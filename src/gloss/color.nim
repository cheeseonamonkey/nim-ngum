## gloss/color — parse gum/Lip Gloss color strings → SGR escapes.
##
## gum passes colors as strings via Lip Gloss: `""` (none), named
## (`red`/`green`…), 256-color (`9`/`212`), or hex (`#ff0000`). We mirror the
## SGR emit only; `gloss/ttyout` does the colorprofile downgrade (NO_COLOR /
## non-tty → no color; 256-term → collapse truecolor to 256).
import std/[strutils, tables]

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

proc parseColor*(s: string): Color =
  ## Parse a gum/Lip Gloss color string. `""`/unknown → ckNone.
  if s.len == 0: return Color(kind: ckNone)
  let t = s.toLowerAscii()
  if t.startsWith("#") and t.len == 7:
    try:
      return Color(kind: ckHex, r: t[1..2].parseHexInt.uint8,
                              g: t[3..4].parseHexInt.uint8,
                              b: t[5..6].parseHexInt.uint8)
    except ValueError:
      return Color(kind: ckNone)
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