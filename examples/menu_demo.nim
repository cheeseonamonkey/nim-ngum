## Rich composable menu demo.
##
##   nim c -r examples/menu_demo.nim
##
## Shows nested submenus, badges, hints, second-line descriptions, checkboxes,
## typeahead ("type to jump"), theming and viewport scrolling.
import std/[strutils]
import ngum

var debugOn = false
var verbose = true

proc buildMenu(): MenuNode =
  newMenu("Deploy Console", @[
    itemNode("Deploy", action("deploy"), hint = "ship to production",
             badge = "prod", shortcut = "d",
             description = "Runs the release pipeline, then rolls out."),
    submenuNode("Environment", @[
      itemNode("Staging", action("staging"), hint = "safe sandbox"),
      itemNode("Production", action("production"), hint = "users live here"),
      separatorNode(),
      toggleNode("Debug logging", "debug", checked = debugOn,
                 description = "Extra logs in the deploy runner."),
      toggleNode("Verbose output", "verbose", checked = verbose),
    ], hint = "where to", badge = "3"),
    submenuNode("Advanced", @[
      itemNode("Rollback", action("rollback"), hint = "undo last release",
               enabled = proc(): bool = true),
      itemNode("Purge cache", action("purge"), hint = "nuke the CDN",
               enabled = proc(): bool = debugOn),   # gated by a checkbox state
      separatorNode(),
      itemNode("Dry run", action("dry-run"), hint = "check, don't touch"),
    ]),
    itemNode("Quit", action("quit"), shortcut = "q"),
  ])

when isMainModule:
  let theme = newTheme(parseColor("purple"))
  let state = run(buildMenu(), theme, pageSize = 10)
  if state.cancelled:
    echo "cancelled"
  else:
    echo "action: ", state.command.id
    echo "checked: ", state.checkedIds.join(", ")
