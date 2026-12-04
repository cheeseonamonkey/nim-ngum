## Closure-based TUI event loop.
##
## init constructs the state; update mutates it and returns a command; view renders it.
## Commands execute synchronously on the event-loop thread and yield a message.
import std/os
import ./key
import ./term
import ./mouse

type
  MsgKind* = enum
    mKey, mWindowSize, mQuit, mInterrupt, mCustom, mMouse

  Msg* = object
    case kind*: MsgKind
    of mKey: keyMsg*: Key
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

proc key*(key: Key): Msg = Msg(kind: mKey, keyMsg: key)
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
  ## The input terminal is raw in interactive mode, so readChar does not wait for Enter.
  try:
    let first = input.readChar()
    var bytes = $first
    if first == '\x1b':
      # A short readiness window distinguishes the standalone Escape key from a
      # multi-byte terminal sequence without blocking indefinitely.
      if not inputReady(input, 15):
        return Msg(kind: mKey, keyMsg: decode(bytes))
      try:
        let second = input.readChar()
        bytes.add(second)
        if second == '[':
          while bytes.len < 32:
            if not inputReady(input, 15): break
            let next = input.readChar()
            bytes.add(next)
            if next in '@'..'~': break
          if bytes == "\x1b[M":
            for i in 0..<3:
              if not inputReady(input, 15): break
              bytes.add(input.readChar())
            if bytes.len == 6: return mouse(parseMouse(bytes))
          elif bytes.len > 3 and bytes[2] == '<' and bytes[^1] in {'M', 'm'}:
            return mouse(parseMouse(bytes))
        elif second == 'O' and inputReady(input, 15):
          bytes.add(input.readChar())
      except IOError:
        discard
    elif ord(first) >= 0xC2:
      # Preserve a complete UTF-8 token so text-input widgets receive Unicode intact.
      let byte = ord(first)
      let length =
        if byte <= 0xDF: 2
        elif byte <= 0xEF: 3
        elif byte <= 0xF4: 4
        else: 1
      try:
        while bytes.len < length: bytes.add(input.readChar())
      except IOError:
        discard
    Msg(kind: mKey, keyMsg: decode(bytes))
  except IOError:
    # EOF or read error - treat as empty input
    Msg(kind: mKey, keyMsg: Key(kind: kRunes))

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
