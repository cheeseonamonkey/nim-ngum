## gloss/border — the 5 lipgloss border styles gum uses.
##
## A `BorderStyle` is 8 runes: the 4 corners + the 4 edges (top/right/bottom/left).
## `HiddenBorder` uses spaces so the box collapses visually. `noBorder` is the
## zero value (all spaces) — no border drawn.

type
  BorderStyle* = object
    topLeft*, topRight*, bottomLeft*, bottomRight*: string
    top*, right*, bottom*, left*: string

proc noBorder*(): BorderStyle =
  ## Empty border (all spaces) — equivalent to no border.
  BorderStyle()

proc normalBorder*(): BorderStyle =
  BorderStyle(
    topLeft: "┌", topRight: "┐", bottomLeft: "└", bottomRight: "┘",
    top: "─", right: "│", bottom: "─", left: "│")

proc roundedBorder*(): BorderStyle =
  BorderStyle(
    topLeft: "╭", topRight: "╮", bottomLeft: "╰", bottomRight: "╯",
    top: "─", right: "│", bottom: "─", left: "│")

proc thickBorder*(): BorderStyle =
  BorderStyle(
    topLeft: "┏", topRight: "┓", bottomLeft: "┗", bottomRight: "┛",
    top: "━", right: "┃", bottom: "━", left: "┃")

proc doubleBorder*(): BorderStyle =
  BorderStyle(
    topLeft: "╔", topRight: "╗", bottomLeft: "╚", bottomRight: "╝",
    top: "═", right: "║", bottom: "═", left: "║")

proc hiddenBorder*(): BorderStyle =
  ## Border with spaces — the content keeps its frame width but invisible.
  let s = " "
  BorderStyle(
    topLeft: s, topRight: s, bottomLeft: s, bottomRight: s,
    top: s, right: s, bottom: s, left: s)

proc hasBorder*(b: BorderStyle): bool =
  ## True if a border style is set at all — including `HiddenBorder`, whose
  ## runes are spaces: an *invisible* frame that still reserves its 2 columns,
  ## matching lipgloss (`gum_src/style/borders.go` maps `"hidden"` to it).
  ## `noBorder` (all-empty runes) is the only one that returns false.
  b.topLeft.len > 0