## Small, noninteractive formatting commands backed by gloss.
## Parsing/rendering are pure; only runFormatting reads stdin or writes output.
import std/strutils
from std/terminal import isatty
import ../../gloss/[style, color, border, layout, ttyout]
import ../../stdin/stdin as pipedStdin

type
  FormattingOptions* = object
    command*: string
    text*: seq[string]
    wantsHelp*: bool
    textStyle*: Style
    horizontal*: bool
    alignment*: Position
    formatType*: string
    level*, prefix*: string

proc formattingHelp*(command: string): string =
  case command
  of "style":
    result = """Usage: ngum style [OPTIONS] [TEXT ...]
Styles text arguments joined with newlines, or piped stdin.
  --foreground COLOR  --background COLOR  Named, 0-255, or #RRGGBB colors
  --bold[=BOOL]  --italic[=BOOL]  --underline[=BOOL]
  --border STYLE      none, normal, rounded, thick, double, hidden
  --padding VALUES    Quoted 1, 2, or 4 nonnegative integers (CSS order)
  --width COLUMNS     Nonnegative minimum width, including border/padding
  --align POSITION    left, center, right
  --help, -h          Show help
  --                  Treat remaining arguments as literal text"""
  of "join":
    result = """Usage: ngum join [OPTIONS] [BLOCK ...]
Joins multiline arguments; with no arguments, each piped line is a block.
  --vertical          Stack blocks (default)
  --horizontal        Place blocks side by side
  --align POSITION    left/center/right (vertical), top/center/bottom (horizontal)
  --help, -h          Show help
  --                  Treat remaining arguments as literal blocks"""
  of "format":
    result = """Usage: ngum format [--type plain] [TEXT ...]
Plain text passthrough: arguments are joined with newlines, or read from stdin.
Only plain is supported. Markdown, templates, and other renderers are unavailable.
  --help, -h          Show help
  --                  Treat remaining arguments as literal text"""
  of "log":
    result = """Usage: ngum log [OPTIONS] [TEXT ...]
Prints LEVEL [PREFIX: ]MESSAGE to stdout; text arguments are joined with spaces.
With no text arguments, reads piped stdin. No timestamps, filtering, or fatal exit.
  --level LEVEL       debug, info (default), warn, error, fatal
  --prefix TEXT       Optional prefix followed by a colon
  --help, -h          Show help
  --                  Treat remaining arguments as literal text"""
  else:
    raise newException(ValueError, "unknown formatting command '" & command & "'")

proc nonnegative(value, flag: string): int =
  try:
    result = parseInt(value)
  except ValueError:
    raise newException(ValueError, flag & " requires a nonnegative integer")
  if result < 0:
    raise newException(ValueError, flag & " requires a nonnegative integer")

proc boolean(value, flag: string): bool =
  case value.toLowerAscii()
  of "true": true
  of "false": false
  else: raise newException(ValueError, flag & " expects true or false")

proc selectedColor(value, flag: string): Color =
  result = parseColor(value)
  if value.len > 0 and result.kind == ckNone:
    raise newException(ValueError, flag & ": invalid color '" & value & "'")

proc selectedBorder(value: string): BorderStyle =
  case value.toLowerAscii()
  of "none": noBorder()
  of "normal": normalBorder()
  of "rounded": roundedBorder()
  of "thick": thickBorder()
  of "double": doubleBorder()
  of "hidden": hiddenBorder()
  else:
    raise newException(ValueError, "--border expects none, normal, rounded, thick, double, or hidden")

proc padded(s: Style; value: string): Style =
  let parts = value.replace(',', ' ').splitWhitespace()
  var sizes: seq[int]
  for part in parts:
    sizes.add nonnegative(part, "--padding")
  case sizes.len
  of 1: s.padding(sizes[0])
  of 2: s.padding(sizes[0], sizes[1])
  of 4: s.padding(sizes[0], sizes[1], sizes[2], sizes[3])
  else:
    raise newException(ValueError, "--padding requires 1, 2, or 4 integers in a single argument")

proc selectedAlignment(value: string; horizontal: bool): Position =
  case value.toLowerAscii()
  of "center": return posCenter
  of "left":
    if not horizontal: return posLeft
  of "right":
    if not horizontal: return posRight
  of "top":
    if horizontal: return posTop
  of "bottom":
    if horizontal: return posBottom
  else: discard
  raise newException(ValueError, "--align expects " &
    (if horizontal: "top, center, or bottom" else: "left, center, or right"))

proc optionValue(args: seq[string]; index: var int; flag: string;
                 attached: bool; value: string): string =
  if attached: return value
  if index + 1 >= args.len or args[index + 1].startsWith("--"):
    raise newException(ValueError, flag & " requires a value")
  inc index
  args[index]

