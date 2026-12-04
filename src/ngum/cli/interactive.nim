## Small keyboard-only interactive commands; deliberately not full gum flag parity.
## UI/help/errors go to stderr; stdout receives submitted values only.
import std/[os, strutils, terminal, monotimes, times]
import ../../tea/[key, term]
import ../../gloss/ansi
when defined(posix):
  import std/[posix, termios]

type
  InteractiveOptions* = object
    command*, header*, placeholder*, value*: string
    affirmative*, negative*: string
    items*: seq[string]
    height*: int
    password*, defaultYes*, help*, hasValue*: bool

proc interactiveHelp*(command: string): string =
  let common = "  --header TEXT  --help (-h)\n"
  case command
  of "choose":
    "Usage: ngum choose [--height N] [--header TEXT] [--] [ITEM ...]\n" &
      common & "Arrows: select; Enter: submit; Escape: cancel. Items may come from piped lines."
  of "filter":
    "Usage: ngum filter [--value QUERY] [--height N] [--header TEXT] [--] [ITEM ...]\n" &
      common & "Type to filter (case-insensitive substring); up/down: select; Enter: submit; Escape: cancel."
  of "input":
    "Usage: ngum input [--value TEXT] [--placeholder TEXT] [--password] [--header TEXT]\n" &
      common & "Type text; left/right/home/end: move; Backspace/Delete: edit; Enter: submit; Escape: cancel."
  of "write":
    "Usage: ngum write [--value TEXT] [--placeholder TEXT] [--header TEXT]\n" &
      common & "Type text; Ctrl-J: newline; Enter or Ctrl-D: submit; Escape: cancel. Left/right/home/end and deletion edit text."
  of "confirm":
    "Usage: ngum confirm [--default yes|no] [--affirmative TEXT] [--negative TEXT] [PROMPT]\n" &
      common & "Arrows/Tab: select; y/n or Enter: answer; Escape: cancel. Status 0=yes, 1=no; no stdout."
  else: raise newException(ValueError, "unknown interactive command: " & command)

proc parseInteractiveArgs*(command: string; args: seq[string]): InteractiveOptions =
  ## Pure strict parser. Supports --flag=value and -- to end option parsing.
  discard interactiveHelp(command) # Validate command.
  result = InteractiveOptions(command: command, height: 8,
    affirmative: "Yes", negative: "No", defaultYes: true)
  var i = 0
  var positional = false
  while i < args.len:
    let arg = args[i]
    inc i
    if not positional and arg == "--":
      positional = true
      continue
    if not positional and arg in ["--help", "-h"]:
      result.help = true
      continue
    if not positional and arg == "--password":
      if command != "input": raise newException(ValueError, "--password is only supported by input")
      result.password = true
      continue
    if not positional and arg.startsWith("-"):
      let eq = arg.find('=')
      let flag = if eq < 0: arg else: arg[0..<eq]
      if flag notin ["--header", "--height", "--value", "--placeholder", "--default", "--affirmative", "--negative"]:
        raise newException(ValueError, "unsupported option: " & flag)
      let allowed =
        flag == "--header" or
        (flag == "--height" and command in ["choose", "filter"]) or
        (flag == "--value" and command in ["filter", "input", "write"]) or
        (flag == "--placeholder" and command in ["input", "write"]) or
        (flag in ["--default", "--affirmative", "--negative"] and command == "confirm")
      if not allowed: raise newException(ValueError, flag & " is not supported by " & command)
      var value: string
      if eq >= 0: value = arg[eq+1..^1]
      else:
        if i >= args.len: raise newException(ValueError, "missing value for " & flag)
        value = args[i]
        inc i
      case flag
      of "--header": result.header = value
      of "--height":
        result.height = parseInt(value)
        if result.height notin 1..50: raise newException(ValueError, "--height must be between 1 and 50")
      of "--value": result.value = value; result.hasValue = true
      of "--placeholder": result.placeholder = value
      of "--default":
        if value notin ["yes", "no"]: raise newException(ValueError, "--default must be yes or no")
        result.defaultYes = value == "yes"
      of "--affirmative": result.affirmative = value
      of "--negative": result.negative = value
      else: discard
    else:
      result.items.add arg
  if command in ["input", "write"] and result.items.len > 0:
    raise newException(ValueError, command & " does not accept positional arguments")
  if command == "confirm":
    if result.items.len > 1: raise newException(ValueError, "confirm accepts one prompt")
    if result.items.len == 1: result.header = result.items[0]
    elif result.header.len == 0: result.header = "Are you sure?"

proc optionLines*(text: string): seq[string] =
  ## Ignore only the final line terminator; retain empty entries and CRLF data.
  if text.len == 0: return @[]
  result = text.split('\n')
  if result[^1] == "": result.setLen(result.len - 1)
  for line in result.mitems:
    if line.endsWith("\r"): line.setLen(line.len - 1)

