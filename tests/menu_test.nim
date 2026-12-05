import std/unittest
import std/strutils
import std/sequtils
import std/[monotimes, times]
import ngum/menu
import ngum/cli/interactive
import tea/runtime
import tea/key
import gloss/ansi
proc plainText(s: string): string = ansi.strip(s)

proc key(name: string): Msg =
  ## Map a key name to its escape sequence for tests.
  let raw = case name
    of "up": "\x1b[A"
    of "down": "\x1b[B"
    of "right": "\x1b[C"
    of "left": "\x1b[D"
    of "enter": "\r"
    of "esc": "\x1b"
    else: name
  Msg(kind: mKey, keyMsg: decode(raw))

suite "menu trees":
  test "enter on an item records its action and quits":
    var st = MenuState(root: newMenu("M", @[itemNode("Go", action "go")]))
    let cmd = menuUpdate(st, key("enter"))
    check st.command.id == "go"
    check cmd.kind == cmdQuit

  test "initial selection skips disabled items for rendering and activation":
    var st = MenuState(root: newMenu("M", @[
      itemNode("Locked", action "x", enabled = proc(): bool = false),
      itemNode("Open", action "y")]))
    check plainText(menuRender(st)).contains("❯ Open")
    discard menuUpdate(st, key("enter"))
    check st.command.id == "y"

  test "invisible items are hidden from rendering and navigation":
    var st = MenuState(root: newMenu("M", @[
      itemNode("Shown", action "a"),
      itemNode("Ghost", action "b", visible = proc(): bool = false)]))
    check plainText(menuRender(st)).contains("Shown")
    check not plainText(menuRender(st)).contains("Ghost")
    discard menuUpdate(st, key("down"))   # wraps to last visible (index 0)
    check st.selection == 0

  test "submenu navigation pushes and pops the path":
    var st = MenuState(root: newMenu("Root", @[
      itemNode("Leaf", action "leaf"),
      submenuNode("Sub", @[itemNode("Deep", action "deep")])]))
    st.selection = 1
    discard menuUpdate(st, key("right"))
    check st.path == @[1]
    check currentPath(st) == @["Root", "Sub"]
    st.selection = 0
    discard menuUpdate(st, key("enter"))
    check st.command.id == "deep"
    # new state, back out instead
    var st2 = MenuState(root: newMenu("Root", @[
      itemNode("Leaf", action "leaf"),
      submenuNode("Sub", @[itemNode("Deep", action "deep")])]))
    st2.selection = 1
    discard menuUpdate(st2, key("right"))
    discard menuUpdate(st2, key("left"))
    check st2.path.len == 0
    check st2.selection == 1  # restored onto the submenu entry

  test "escape on the root cancels; escape inside a submenu pops":
    var st = MenuState(root: newMenu("M", @[
      submenuNode("Sub", @[itemNode("Deep", action "d")])]))
    discard menuUpdate(st, key("right"))
    discard menuUpdate(st, key("esc"))
    check st.path.len == 0 and not st.cancelled
    discard menuUpdate(st, key("esc"))
    check st.cancelled

  test "selection wraps in both directions":
    var st = MenuState(root: newMenu("M", @[
      itemNode("a", action "a"), itemNode("b", action "b")]))
    discard menuUpdate(st, key("up"))
    check st.selection == 1
    discard menuUpdate(st, key("down"))
    check st.selection == 0

  test "separators are skipped during navigation":
    var st = MenuState(root: newMenu("M", @[
      itemNode("a", action "a"),
      separatorNode(),
      itemNode("b", action "b")]))
    discard menuUpdate(st, key("down"))
    check st.selection == 2          # jumped over the separator
    discard menuUpdate(st, key("up"))
    check st.selection == 0          # and back over it
    # entering from above a trailing separator never rests on it
    var st2 = MenuState(root: newMenu("M", @[
      itemNode("a", action "a"), separatorNode()]))
    discard menuUpdate(st2, key("down"))
    check st2.selection == 0

  test "navigation and typeahead skip disabled rows and separators":
    var st = newMenuState(newMenu("M", @[
      itemNode("Alpha", action "a"),
      itemNode("Beta locked", action "locked", enabled = proc(): bool = false),
      separatorNode(),
      itemNode("Beta open", action "open"),
      itemNode("Last locked", action "last", enabled = proc(): bool = false)]))
    discard menuUpdate(st, key("down"))
    check st.selection == 3
    discard menuUpdate(st, key("down"))
    check st.selection == 0
    discard menuUpdate(st, key("up"))
    check st.selection == 3
    discard menuUpdate(st, key("home"))
    discard menuUpdate(st, key("b"))
    check st.selection == 3
    discard menuUpdate(st, key("\x1b[5~"), pageSize = 1)
    check st.selection == 0
    discard menuUpdate(st, key("\x1b[6~"), pageSize = 1)
    check st.selection == 3

  test "no selectable rows cannot be activated or matched":
    var st = newMenuState(newMenu("M", @[
      separatorNode(),
      itemNode("Locked", action "x", enabled = proc(): bool = false)]))
    check not plainText(menuRender(st)).contains("❯")
    discard menuUpdate(st, key("l"))
    check st.selection == -1
    discard menuUpdate(st, key("down"))
    discard menuUpdate(st, key("enter"))
    check st.selection == -1
    check st.command.id == ""

  test "selection tracks dynamically disabled rows":
    var enabled = true
    var st = newMenuState(newMenu("M", @[
      itemNode("First", action "first", enabled = proc(): bool = enabled),
      itemNode("Second", action "second")]))
    enabled = false
    check plainText(menuRender(st)).contains("❯ Second")
    discard menuUpdate(st, key("enter"))
    check st.command.id == "second"

  test "three-level nesting resolves breadcrumbs":
    let deep = newMenu("L1", @[newMenu("L2", @[
      newMenu("L3", @[itemNode("End", action "end3")])])])
    var st = MenuState(root: deep)
    for _ in 0 ..< 3: discard menuUpdate(st, key("right"))
    check currentPath(st) == @["L1", "L2", "L3"]
    discard menuUpdate(st, key("enter"))
    check st.command.id == "end3"

  test "render shows breadcrumb, cursor, hints, and footer":
    var st = MenuState(root: newMenu("Main", @[
      itemNode("Deploy", action "deploy", hint = "ship it")]))
    let plain = plainText(menuRender(st))
    check plain.contains("Main")
    check plain.contains("Deploy")
    check plain.contains("ship it")
    check plain.contains("move")

