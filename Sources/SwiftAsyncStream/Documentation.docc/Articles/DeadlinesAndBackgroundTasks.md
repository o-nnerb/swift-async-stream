# Deadlines and background tasks

Limit how long an operation is awaited, and start tasks that tests can still follow.

## Set a deadline

```swift
do {
    let profile = try await withTaskTimeout(seconds: 5) {
        try await fetchProfile("42")
    }
    print(profile)
} catch let error as TaskTimeoutError {
    print("Gave up after \(error.seconds)s")
}
```

``TaskTimeoutError`` is distinct from `CancellationError`, so you can retry a slow operation
without retrying one your caller abandoned.

The operation and the timer are children of the current task. Cancelling the caller cancels both.

## The operation has to cooperate

At the deadline the operation is cancelled, and `withTaskTimeout` still waits for it to return, as
any task group does. An operation that ignores cancellation delays the call for as long as it runs.
The call then throws ``TaskTimeoutError``, and the late result is discarded.

## Start a detached task

`Task.detached` starts work that inherits neither priority nor task-local values from its caller.
That is often what a drain loop or a monitor wants, and it also hides the work from test tools that
rely on task locals.

``_Concurrency/Task/detachedUnlessDisabled(priority:operation:)-6kfkn`` behaves like `Task.detached` in
production. A test can turn it into a plain `Task` with the `.taskDetachmentDisabled` trait from
`SwiftAsyncTesting`.

```swift
Task.detachedUnlessDisabled(priority: .utility) {
    await flushCache()
}
```
