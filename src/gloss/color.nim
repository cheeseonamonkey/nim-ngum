## gloss/color — parse gum/Lip Gloss color strings → SGR escapes.
##
## gum passes colors as strings via Lip Gloss: `""` (none), named
## (`red`/`green`…), 256-color (`9`/`212`), or hex (`#ff0000`). We mirror the
## SGR emit only; `gloss/ttyout` does the colorprofile downgrade (NO_COLOR /
## non-tty → no color; 256-term → collapse truecolor to 256).
##
## CLI parsing adds short hex (`#f0a`), `rgb(r,g,b)` tuples, common aliases
## (gray, purple, pink…), and a range error for `rgb()` channels. Invalid
## color arguments raise `ValueError` whose message (via `colorError`) renders
## a swatch grid — each color painted in itself — so users can see what is
## accepted and pick from it.
import std/[strutils, tables, sequtils]

type
  ColorKind* = enum
    ckNone       ## empty string — no color
    ck256        ## 256-color index (named colors map to their 256 index)
    ckHex        ## truecolor #rrggbb
  Color* = object
    kind*: ColorKind
    idx*: int            ## 256-color index (0..255)
    r*, g*, b*: uint8    ## truecolor channels

template rgb*(red, green, blue: static[int]): Color =
  ## Create a truecolor value with compile-time checked channels.
  static:
    doAssert red in 0..255 and green in 0..255 and blue in 0..255,
      "RGB channels must be in 0..255"
  Color(kind: ckHex, r: uint8(red), g: uint8(green), b: uint8(blue))

template ansiColor*(index: static[int]): Color =
  ## Create a 256-color value with a compile-time checked index.
  static:
    doAssert index in 0..255, "ANSI color index must be in 0..255"
  Color(kind: ck256, idx: index)

# Named colors → their 256-color index (lipgloss-compatible mapping).
const baseNames*: array[16, string] = [
  "black", "red", "green", "yellow", "blue", "magenta", "cyan", "white",
  "brightblack", "brightred", "brightgreen", "brightyellow",
  "brightblue", "brightmagenta", "brightcyan", "brightwhite"]
const baseIdx*: array[16, int] = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15]

proc namedTable(): Table[string, int] =
  for i, n in baseNames: result[n] = baseIdx[i]
let gNamed* = namedTable()

# --- Common aliases → truecolor -----------------------------------------------

const
  baseAliases*: array[23, (string, (int, int, int))] = [
    ("black", (0, 0, 0)), ("red", (224, 49, 49)), ("green", (15, 157, 88)),
    ("yellow", (193, 125, 17)), ("blue", (68, 138, 255)),
    ("magenta", (214, 93, 214)), ("cyan", (41, 184, 219)),
    ("white", (229, 229, 229)), ("gray", (154, 154, 154)),
    ("grey", (154, 154, 154)), ("purple", (167, 87, 226)),
    ("pink", (255, 107, 181)), ("orange", (255, 152, 61)),
    ("brown", (160, 106, 66)), ("violet", (154, 101, 226)),
    ("lavender", (186, 151, 255)), ("teal", (45, 212, 191)),
    ("coral", (255, 127, 80)), ("mint", (110, 231, 183)),
    ("gold", (250, 204, 21)), ("lilac", (216, 180, 254)),
    ("sky", (125, 211, 252)), ("blush", (255, 182, 193))]

proc aliasTable(): Table[string, (int, int, int)] =
  for (name, c) in baseAliases: result[name] = c
let gAlias* = aliasTable()

