## gloss/layout — block joining (lipgloss JoinHorizontal / JoinVertical).
##
## `JoinHorizontal(pos, blocks...)` places multi-line blocks *side by side*;
## `pos` (Top/Center/Bottom) sets their vertical alignment.
## `JoinVertical(pos, blocks...)` stacks blocks top-to-bottom; `pos`
## (Left/Center/Right) sets their horizontal alignment.
##
## Widths are ANSI-aware via `gloss/ansi.stringWidth` so pre-styled blocks align
## correctly. Port of lipgloss's public join API — gum calls these 8 times.
import std/strutils
import ./ansi  # stringWidth, strip

type
  Position* = enum
    posTop, posCenter, posBottom, posLeft, posRight
  ## `posLeft`/`posRight` alias `posTop`/`posBottom` respectively for vertical
  ## joins — kept distinct for readability at call sites.

proc align*(p: Position; width, content: int): int =
  ## Leading-column offset to place `content` (cols) within `width` (cols).
  let pad = max(0, width - content)
  case p
  of posLeft, posTop: 0
  of posCenter: pad div 2
  of posRight, posBottom: pad

proc lineOffsets*(p: Position; width, content: int): (int, int) =
  ## (leftPad, rightPad) in columns for aligning `content` inside `width`.
  let pad = max(0, width - content)
  case p
  of posLeft, posTop: (0, pad)
  of posCenter: (pad div 2, pad - pad div 2)
  of posRight, posBottom: (pad, 0)

proc blocksToLines(b: string): seq[string] =
  ## Split a block into its lines (no trailing newline preserved on last).
  if b.len == 0: return @[""]
  result = b.split('\n')
  if result.len == 0: result = @[""]

proc joinHorizontal*(p: Position; blocks: varargs[string]): string =
  ## Place blocks side by side; align vertically by `p` (Top/Center/Bottom).
  if blocks.len == 0: return ""
  var grids: seq[seq[string]]
  var colW: seq[int]
  var maxH = 0
  for b in blocks:
    let lines = blocksToLines(b)
    grids.add lines
    maxH = max(maxH, lines.len)
    var w = 0
    for l in lines: w = max(w, stringWidth(l))
    colW.add w
  # Pad each block's lines to maxH according to vertical alignment `p`:
  #   top    → blanks appended at the bottom (content sits at top)
  #   bottom → blanks prepended at the top    (content sits at bottom)
  #   center → blanks split                                  (content centered)
  for i in 0 ..< grids.len:
    let extra = maxH - grids[i].len
    if extra > 0:
      case p
      of posBottom: grids[i] = repeat("", extra) & grids[i]
      of posCenter: grids[i] = repeat("", extra div 2) & grids[i] & repeat("", extra - extra div 2)
      else: grids[i] = grids[i] & repeat("", extra)
  var acc: seq[string]
  for row in 0 ..< maxH:
    var line = ""
    for col in 0 ..< grids.len:
      let cell = grids[col][row]
      let cw = stringWidth(cell)
      line.add cell & spaces(colW[col] - cw)   # left-align within column
    acc.add line
  acc.join("\n")

proc joinVertical*(p: Position; blocks: varargs[string]): string =
  ## Stack blocks top-to-bottom; align horizontally by `p` (Left/Center/Right).
  if blocks.len == 0: return ""
  var maxW = 0
  var grids: seq[seq[string]]
  for b in blocks:
    let lines = blocksToLines(b)
    grids.add lines
    for l in lines:
      maxW = max(maxW, stringWidth(l))
  var acc: seq[string]
  for g in grids:
    for line in g:
      let (lpad, rpad) = lineOffsets(p, maxW, stringWidth(line))
      acc.add spaces(lpad) & line & spaces(rpad)
  result = acc.join("\n")