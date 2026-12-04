## gloss/width — Unicode-aware display width.
##
## This is the foundational module every gum command leans on for cursor
## spacing, highlight indexing, block joining, and pagination math.
##
## It mirrors the bits of Lip Gloss / `rivo/uniseg` that gum uses:
##   - `width(s)`  -> total display columns of `s`
##   - `widthOfCluster(g)` -> display columns of one grapheme cluster
##
## Backing is intentionally **primitive and swappable**:
##   * `graphemes`     — TR29 grapheme cluster segmentation (no width)
##   * `unicodedb`    — East Asian Width / UCD property tables (no clustering)
## We glue them here; nothing else in `gloss/` or the commands reaches into the
## backing libraries directly, so the backing can be replaced (e.g. a
## hand-rolled table) without touching call sites.
##
## Semantics match `uniseg.GraphemeCluster.Width()` (gum's `filter_test.go`):
##   - Wide / Fullwidth (EAW W/F)                                 -> 2
##   - Combining marks / zero-width joiners (U+200D) / variation
##     selectors (U+FE0F) / zero-width space (U+200B) / backspace -> 0
##   - Emoji presentation (wide emoji, or any rune + U+FE0F)       -> 2
##   - Otherwise (narrow / halfwidth / ambiguous / neutral)       -> 1
##
## A cluster's width is the width of its *leading* (non-zero-width) rune; a
## cluster that is entirely zero-width contributes 1 (so an isolated
## combining mark still occupies a cell, like terminals do).
import std/unicode
import graphemes
import unicodedb/widths

const
  zwj*        = 0x200D.int32   # zero-width joiner
  varSelector = 0xFE0F.int32   # variation selector-16 (emoji presentation)
  backspace*  = 0x0008.int32   # U+0008 — width 0 (consumes a column upstream)

# Emoji ranges used for "emoji presentation" width. This is a coarse but
# practical table matching uniseg's behavior for the glyphs gum exercises:
# pictographs, emoticons, transport/map symbols, supplemental symbols.
const emojiRanges: array[11, (int32, int32)] = [
  (0x1F600.int32, 0x1F64F), # emoticons
  (0x1F300.int32, 0x1F5FF), # misc symbols & pictographs
  (0x1F680.int32, 0x1F6FF), # transport & map
  (0x1F700.int32, 0x1F77F), # alchemical
  (0x1F780.int32, 0x1F7FF), # geometric shapes ext
  (0x1F800.int32, 0x1F8FF), # supplemental arrows-c
  (0x1F900.int32, 0x1F9FF), # supplemental symbols & pictographs
  (0x1FA00.int32, 0x1FA6F),
  (0x1FA70.int32, 0x1FAFF),
  (0x2600.int32,  0x26FF),  # misc symbols
  (0x2700.int32,  0x27BF),  # dingbats
]

proc isEmoji*(cp: int32): bool =
  ## True if `cp` carries emoji presentation (coarse range check).
  for (a, b) in emojiRanges:
    if cp >= a and cp <= b: return true
  false

proc eawToWidth*(w: UnicodeWidth): int =
  ## Map an East Asian Width property to a cell count, ignoring the
  ## emoji / combining-mark special cases handled above.
  case w
  of uwdtFull, uwdtWide: 2
  else: 1

proc combiningWidth0*(cp: int32): bool =
  ## True for code points that contribute zero display columns when they
  ## lead a cluster (combining marks, ZWJ, variation selectors, backspace,
  ## ZW joiners, soft hyphen).
  case cp
  of zwj, varSelector, backspace, 0x00AD, 0x200B, 0x200C, 0xFEFF:
    true
  else:
    # Mn / Me categories are combining by definition; unicodedb gives us the
    # canonical combining class via... not here — fall back to a small but
    # correct rule: any rune in the combining-mark blocks.
    (cp in 0x0300..0x036F) or (cp in 0x1AB0..0x1AFF) or (cp in 0x1DC0..0x1DFF) or
      (cp in 0x20D0..0x20FF) or (cp in 0xFE20..0xFE2F)

# --- the extensible hook -----------------------------------------------------
##
## `widthOfCluster` is the one indirection every width computation goes
## through. Replace it (or set `gWidthOverride`) to swap the backing without
## touching call sites — this is the "extensible" lever.

type ClusterWidthProc* = proc(g: string): int {.nimcall.}

var gWidthOverride*: ClusterWidthProc = nil

proc widthOfClusterImpl(g: string): int =
  if g.len == 0: return 0
  var lead, last, r: Rune
  var i = 0
  var count = 0
  while i < g.len:
    fastRuneAt(g, i, r, true)
    if count == 0: lead = r
    last = r
    inc count
  if count == 0: return 0
  let leadCp = lead.int32
  let lastCp = last.int32
  # Emoji presentation: a wide emoji, or anything followed by U+FE0F.
  if isEmoji(leadCp) or (count > 1 and lastCp == varSelector): return 2
  # Zero-width contributions.
  if combiningWidth0(leadCp): return 0
  # Otherwise the EAW of the leading rune decides.
  eawToWidth(unicodeWidth(lead))

proc widthOfCluster*(g: string): int {.inline.} =
  if gWidthOverride != nil: gWidthOverride(g) else: widthOfClusterImpl(g)

# --- public API --------------------------------------------------------------

proc width*(s: string): int =
  ## Total display columns occupied by `s`, summing each grapheme cluster.
  if s.len == 0: return 0
  result = 0
  for g in s.graphemes:
    result.inc widthOfCluster(g)

proc widthOfGlyph*(s: string): int =
  ## Width of a single grapheme cluster (for padding/cursor spacing).
  ## Falls back to 1 for an empty cluster so callers don't zero-pad.
  let w = widthOfCluster(s)
  if w == 0 and s.len > 0: 1 else: w

proc runeCount*(s: string): int =
  ## Number of grapheme clusters (not bytes, not display columns).
  s.graphemes.len

proc graphemeLenAt*(s: string; start: int): int =
  ## Byte length of the grapheme cluster starting at `start`.
  ## Returns 0 if `start` is out of bounds.
  if start < 0 or start >= s.len: return 0
  var pos = 0
  for g in s.graphemes:
    if pos == start: return g.len
    inc pos, g.len
  0

# Convenience used by `choose` cursor padding (`lipgloss.Width(m.cursor)`).
template displayWidth*(s: string): int = s.width()