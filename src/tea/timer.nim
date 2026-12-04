## Small monotonic timer primitive; no worker thread or polling goroutine required.
import std/[monotimes, times]

type
  Timer* = object
    deadline: MonoTime

proc startTimer*(duration: Duration): Timer =
  ## Start a deadline timer. Query expired() from the event loop.
  Timer(deadline: getMonoTime() + duration)

proc expired*(timer: Timer): bool =
  getMonoTime() >= timer.deadline

proc remaining*(timer: Timer): Duration =
  if timer.expired(): initDuration()
  else: timer.deadline - getMonoTime()

proc ms*(duration: Duration): int =
  duration.inMilliseconds.int
