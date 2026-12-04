## tea/mouse — mouse input handling (DECSET 1006/1015/1000).
##
## Parses ANSI mouse sequences from CSI M Cb Cx Cy.
## Use `enableMouse()` in your TUI to start receiving mouse events.
##
## Supported modes:
##   - 1000: Mouse clicks only
##   - 1002: Clicks + drag
##   - 1006: SGR extended (recommended)
##   - 1015: URxvt style

type
  MouseButton* = enum
    mbLeft, mbMiddle, mbRight, mbScrollUp, mbScrollDown, mbRelease

  MouseEventKind* = enum
    mePress, meDrag, meRelease

  MouseEvent* = object
    kind*: MouseEventKind
    button*: MouseButton
    col*, row*: int  # 0-based column/row
    valid*: bool     # false when the input was not a mouse sequence

# --- parsing helpers ----------------------------------------------------------

proc parseNumber(s: string; pos: var int): int =
  ## Parse a decimal run starting at `pos`; -1 when there are no digits.
  var v = 0
  var any = false
  while pos < s.len and s[pos] in '0'..'9':
    any = true
    v = v * 10 + (ord(s[pos]) - ord('0'))
    if v > 99_999: v = 99_999   # clamp; such coordinates are invalid anyway
    inc pos
  if any: v else: -1

proc buttonFor(cb: int): MouseButton =
  ## Map an SGR/X10 button code to a button (wheel bits: 64+; button: cb and 3).
  if (cb and 64) != 0:
    if (cb and 1) == 0: mbScrollUp else: mbScrollDown
  else:
    case (cb and 3)
    of 0: mbLeft
    of 1: mbMiddle
    else: mbRight

proc parseMouse*(s: string): MouseEvent =
  ## Parse a mouse sequence into an event. `result.valid` is false (other
  ## fields left at their defaults) when `s` is not a complete, well-formed
  ## SGR (`ESC [ < Cb ; Cx ; Cy M/m`) or X10 (`ESC [ M Cb Cx Cy`) sequence.
  if s.len < 4 or s[0] != '\x1b' or s[1] != '[':
    return MouseEvent()

  # SGR mode: ESC [ < Cb ; Cx ; Cy M (press/drag) or m (release)
  if s[2] == '<':
    var pos = 3
    let cb = parseNumber(s, pos)
    if cb < 0 or pos >= s.len or s[pos] != ';': return MouseEvent()
    inc pos
    let cx = parseNumber(s, pos)
    if cx < 0 or pos >= s.len or s[pos] != ';': return MouseEvent()
    inc pos
    let cy = parseNumber(s, pos)
    if cy < 0 or pos >= s.len or s[pos] notin {'M', 'm'} or pos != s.high:
      return MouseEvent()
    let term = s[pos]
    if cx < 1 or cy < 1: return MouseEvent()
    result.button = buttonFor(cb)
    result.kind =
      if term == 'm': meRelease
      elif (cb and 32) != 0: meDrag
      else: mePress
    result.col = cx - 1
    result.row = cy - 1
    result.valid = true
    return result

  # Standard mode (X10/1000/1002): ESC [ M Cb Cx Cy
  # X10 encoding: bits 0-1 = button, bit 2 = shift, bit 3 = meta, bit 4 = ctrl,
  # bit 5 = motion (drag), bit 6 = wheel (64+button).
  # NOTE: X10 mode has no release events (that's what SGR mode is for);
  # everything with the motion bit is a drag, the rest are presses.
  if s.len != 6 or s[2] != 'M': return MouseEvent()
  let cb = ord(s[3])
  let cx = ord(s[4])
  let cy = ord(s[5])
  if cx < 33 or cy < 33: return MouseEvent()   # coordinates are 1-based + 32
  result.button = buttonFor(cb)
  result.kind = if (cb and 32) != 0: meDrag else: mePress
  result.col = cx - 33
  result.row = cy - 33
  result.valid = true

proc enableMouse*(): string =
  ## Enable SGR mouse tracking (DECSET 1006).
  "\x1b[?1006h"

proc disableMouse*(): string =
  ## Disable mouse tracking (DECRST 1006).
  "\x1b[?1006l"

proc enableMouseClicks*(): string =
  ## Enable mouse click tracking (DECSET 1000).
  "\x1b[?1000h"

proc disableMouseClicks*(): string =
  ## Disable mouse click tracking (DECRST 1000).
  "\x1b[?1000l"

proc enableMouseDrag*(): string =
  ## Enable mouse drag tracking (DECSET 1002).
  "\x1b[?1002h"

proc disableMouseDrag*(): string =
  ## Disable mouse drag tracking (DECRST 1002).
  "\x1b[?1002l"
