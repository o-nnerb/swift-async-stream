# Controlling test execution

Attach background tasks to a test, and limit how many tests run at once.

## Attach detached tasks

`SwiftAsyncStream` starts some work with `Task.detachedUnlessDisabled`, such as the drain loop of
`SerialCoalescingQueue` and the watchdog of `AsyncLock`. Detached work does not see the test's task
locals, so leak trackers and similar tools cannot follow it. The same applies to your own calls.

``TaskDetachmentDisabledTrait`` turns those into ordinary tasks, for a test or a whole suite:

```swift
@Suite(.taskDetachmentDisabled)
struct CacheTests {

    @Test
    func flushSeesTaskLocals() async throws {
        // ...
    }
}
```

## Limit parallel tests

Some resources, such as a fake server with a few connections, tolerate only so much parallel use.
``Testing/Trait/concurrent(_:)`` caps how many tests holding it run at once:

```swift
@Suite(.concurrent(2))
struct DatabaseTests {
    // At most 2 of these run at the same time.
}
```

Every use without an `id` shares one pool. ``Testing/Trait/concurrent(_:id:)`` creates a pool per
name:

```swift
@Suite(.concurrent(3, id: "fakeServer"))
struct UploadTests {}

@Suite(.concurrent(3, id: "fakeServer"))
struct DownloadTests {}
```

All uses of a pool must give the same limit. A different number traps, because picking one of them
silently would hide a configuration mistake.

Passing `nil` turns the trait off, which is convenient when the limit is optional:

```swift
@Suite(.concurrent(ProcessInfo.processInfo.environment["MAX_CONCURRENT_DB"].flatMap(Int.init)))
struct OptionalLimitTests {}
```
