# Debugging stuck tasks

Find out who holds a primitive and who is waiting for it.

## Overview

A task that waits for something that never happens leaves no trace. The primitives record the
function, file and line of each waiter, and print them in `debugDescription`.

```swift
print(lock)
```

```text
AsyncLock
holder: running (refresh() at App/Session.swift:12)
pending (1):
  - waiting (reload() at App/Feed.swift:40)
```

| Type | The description lists |
|---|---|
| ``AsyncLock`` | the holder and the queue |
| ``AsyncSemaphore`` | free permits and the queue |
| ``AsyncCancellableSemaphore`` | free permits and the queue |
| ``AsyncSignal`` | whether it is open, and the queue |
| ``SerialCoalescingQueue`` | the running job and the waiting ones, with their number of callers |

``SerialCoalescingQueue`` is an actor, so read it with `await queue.debugDescription`.

## Read the result

- The same call site holding a lock and waiting for it means the lock was taken twice.
- A semaphore with no free permits and a growing queue usually means a `wait` without a matching
  `signal`. The `withPermit` methods prevent this.
- A closed signal with waiters means `signal()` was not called yet.
- A queue whose running job never changes has an operation that does not return, or one that
  submits to its own queue.

## Catch it automatically

For ``AsyncLock``, pass a ``AsyncLock/Watchdog`` and the report arrives without you asking. See
<doc:MutualExclusion>.
