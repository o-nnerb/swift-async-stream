// Copyright 2026 Brenno Giovanini de Moura
// SPDX-License-Identifier: Apache-2.0

/// Owns the chain of published elements and the window kept for consumers that fall behind.
///
/// A consumer holds the cell it is parked on, and each cell holds its successor. What the chain
/// holds on top of that, set by ``Retention``, is what decides the floor on memory: while it
/// holds a head, nothing behind that head can ever be released. Without one, a cell goes away as
/// soon as the slowest consumer has moved past it.
final class NodeChain<Element: Sendable>: @unchecked Sendable {

    // MARK: - Inner types

    /// What producing an element leaves for the caller to do once every lock is released.
    ///
    /// Besides the consumers to wake, it owns whatever the chain let go of. Any of it may be the
    /// last reference to an element, whose `deinit` is free to call back into the subject, so it
    /// has to stay alive until the critical section is over.
    struct Publication {
        /// The cells to signal, in the order they should be woken.
        var signals = [NodeSubject<Element>]()
        /// Elements the buffering policy discarded.
        var discarded = [Element]()
        /// The cell that stopped being the latest one.
        var previous: NodeSubject<Element>?
        /// A cell the chain only looked at, and may be the last to let go of.
        var inspected: NodeSubject<Element>?
    }

    /// What the chain keeps alive by itself, whether or not anyone is subscribed.
    enum Retention: Sendable {
        /// The whole window, for subjects that replay it to new subscribers.
        case window
        /// Only the latest element, for subjects that hand it to new subscribers.
        case latest
        /// Nothing, for subjects that only broadcast future elements.
        case nothing
    }

    /// A cell the chain can still trim without being the one that keeps it alive.
    private struct WeakCell {
        weak var node: NodeSubject<Element>?
    }

    // MARK: - Internal properties

    /// Subscription point for a subject that only broadcasts future elements.
    var futureCursor: NodeSubject<Element> {
        lock.withLock { _tail }
    }

    /// Subscription point for a subject that replays its current element.
    var currentCursor: NodeSubject<Element> {
        lock.withLock { _latest ?? _tail }
    }

    /// Elements currently retained by the chain's replay window.
    ///
    /// Zero when the chain holds no window, either because its ``Retention`` never asked for one
    /// or because the head has been handed over. What stays alive is then decided by where the
    /// consumers are standing.
    var count: Int {
        lock.withLock { _count }
    }

    /// Whether the chain still holds a replayable window.
    var holdsBuffer: Bool {
        lock.withLock { _head != nil }
    }

    /// Slots held by the queue that trims a chain without a head. For tests.
    var trimmableStorageCount: Int {
        lock.withLock { _trimmable.storageCount }
    }

    // MARK: - Private properties

    private let lock = Lock()
    private let policy: SubjectBufferingPolicy
    private let retention: Retention

    // MARK: - Unsafe properties

    // Only set under `.window`, and given up by `.untilFirstIteration`. Everything behind the
    // head is retained through it, so releasing it is what actually frees memory.
    private var _head: NodeSubject<Element>?

    private var _latest: NodeSubject<Element>?
    private var _tail: NodeSubject<Element>
    private var _count = 0
    private var _isCompleted = false

    // Oldest first. Stands in for the head when trimming a chain that has none: the cells still
    // alive are the ones some consumer can reach. Only used under `.bufferingNewest`.
    private var _trimmable = FIFOQueue<WeakCell>()

    // MARK: - Inits

    init(policy: SubjectBufferingPolicy, retention: Retention = .window) {
        if case .bufferingNewest(let limit) = policy {
            precondition(limit >= 1, "bufferingNewest requires a limit of at least one element")
        }

        let node = NodeSubject<Element>()

        self.policy = policy
        self.retention = retention
        _head = retention == .window ? node : nil
        _tail = node
    }

    convenience init(
        _ element: Element,
        policy: SubjectBufferingPolicy,
        retention: Retention = .window
    ) {
        self.init(policy: policy, retention: retention)
        send(element)
    }

    deinit {
        finish()
    }

    // MARK: - Internal methods

    /// Subscription point for a subject that replays everything still inside the window.
    ///
    /// Under ``SubjectBufferingPolicy/untilFirstIteration`` this hands the window over and the
    /// chain stops holding it, which makes the call single use.
    ///
    /// - Returns: The oldest retained cell, or `nil` when the window has already been handed
    /// over. Never the tail: giving a second reader whatever happened to survive would be a
    /// partial result that changes with how far the first reader got.
    func makeReplayCursorIfAvailable() -> NodeSubject<Element>? {
        lock.withLock { () -> NodeSubject<Element>? in
            guard let head = _head else {
                return nil
            }

            if case .untilFirstIteration = policy {
                _head = nil
                _count = .zero
            }

            return head
        }
    }

