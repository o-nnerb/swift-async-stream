# Coalescing identical work

Run a burst of equal requests once, and serialize everything else.

## Overview

``SerialCoalescingQueue`` runs one job at a time. A job submitted while an equal job is waiting at
the back of the queue does not get its own slot: both callers share one execution and receive the
same result.

## Describe the job

A job is any type conforming to ``CoalescingJob``. Equality is the whole policy, so include in the
job everything that changes the result.

```swift
struct RefreshJob: CoalescingJob {
    let accountID: String
}
```

## Submit it

```swift
let queue = SerialCoalescingQueue<RefreshJob, Profile>()

let profile = try await queue.submit(RefreshJob(accountID: "42")) { job in
    try await fetchProfile(job.accountID)
}
```

The operation must depend only on the job. When two submissions coalesce, only the first operation
runs and the second is discarded.

## What coalesces

- Only the last waiting job can be joined. Submitting A, B, A runs three executions.
- A job that already started cannot be joined, so a caller never receives a result computed by an
  execution that began before it asked.
- A type can refuse to share by returning `false` from ``CoalescingJob/isCoalescable``.

## Errors and cancellation

An error thrown by the operation reaches every caller that shared it.

A caller that is cancelled while its job is still waiting leaves the queue and gets
`CancellationError`. If every caller of a job leaves, the job never runs. Once a job has started it
runs to completion, and its callers receive its result even if they were cancelled meanwhile.

## Avoid deadlocks

The queue is not reentrant. An operation that submits to its own queue waits for a job that cannot
start until the operation returns.

## Wait for the queue to drain

The queue runs jobs in a background task. Tests can wait for it before finishing:

```swift
await queue.waitUntilIdle()
```
