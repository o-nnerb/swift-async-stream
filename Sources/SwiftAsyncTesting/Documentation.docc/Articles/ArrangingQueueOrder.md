# Arranging queue order in tests

Put waiters in a known order before you release them.

## Overview

Creating a `Task` does not decide when it reaches a lock or a queue, so tasks can arrive in a
different order than they were created. A test that depends on the order has to admit one waiter,
confirm it arrived, and only then create the next.

`SwiftAsyncStream` exposes hooks for this behind `@_spi(Testing)`. They are not part of the stable
API and are meant for test targets only.

```swift
@_spi(Testing) import SwiftAsyncStream
import Testing

@Test
func servesInArrivalOrder() async throws {
    let lock = AsyncLock()
    let order = InlineProperty(wrappedValue: [Int]())

    await lock.lock()

    let first = Task { await lock.withLockVoid { order.withValue { $0.append(1) } } }
    try await lock.waitForPendingOperations(1)

    let second = Task { await lock.withLockVoid { order.withValue { $0.append(2) } } }
    try await lock.waitForPendingOperations(2)

    lock.unlock()
    await first.value
    await second.value

    #expect(order.wrappedValue == [1, 2])
}
```

## The hooks

| Type | Wait with | Inspect |
|---|---|---|
| `AsyncLock` | `waitForPendingOperations(_:timeout:)` | `pendingCount` |
| `AsyncSemaphore` | `waitForWaiters(_:timeout:)` | `waitingCount` |
| `AsyncCancellableSemaphore` | `waitForWaiters(_:timeout:)` | `waitingCount` |
| `AsyncSignal` | `waitForWaiters(_:timeout:)` | `waitingCount` |
| `SerialCoalescingQueue` | `waitForPendingWaiters(_:timeout:)` | `pendingBatchCount`, `pendingWaiterCount`, `runningJob` |

Each wait gives up after 2 seconds by default and throws an error saying how many waiters it
expected and how many it found.

`ReplaySubject` also exposes `bufferedCount` and `holdsBuffer`.
