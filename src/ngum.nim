## ngum — main entry point for gum Nim port.
##
## Provides a single import point for the core gum functionality.
## Use specific submodules for fine-grained imports:
##   - gloss/ansi for ANSI operations
##   - tea/key for key decoding
##   - tea/runtime for event loop
##   - gloss/style for styling
##   - tea/mouse for mouse input
##   - gloss/cliutils for spinner and CLI helpers (also usable from library)

import ./gloss/ansi
import ./gloss/color
import ./gloss/border
import ./gloss/layout
import ./gloss/width
import ./gloss/style
import ./gloss/ttyout
import ./gloss/cliutils
import ./tea/key
import ./tea/runtime
import ./tea/term
import ./tea/mouse
import ./tea/timer
import ./exit/exit
import ./ngum/components
import ./ngum/widget
import ./ngum/version
import ./ngum/menu
import ./ngum/extras

export ansi
export color
export border
export layout
export width
export style
export ttyout
export cliutils
export key
export runtime
export term
export mouse
export timer
export exit
export components
export widget
export version
export menu
export extras

when isMainModule:
  import ngum/cli/app
  let status = app.main()
  when defined(posix):
    import std/posix
    if status > 127:
      system.stdout.flushFile()
      system.stderr.flushFile()
      posix.exitnow(cint(status))
  system.quit(status)
