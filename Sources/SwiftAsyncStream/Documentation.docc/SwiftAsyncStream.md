# ``SwiftAsyncStream``

Concurrency primitives and multi-subscriber subjects for Swift's async/await, built on a single
suspension primitive and a single locking primitive.

@Metadata {

    @PageColor(purple)

    @Available(macOS, introduced: "12.0")
    @Available(iOS, introduced: "15.0")
    @Available(tvOS, introduced: "15.0")
    @Available(watchOS, introduced: "9.0")
    @Available("Swift", introduced: "6.4")

    @SupportedLanguage(swift)
}

## Overview

The standard library and [swift-async-algorithms](https://github.com/apple/swift-async-algorithms)
cover operators and single-consumer channels. ``SwiftAsyncStream`` covers what sits underneath
them: mutual exclusion, events, permits, coalescing, and Combine style subjects that broadcast to
every subscriber at once.

It deliberately does not reimplement operators. Reach for swift-async-algorithms for `map`,
`debounce`, `combineLatest` and friends, and use `eraseToAnyAsyncSequence()` to connect the two.

Start with <doc:GettingStarted>. Before you put a primitive in production, read
<doc:CancellationContract>: it is the one design rule the whole package turns on.

## Topics

### Essentials

- <doc:GettingStarted>
- <doc:CancellationContract>

### Mutual exclusion

- <doc:MutualExclusion>
- ``AsyncLock``
- ``Lock``

### Coordinating tasks

- <doc:CoordinatingTasks>
- ``AsyncSemaphore``
- ``AsyncCancellableSemaphore``
- ``AsyncSignal``

### Coalescing work

- <doc:CoalescingWork>
- ``SerialCoalescingQueue``
- ``CoalescingJob``

### Broadcasting values

- <doc:BroadcastingValues>
- ``EventSubject``
- ``ValueSubject``
- ``ReplaySubject``
- ``SubjectBufferingPolicy``
- ``SubjectAsyncIterator``
- ``AnyAsyncSequence``

### Deadlines and background tasks

- <doc:DeadlinesAndBackgroundTasks>
- ``withTaskTimeout(seconds:of:body:)``
- ``TaskTimeoutError``
- ``_Concurrency/Task/detachedUnlessDisabled(priority:operation:)-6kfkn``
- ``_Concurrency/Task/detachedUnlessDisabled(priority:operation:)-6vbe1``

### Supporting types

- ``FIFOQueue``
- ``InlineProperty``

### Maintaining your code

- <doc:DebuggingStuckTasks>
- <doc:Migrating>
