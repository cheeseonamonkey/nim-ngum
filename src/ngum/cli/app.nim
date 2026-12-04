## Command-line entry point. Interactive views use stderr; results use stdout.
import std/[os, osproc]
import ./[interactive, formatting]
import ../version
import ../../gloss/[style, color, ttyout, layout, cliutils, border]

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

proc runSpin(args: seq[string]): int =
  if args.len == 0 or args == @["--help"]:
    let s = newStyle().foreground(parseColor("cyan")).bold()
    ttyout.writeRaw(render(s, "ngum spin — run a command with a status message") & "\n\n")
    ttyout.writeRaw("Usage: ngum spin [--title TEXT] -- COMMAND [ARG ...]\n")
    ttyout.writeRaw("Runs COMMAND directly, preserving its output and exit status.\n")
    return 0
  var i = 0
  var title = "Running..."
  if args[i] == "--title":
    if args.len < 3:
      let s = newStyle().foreground(parseColor("red"))
      ttyout.writeLine(render(s, "ngum spin: --title requires text and a command"))
      return 2
    title = args[1]
    i = 2
  if i < args.len and args[i] == "--": inc i
  if i >= args.len:
    let s = newStyle().foreground(parseColor("red"))
    ttyout.writeLine(render(s, "ngum spin: missing command"))
    return 2
  let s = newStyle().foreground(parseColor("cyan"))
  ttyout.writeRaw(render(s, title) & "\n")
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
    ttyout.writeLine(render(s, "ngum " & ngumVersion))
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
      ttyout.writeLine(render(s, "ngum: unknown command '" & args[0] & "'"))
      result = 2
  except CatchableError as error:
    let s = newStyle().foreground(parseColor("red"))
    ttyout.writeLine(render(s, "ngum: " & error.msg))
    result = 1

proc main*(): int = main(commandLineParams())
