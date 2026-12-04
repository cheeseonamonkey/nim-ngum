## gloss/style — the lipgloss `Style` gum builds everywhere.
##
## Surface (from `gum_src/style/lipgloss.go::ToLipgloss` + per-widget uses):
##   Foreground/Background/BorderForeground/BorderBackground (Color)
##   Align (Position)  Border (BorderStyle)  Height/Width (int)
##   Margin/Padding (1/2/4 ints → t,r,b,l)  Bold/Faint/Italic/Strikethrough/
##   Underline/Reverse/Blink (bool)
##
## `Render(s)` composes: text-attr+color SGR → padding → border (with border
## colors) → width/height alignment → margin. Width/Height include the border
## but not the margin (lipgloss semantics). Colors downgrade via `gloss/ttyout`
## at emit time once a profile is chosen; here we always emit truecolor/256.
import std/[sequtils, strutils]
import ./[color, border, ansi, layout, ttyout]

type
  Style* = object
    fg*, bg*: Color
    borderFg*, borderBg*: Color
    bold*, faint*, italic*, underline*, strikethrough*, reverse*, blink*: bool
    inline*: bool
    width*, height*: int            # 0 = unset
    pTop*, pRight*, pBottom*, pLeft*: int
    mTop*, mRight*, mBottom*, mLeft*: int
    border*: BorderStyle
    alignH*: Position                # default posLeft
    alignV*: Position                # default posTop

proc newStyle*(): Style =
  ## Fresh default style (lipgloss.NewStyle equivalent).
  Style(alignH: posLeft, alignV: posTop)

# --- builder setters (return a copy so chains compose like lipgloss) ---------

proc foreground*(s: Style; c: Color): Style = result = s; result.fg = c
proc background*(s: Style; c: Color): Style = result = s; result.bg = c
proc borderForeground*(s: Style; c: Color): Style = result = s; result.borderFg = c
proc borderBackground*(s: Style; c: Color): Style = result = s; result.borderBg = c
proc bold*(s: Style; v: bool = true): Style = result = s; result.bold = v
proc faint*(s: Style; v: bool = true): Style = result = s; result.faint = v
proc italic*(s: Style; v: bool = true): Style = result = s; result.italic = v
proc underline*(s: Style; v: bool = true): Style = result = s; result.underline = v
proc strikethrough*(s: Style; v: bool = true): Style = result = s; result.strikethrough = v
proc reverse*(s: Style; v: bool = true): Style = result = s; result.reverse = v
proc blink*(s: Style; v: bool = true): Style = result = s; result.blink = v
proc inline*(s: Style; v: bool = true): Style = result = s; result.inline = v
proc width*(s: Style; w: int): Style = result = s; result.width = w
proc height*(s: Style; h: int): Style = result = s; result.height = h
proc align*(s: Style; p: Position): Style =
  ## Horizontal alignment (lipgloss.Align sets horizontal; vertical via alignV).
  result = s; result.alignH = p
proc alignHorizontal*(s: Style; p: Position): Style = result = s; result.alignH = p
proc alignVertical*(s: Style; p: Position): Style = result = s; result.alignV = p

proc border*(s: Style; b: BorderStyle; v: bool = true): Style =
  result = s
  result.border = if v: b else: noBorder()

# 1/2/4-int padding/margin (lipgloss.Padding / .Margin semantics).
proc padding*(s: Style; t, r, b, l: int): Style =
  result = s; result.pTop = t; result.pRight = r; result.pBottom = b; result.pLeft = l
proc padding*(s: Style; n: int): Style = s.padding(n, n, n, n)
proc padding*(s: Style; v, h: int): Style = s.padding(v, h, v, h)
proc margin*(s: Style; t, r, b, l: int): Style =
  result = s; result.mTop = t; result.mRight = r; result.mBottom = b; result.mLeft = l
proc margin*(s: Style; n: int): Style = s.margin(n, n, n, n)
proc margin*(s: Style; v, h: int): Style = s.margin(v, h, v, h)

# --- SGR emit helpers --------------------------------------------------------

const reset* = "\x1b[0m"

proc attrsOpen(s: Style): string =
  ## Combined text-attribute SGR (bold/faint/…/strikethrough/reverse/blink).
  var codes: seq[int]
  if s.bold: codes.add 1
  if s.faint: codes.add 2
  if s.italic: codes.add 3
  if s.underline: codes.add 4
  if s.blink: codes.add 5
  if s.reverse: codes.add 7
  if s.strikethrough: codes.add 9
  if codes.len > 0:
    result = "\x1b[" & codes.join(";") & "m"

