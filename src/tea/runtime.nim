## Closure-based TUI event loop.
##
## init constructs the state; update mutates it and returns a command; view renders it.
## Commands execute synchronously on the event-loop thread and yield a message.
import std/[os, strutils]
import ./key
import ./term
import ./mouse

when defined(posix):
  import std/[posix, termios]

proc readByteRaw(input: File; byte: var char): bool =
  ## Unbuffered single-byte read: never pre-consumes bytes past this event.
  ## `File.readChar` uses stdio buffering, which races `inputReady`'s fd poll
  ## (a buffered escape sequence makes the follow-up select report empty).
  when defined(posix):
    while true:
      let n = posix.read(getFileHandle(input), addr byte, 1)
      if n == 1: return true
      if n < 0 and osLastError() == OSErrorCode(EINTR): continue
      return false
  else:
    try:
      byte = input.readChar()
      true
    except IOError:
      false

type
  MsgKind* = enum
    mKey, mWindowSize, mQuit, mInterrupt, mCustom, mMouse

  Msg* = object
    case kind*: MsgKind
    of mKey: keyMsg*: key.Key
    of mWindowSize: windowSize*: WindowSizeMsg
    of mCustom: custom*: string
    of mMouse: mouseEvent*: MouseEvent
    else: discard

  WindowSizeMsg* = object
    width*, height*: int

  CmdKind* = enum
    cmdNone, cmdTask, cmdQuit, cmdInterrupt, cmdBatch

  Cmd* = object
    case kind*: CmdKind
    of cmdTask: task*: proc(): Msg {.closure.}
    of cmdBatch: tasks*: seq[Cmd]
    else: discard

  ProgramOpts* = object
    rawMode*: bool
    clearOnStart*: bool
    input*, output*: File

  UpdateProc*[S] = proc(state: var S; msg: Msg): Cmd {.closure.}
  ViewProc*[S] = proc(state: S): string {.closure.}

proc key*(k: key.Key): Msg = Msg(kind: mKey, keyMsg: k)
proc windowSize*(width, height: int): Msg =
  Msg(kind: mWindowSize, windowSize: WindowSizeMsg(width: width, height: height))
proc mouse*(e: MouseEvent): Msg =
  Msg(kind: mMouse, mouseEvent: e)
proc quitCmd*(): Cmd = Cmd(kind: cmdQuit)
proc interruptCmd*(): Cmd = Cmd(kind: cmdInterrupt)
proc command*(task: proc(): Msg {.closure.}): Cmd = Cmd(kind: cmdTask, task: task)
proc batch*(commands: varargs[Cmd]): Cmd = Cmd(kind: cmdBatch, tasks: @commands)
proc noCmd*(): Cmd = Cmd(kind: cmdNone)

proc readInputMsg*(input: File): Msg =
  ## Read one UTF-8/text byte or a complete CSI/SS3 terminal key sequence.
  ## Reads are unbuffered (`readByteRaw`); a short readiness window
  ## distinguishes the standalone Escape key from multi-byte sequences.
  var first: char
  if not readByteRaw(input, first):
    # EOF or read error - treat as empty input
    return Msg(kind: mKey, keyMsg: key.Key(kind: kRunes))
  var bytes = $first
  if first == '\x1b':
    if not inputReady(input, 15):
      return Msg(kind: mKey, keyMsg: decode(bytes))
    var second: char
    if readByteRaw(input, second):
      bytes.add(second)
      if second == '[':
        while bytes.len < 32:
          if not inputReady(input, 15): break
          var next: char
          if not readByteRaw(input, next): break
          bytes.add(next)
          if next in '@'..'~': break
        if bytes == "\x1b[M":
          for i in 0..<3:
            if not inputReady(input, 15): break
            var b: char
            if readByteRaw(input, b): bytes.add(b)
          if bytes.len == 6: return mouse(parseMouse(bytes))
        elif bytes.len > 3 and bytes[2] == '<' and bytes[^1] in {'M', 'm'}:
          return mouse(parseMouse(bytes))
      elif second == 'O' and inputReady(input, 15):
        var b: char
        if readByteRaw(input, b): bytes.add(b)
  elif ord(first) >= 0xC2:
    # Preserve a complete UTF-8 token so text-input widgets receive Unicode intact.
    let byte = ord(first)
    let length =
      if byte <= 0xDF: 2
      elif byte <= 0xEF: 3
      elif byte <= 0xF4: 4
      else: 1
    while bytes.len < length:
      var b: char
      if not readByteRaw(input, b): break
      bytes.add(b)
  Msg(kind: mKey, keyMsg: decode(bytes))

proc execute[S, U](cmd: Cmd; state: var S; update: U): bool =
  ## Execute command tree. Return false when a quit/interrupt command is encountered.
  case cmd.kind
  of cmdNone: true
  of cmdQuit, cmdInterrupt: false
  of cmdTask:
    let msg = cmd.task()
    execute(update(state, msg), state, update)
  of cmdBatch:
    for child in cmd.tasks:
      if not execute(child, state, update): return false
    true

proc run*(init: auto; update: auto; view: auto;
          opts = ProgramOpts(rawMode: true)): auto =
  ## Run until update returns quitCmd()/interruptCmd(), or a command requests it.
  ## Raw mode is only enabled for a tty; piped stdin therefore remains usable.
  var state = init()
  var previous = ""
  var rawState: RawState
  let input = if opts.input == nil: stdin else: opts.input
  let output = if opts.output == nil: stdout else: opts.output
  if opts.rawMode and input == stdin: rawState = enterRawMode()
  try:
    if opts.clearOnStart: output.write("\x1b[H\x1b[2J")
    renderFrame(view(state), previous, output)
    while true:
      var msg: Msg
      try:
        msg = readInputMsg(input)
      except IOError:
        break
      let cmd = update(state, msg)
      if cmd.kind in {cmdQuit, cmdInterrupt}: break
      if not execute(cmd, state, update): break
      let frame = view(state)
      renderFrame(frame, previous, output)
  finally:
    restoreRawMode(rawState)
  result = state
