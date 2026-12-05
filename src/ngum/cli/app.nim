## Command-line entry point. Interactive views use stderr; results use stdout.
import std/[os, osproc, strutils]
import ./[interactive, formatting]
import ../version
import ../../gloss/[style, color, ttyout, border]

const helpText = """ngum — composable terminal tools

Usage: ngum <command> [options] [arguments]

  choose   Select from a list using the keyboard
  filter   Search and select a list item
  input    Read a single-line value
  write    Read multiline text
  confirm  Ask a yes/no question
  style    Style text using the library
  join     Join text blocks
  format   Format text
  log      Print a labelled message
  spin     Run a command with a status message

Run ngum <command> --help for command-specific options.
--version prints the version. Escape cancels interactive prompts.
"""

proc renderBlock(body: string): string =
  ## Render styled help block with border.
  let style = newStyle().border(normalBorder()).padding(1, 2)
  style.render(body)

proc runSpin*(args: seq[string]): int =
  if args.len == 0 or args == @["--help"]:
    let s = newStyle().foreground(parseColor("cyan")).bold()
    ttyout.writeRaw(render(s, "ngum spin — let the command run, with a little drama") & "\n\n")
    ttyout.writeRaw("Usage: ngum spin [--color COLOR] [--title TEXT] -- COMMAND [ARG ...]\n")
    ttyout.writeRaw("Runs COMMAND directly, preserving its output and exit status.\n")
    ttyout.writeRaw("--color COLOR  sets the status-line color (default purple; invalid value prints the swatch grid and exits 2).\n")
    return 0
  var i = 0
  var title = "Running..."
  var accent = parseColor("purple")
  # Flags in any order before the command.
  while i < args.len and args[i].startsWith("-"):
    let flag = args[i]
    if flag in ["--help", "-h"]:
      # handled by the early return above for args[0]; tolerate here too
      return 0
    if flag == "--": break
    if flag notin ["--color", "--title"]:
      let s = newStyle().foreground(parseColor("red"))
      ttyout.writeLine(render(s, "ngum spin: unsupported option: " & flag), detectProfile())
      return 2
    if i + 1 >= args.len:
      let s = newStyle().foreground(parseColor("red"))
      ttyout.writeLine(render(s, "ngum spin: " & flag & " requires a value"), detectProfile())
      return 2
    let value = args[i + 1]
    if flag == "--color":
      try:
        accent = parseColorStrict(value, "--color")
      except ValueError as error:
        let s = newStyle().foreground(parseColor("red"))
        ttyout.writeLine(render(s, "ngum spin: " & error.msg), detectProfile())
        return 2
    else:
      title = value
    i += 2
  if i < args.len and args[i] == "--": inc i
  if i >= args.len:
    let s = newStyle().foreground(parseColor("red"))
    ttyout.writeLine(render(s, "ngum spin: missing command — boring spinner, give me a job"), detectProfile())
    return 2
  let s = newStyle().foreground(accent)
  ttyout.writeRaw(downgradeSgr(render(s, title), detectProfile()) & "\n")
  let childArgs = if i + 1 < args.len: args[i+1..^1] else: @[]
  let child = startProcess(args[i], args = childArgs,
                           options = {poUsePath, poParentStreams})
  try:
    result = child.waitForExit()
  finally:
    child.close()

proc main*(args: seq[string]): int =
  if args.len == 0 or args[0] in ["--help", "-h", "help"]:
    ttyout.writeRaw(renderBlock(helpText))
    return 0
  if args[0] == "--version":
    let s = newStyle().foreground(parseColor("cyan")).bold()
    ttyout.writeRaw(downgradeSgr(render(s, "ngum " & ngumVersion), detectProfile()) & "\n")
    return 0
  let rest = if args.len > 1: args[1..^1] else: @[]
  try:
    case args[0]
    of "choose", "filter", "input", "write", "confirm":
      result = runInteractive(args[0], rest)
    of "style", "join", "format", "log":
      result = runFormatting(args[0], rest)
    of "spin": result = runSpin(rest)
    else:
      let s = newStyle().foreground(parseColor("red"))
      ttyout.writeLine(downgradeSgr(render(s, "ngum: unknown command '" & args[0] & "'"), detectProfile()))
      result = 2
  except CatchableError as error:
    let s = newStyle().foreground(parseColor("red"))
    ttyout.writeLine(downgradeSgr(render(s, "ngum: " & error.msg), detectProfile()))
    result = 1

proc main*(): int = main(commandLineParams())