proc openSgr(s: Style): string =
  ## Full "open" escape for content text: attrs + fg + bg.
  let a = s.attrsOpen()
  result = a & s.fg.sgrFg() & s.bg.sgrBg()

proc borderOpen(s: Style): string =
  ## Open escape for border glyphs: borderFg + borderBg (+ bold/italic attrs).
  result = s.attrsOpen() & s.borderFg.sgrFg() & s.borderBg.sgrBg()

proc wrapOpen*(op, g: string): string =
  ## Wrap glyph string `g` in an open SGR `op` + reset, or pass through if `op` empty.
  if op.len > 0: op & g & reset else: g

# --- Render -------------------------------------------------------------------

proc splitLines(s: string): seq[string] =
  if s.len == 0: return @[""]
  result = s.split('\n')
  if result.len == 0: result = @[""]

proc renderRow(s: Style; text: string; innerW: int): string =
  ## One inside-border content row: pLeft + aligned text (padded to innerW) + pRight.
  let lw = ansi.stringWidth(text)
  let (lpad, rpad) = lineOffsets(s.alignH, innerW, lw)
  let aligned = spaces(lpad) & text & spaces(rpad)
  let body = spaces(s.pLeft) & aligned & spaces(s.pRight)
  let op = s.openSgr()
  if op.len > 0: op & body & reset else: body

proc padBlankRow(s: Style; w: int): string =
  ## A blank row of width `w` (pTop/pBottom), bg-filled if a bg is set.
  if s.bg.kind != ckNone: s.bg.sgrBg() & spaces(w) & reset else: spaces(w)

proc render*(s: Style; content: string): string =
  ## Render `content` under this style (lipgloss Style.Render).
  if s.inline:
    let op = s.openSgr()
    let body = content.split('\n').join("")
    return if op.len > 0: op & body & reset else: body

  let lines = content.splitLines()
  let hasBdr = s.border.hasBorder
  let frameW = (if hasBdr: 2 else: 0) + s.pLeft + s.pRight
  let frameH = (if hasBdr: 2 else: 0) + s.pTop + s.pBottom
  var maxLw = 0
  for l in lines: maxLw = max(maxLw, ansi.stringWidth(l))
  let innerW = if s.width != 0: max(0, s.width - frameW) else: maxLw
  let insideW = s.pLeft + innerW + s.pRight     # width inside the border

  var rows: seq[string]
  # top padding
  for _ in 0 ..< s.pTop: rows.add s.padBlankRow(insideW)
  # content
  for l in lines: rows.add s.renderRow(l, innerW)
  # bottom padding
  for _ in 0 ..< s.pBottom: rows.add s.padBlankRow(insideW)

  # border
  if hasBdr:
    let b = s.border
    let bop = s.borderOpen()
    let top = b.topLeft & b.top.repeat(insideW) & b.topRight
    let bot = b.bottomLeft & b.bottom.repeat(insideW) & b.bottomRight
    var framed: seq[string]
    framed.add wrapOpen(bop, top)
    for r in rows:
      framed.add wrapOpen(bop, b.left) & r & wrapOpen(bop, b.right)
    framed.add wrapOpen(bop, bot)
    rows = framed

  # height — reserve `s.height` rows. Pad short content per `alignV`
  # (top: blanks below; bottom: blanks above; center: split), and truncate
  # overflow top-anchored (keep the first `height` rows).
  if s.height != 0:
    let target = s.height
    let boxW = if hasBdr: insideW + 2 else: insideW
    let extra = max(0, target - rows.len)
    if extra > 0:
      case s.alignV
      of posBottom:
        rows = newSeqWith(extra, spaces(boxW)) & rows
      of posCenter:
        let pre = extra div 2
        rows = newSeqWith(pre, spaces(boxW)) & rows & newSeqWith(extra - pre, spaces(boxW))
      else:  # posTop (posLeft/posRight are nonsensical for vertical; act as top)
        rows = rows & newSeqWith(extra, spaces(boxW))
    if rows.len > target:
      rows = rows[0 ..< target]

  # margin
  var acc: seq[string]
  for _ in 0 ..< s.mTop: acc.add ""
  for r in rows:
    acc.add spaces(s.mLeft) & r & spaces(s.mRight)
  for _ in 0 ..< s.mBottom: acc.add ""

  result = acc.join("\n")

proc string*(s: Style): string =
  ## Render the style applied to empty input — matches lipgloss `Style.String()`.
  s.render("")

proc render*(s: Style; content: string; profile: ColorProfile): string =
  ## Render with an explicit color profile, independent of `gProfile`.
  ## Use this from libraries and widgets that must not read process globals.
  downgradeSgr(s.render(content), profile)