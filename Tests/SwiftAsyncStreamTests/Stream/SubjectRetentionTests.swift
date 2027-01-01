// Copyright 2026 Brenno Giovanini de Moura
// SPDX-License-Identifier: Apache-2.0

import Testing

@testable import SwiftAsyncStream

/// An element is released once the slowest live subscriber has passed it.
struct SubjectRetentionTests {

    private final class Box: Sendable {

        let value: Int
        private let onDeinit: @Sendable () -> Void

        init(_ value: Int, onDeinit: @escaping @Sendable () -> Void = {}) {
            self.value = value
            self.onDeinit = onDeinit
        }

        deinit {
            onDeinit()
        }
    }

    private struct WeakBox {
        weak var box: Box?
    }

    private func send(
        _ values: ClosedRange<Int>,
        to send: (Box) -> Void
    ) -> [WeakBox] {
        values.map { value in
            let box = Box(value)
            send(box)
            return WeakBox(box: box)
        }
    }

    private func alive(_ boxes: [WeakBox]) -> [Int] {
        boxes.compactMap { $0.box?.value }
    }

    // MARK: - EventSubject

    @Test(arguments: [SubjectBufferingPolicy.unbounded, .bufferingNewest(3)])
    func eventSubjectKeepsNothingWithoutSubscribers(policy: SubjectBufferingPolicy) {
        let subject = EventSubject<Box>(bufferingPolicy: policy)

        let boxes = send(1...1000, to: subject.send)

        #expect(alive(boxes) == [])
        withExtendedLifetime(subject) {}
    }

    @Test
    func eventSubjectReleasesWhatTheSlowestSubscriberHasPassed() async {
        let subject = EventSubject<Box>()
        var fast = subject.makeAsyncIterator()
        var slow = subject.makeAsyncIterator()

        let boxes = send(1...3, to: subject.send)

        for value in 1...3 {
            #expect(await fast.next()?.value == value)
        }

        #expect(alive(boxes) == [1, 2, 3])

        #expect(await slow.next()?.value == 1)
        #expect(alive(boxes) == [2, 3])

        #expect(await slow.next()?.value == 2)
        #expect(await slow.next()?.value == 3)
        #expect(alive(boxes) == [])
    }

    @Test
    func eventSubjectReleasesWhatAnAbandonedSubscriberHeld() {
        let subject = EventSubject<Box>()
        var iterator: EventSubject<Box>.AsyncIterator? = subject.makeAsyncIterator()

        let boxes = send(1...3, to: subject.send)

        #expect(alive(boxes) == [1, 2, 3])
        withExtendedLifetime(iterator) {}

        iterator = nil

        #expect(alive(boxes) == [])
        withExtendedLifetime(subject) {}
    }

    @Test
    func eventSubjectTrimsForAStalledSubscriber() async {
        let subject = EventSubject<Box>(bufferingPolicy: .bufferingNewest(2))
        var iterator = subject.makeAsyncIterator()

        let boxes = send(1...10, to: subject.send)

        #expect(alive(boxes) == [9, 10])
        #expect(await iterator.next()?.value == 9)
        #expect(await iterator.next()?.value == 10)
        #expect(alive(boxes) == [])
    }

    // MARK: - ValueSubject

    @Test(arguments: [SubjectBufferingPolicy.unbounded, .bufferingNewest(3)])
    func valueSubjectKeepsOnlyTheCurrentValueWithoutSubscribers(policy: SubjectBufferingPolicy) {
        let subject = ValueSubject(Box(0), bufferingPolicy: policy)

        let boxes = send(1...1000) { subject.value = $0 }

        #expect(alive(boxes) == [1000])
        #expect(subject.value.value == 1000)
    }

    @Test
    func valueSubjectReleasesWhatTheSubscriberHasPassed() async {
        let subject = ValueSubject(Box(0))
        var iterator = subject.makeAsyncIterator()

        let boxes = send(1...3) { subject.value = $0 }

        #expect(alive(boxes) == [1, 2, 3])

        for value in 0...3 {
            #expect(await iterator.next()?.value == value)
        }

        #expect(alive(boxes) == [3])
    }

    @Test
    func valueSubjectTrimsForAStalledSubscriber() async {
        let subject = ValueSubject(Box(0), bufferingPolicy: .bufferingNewest(2))
        var iterator = subject.makeAsyncIterator()

        let boxes = send(1...10) { subject.value = $0 }

        #expect(alive(boxes) == [9, 10])
        #expect(await iterator.next()?.value == 9)
        #expect(await iterator.next()?.value == 10)
        #expect(alive(boxes) == [10])
    }

    /// Replacing the value can now be what frees the previous one, so its `deinit` must not run
    /// while the subject is holding a lock.
    @Test
    func aReplacedValueCanWriteBackFromItsDeinit() {
        let subject = ValueSubject(Box(0))

        subject.value = Box(1) { subject.value = Box(3) }
        subject.value = Box(2)

        #expect(subject.value.value == 3)
    }