proc filterIndices*(items: seq[string]; query: string): seq[int] =
  ## Stable, ASCII-case-insensitive substring matching (not fuzzy matching).
  let needle = query.toLowerAscii()
  for i, item in items:
    if item.toLowerAscii().contains(needle): result.add i

proc previousChar(text: string; cursor: int): int =
  result = max(0, cursor - 1)
  while result > 0 and (ord(text[result]) and 0xC0) == 0x80: dec result

proc nextChar(text: string; cursor: int): int =
  result = min(text.len, cursor + 1)
  while result < text.len and (ord(text[result]) and 0xC0) == 0x80: inc result

proc safeLine(text: string; width: int): string =
  var plain = ansi.strip(text)
  for c in plain.mitems:
    if ord(c) < 32 or ord(c) == 127: c = ' '
  ansi.cut(plain, 0, max(1, width))

when defined(posix):
  proc readByte(input: File; timeoutMs: int; byte: var char): bool =
    # Do not mix stdio buffering with poll: read(2) consumes exactly one byte.
    if timeoutMs >= 0 and not inputReady(input, timeoutMs): return false
    while true:
      let n = posix.read(getFileHandle(input), addr byte, 1)
      if n == 1: return true
      if n < 0 and osLastError() == OSErrorCode(EINTR): continue
      return false

  proc readKey(input: File): key.Key =
    var c: char
    if not readByte(input, -1, c): return key.Key(kind: kRunes)
    var bytes = $c
    if c == '\x1b':
      if readByte(input, 25, c):
        bytes.add c
        if c in ['[', 'O']:
          while bytes.len < 64 and readByte(input, 25, c):
            bytes.add c
            if c in '@'..'~': break
          # Consume/ignore legacy mouse payload too; never enable mouse tracking.
          if bytes == "\x1b[M":
            for unused in 0..<3:
              if readByte(input, 25, c): bytes.add c
    elif ord(c) in 0xC2..0xF4:
      let count = if ord(c) < 0xE0: 2 elif ord(c) < 0xF0: 3 else: 4
      while bytes.len < count and readByte(input, 25, c): bytes.add c
    decode(bytes)

  proc pipedText(): string =
    # Bounded collection: an idle/open pipe must not hold the CLI forever.
    # Fail rather than submitting truncated data if a producer stalls.
    var buffer: array[4096, char]
    let deadline = getMonoTime() + initDuration(seconds = 1)
    while getMonoTime() < deadline:
      if not inputReady(stdin, 25): continue
      let n = posix.read(getFileHandle(stdin), addr buffer[0], buffer.len)
      if n == 0: return
      if n < 0:
        if osLastError() == OSErrorCode(EINTR): continue
        raise newException(IOError, "could not read piped stdin")
      for i in 0..<n: result.add buffer[i]
      if result.len > 1_048_576: raise newException(IOError, "piped input exceeds 1 MiB")
    raise newException(IOError, "piped stdin must finish promptly (use --value or positional items)")

  proc session(opts: InteractiveOptions; input: File): int =
    var saved: Termios
    let fd = getFileHandle(input)
    if tcGetAttr(fd, addr saved) != 0: raise newException(IOError, "cannot read terminal settings")
    var raw = saved
    raw.c_iflag = raw.c_iflag and not Cflag(BRKINT or ICRNL or INPCK or ISTRIP or IXON)
    raw.c_cflag = raw.c_cflag or Cflag(CS8)
    raw.c_lflag = raw.c_lflag and not Cflag(ECHO or ICANON or IEXTEN or ISIG)
    raw.c_cc[VMIN] = char(1)
    raw.c_cc[VTIME] = char(0)
    if tcSetAttr(fd, TCSANOW, addr raw) != 0: raise newException(IOError, "cannot enable raw input")
    var text = opts.value
    var cursor = text.len
    var selection = 0
    var yes = opts.defaultYes
    try:
      stderr.write("\x1b[?1049h\x1b[?25l")
      while true:
        let (rows, cols) = getWinSize()
        let width = max(1, cols - 2)
        var frame = safeLine(opts.header, width) & "\n"
        let matching = filterIndices(opts.items, if opts.command == "filter": text else: "")
        if matching.len > 0: selection = min(selection, matching.len - 1)
        else: selection = 0
        case opts.command
        of "choose", "filter":
          if opts.command == "filter": frame.add("Filter: " & safeLine(text, width - 8) & "\n")
          let height = min(opts.height, max(1, rows - 5))
          let first = max(0, selection - height + 1)
          for i in first..<min(matching.len, first + height):
            frame.add((if i == selection: "> " else: "  ") & safeLine(opts.items[matching[i]], width) & "\n")
          if matching.len == 0: frame.add("(no matches)\n")
          frame.add("Up/down select | Enter submit | Escape cancel")
        of "confirm":
          frame.add((if yes: "> " else: "  ") & safeLine(opts.affirmative, width) & "\n")
          frame.add((if yes: "  " else: "> ") & safeLine(opts.negative, width) & "\n")
          frame.add("Arrows/Tab select | Enter answer | Escape cancel")
        else:
          if text.len == 0: frame.add("|" & safeLine(opts.placeholder, width - 1) & "\n")
          elif opts.password:
            frame.add(safeLine(repeat('*', cursor) & "|" & repeat('*', text.len - cursor), width) & "\n")
          else:
            var display = text
            display.insert("|", cursor)
            let lines = display.split('\n')
            for i in max(0, lines.len - max(1, rows - 5))..<lines.len:
              frame.add(safeLine(lines[i], width) & "\n")
          frame.add(if opts.command == "write": "Ctrl-J newline | Enter/Ctrl-D submit | Escape cancel" else: "Enter submit | Escape cancel")
        stderr.write("\x1b[H\x1b[2J" & frame)
        stderr.flushFile()
        let k = readKey(input)
        let name = k.string
        if name == "esc": return 1
        if name == "ctrl+c": return 130
        if k.kind == kRunes and k.seq.len == 0: return 1 # EOF, never busy-loop.
        if opts.command == "confirm":
          if name in ["left", "right", "up", "down", "tab"]: yes = not yes
          elif name.toLowerAscii() == "y": return 0
          elif name.toLowerAscii() == "n": return 1
          elif name == "enter": return (if yes: 0 else: 1)
          continue
        if opts.command in ["choose", "filter"]:
          if name == "up" or (name == "left" and opts.command == "choose"):
            selection = max(0, selection - 1)
          elif name == "down" or (name == "right" and opts.command == "choose"):
            selection = min(max(0, matching.len - 1), selection + 1)
          elif name == "enter" and matching.len > 0:
            stdout.write(opts.items[matching[selection]] & "\n")
            stdout.flushFile()
            return 0
          if opts.command == "choose": continue
        elif name == "enter" or (name == "ctrl+d" and opts.command == "write"):
          stdout.write(text & "\n")
          stdout.flushFile()
          return 0
        case name
        of "left": cursor = previousChar(text, cursor)
        of "right": cursor = nextChar(text, cursor)
        of "home", "ctrl+a": cursor = 0
        of "end", "ctrl+e": cursor = text.len
        of "backspace":
          if cursor > 0:
            let start = previousChar(text, cursor)
            text.delete(start..cursor-1)
            cursor = start
            selection = 0
        of "delete":
          if cursor < text.len: text.delete(cursor..nextChar(text, cursor)-1)
        of "ctrl+j":
          if opts.command == "write": text.insert("\n", cursor); inc cursor
        else:
          if k.kind == kRunes and k.seq.len > 0 and ord(k.seq[0]) >= 32:
            text.insert(k.seq, cursor)
            cursor += k.seq.len
            selection = 0
    finally:
      discard tcSetAttr(fd, TCSANOW, addr saved)
      stderr.write("\x1b[?25h\x1b[?1049l")
      stderr.flushFile()

