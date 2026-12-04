## gloss/ttyout — colorprofile detection + the NO_COLOR / pipe-aware writer.
##
## lipgloss auto-detects the terminal's color capability via its default
## renderer; we mirror that detection here. `detectProfile()` reads NO_COLOR,
## `COLORTERM`, and `TERM` (and `isatty`) and returns one of:
##   cpNone  — no color (NO_COLOR set, dumb TERM, or not a tty)
##   cpAnsi16 — base 16
##   cpAnsi256 — 256-color (TERM*256* or COLORTERM set without truecolor)
##   cpTrueColor — 24-bit (`COLORTERM=truecolor`/`24bit`)
##
## The `gum` CLI's stdout may be a pipe: in that case lipgloss strips color so
## downstream consumers get plain text. `gProfile` is the global widgets read;
## `stripIfDisabled` applies that downgrade at write time. Library code that
## should not depend on process globals uses `downgradeSgr(s, profile)` (or
## `gloss/style.render(s, content, profile)`) instead.
import std/[os, terminal, strutils]
import ./ansi  # strip

type
  ColorProfile* = enum
    cpNone, cpAnsi16, cpAnsi256, cpTrueColor

var gProfile* = cpTrueColor          ## current profile; set once at startup

proc noColorEnv(): bool =
  ## NO_COLOR spec: present *and non-empty* → disable color. (An empty value
  ## does NOT disable per the spec; lipgloss/gum follow the same rule.)
  let v = getEnv("NO_COLOR")
  v.len > 0

proc dumbTerm(): bool =
  let t = getEnv("TERM")
  t == "dumb" or t.len == 0

proc detectProfile*(isTty: bool): ColorProfile =
  ## Detect the color profile given whether `stdout` is a terminal.
  if noColorEnv() or not isTty or dumbTerm():
    return cpNone
  let ct = getEnv("COLORTERM").toLowerAscii()
  if ct == "truecolor" or ct == "24bit":
    return cpTrueColor
  if getEnv("TERM").contains("256") or ct.len > 0:
    return cpAnsi256
  cpAnsi16

proc detectProfile*(): ColorProfile =
  ## Detect using `isatty(stdout)`.
  detectProfile(isatty(stdout))

proc enableColor*(): bool =
  ## Whether the CLI should emit color at all (NO_COLOR unset + stdout is tty).
  (not noColorEnv()) and isatty(stdout)

# --- color capability downgrade ------------------------------------------------

const
  escCh = '\x1b'
  level6 = [0, 95, 135, 175, 215, 255]
  # xterm's base-16 palette — the reference points used both for 16-color
  # output and when quantising truecolor/256 colors down to 16.
  base16: array[16, (int, int, int)] = [
    (0, 0, 0), (205, 49, 49), (13, 188, 121), (229, 229, 16),
    (36, 114, 200), (188, 63, 188), (17, 168, 205), (229, 229, 229),
    (102, 102, 102), (241, 76, 76), (35, 209, 139), (245, 245, 67),
    (59, 142, 234), (214, 93, 214), (41, 184, 219), (255, 255, 255)]

proc closestLevel(v: int): int =
  ## Index into `level6` of the closest cube level to `v` (0..255).
  var best = high(int)
  for i, level in level6:
    let d = abs(v - level)
    if d < best:
      best = d
      result = i

proc rgbFrom256(idx: int): (int, int, int) =
  ## Expand an xterm-256 index to its RGB value.
  if idx < 16: base16[idx]
  elif idx < 232:
    let n = idx - 16
    (level6[n div 36], level6[(n div 6) mod 6], level6[n mod 6])
  else:
    let gray = 8 + 10 * (idx - 232)
    (gray, gray, gray)

proc rgbTo256(r, g, b: int): int =
  ## Nearest xterm-256 index: either the 6×6×6 cube or the 24-step gray ramp.
  let cube = 16 + 36 * closestLevel(r) + 6 * closestLevel(g) + closestLevel(b)
  let mean = (r + g + b) div 3
  let gray = if mean < 8: 16 elif mean > 238: 231 else: 232 + (mean - 8) div 10
  let (cr, cg, cb) = rgbFrom256(cube)
  let (gr, gg, gb) = rgbFrom256(gray)
  let dc = (r - cr) * (r - cr) + (g - cg) * (g - cg) + (b - cb) * (b - cb)
  let dg = (r - gr) * (r - gr) + (g - gg) * (g - gg) + (b - gb) * (b - gb)
  if dc <= dg: cube else: gray

