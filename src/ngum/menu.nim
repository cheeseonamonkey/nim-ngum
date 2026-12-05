## ngum/menu — composable menu trees over the tea runtime.
##
## A `Menu` is a tree of `MenuNode` driven by a single `Widget[MenuState]`.
## Submenus are nodes whose `children` are non-empty: navigating in pushes a
## breadcrumb, Escape pops back. Everything is a plain value, so menus can be
## built, filtered, and re-arranged at runtime:
##
##   let menu = newMenu("Main", @[
##     itemNode("Deploy", action("deploy"), hint = "ship it", badge = "prod"),
##     submenuNode("Settings", @[
##       toggleNode("Debug logging", "debug", checked = true),
##       itemNode("Reset", action("reset")),
##     ]),
##   ])
##   let final = menu.run()          # blocks until Escape on the root
##   echo final.command.id           # "deploy" | "" (cancelled)
##   echo final.checkedIds           # toggles the user left on
##
## Features: badges, hints, second-line descriptions, per-item shortcuts,
## toggleable checkboxes, typeahead (type to jump), viewport scrolling,
## theming, and a remappable keymap. Embed `MenuState` in your own state and
## call `menuUpdate`/`menuRender` from your own widget to compose with
## arbitrary views.
import std/[strutils, monotimes, times]
import ../gloss/[style, color, ansi]
import ../tea/[runtime, key]
import ../ngum/widget

type
  MenuAction* = object
    id*: string              ## stable identifier surfaced in `MenuState.command`
    payload*: string         ## optional extra data for the handler

  MenuNodeKind* = enum
    mkItem, mkSubmenu, mkSeparator

  MenuNode* = object
    label*: string           ## display text (item or submenu title)
    hint*: string            ## right-hand description rendered dim
    badge*: string           ## short accent tag, e.g. "prod", "new"
    description*: string     ## second dim line under the label
    shortcut*: string        ## display-only key hint, e.g. "d"
    action*: MenuAction      ## valid for mkItem
    children*: seq[MenuNode] ## valid for mkSubmenu
    toggleable*: bool        ## mkItem: shows [ ]/[x], Space flips it
    checkedDefault*: bool    ## initial checkbox state
    enabled*: proc(): bool {.closure.}   ## nil = always enabled
    visible*: proc(): bool {.closure.}   ## nil = always visible
    case kind*: MenuNodeKind
    of mkItem, mkSubmenu, mkSeparator: discard

  MenuKeys* = object
    up*, down*, left*, right*, back*, activate*, toggle*, quit*: seq[string]

  MenuTheme* = object
    accent*: Color
    marker*: string          ## selection cursor, default "❯"
    indent*: int             ## spaces before the marker
    showFooter*: bool

  MenuState* = object
    root*: MenuNode
    path*: seq[int]          ## child indices in the underlying menu tree
    selection*: int          ## index into the visible children at `path`
    command*: MenuAction     ## last accepted action (empty id = none yet)
    cancelled*: bool
    checked*: seq[string]    ## ids of toggled-on items
    search*: string          ## typeahead buffer
    searchUntil*: MonoTime   ## buffer expiry
    offset*: int             ## first rendered row (viewport scroll)

# --- constructors -------------------------------------------------------------

proc action*(id: string; payload = ""): MenuAction = MenuAction(id: id, payload: payload)

proc itemNode*(label: string; act: MenuAction; hint = ""; badge = "";
               description = ""; shortcut = "";
               enabled: proc(): bool {.closure.} = nil;
               visible: proc(): bool {.closure.} = nil): MenuNode =
  MenuNode(kind: mkItem, label: label, action: act, hint: hint, badge: badge,
           description: description, shortcut: shortcut,
           enabled: enabled, visible: visible)

proc toggleNode*(label: string; id: string; checked = false; hint = "";
                 badge = ""; description = ""; shortcut = "";
                 enabled: proc(): bool {.closure.} = nil;
                 visible: proc(): bool {.closure.} = nil): MenuNode =
  ## Checkbox row: Space flips it; its id appears in `MenuState.checkedIds`.
  result = itemNode(label, action(id), hint, badge, description, shortcut,
                    enabled, visible)
  result.toggleable = true
  result.checkedDefault = checked