proc parseColor*(s: string): Color =
  ## Parse a gum/Lip Gloss color string. `""`/unknown → ckNone.
  ## Accepts named colors (base16 + aliases like gray/purple/pink),
  ## `rgb(r,g,b)` tuples, 0-255 ints, and hex (`#rrggbb` or short `#rgb`).
  if s.len == 0: return Color(kind: ckNone)
  let t = s.toLowerAscii()
  if t.startsWith("#") and t.len == 7:
    try:
      return Color(kind: ckHex, r: t[1..2].parseHexInt.uint8,
                              g: t[3..4].parseHexInt.uint8,
                              b: t[5..6].parseHexInt.uint8)
    except ValueError:
      return Color(kind: ckNone)
  if t.startsWith("#") and t.len == 4:
    # Short hex `#rgb` → `#rrggbb`.
    try:
      let r = t[1..1].parseHexInt
      let g = t[2..2].parseHexInt
      let b = t[3..3].parseHexInt
      return Color(kind: ckHex,
        r: uint8(r * 17), g: uint8(g * 17), b: uint8(b * 17))
    except ValueError:
      return Color(kind: ckNone)
  if t.startsWith("rgb(") and t.endsWith(")"):
    try:
      let inner = t[4 ..< ^1]
      let parts = inner.replace(',', ' ').splitWhitespace()
      if parts.len == 3:
        let r = parts[0].parseInt
        let g = parts[1].parseInt
        let b = parts[2].parseInt
        if r in 0..255 and g in 0..255 and b in 0..255:
          return Color(kind: ckHex, r: r.uint8, g: g.uint8, b: b.uint8)
    except ValueError:
      discard
    return Color(kind: ckNone)
  if t in gAlias:
    let c = gAlias[t]
    return Color(kind: ckHex, r: c[0].uint8, g: c[1].uint8, b: c[2].uint8)
  if t in gNamed:
    return Color(kind: ck256, idx: gNamed[t])
  try:
    let n = t.parseInt
    if n in 0..255: return Color(kind: ck256, idx: n)
  except ValueError: discard
  Color(kind: ckNone)

proc sgrFg*(c: Color): string =
  ## SGR escape for foreground (empty if none).
  case c.kind
  of ckNone: ""
  of ck256: "\x1b[38;5;" & $c.idx & "m"
  of ckHex: "\x1b[38;2;" & $c.r.int & ";" & $c.g.int & ";" & $c.b.int & "m"

proc sgrBg*(c: Color): string =
  ## SGR escape for background (empty if none).
  case c.kind
  of ckNone: ""
  of ck256: "\x1b[48;5;" & $c.idx & "m"
  of ckHex: "\x1b[48;2;" & $c.r.int & ";" & $c.g.int & ";" & $c.b.int & "m"

# --- Swatch grid (error output when a color is invalid) -----------------------

proc hexOf*(r, g, b: int): string =
  ## `#RRGGBB` for an RGB triple.
  const digits = "0123456789abcdef"
  result = "#"
  for v in [r, g, b]:
    result.add digits[(v shr 4) and 0xF]
    result.add digits[v and 0xF]

proc sgrBgTrue(r, g, b: int): string =
  "\x1b[48;2;" & $r & ";" & $g & ";" & $b & "m"

proc swatch*(name: string; r, g, b: int; pad = 15): string =
  ## One swatch cell: truecolor background of the color itself with `name`
  ## inside. Terminals without 24-bit downgrade via gloss/ttyout.
  let label = name & " " & hexOf(r, g, b)
  sgrBgTrue(r, g, b) & label.alignLeft(pad) & "\x1b[0m"

proc swatchGrid*(cols = 3; pad = 15): string =
  ## Grid of swatches, each painted in its own color, 2 per row.
  var cells: seq[string]
  for (name, c) in baseAliases:
    cells.add swatch(name, c[0], c[1], c[2], pad)
  result = ""
  var i = 0
  while i < cells.len:
    result.add cells[i ..< min(i + cols, cells.len)].join(" ") & "\n"
    i += cols

proc colorError*(flag, value: string): string =
  ## Full error message: what went wrong + swatch grid of valid options.
  let prefix = if flag.len > 0: flag & ": " else: ""
  prefix & "invalid color '" & value & "'\n\nAvailable colors:\n" & swatchGrid()

proc parseColorStrict*(s: string; flag = ""): Color =
  ## Parse for CLI consumption: valid input → Color; invalid input →
  ## ValueError with `colorError` (message includes the swatch grid).
  let c = parseColor(s)
  if s.len == 0:
    Color(kind: ckNone)
  elif c.kind == ckNone:
    raise newException(ValueError, colorError(flag, s))
  else:
    c

proc shade*(c: Color; amt: uint8): Color =
  ## Darken each channel by `amt` (saturating at 0). Only meaningful for
  ## truecolor; 256/none pass through unchanged.
  if c.kind != ckHex: return c
  Color(kind: ckHex,
    r: (if c.r > amt: c.r - amt else: 0),
    g: (if c.g > amt: c.g - amt else: 0),
    b: (if c.b > amt: c.b - amt else: 0))