suite "interactive arg parsing regressions":
  test "--no-limit does not swallow the first item":
    let o = parseInteractiveArgs("choose", @["--no-limit", "a", "b", "c"])
    check o.multiSelect
    check o.items == @["a", "b", "c"]

  test "--no-limit works after other flags":
    let o = parseInteractiveArgs("choose", @["--height", "5", "--no-limit", "x"])
    check o.multiSelect and o.height == 5 and o.items == @["x"]

  test "--no-limit is rejected on non-choose commands":
    try:
      discard parseInteractiveArgs("filter", @["--no-limit", "x"])
      check false
    except ValueError as e:
      check e.msg.contains("--no-limit is not supported by filter")

suite "interactive parser error paths":
  test "--color without value raises":
    try:
      discard parseInteractiveArgs("choose", @["--color"])
      check false
    except ValueError as e:
      check e.msg.contains("missing value for --color")

  test "--color invalid value raises with swatch grid":
    try:
      discard parseInteractiveArgs("choose", @["--color", "blurple"])
      check false
    except ValueError as e:
      check e.msg.contains("--color: invalid color 'blurple'")
      check e.msg.contains("purple")

  test "--header with --no-limit keeps both":
    let o = parseInteractiveArgs("choose", @["--header", "Pick", "--no-limit", "a"])
    check o.header == "Pick" and o.multiSelect and o.items == @["a"]