proc rgbTo16(r, g, b: int): int =
  ## Nearest base-16 palette index by squared RGB distance.
  var best = high(int)
  for i, c in base16:
    let d = (r - c[0]) * (r - c[0]) +
            (g - c[1]) * (g - c[1]) +
            (b - c[2]) * (b - c[2])
    if d < best:
      best = d
      result = i

proc sgr256Params(fg: bool; idx: int): string =
  (if fg: "38;5;" else: "48;5;") & $idx

proc sgr16Params(fg: bool; idx: int): string =
  let code =
    if idx < 8: (if fg: 30 else: 40) + idx
    else: (if fg: 90 else: 100) + idx - 8
  $code

proc colorParams(profile: ColorProfile; fg: bool; idx: int): string =
  ## Convert a 256-color index to profile-appropriate SGR parameters.
  if profile == cpAnsi16:
    let (r, g, b) = rgbFrom256(idx)
    sgr16Params(fg, rgbTo16(r, g, b))
  else:
    sgr256Params(fg, idx)

proc colorParams(profile: ColorProfile; fg: bool; r, g, b: int): string =
  ## Convert truecolor RGB to profile-appropriate SGR parameters.
  if profile == cpAnsi16: sgr16Params(fg, rgbTo16(r, g, b))
  else: sgr256Params(fg, rgbTo256(r, g, b))

proc paramInt(parts: seq[string]; i: int): int =
  ## Parsed integer at `i`, or -1 when absent/malformed.
  if i >= parts.len: return -1
  try: parseInt(parts[i])
  except ValueError: -1

proc rewriteSgr(params: string; profile: ColorProfile): string =
  ## Downgrade extended colors inside one SGR parameter list, keeping attrs.
  let parts = params.split(';')
  var rewritten: seq[string]
  var i = 0
  while i < parts.len:
    let p = parts[i]
    if p == "38" or p == "48":
      let fg = p == "38"
      if paramInt(parts, i + 1) == 2:
        let r = paramInt(parts, i + 2)
        let g = paramInt(parts, i + 3)
        let b = paramInt(parts, i + 4)
        if r in 0..255 and g in 0..255 and b in 0..255:
          rewritten.add colorParams(profile, fg, r, g, b)
          inc i, 5
          continue
      elif paramInt(parts, i + 1) == 5:
        let idx = paramInt(parts, i + 2)
        if idx in 0..255:
          rewritten.add colorParams(profile, fg, idx)
          inc i, 3
          continue
    rewritten.add p
    inc i
  if rewritten.len == 0: return "\x1b[m"
  "\x1b[" & rewritten.join(";") & "m"

proc downgradeSgr*(s: string; profile = gProfile): string =
  ## Rewrite SGR styles to what `profile` can display:
  ##
  ##   cpTrueColor — pass through unchanged
  ##   cpAnsi256   — truecolor → 256-color; 256-color kept
  ##   cpAnsi16    — truecolor/256-color → base 16
  ##   cpNone      — all ANSI removed
  ##
  ## Non-SGR escapes and literal text are copied verbatim.
  if profile == cpNone: return ansi.strip(s)
  if profile == cpTrueColor or s.len == 0: return s
  result = newStringOfCap(s.len)
  var i = 0
  while i < s.len:
    if s[i] == escCh and i + 1 < s.len and s[i+1] == '[':
      var j = i + 2
      while j < s.len and s[j].ord in 0x20..0x3F: inc j
      if j < s.len and s[j] == 'm':
        result.add rewriteSgr(s[i+2 ..< j], profile)
        i = j + 1
        continue
      if j < s.len: inc j   # copy the final byte too
      result.add s[i ..< j]
      i = j
      continue
    result.add s[i]
    inc i

proc stripIfDisabled*(s: string; profile = gProfile): string =
  ## Downgrade styling to what `profile` supports (cpNone strips ANSI).
  downgradeSgr(s, profile)

proc writeLine*(s: string; profile = gProfile) =
  ## Write `s` + newline to stdout, downgrading color per `profile`.
  echo stripIfDisabled(s, profile)

proc writeRaw*(s: string; profile = gProfile) =
  ## Write `s` (no newline) to stdout, downgrading color per `profile`.
  stdout.write stripIfDisabled(s, profile)
