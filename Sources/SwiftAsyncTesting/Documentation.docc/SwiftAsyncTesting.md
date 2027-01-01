# ``SwiftAsyncTesting``

`AsyncExpectation`, the equivalent of `XCTestExpectation` that Swift Testing does not ship.

@Metadata {

    @PageColor(green)

    @Available(macOS, introduced: "12.0")
    @Available(iOS, introduced: "15.0")
    @Available(tvOS, introduced: "15.0")
    @Available(watchOS, introduced: "9.0")
    @Available("Swift", introduced: "6.4")

    @SupportedLanguage(swift)
}

## Overview

``SwiftAsyncTesting`` lets a test wait for a known number of asynchronous events instead of
guessing with `Task.sleep`, and adds Swift Testing traits that control how tests run. It
re-exports `SwiftAsyncStream`, so one import gives you both.

## Topics

### Expectations

- <doc:WaitingForEvents>
- ``AsyncExpectation``
- ``expectations(_:timeout:)``
- ``AsyncExpectationTimeout``

### Traits

- <doc:ControllingTestExecution>
- ``TaskDetachmentDisabledTrait``
- ``ConcurrentExecutionTrait``

### Deterministic tests

- <doc:ArrangingQueueOrder>
