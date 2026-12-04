## gloss/ansi — ANSI-aware string ops.

import ./width

const
  Esc = '\x1b'
  CSI = '['
  OSC = ']'

# --- Sequence parsing helpers ---

type AnsiKind* = enum
  anPlain, anCsi, anOsc

proc skipCSI(s: string; start: int): int =
  var i = start
  while i < s.len and (s[i].ord in 0x20..0x3F): inc i
  if i < s.len and s[i].ord in 0x40..0x7E: inc i
  return i

proc skipOSC(s: string; start: int): int =
  var i = start
  while i < s.len:
    if s[i].ord == 0x07: inc i; break
    if s[i].ord == Esc.ord and i + 1 < s.len and s[i+1] == '\\': i += 2; break
    inc i
  return i

iterator ansiRanges*(s: string): (int, int, AnsiKind) =
  var i = 0
  while i < s.len:
    if s[i].ord == Esc.ord and i + 1 < s.len:
      if s[i+1] == CSI:
        let j = skipCSI(s, i + 2)
        yield (i, j, anCsi)
        i = j
        continue
      elif s[i+1] == OSC:
        let j = skipOSC(s, i + 2)
        yield (i, j, anOsc)
        i = j
        continue
    inc i

# --- Strip ---

proc strip*(s: string): string =
  ## Remove all ANSI escape sequences from `s`, leaving the literal text.
  result = newStringOfCap(s.len)
  var i = 0
  while i < s.len:
    if s[i].ord == Esc.ord and i + 1 < s.len:
      if s[i+1] == CSI:
        i = skipCSI(s, i + 2)
        continue
      elif s[i+1] == OSC:
        i = skipOSC(s, i + 2)
        continue
    result.add s[i]
    inc i

proc stripped*(s: string): string {.inline.} = s.strip()

# --- Width ---

proc stringWidth*(s: string): int =
  s.strip().width()

# --- Cut ---

type
  SgrState = object
    activeSgr: string
    hasReset: bool
    sawStyledInRange: bool

proc updateSGR(state: var SgrState; seq: string) =
  state.activeSgr.add seq
  state.hasReset = (seq == "\x1b[0m")

proc cut*(s: string; a, b: int): string =
  ## Slice `s` between visible-column offsets `a` and `b`, preserving styling.
  if a >= b or a < 0 or s.len == 0: return ""
  var
    col = 0
    i = 0
    state = SgrState()
    buf = newStringOfCap(s.len)
  while i < s.len:
    if s[i].ord == Esc.ord and i + 1 < s.len and s[i+1] == CSI:
      let j = skipCSI(s, i + 2)
      let seq = s[i ..< j]
      if seq.len > 2 and s[j-1] == 'm': updateSGR(state, seq)
      i = j
      continue
    let gLen = graphemeLenAt(s, i)
    if gLen == 0: inc i; continue
    let cluster = s[i ..< i + gLen]
    let w = widthOfCluster(cluster)
    if col >= a and col < b:
      if state.activeSgr.len > 0: buf.add state.activeSgr
      buf.add cluster
      # Only force a trailing reset when the slice (or the style active on it)
      # actually carried styling; a bare-text slice must round-trip verbatim.
      if state.activeSgr.len > 0 or state.hasReset:
        state.sawStyledInRange = true
    inc col, w
    inc i, gLen
  if state.sawStyledInRange and not (buf.len > 0 and buf[^1] == 'm'):
    buf.add "\x1b[0m"
  result = buf
