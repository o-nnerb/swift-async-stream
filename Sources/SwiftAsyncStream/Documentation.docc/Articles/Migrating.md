# Migrating between versions

What to change when you update the package.

## To 3.0.2, from 3.0.0 or 3.0.1

``AsyncLock``, ``AsyncSemaphore`` and ``AsyncSignal`` no longer take an
`isolation: isolated (any Actor)? = #isolation` parameter on `withLock`, `withLockVoid`, `lock`,
`withPermit`, `withPermitVoid` and `wait`. They are now `nonisolated(nonsending)`
([SE-0461](https://github.com/swiftlang/swift-evolution/blob/main/proposals/0461-async-function-isolation.md)),
which runs them on the caller's actor without a parameter.

The argument was defaulted, so most code does not change. If you passed it, delete it:

```swift
// Before
await lock.withLock(isolation: self) { … }

// After
await lock.withLock { … }
```

An uncontended `wait()` or `lock()` called from the main actor no longer suspends, so other work
queued on the main actor does not run in the middle of it. The `block` of `withLock` and
`withPermit` is still `@Sendable` and nonisolated.

This release also adds ``AsyncCancellableSemaphore``.

## To 3.0, from 2.x

The minimum toolchain is Swift 6.4. There are no API changes. If you are on Swift 6.2 or 6.3, stay
on 2.1.x.

## To 2.0, from 1.x

| 1.x | 2.0 |
|---|---|
| `PassthroughSubject` | ``EventSubject`` |
| `await signal.wait()` | `try await signal.wait()`, which throws on cancellation |
| `withTaskTimeout` throwing `CancellationError` on timeout | throws ``TaskTimeoutError`` |
| `expectations` throwing `CancellationError` on timeout | throws `AsyncExpectationTimeout` |
| `node.stateDataSource`, `node.nextDataSource` | `node.snapshot` |
| `AsyncOperation.State.finished` | `.running` |
| `InlineProperty: Sendable` | conditional on `Value: Sendable` |

These changes do not break compilation:

- A cancelled waiter now terminates. In 1.x, cancelling a task waiting on ``AsyncSignal``, or on
  anything built over it, left the task suspended forever.
- ``AnyAsyncSequence`` no longer shares one iterator between consumers.
- `AsyncExpectation.fulfill()` is atomic, so concurrent calls no longer lose a count.
- Inverted expectations fail as soon as they are fulfilled.
- Foundation is no longer imported. Import it yourself if you relied on receiving it.
- ``InlineProperty`` gained ``InlineProperty/withValue(_:)`` for updates that depend on the current
  value.

Tests that passed in 1.x because a hang was hidden may now fail and report it.
