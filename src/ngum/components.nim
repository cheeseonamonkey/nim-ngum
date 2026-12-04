## ngum/components — reusable TUI widgets.
##
## Provides ready-to-use interactive components that follow a consistent
## Component interface. Use these to build applications quickly without
## reinventing common UI patterns.
##
## Components are plain values: render them yourself, or wrap them in a
## `ngum/widget` `Widget[S]` to compose render/handle pairs.

import ../tea/mouse
import ../gloss/style

# --- Component Types ---

type
  ComponentState* = enum
    csActive, csFocused, csSelected, csError

  ComponentEvent* = enum
    ceEnter, ceLeave, ceChange, ceSubmit, ceCancel

  Component*[S] = object
    state*: ComponentState
    value*: string
    style*: Style

proc focus*[S](c: var Component[S]) = c.state = csFocused
proc blur*[S](c: var Component[S]) = c.state = csActive
proc select*[S](c: var Component[S]) = c.state = csSelected
proc reset*[S](c: var Component[S]) =
  c.state = csActive
  c.value = ""

# --- Input ---

type Input*[S] = Component[S]

proc input*(): Input[void] =
  Input[void](
    state: csActive,
    value: "",
    style: newStyle()
  )

proc input*(value: string): Input[void] =
  Input[void](
    state: csActive,
    value: value,
    style: newStyle()
  )

proc setInput*[S](c: var Input[S]; val: string) = c.value = val

# --- Text Area ---

type Textarea*[S] = Component[S]

proc textarea*(): Textarea[void] =
  Textarea[void](
    state: csActive,
    value: "",
    style: newStyle()
  )

proc textarea*(value: string): Textarea[void] =
  Textarea[void](
    state: csActive,
    value: value,
    style: newStyle()
  )

# --- Button ---

type Button*[S] = Component[S]

proc button*(): Button[void] =
  Button[void](
    state: csActive,
    value: "",
    style: newStyle()
  )

proc button*(label: string): Button[void] =
  Button[void](
    state: csActive,
    value: label,
    style: newStyle()
  )

proc setPressed*[S](c: var Button[S], pressed: bool) =
  c.state = if pressed: csSelected else: csActive

# --- Select (Dropdown) ---

type SelectItem* = object
  label*: string
  value*: string

type Select*[S] = object
  component: Component[S]
  items*: seq[SelectItem]
  selectedIndex*: int

proc select*(): Select[void] =
  Select[void](
    component: Component[void](state: csActive, style: newStyle()),
    items: @[],
    selectedIndex: 0
  )

proc select*(items: seq[SelectItem]): Select[void] =
  Select[void](
    component: Component[void](state: csActive, style: newStyle()),
    items: items,
    selectedIndex: 0
  )

proc clampIndex(index, itemCount: int): int =
  if itemCount == 0: 0 else: min(max(0, index), itemCount - 1)

proc setSelectedIndex*[S](s: var Select[S]; idx: int) =
  ## Clamp `idx` into the item range (`0` when there are no items).
  s.selectedIndex = clampIndex(idx, s.items.len)

proc selectedValue*[S](s: Select[S]): string =
  if s.items.len > 0 and s.selectedIndex in 0..<s.items.len:
    s.items[s.selectedIndex].value
  else: ""
proc selectedLabel*[S](s: Select[S]): string =
  if s.items.len > 0 and s.selectedIndex in 0..<s.items.len:
    s.items[s.selectedIndex].label
  else: ""

# --- Confirm Dialog ---

type Confirm*[S] = object
  component: Component[S]
  message*: string
  acceptLabel*: string
  cancelLabel*: string

proc confirm*(): Confirm[void] =
  Confirm[void](
    component: Component[void](state: csActive, style: newStyle()),
    message: "",
    acceptLabel: "OK",
    cancelLabel: "Cancel"
  )

# --- Checkbox ---

type Checkbox*[S] = Component[S]

proc checkbox*(): Checkbox[void] =
  Checkbox[void](
    state: csActive,
    value: "",
    style: newStyle()
  )

proc setChecked*[S](c: var Checkbox[S]; checked: bool) =
  c.state = if checked: csSelected else: csActive
proc isChecked*[S](c: Checkbox[S]): bool = c.state == csSelected

# --- List ---

type ListItem* = object
  label*: string
  selected*: bool

type List*[S] = object
  component: Component[S]
  items*: seq[ListItem]
  selectedIndex*: int

proc list*(): List[void] =
  List[void](
    component: Component[void](state: csActive, style: newStyle()),
    items: @[],
    selectedIndex: 0
  )

proc list*(items: seq[ListItem]): List[void] =
  List[void](
    component: Component[void](state: csActive, style: newStyle()),
    items: items,
    selectedIndex: 0
  )

proc selectIndex*[S](s: var List[S]; idx: int) =
  ## Clamp `idx` into the item range (`0` when there are no items).
  s.selectedIndex = clampIndex(idx, s.items.len)

proc mouseSelect*[S](s: var List[S]; e: MouseEvent; top = 0): bool =
  ## Select the item under a left click at `e.row`, offset by `top` rows when
  ## the list is scrolled. Returns true if the selection changed. Malformed
  ## events and non-left clicks are ignored.
  if not e.valid or e.button != mbLeft: return false
  let idx = e.row + top
  if idx < 0 or idx >= s.items.len or idx == s.selectedIndex: return false
  s.selectedIndex = idx
  true

proc selected*[S](s: List[S]): ListItem =
  if s.items.len > 0 and s.selectedIndex in 0..<s.items.len:
    s.items[s.selectedIndex]
  else: ListItem()

# --- Renderers ---

proc renderComponent*[S](c: Component[S]): string = c.style.render(c.value)
proc renderInput*[S](c: Input[S]): string = renderComponent(c)
proc renderTextarea*[S](c: Textarea[S]): string = renderComponent(c)
proc renderButton*[S](c: Button[S]): string = renderComponent(c)