proc runInteractive*(command: string; args: seq[string]): int =
  ## 0 submitted/yes/help; 1 cancelled/no; 2 invalid arguments/no tty; 130 Ctrl-C.
  ## Noninteractive invocations fail before reading stdin. POSIX piped data uses
  ## /dev/tty for keys; stdin collection is size/time bounded. No mouse support.
  try:
    var opts = parseInteractiveArgs(command, args)
    if opts.help:
      stderr.write(interactiveHelp(command) & "\n")
      return 0
    when defined(posix):
      var input = stdin
      var owned = false
      if not isatty(stdin):
        if not open(input, "/dev/tty", fmRead):
          raise newException(IOError, "interactive terminal required (no /dev/tty)")
        owned = true
      try:
        if not isatty(input) or not isatty(stderr):
          raise newException(IOError, "interactive input and stderr terminals required")
        if not isatty(stdin):
          if opts.command in ["choose", "filter"] and opts.items.len == 0:
            opts.items = optionLines(pipedText())
          elif opts.command in ["input", "write"] and not opts.hasValue:
            opts.value = pipedText()
            if opts.command == "input": opts.value = opts.value.strip(chars = {'\r', '\n'})
        if opts.command in ["choose", "filter"] and opts.items.len == 0:
          raise newException(ValueError, "provide at least one item (arguments or piped lines)")
        return session(opts, input)
      finally:
        if owned: input.close()
    else:
      raise newException(IOError, "interactive commands currently require a POSIX terminal")
  except CatchableError as exc:
    stderr.write(command & ": " & exc.msg & "\n")
    return 2

when isMainModule:
  let args = commandLineParams()
  if args.len == 0:
    stderr.write("Usage: interactive choose|filter|input|write|confirm [arguments]\n")
    quit(2)
  let status = runInteractive(args[0], args[1..^1])
  when defined(posix):
    # Nim quit clamps codes to 127; preserve the conventional interrupt status.
    if status == 130:
      stdout.flushFile()
      stderr.flushFile()
      posix.exitnow(cint(status))
  quit(status)
