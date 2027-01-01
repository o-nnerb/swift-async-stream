# Mutual exclusion

Protect state with an asynchronous lock, or with a synchronous one when nothing suspends.

## Choose between the two locks

``Lock`` blocks the calling thread. Use it for a few reads and writes with no `await` between them.
``AsyncLock`` suspends the calling task instead, and can be held across an `await`.

An actor already serializes access to its own state, but it is reentrant: another call can run
while one is suspended. ``AsyncLock`` keeps the section closed until the block returns.

## Use AsyncLock

```swift
let lock = AsyncLock()

let session = try await lock.withLock {
    try await refreshSession()
}
```

``AsyncLock/withLock(function:file:line:_:)`` releases on every path out of the block, including a
throw. The typed error of the block is preserved. Waiters are served in arrival order.

The method is `nonisolated(nonsending)`, so it runs on the caller's actor without hopping. The
block is `@Sendable` and nonisolated, so it cannot touch the caller's actor state directly.
Return a value and assign it after the call.

``AsyncLock/lock(function:file:line:)`` and ``AsyncLock/unlock()`` exist for sections that do not
fit in a closure. Pair them with `defer`:

```swift
await lock.lock()
defer { lock.unlock() }
```

## Do not re-enter

Neither lock is reentrant. Taking an ``AsyncLock`` again from inside its own block suspends the
task behind itself, and it never resumes. A watchdog helps you find this.

## Report sections that run too long

A lock that is never released produces no error. ``AsyncLock/Watchdog`` reports a section that
outlives a deadline, with the call site that holds the lock and those queued behind it:

```swift
#if DEBUG
let lock = AsyncLock(watchdog: .init(seconds: 5))
#else
let lock = AsyncLock()
#endif
```

The report is printed by default. Pass `report:` to send it somewhere else. The watchdog only
reports: it does not release the lock or cancel the holder.

## Use Lock

```swift
final class Counter: @unchecked Sendable {

    private let lock = Lock()
    private var value = 0

    func increment() -> Int {
        lock.withLock {
            value += 1
            return value
        }
    }
}
```

Keep the section short. Do not resume a continuation or call code you were given while holding the
lock. For a single value, ``InlineProperty`` wraps this pattern:

```swift
let counter = InlineProperty(wrappedValue: 0)

counter.withValue { $0 += 1 }
```

Use ``InlineProperty/withValue(_:)`` whenever the new value depends on the old one.
`counter.wrappedValue += 1` takes the lock twice and loses updates under contention.
