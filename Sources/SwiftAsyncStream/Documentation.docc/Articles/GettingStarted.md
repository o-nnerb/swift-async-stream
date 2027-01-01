# Getting started

Add the package, then pick a primitive by the problem you have.

## Add the package

```swift
.package(url: "https://github.com/o-nnerb/swift-async-stream.git", from: "3.0.2")
```

The package ships two libraries. `SwiftAsyncStream` is the one your app links.
`SwiftAsyncTesting` adds expectations and test traits, and belongs only in test targets.

```swift
.target(name: "MyTarget", dependencies: [
    .product(name: "SwiftAsyncStream", package: "swift-async-stream")
])

.testTarget(name: "MyTargetTests", dependencies: [
    .product(name: "SwiftAsyncTesting", package: "swift-async-stream")
])
```

It requires Swift 6.4 and runs on iOS 15, macOS 12, tvOS 15, watchOS 9, Linux and Windows. It has
no dependencies and does not import Foundation.

## Pick a primitive

| You need | Use | Read |
|---|---|---|
| One task at a time in a section that suspends | ``AsyncLock`` | <doc:MutualExclusion> |
| A short synchronous critical section | ``Lock`` | <doc:MutualExclusion> |
| At most N tasks at a time, every caller must run | ``AsyncSemaphore`` | <doc:CoordinatingTasks> |
| At most N tasks at a time, cancelled callers should leave | ``AsyncCancellableSemaphore`` | <doc:CoordinatingTasks> |
| Tasks that wait until something happens | ``AsyncSignal`` | <doc:CoordinatingTasks> |
| Identical requests that should run once | ``SerialCoalescingQueue`` | <doc:CoalescingWork> |
| Every subscriber receiving every value | ``EventSubject``, ``ValueSubject``, ``ReplaySubject`` | <doc:BroadcastingValues> |
| A deadline on an operation | ``withTaskTimeout(seconds:of:body:)`` | <doc:DeadlinesAndBackgroundTasks> |

## A first example

A token refresh is a typical case. Many requests notice at the same moment that the token expired,
and only one of them should refresh it.

```swift
import SwiftAsyncStream

final class Session: Sendable {

    private let lock = AsyncLock()
    private let token = InlineProperty<String?>(wrappedValue: nil)

    func validToken(refresh: @Sendable () async throws -> String) async throws -> String {
        try await lock.withLock {
            if let current = token.wrappedValue {
                return current
            }

            let fresh = try await refresh()
            token.wrappedValue = fresh
            return fresh
        }
    }
}
```

The first caller refreshes. The others wait on the lock, then find the token already there. A
refresh that throws releases the lock, and the next caller in line tries again.
