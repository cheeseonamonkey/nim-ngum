## gloss/app — shared TUI components for ngum and library consumers.
##
## Common patterns that work both in the CLI and when ngum is used as a
## dependency.

proc logInfo*(msg: string) =
  ## Write a CLI-friendly info message (stderr).
  stderr.writeLine("[info] " & msg)

proc logError*(msg: string) =
  ## Write a CLI-friendly error message (stderr).
  stderr.writeLine("[error] " & msg)

proc logSuccess*(msg: string) =
  ## Write a CLI-friendly success message (stderr).
  stderr.writeLine("[success] " & msg)

proc logWarning*(msg: string) =
  ## Write a CLI-friendly warning message (stderr).
  stderr.writeLine("[warning] " & msg)
