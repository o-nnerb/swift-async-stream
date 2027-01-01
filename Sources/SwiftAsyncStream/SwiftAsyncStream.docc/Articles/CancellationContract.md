# The cancellation contract

Why some primitives ignore cancellation and others throw.

## Overview

The rule is this: a primitive whose release is guaranteed is cancellation transparent, and a
primitive whose release is not guaranteed must be cancellable.

Cancellation in Swift is cooperative. It does not stop a task, and it never resumes a suspended
continuation on its own. So a primitive has two honest options when a waiter is cancelled. It can
leave the waiter in the queue, which is safe only if the queue is guaranteed to drain. Or it can
pull the waiter out and resume it, which requires a way to say "you did not acquire", which in
turn requires throwing.

| Primitive | When a waiter is cancelled | Because |
|---|---|---|
| ``AsyncLock`` | it still takes its turn | the holder releases through `defer` |
| ``AsyncSemaphore`` | it still takes its turn | the permit comes back through `defer` |
| ``AsyncCancellableSemaphore`` | `CancellationError` | permits can be held for an unbounded time |
| ``AsyncSignal`` | `CancellationError` | nothing guarantees `signal()` ever arrives |
| ``SerialCoalescingQueue`` | `CancellationError`, if its job has not started | a waiter can leave before dispatch |
| Subjects | the sequence ends | `next()` returns `nil` and `for await` exits |

## Transparent waiting

A cancelled task that is queued on an ``AsyncLock`` or an ``AsyncSemaphore`` still gets its turn
and runs the critical section. If the work is pointless once the task is cancelled, check inside
the section:

```swift
try await lock.withLock {
    try Task.checkCancellation()
    return try await work()
}
```

The throw leaves the closure, and the lock is released as usual.

There is no third option. A non-throwing `lock()` that returned early on cancellation would
either let the caller into a section it does not own, or never resume it. The second is a task
suspended forever with no error, no crash and no log.

## Cancellable waiting

``AsyncSignal`` and ``AsyncCancellableSemaphore`` throw as soon as the task is cancelled, including
when it was already cancelled before it asked.

```swift
do {
    try await ready.wait()
} catch {
    // Cancelled. The signal did not open for this task.
    return
}
```

With ``AsyncCancellableSemaphore`` there is one race to know about. A waiter that is handed a permit
at the moment it is cancelled keeps the permit, and `wait` returns normally. Use
``AsyncCancellableSemaphore/withPermit(function:file:line:_:)`` so the permit goes back on every
path.

## Work that has already started

Cancellation removes waiters. It does not reach work that another caller depends on. A
``SerialCoalescingQueue`` job that is already running finishes, and every caller that joined it,
cancelled or not, receives its result.