proc parseFormatting*(command: string; args: seq[string]): FormattingOptions =
  ## Parse command options without I/O; invalid/unsupported options raise ValueError.
  discard formattingHelp(command) # Validate even when args is empty.
  result = FormattingOptions(command: command, textStyle: newStyle(),
    alignment: posLeft, formatType: "plain", level: "info")
  var index = 0
  var literal = false
  var alignment = ""
  var hasAlignment = false
  var direction = ""
  while index < args.len:
    let arg = args[index]
    if not literal and arg == "--":
      literal = true
    elif not literal and arg in ["--help", "-h"]:
      result.wantsHelp = true
      return
    elif not literal and arg.startsWith("-") and arg != "-":
      let equals = arg.find('=')
      let attached = equals >= 0
      let flag = if attached: arg[0 ..< equals] else: arg
      let value = if attached: arg[equals + 1 .. ^1] else: ""
      template takeValue(): string =
        optionValue(args, index, flag, attached, value)
      case command
      of "style":
        case flag
        of "--foreground": result.textStyle = result.textStyle.foreground(selectedColor(takeValue(), flag))
        of "--background": result.textStyle = result.textStyle.background(selectedColor(takeValue(), flag))
        of "--bold": result.textStyle = result.textStyle.bold(if attached: boolean(value, flag) else: true)
        of "--italic": result.textStyle = result.textStyle.italic(if attached: boolean(value, flag) else: true)
        of "--underline": result.textStyle = result.textStyle.underline(if attached: boolean(value, flag) else: true)
        of "--border": result.textStyle = result.textStyle.border(selectedBorder(takeValue()))
        of "--padding": result.textStyle = padded(result.textStyle, takeValue())
        of "--width": result.textStyle = result.textStyle.width(nonnegative(takeValue(), flag))
        of "--align":
          alignment = takeValue()
          hasAlignment = true
        else: raise newException(ValueError, "unknown style option '" & flag & "'")
      of "join":
        case flag
        of "--horizontal", "--vertical":
          if attached:
            raise newException(ValueError, flag & " does not take a value")
          if direction.len > 0 and direction != flag:
            raise newException(ValueError, "--horizontal and --vertical are mutually exclusive")
          direction = flag
          result.horizontal = flag == "--horizontal"
        of "--align":
          alignment = takeValue()
          hasAlignment = true
        else: raise newException(ValueError, "unknown join option '" & flag & "'")
      of "format":
        case flag
        of "--type": result.formatType = takeValue().toLowerAscii()
        else: raise newException(ValueError, "unknown format option '" & flag & "'")
      of "log":
        case flag
        of "--level": result.level = takeValue().toLowerAscii()
        of "--prefix": result.prefix = takeValue()
        else: raise newException(ValueError, "unknown log option '" & flag & "'")
      else: discard # command was validated above
    else:
      result.text.add arg
    inc index
  if hasAlignment:
    result.alignment = selectedAlignment(alignment, command == "join" and result.horizontal)
  elif result.horizontal:
    result.alignment = posTop
  if command == "style":
    result.textStyle = result.textStyle.align(result.alignment)
  if command == "format" and result.formatType != "plain":
    raise newException(ValueError, "format type '" & result.formatType &
      "' is unsupported; use --type plain (no Markdown renderer is available)")
  if command == "log" and result.level notin ["debug", "info", "warn", "error", "fatal"]:
    raise newException(ValueError, "--level expects debug, info, warn, error, or fatal")

proc withoutFinalNewline(text: string): string =
  ## Remove one input record terminator, preserving other whitespace/blank lines.
  result = text
  if result.endsWith("\n"):
    result.setLen(result.len - 1)
    if result.endsWith("\r"): result.setLen(result.len - 1)

proc renderFormatting*(options: FormattingOptions; pipedInput = ""): string =
  ## Pure render. Positional text overrides pipedInput. ANSI is retained here;
  ## runFormatting applies the stdout profile using gloss/ttyout.
  if options.wantsHelp: return formattingHelp(options.command)
  var blocks = options.text
  if blocks.len == 0:
    let text = withoutFinalNewline(pipedInput)
    blocks = if options.command == "join": text.splitLines() else: @[text]
  case options.command
  of "style": result = options.textStyle.render(blocks.join("\n"))
  of "join":
    result = if options.horizontal: joinHorizontal(options.alignment, blocks)
             else: joinVertical(options.alignment, blocks)
  of "format":
    if options.formatType != "plain":
      raise newException(ValueError, "only --type plain is supported; no Markdown renderer is available")
    result = blocks.join("\n")
  of "log":
    let labelColor = case options.level
      of "debug": "cyan"
      of "info": "blue"
      of "warn": "yellow"
      of "error", "fatal": "red"
      else: raise newException(ValueError, "invalid log level '" & options.level & "'")
    let label = newStyle().bold().foreground(parseColor(labelColor)).render(options.level.toUpperAscii())
    let prefix = if options.prefix.len > 0: options.prefix & ": " else: ""
    result = label & " " & prefix & blocks.join(" ")
  else:
    raise newException(ValueError, "unknown formatting command '" & options.command & "'")

proc runFormatting*(command: string; args: seq[string]): int =
  ## Exit 0 on success, 2 on usage errors, 1 on I/O errors. Never read a TTY.
  try:
    let options = parseFormatting(command, args)
    if options.wantsHelp:
      stdout.writeLine(formattingHelp(command))
      return 0
    var input = ""
    if options.text.len == 0:
      if isatty(stdin) or pipedStdin.isEmpty():
        raise newException(ValueError, "provide text arguments or pipe stdin; see --help")
      input = pipedStdin.readAll()
    ttyout.writeLine(renderFormatting(options, input), detectProfile())
    result = 0
  except ValueError as error:
    stderr.writeLine("ngum " & command & ": " & error.msg)
    result = 2
  except IOError as error:
    stderr.writeLine("ngum " & command & ": " & error.msg)
    result = 1
