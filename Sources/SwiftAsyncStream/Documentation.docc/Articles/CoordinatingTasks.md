# Coordinating tasks

Bound how many tasks run at once, or hold them until something happens.

## Bound concurrency

``AsyncSemaphore`` admits a fixed number of tasks at a time.

```swift
let semaphore = AsyncSemaphore(permits: 4)

await withTaskGroup(of: Void.self) { group in
    for url in urls {
        group.addTask {
            await semaphore.withPermitVoid { await download(url) }
        }
    }
}
```

Waiters are served in arrival order, and a returned permit goes to the first of them. Prefer
``AsyncSemaphore/withPermit(function:file:line:_:)`` over calling `wait` and `signal` yourself,
because it returns the permit on every path. Like the locks, semaphores are not reentrant.

## Let cancelled callers leave

When a permit can be held for as long as a server takes to answer, a caller that was cancelled
should not stay in line. ``AsyncCancellableSemaphore`` removes it and throws.

```swift
let slots = AsyncCancellableSemaphore(permits: 2)

try await slots.withPermitVoid {
    try await send(request)
}
```

If the task is cancelled before it gets a permit, the closure never runs and there is nothing to
give back. Once the closure is running, cancelling the task behaves as it does in any other code.

## Wait for an event

``AsyncSignal`` is a gate. Tasks that call `wait` suspend while it is closed, and
``AsyncSignal/signal()`` opens it for all of them at once.

```swift
let ready = AsyncSignal()

Task {
    await loadConfiguration()
    ready.signal()
}

try await ready.wait()
```

The gate stays open after `signal()`, so later calls to `wait` return immediately. Close it again
with ``AsyncSignal/lock()``. Create it with `AsyncSignal(true)` to start open.

Do not build an event out of an ``AsyncSemaphore`` with zero permits. Its waiters cannot be
cancelled, so if the signal never arrives they never resume.