    /// Same as ``makeReplayCursorIfAvailable()``, for callers with no way to report the misuse.
    /// - Warning: Traps when the window has already been handed over.
    func makeReplayCursor() -> NodeSubject<Element> {
        guard let cursor = makeReplayCursorIfAvailable() else {
            preconditionFailure(
                """
                This subject buffers only until its first iteration and has already been \
                iterated. Create one subject per consumer, or use a policy that keeps the \
                buffer for every subscriber.
                """
            )
        }

        return cursor
    }

    /// Appends an element and hands back what is left to do outside the lock.
    ///
    /// - Important: Signal the cells, and let the publication go, only after releasing every
    /// lock the caller holds. Resuming a continuation or releasing an element inside a critical
    /// section invites deadlock, priority inversion and reentrancy.
    @discardableResult
    func produce(_ element: Element) -> Publication {
        lock.withLock { () -> Publication in
            var publication = Publication()

            guard !_isCompleted, let next = _tail.fill(element) else {
                return publication
            }

            let filled = _tail
            publication.signals.append(filled)

            if retention != .nothing {
                publication.previous = _latest
                _latest = filled
            }

            _tail = next

            // Only counts what the chain itself is holding. Without a head it retains no
            // window, so there is nothing to count.
            if _head != nil {
                _count += 1
                _trim(into: &publication)
            } else if retention != .window {
                _trimWithoutHead(appending: filled, into: &publication)
            }

            return publication
        }
    }

    /// Ends the chain and hands back the cell whose consumers have to be woken.
    /// - Important: Same signalling rule as ``produce(_:)``.
    func complete() -> NodeSubject<Element>? {
        lock.withLock { () -> NodeSubject<Element>? in
            guard !_isCompleted else {
                return nil
            }

            _isCompleted = true
            _tail.complete()
            return _tail
        }
    }

    /// Appends an element and wakes its consumers.
    /// - Warning: Never call while holding a lock. Use ``produce(_:)`` instead and signal after
    /// releasing it.
    func send(_ element: Element) {
        let publication = produce(element)

        for node in publication.signals {
            node.producer.signal()
        }
    }

    /// Ends the chain and wakes its consumers.
    /// - Warning: Same rule as ``send(_:)``.
    func finish() {
        complete()?.producer.signal()
    }

    // MARK: - Unsafe methods

    /// Trims the window down to the policy limit.
    ///
    /// The discarded cells are added to the ones to signal, so anyone parked on them skips
    /// forward instead of stalling.
    /// - Warning: Lockless. The caller must be holding ``lock``.
    private func _trim(into publication: inout Publication) {
        guard case .bufferingNewest(let limit) = policy else {
            return
        }

        // `limit` is at least one, so the latest cell is never reachable here: dropping stops
        // while at least one produced cell remains.
        while _count > limit, let head = _head, let next = head.nextNode {
            _discard(head, into: &publication)

            _head = next
            _count -= 1
        }
    }

    /// Same as ``_trim(into:)``, for a chain that leaves the cells to its consumers.
    /// - Warning: Lockless. The caller must be holding ``lock``.
    private func _trimWithoutHead(
        appending node: NodeSubject<Element>,
        into publication: inout Publication
    ) {
        guard case .bufferingNewest(let limit) = policy else {
            return
        }

        _trimmable.append(WeakCell(node: node))

        // Cells die oldest first, since each one holds its successor, so clearing the dead
        // ones from the front keeps the queue no longer than what consumers still hold.
        while let oldest = _trimmable.first {
            // Reading a weak reference takes a strong one, and the consumer holding the cell
            // may let go meanwhile. Read it once, and never release it here.
            let node = oldest.node

            guard node == nil || _trimmable.count > limit else {
                publication.inspected = node
                return
            }

            _ = _trimmable.popFirst()

            if let node {
                _discard(node, into: &publication)
            }
        }
    }

    /// - Warning: Lockless. The caller must be holding ``lock``.
    private func _discard(_ node: NodeSubject<Element>, into publication: inout Publication) {
        if let element = node.drop() {
            publication.discarded.append(element)
        }

        publication.signals.append(node)
    }
}