    // MARK: - Releasing outside the locks

    // Each `deinit` below takes the subject's lock again, so releasing the element while that
    // lock is held crashes the test process.

    @Test(arguments: [SubjectBufferingPolicy.unbounded, .bufferingNewest(1)])
    func eventSubjectElementsCanUseTheSubjectFromTheirDeinit(policy: SubjectBufferingPolicy) {
        let subject = EventSubject<Box>(bufferingPolicy: policy)
        let stalled = subject.makeAsyncIterator()
        let released = InlineProperty(wrappedValue: 0)

        for value in 1...5 {
            subject.send(
                Box(value) {
                    _ = subject.makeAsyncIterator()
                    released.wrappedValue += 1
                }
            )
        }

        #expect(released.wrappedValue == (policy == .unbounded ? 0 : 4))
        withExtendedLifetime(stalled) {}
    }

    @Test(arguments: [1, 3], [false, true])
    func valueSubjectElementsCanUseTheSubjectFromTheirDeinit(limit: Int, isStalled: Bool) {
        let subject = ValueSubject(Box(0), bufferingPolicy: .bufferingNewest(limit))
        let stalled = isStalled ? subject.makeAsyncIterator() : nil
        let released = InlineProperty(wrappedValue: 0)

        for value in 1...10 {
            subject.value = Box(value) {
                _ = subject.value
                _ = subject.makeAsyncIterator()
                released.wrappedValue += 1
            }
        }

        #expect(released.wrappedValue == (isStalled ? 10 - limit : 9))
        withExtendedLifetime(stalled) {}
    }

    @Test
    func replaySubjectElementsCanUseTheSubjectWhenTrimmed() {
        let subject = ReplaySubject<Box>(bufferingPolicy: .bufferingNewest(1))
        let released = InlineProperty(wrappedValue: 0)

        for value in 1...5 {
            subject.send(
                Box(value) {
                    _ = subject.makeAsyncIterator()
                    released.wrappedValue += 1
                }
            )
        }

        #expect(released.wrappedValue == 4)
    }

    @Test
    func replaySubjectElementsCanUseTheSubjectAfterTheHandover() async {
        let subject = ReplaySubject<Box>(bufferingPolicy: .untilFirstIteration)
        var iterator = subject.makeAsyncIterator()
        let released = InlineProperty(wrappedValue: 0)

        subject.send(
            Box(1) {
                _ = subject.makeIteratorIfAvailable()
                released.wrappedValue += 1
            }
        )

        #expect(await iterator.next()?.value == 1)

        subject.send(Box(2))

        #expect(released.wrappedValue == 1)
    }

    // MARK: - Concurrency

    /// The limit is never reached, so the only thing the publisher does with the old cells is
    /// look at whether they are still alive, while the consumer is letting go of them.
    @Test
    func lookingAtACellNeverMakesThePublisherReleaseItUnderTheLock() async {
        let subject = EventSubject<Box>(bufferingPolicy: .bufferingNewest(1_000_000))
        var iterator = subject.makeAsyncIterator()

        let consumer = Task {
            var count = 0

            while let box = await iterator.next(), box.value == count {
                count += 1
            }

            return count
        }

        for value in 0..<200_000 {
            subject.send(Box(value) { _ = subject.makeAsyncIterator() })
        }

        subject.completed()

        #expect(await consumer.value == 200_000)
    }

    /// A consumer racing a publisher that is trimming sees gaps, but never goes backwards and
    /// never misses the last element.
    @Test(arguments: [SubjectBufferingPolicy.unbounded, .bufferingNewest(1), .bufferingNewest(8)])
    func consumersRacingThePublisherStayInOrder(policy: SubjectBufferingPolicy) async {
        let subject = EventSubject<Box>(bufferingPolicy: policy)
        let iterators = (0..<4).map { _ in subject.makeAsyncIterator() }

        await withTaskGroup(of: Void.self) { group in
            for var iterator in iterators {
                group.addTask {
                    var last = -1

                    while let box = await iterator.next() {
                        if policy == .unbounded {
                            #expect(box.value == last + 1)
                        } else {
                            #expect(box.value > last)
                        }

                        last = box.value
                    }

                    #expect(last == 19_999)
                }
            }

            group.addTask {
                for value in 0..<20_000 {
                    subject.send(Box(value))
                }

                subject.completed()
            }
        }
    }

    // MARK: - Long chains

    @Test(arguments: [SubjectBufferingPolicy.unbounded, .bufferingNewest(100_000)])
    func abandoningASubscriberReleasesALongChain(policy: SubjectBufferingPolicy) {
        let subject = EventSubject<Box>(bufferingPolicy: policy)
        var iterator: EventSubject<Box>.AsyncIterator? = subject.makeAsyncIterator()

        let boxes = send(1...200_000, to: subject.send)

        #expect(!alive(boxes).isEmpty)
        withExtendedLifetime(iterator) {}

        iterator = nil

        #expect(alive(boxes) == [])
        withExtendedLifetime(subject) {}
    }
}
