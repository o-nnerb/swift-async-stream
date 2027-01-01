# Broadcasting values

Send each value to every subscriber with the three subjects.

## Overview

A subject is an `AsyncSequence` you publish into. Unlike `AsyncChannel`, where a value is consumed
by whichever iterator gets there first, every subscriber receives every value from the point where
it joined.

| Subject | A new subscriber starts at |
|---|---|
| ``EventSubject`` | the next value published |
| ``ValueSubject`` | the current value |
| ``ReplaySubject`` | the oldest value still buffered |

## Subscribe before you publish

A subscription begins when the iterator is created, not when you create the `Task` that loops over
the subject. A value sent to an ``EventSubject`` before the task reaches its `for await` is never
seen by that task. When that matters, create the iterator first:

```swift
let events = EventSubject<Int>()
let subscription = events.makeAsyncIterator()

Task {
    var iterator = subscription

    while let value = await iterator.next() {
        print(value)
    }
}

events.send(42)
```

An iterator is a subscriber for as long as it exists, read or not. The task above captures
`subscription` and reads through a copy of it, so the original stays on the first value and every
value sent stays in memory until the task ends. That is fine for a short exchange such as a test.
For a long running loop, write `for await` over the subject inside the task, or give the subject a
`.bufferingNewest` policy.

Use a ``ValueSubject`` or a ``ReplaySubject`` when late subscribers need to see earlier values.

## Hold a current value

```swift
let state = ValueSubject("idle")

state.value = "loading"
print(state.value)
```

Each read and each write is safe on its own. `value += 1` is two operations, so concurrent writers
can lose updates.

## Replay history

```swift
let history = ReplaySubject<String>(bufferingPolicy: .bufferingNewest(10))
```

A new subscriber receives the last ten values, oldest first, and then continues live.

## Bound the memory

An ``EventSubject`` or a ``ValueSubject`` releases a value once the slowest live subscriber has
moved past it. With no subscriber, an ``EventSubject`` keeps nothing and a ``ValueSubject`` keeps
only its current value. A ``ReplaySubject`` holds its buffer whether or not anyone is reading.

``SubjectBufferingPolicy`` bounds how many values can pile up.

- `.unbounded`, the default for ``EventSubject`` and ``ValueSubject``, never discards. One stalled
  subscriber keeps every value published since it stalled, and a ``ReplaySubject`` keeps every
  value for as long as it lives.
- `.bufferingNewest(n)` keeps at most the last `n`. A subscriber that falls further behind skips
  the values it missed, without an error.
- `.untilFirstIteration` is only for ``ReplaySubject``. It keeps everything until the first
  iterator is created, hands the buffer to that iterator and stops retaining it. Creating a second
  iterator traps, unless you use ``ReplaySubject/makeIteratorIfAvailable()``.

If a subscriber can fall behind, or for a long lived ``ReplaySubject``, choose `.bufferingNewest`.
On a ``ValueSubject``, `.bufferingNewest(1)` makes a slow subscriber jump to the latest value.

The policy limits values, not all memory. An iterator that stops reading without being released
still uses some memory for each value published after it stopped, though not the value itself.
Cancel its task, or let go of the iterator, to free it.

## End the sequence

A `for await` loop over a subject exits when:

- the publisher calls `completed()` on an ``EventSubject`` or a ``ReplaySubject``;
- every copy of the subject is released;
- the subscribing task is cancelled.

``ValueSubject`` has no `completed()`. It ends when it is released. A task that captures the
subject keeps it alive, so cancel that task to stop it.

## Connect to other libraries

``AnyAsyncSequence`` hides the concrete type of a sequence, so you can expose a subject without
letting callers publish into it:

```swift
struct Downloads {

    private let progress = ValueSubject(0.0)

    var updates: AnyAsyncSequence<Double> {
        progress.eraseToAnyAsyncSequence()
    }
}
```

Each call to `makeAsyncIterator()` asks the wrapped sequence for a new iterator, so subjects keep
broadcasting. A sequence that only supports one consumer still supports only one after erasure.

Erasure also removes throwing. If the wrapped sequence throws, the erased one ends as though it had
finished, and the error is lost.