proc submenuNode*(label: string; children: seq[MenuNode]; hint = ""; badge = "";
                  description = ""; shortcut = "";
                  enabled: proc(): bool {.closure.} = nil;
                  visible: proc(): bool {.closure.} = nil): MenuNode =
  MenuNode(kind: mkSubmenu, label: label, children: children, hint: hint,
           badge: badge, description: description, shortcut: shortcut,
           enabled: enabled, visible: visible)

proc separatorNode*(): MenuNode = MenuNode(kind: mkSeparator)

proc newMenu*(title: string; children: seq[MenuNode]): MenuNode =
  submenuNode(title, children)

proc defaultKeys*(): MenuKeys =
  MenuKeys(up: @["up", "k"], down: @["down", "j"],
           left: @["left"], right: @["right"],
           back: @["esc"], activate: @["enter"], toggle: @[" "], quit: @["esc"])

proc newTheme*(accent = parseColor("purple"); marker = "❯"; indent = 0;
               showFooter = true): MenuTheme =
  MenuTheme(accent: accent, marker: marker, indent: indent, showFooter: showFooter)

# --- navigation helpers --------------------------------------------------------

proc nodeAt*(root: MenuNode; path: seq[int]): MenuNode =
  result = root
  for idx in path:
    if result.kind != mkSubmenu or idx < 0 or idx >= result.children.len:
      return root   # defensive: malformed path falls back to root
    result = result.children[idx]

proc visibleChildren*(node: MenuNode): seq[MenuNode] =
  if node.kind != mkSubmenu: return @[]
  for child in node.children:
    if child.visible.isNil or child.visible():
      result.add child

proc currentPath*(state: MenuState): seq[string] =
  ## Breadcrumb labels from root to the current submenu.
  result = @[state.root.label]
  var node = state.root
  for idx in state.path:
    if node.kind != mkSubmenu or idx < 0 or idx >= node.children.len: break
    node = node.children[idx]
    result.add node.label

proc seedChecked*(node: MenuNode): seq[string] =
  ## Ids of toggleable nodes created with `checked = true`, for initial state.
  if node.kind == mkSubmenu:
    for child in node.children:
      result.add seedChecked(child)
  elif node.kind == mkItem and node.toggleable and node.checkedDefault:
    result.add node.action.id

proc newMenuState*(root: MenuNode): MenuState =
  ## Initial state with `checked` seeded from `toggleNode(checked = true)`.
  MenuState(root: root, checked: seedChecked(root))

proc isChecked*(state: MenuState; id: string): bool = id in state.checked

proc checkedIds*(state: MenuState): seq[string] = state.checked

proc toggleChecked*(state: var MenuState; id: string) =
  ## Flip an id in the checked set (idempotent bookkeeping).
  let at = state.checked.find(id)
  if at >= 0: state.checked.delete(at)
  else: state.checked.add id

proc selectable(kids: seq[MenuNode]; i: int): bool =
  i >= 0 and i < kids.len and kids[i].kind != mkSeparator and
    (kids[i].enabled.isNil or kids[i].enabled())

proc normalizedSelection(kids: seq[MenuNode]; selection: int; dir = 1): int =
  if kids.len == 0: return -1
  let start = clamp(selection, 0, kids.len - 1)
  var i = start
  while i >= 0 and i < kids.len:
    if selectable(kids, i): return i
    i += dir
  i = start - dir
  while i >= 0 and i < kids.len:
    if selectable(kids, i): return i
    i -= dir
  -1

# --- rendering -----------------------------------------------------------------

