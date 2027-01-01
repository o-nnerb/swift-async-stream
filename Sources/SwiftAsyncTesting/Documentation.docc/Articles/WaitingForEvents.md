# Waiting for asynchronous events

Replace sleeps with expectations.

## Overview

``AsyncExpectation`` counts fulfillments, and ``expectations(_:timeout:)`` suspends until the count
is reached. It works with Swift Testing and XCTest. Misuse, such as fulfilling too many times, is
reported with `Issue.record` at the place where the expectation was created, or with `XCTFail`
outside Swift Testing.

## Wait for a number of events

```swift
import SwiftAsyncTesting
import Testing

@Test
func publishesEveryValue() async throws {
    let subject = EventSubject<Int>()
    let subscription = subject.makeAsyncIterator()

    let expectation = AsyncExpectation()
    expectation.expectedFulfillmentCount = 3

    Task {
        var iterator = subscription

        while await iterator.next() != nil {
            expectation.fulfill()
        }
    }

    subject.send(1)
    subject.send(2)
    subject.send(3)

    try await expectations([expectation], timeout: 1)
}
```

The iterator is created before the first `send`. Creating it inside the task would let the values
go out before anyone subscribed.

## When it times out

The default timeout is 60 seconds. When it passes, ``expectations(_:timeout:)`` throws
``AsyncExpectationTimeout``, which carries the description, where the expectation was created, and
how many fulfillments arrived out of how many were expected. The description defaults to the name
of the function that created it. Pass `description:` when a test has more than one.

## Extra fulfillments

Fulfilling more often than expected is a failure. Set ``AsyncExpectation/assertForOverFulfill`` to
`false` to allow it.

## Check that something does not happen

An inverted expectation fails if it is fulfilled.

```swift
let expectation = AsyncExpectation(description: "no retry")
expectation.isInverted = true

try await expectations([expectation], timeout: 0.2)
```

The only way to confirm that nothing happened is to wait the whole timeout, so pass a short one. A
fulfillment fails the test immediately.