suite "rich menu features":
  test "badges, descriptions and shortcuts render":
    let rendered = plainText(menuRender(MenuState(root: newMenu("M", @[
      itemNode("Deploy", action "d", hint = "ship", badge = "prod",
               shortcut = "d"),
      itemNode("Build", action "b", description = "compile everything")]))))
    check rendered.contains("[prod]")
    check rendered.contains("(d)")
    check rendered.contains("compile everything")

  test "toggle nodes seed checked state and flip with space":
    let root = newMenu("M", @[
      toggleNode("Debug", "debug", checked = true),
      toggleNode("Verbose", "verbose")])
    var st = newMenuState(root)
    check st.isChecked("debug") and not st.isChecked("verbose")
    check plainText(menuRender(st)).contains("[x] Debug")
    discard menuUpdate(st, Msg(kind: mKey, keyMsg: decode(" ")))
    check st.isChecked("debug") == false      # toggled off
    discard menuUpdate(st, Msg(kind: mKey, keyMsg: decode("\x1b[B")))
    discard menuUpdate(st, Msg(kind: mKey, keyMsg: decode(" ")))
    check st.checkedIds == @["verbose"]

  test "typeahead jumps to the first matching label":
    var st = MenuState(root: newMenu("M", @[
      itemNode("Alpha", action "a"), itemNode("Settings", action "s"),
      itemNode("Shell", action "h")]))
    discard menuUpdate(st, Msg(kind: mKey, keyMsg: decode("s")))
    check st.selection == 1
    discard menuUpdate(st, Msg(kind: mKey, keyMsg: decode("h")))
    check st.selection == 2                   # "sh" → Shell
    check st.search == "sh"

  test "typeahead buffer expires":
    var st = MenuState(root: newMenu("M", @[
      itemNode("Alpha", action "a"), itemNode("Beta", action "b")]))
    let t0 = getMonoTime()
    discard menuUpdate(st, Msg(kind: mKey, keyMsg: decode("b")), now = t0)
    check st.selection == 1
    discard menuUpdate(st, Msg(kind: mKey, keyMsg: decode("a")),
                       now = t0 + initDuration(milliseconds = 900))
    check st.search == "a"

  test "viewport scrolls to keep selection visible":
    var kids: seq[MenuNode]
    for i in 0 ..< 30: kids.add itemNode("item" & $i, action($i))
    var st = MenuState(root: newMenu("M", kids))
    for _ in 0 ..< 10:
      discard menuUpdate(st, Msg(kind: mKey, keyMsg: decode("\x1b[B")), pageSize = 5)
    check st.selection == 10
    check st.offset == 6                      # 10 - 5 + 1
    let rendered = plainText(menuRender(st, newTheme(), maxRows = 5))
    check rendered.contains("item10")
    check not rendered.contains("item0 ")

  test "pgdown moves by a page":
    var kids: seq[MenuNode]
    for i in 0 ..< 30: kids.add itemNode("item" & $i, action($i))
    var st = MenuState(root: newMenu("M", kids))
    discard menuUpdate(st, Msg(kind: mKey, keyMsg: decode("\x1b[6~")), pageSize = 5)
    check st.selection == 5

  test "custom keymap remaps navigation":
    var st = MenuState(root: newMenu("M", @[
      itemNode("a", action "a"), itemNode("b", action "b")]))
    var keys = defaultKeys()
    keys.down = @["n"]
    discard menuUpdate(st, Msg(kind: mKey, keyMsg: decode("n")), keys = keys)
    check st.selection == 1
    discard menuUpdate(st, Msg(kind: mKey, keyMsg: decode("\x1b[B")), keys = keys)
    check st.selection == 1                   # arrow no longer mapped

  test "hidden siblings do not change submenu identity":
    var showFirst = false
    var st = newMenuState(newMenu("Root", @[
      itemNode("Hidden", action "hidden", visible = proc(): bool = showFirst),
      submenuNode("Settings", @[itemNode("Apply", action "apply")])]))
    discard menuUpdate(st, key("enter"))
    check currentPath(st) == @["Root", "Settings"]
    showFirst = true
    check currentPath(st) == @["Root", "Settings"]
    discard menuUpdate(st, key("left"))
    check st.selection == 1
    discard menuUpdate(st, key("enter"))
    discard menuUpdate(st, key("enter"))
    check st.command.id == "apply"

  test "custom quit and toggle bindings are respected":
    var st = newMenuState(newMenu("Root", @[toggleNode("Debug", "debug")]))
    var keys = defaultKeys()
    keys.toggle = @["t"]
    keys.quit = @["q"]
    discard menuUpdate(st, key(" "), keys = keys)
    check not st.isChecked("debug")
    discard menuUpdate(st, key("t"), keys = keys)
    check st.isChecked("debug")
    check menuUpdate(st, key("q"), keys = keys).kind == cmdQuit
    check st.cancelled