proc menuRender*(state: MenuState; theme = newTheme(); maxRows = 0): string =
  ## Render the current menu level. `maxRows` > 0 confines the list to a
  ## scrolling window (the state's `offset` is honoured); 0 renders all rows.
  let node = nodeAt(state.root, state.path)
  let kids = visibleChildren(node)
  let pad = spaces(theme.indent)

  var header = pad
  let crumbs = currentPath(state)
  for i, crumb in crumbs:
    if i > 0: header.add(newStyle().faint().render(" › "))
    header.add(if i == crumbs.len - 1:
      newStyle().foreground(theme.accent).bold().render(crumb)
    else: newStyle().faint().render(crumb))

  var lines: seq[string] = @[header, ""]
  if kids.len == 0:
    lines.add pad & newStyle().faint().render("(empty)")
    if theme.showFooter:
      lines.add ""
      lines.add newStyle().faint().render("esc quit")
    return lines.join("\n")

  let sel = normalizedSelection(kids, state.selection)
  var first = if maxRows > 0: max(0, min(state.offset, max(0, kids.len - maxRows)))
              else: 0
  if maxRows > 0 and sel >= 0:
    if sel < first: first = sel
    elif sel >= first + maxRows: first = sel - maxRows + 1
  let last = if maxRows > 0: min(kids.len, first + maxRows) else: kids.len

  for i in first ..< last:
    let child = kids[i]
    if child.kind == mkSeparator:
      lines.add pad & newStyle().faint().render("────────────")
      continue
    let isEnabled = child.enabled.isNil or child.enabled()
    let isSel = i == sel and isEnabled
    let marker = if isSel: theme.marker & " " else: "  "
    var style = if isSel: newStyle().foreground(theme.accent).bold()
                else: newStyle().faint()
    if not isEnabled: style = style.faint()
    var body =
      if child.toggleable:
        let box = if isChecked(state, child.action.id): "[x] " else: "[ ] "
        box & child.label
      else: child.label
    var row = pad & style.render(marker & body)
    if child.badge.len > 0:
      row.add " " & newStyle().foreground(theme.accent)
        .render("[" & child.badge & "]")
    if child.hint.len > 0:
      row.add "  " & newStyle().faint().render(child.hint)
    if child.shortcut.len > 0:
      row.add " " & newStyle().faint().render("(" & child.shortcut & ")")
    lines.add row
    if child.description.len > 0:
      lines.add pad & "    " & newStyle().faint().render(child.description)

  if maxRows > 0 and kids.len > maxRows:
    let more = if last < kids.len: " ↓" else: ""
    let up = if first > 0: "↑ " else: ""
    lines.add newStyle().faint().render(up & $kids.len & " items" & more)

  if theme.showFooter:
    lines.add ""
    let verb = if sel >= 0 and kids[sel].kind == mkSubmenu: "open"
               else: "select"
    let toggleHint = if sel >= 0 and kids[sel].toggleable: " · Space toggle" else: ""
    lines.add newStyle().faint().render(
      "↑/↓ move · Enter " & verb & toggleHint & " · Esc back")

  result = lines.join("\n")

# --- update --------------------------------------------------------------------

proc nextSelectable(kids: seq[MenuNode]; start: int; dir: int): int =
  ## First selectable index stepping `dir` from `start`, wrapping; -1 if none.
  if kids.len == 0: return -1
  var i = start
  for _ in 0 ..< kids.len:
    i = (i + dir + kids.len) mod kids.len
    if selectable(kids, i): return i
  -1

proc keepVisible(state: var MenuState; pageSize: int) =
  ## Scroll the viewport so the selection stays on screen.
  if pageSize <= 0 or state.selection < 0: return
  if state.selection < state.offset: state.offset = state.selection
  elif state.selection >= state.offset + pageSize:
    state.offset = state.selection - pageSize + 1

proc findTypeahead(kids: seq[MenuNode]; needle: string; start: int): int =
  ## First selectable child whose label starts with `needle`, scanning from
  ## `from`; case-insensitive.
  let q = needle.toLowerAscii()
  if q.len == 0 or start < 0: return -1
  for i in 0 ..< kids.len:
    let idx = (start + i) mod kids.len
    if not selectable(kids, idx): continue
    if kids[idx].label.toLowerAscii().startsWith(q): return idx
  -1

proc menuUpdate*(state: var MenuState; msg: Msg; keys = defaultKeys();
                 now = getMonoTime(); pageSize = 0): Cmd =
  ## Handle one key message. Enter on an item records `state.command`; the
  ## host decides whether that ends the run. `now` is injectable for tests.
  if msg.kind != mKey: return noCmd()
  let node = nodeAt(state.root, state.path)
  let kids = visibleChildren(node)
  state.selection = normalizedSelection(kids, state.selection)
  let name = msg.keyMsg.string

  let bound = name in keys.up or name in keys.down or name in keys.left or
              name in keys.right or name in keys.back or name in keys.activate or
              name in keys.toggle or name in keys.quit

  # Typeahead: printable runes accumulate in a short-lived buffer. Explicit
  # keymap bindings win, so custom single-letter navigation still works.
  if not bound and msg.keyMsg.kind == kRunes and name.len == 1 and name != " ":
    if now > state.searchUntil: state.search = ""
    state.search.add name
    state.searchUntil = now + initDuration(milliseconds = 700)
    let hit = findTypeahead(kids, state.search, state.selection)
    if hit >= 0: state.selection = hit
    keepVisible(state, pageSize)
    return noCmd()

  case name
  of "pgup":
    state.selection = normalizedSelection(kids, state.selection - max(1, pageSize), -1)
  of "pgdown":
    state.selection = normalizedSelection(kids, state.selection + max(1, pageSize))
  else:
    if name in keys.up:
      let n = nextSelectable(kids, state.selection, -1)
      if n >= 0: state.selection = n
    elif name in keys.down:
      let n = nextSelectable(kids, state.selection, 1)
      if n >= 0: state.selection = n
    elif name == "home":
      state.selection = normalizedSelection(kids, 0)
    elif name == "end":
      state.selection = normalizedSelection(kids, kids.len - 1, -1)
    elif name in keys.left or (name in keys.back and state.path.len > 0):
      if state.path.len > 0:
        let childIndex = state.path[^1]
        state.path.setLen(state.path.len - 1)
        let parent = nodeAt(state.root, state.path)
        state.selection = 0
        var visibleIndex = 0
        for i, child in parent.children:
          if child.visible.isNil or child.visible():
            if i == childIndex:
              state.selection = visibleIndex
              break
            inc visibleIndex
        state.offset = 0
    elif name in keys.back or name in keys.quit:
      state.cancelled = true
      state.search = ""
      return quitCmd()
    elif name in keys.toggle:
      if state.selection in 0..<kids.len:
        let child = kids[state.selection]
        if child.toggleable and (child.enabled.isNil or child.enabled()):
          toggleChecked(state, child.action.id)
    elif name in keys.activate or name in keys.right:
      if state.selection < 0: return noCmd()
      let child = kids[state.selection]
      if not (child.enabled.isNil or child.enabled()): return noCmd()
      case child.kind
      of mkSubmenu:
        var visibleIndex = 0
        for i, candidate in node.children:
          if candidate.visible.isNil or candidate.visible():
            if visibleIndex == state.selection:
              state.path.add i
              break
            inc visibleIndex
        state.selection = 0
        state.offset = 0
      of mkItem:
        state.command = child.action
        return quitCmd()
      of mkSeparator: discard
  state.selection = normalizedSelection(visibleChildren(nodeAt(state.root, state.path)),
                                        state.selection)
  keepVisible(state, pageSize)
  noCmd()

# --- widget assembly -------------------------------------------------------------

proc menuWidget*(root: MenuNode; theme = newTheme(); keys = defaultKeys();
                 pageSize = 0): Widget[MenuState] =
  ## Widget driving the menu tree. After `run`, inspect `state.command`
  ## (accepted item), `state.checkedIds`, or `state.cancelled`.
  widget[MenuState](
    proc(state: MenuState; ctx: RenderCtx): string =
      menuRender(state, theme, pageSize),
    proc(state: var MenuState; msg: Msg): Cmd =
      menuUpdate(state, msg, keys, getMonoTime(), pageSize))

proc run*(root: MenuNode; theme = newTheme(); keys = defaultKeys();
          pageSize = 0): MenuState =
  ## Blocking convenience: run the menu to completion and return final state.
  var state = newMenuState(root)
  runtime.run(
    proc(): MenuState = state,
    proc(st: var MenuState; msg: Msg): Cmd =
      menuUpdate(st, msg, keys, getMonoTime(), pageSize),
    proc(st: MenuState): string = menuRender(st, theme, pageSize))
