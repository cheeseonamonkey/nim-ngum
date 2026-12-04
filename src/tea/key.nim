## tea/key — key decoder producing `Key` with `.string()` matching bubbletea v2.


# --- Types ---

type
  KeyKind* = enum
    kArrow, kDelete, kInsert, kHome, kEnd, kPgUp, kPgDown
    kTab, kEnter, kEsc, kBackspace, kCtrl, kAlt, kShift, kRunes

  Key* = object
    kind*: KeyKind
    ctrl*, alt*, shift*: bool
    rune*: char
    seq*: string

# --- Constants ---

const
  Esc = '\x1b'

# --- Control character name mapping ---

proc ctrlName(c: char): string =
  case c
  of '\x00': return "@"
  of '\x01'..'\x1a': $chr(ord('a') + ord(c) - 1)
  of '\x1b': return "["
  of '\x1c': return "\\"
  of '\x1d': return "]"
  of '\x1e': return "^"
  of '\x1f': return "_"
  else: return "?"

# --- CSI sequence decoder ---

proc parseFinalByte(s: string): char =
  ## Final byte of a CSI sequence (in 0x40..0x7E), '\0' if none.
  if s.len == 0: return '\0'
  let last = s[^1]
  if last.ord in 0x40..0x7E: last else: '\0'

proc tildeName(n: int): string =
  ## Name for `ESC[<n>~`-style keys (home/insert/delete/… and F5..F12).
  case n
  of 1: "home"
  of 2: "insert"
  of 3: "delete"
  of 4: "end"
  of 5: "pgup"
  of 6: "pgdown"
  of 15: "F5"
  of 17: "F6"
  of 18: "F7"
  of 19: "F8"
  of 20: "F9"
  of 21: "F10"
  of 23: "F11"
  of 24: "F12"
  else: ""

proc decodeCSI(s: string): string =
  if s.len < 3 or s[1] != '[': return ""
  # Truncated sequences (no final byte yet) are unknown, not a real key.
  let letter = parseFinalByte(s)
  if letter == '\0': return ""
  # Ignore leading params/modifiers ("1;5A" → 'A'): the final byte names the key.
  # Note: s[2] is the first param char; for plain "ESC[A" it *is* the final byte.
  if s.len == 3:
    case letter
    of 'A': "up"
    of 'B': "down"
    of 'C': "right"
    of 'D': "left"
    of 'H': "home"
    of 'F': "end"
    of 'Z': "shift+tab"
    of 'M', 'n': "mouse"
    else: ""
  else:
    # With params: '~' keys carry a numeric code; letters ignore modifiers.
    if letter == '~':
      # Take digits from the first param only (stop at ';' or non-digit).
      var num = 0
      var sawDigit = false
      for ch in s[2 ..< s.len-1]:
        if ch in '0'..'9':
          sawDigit = true
          num = num * 10 + (ch.ord - '0'.ord)
          if num > 1000: break  # clamp absurd values; only tilde codes matter
        else: break
      if sawDigit: tildeName(num) else: ""
    elif letter in {'A', 'B', 'C', 'D', 'H', 'F'}:
      case letter
      of 'A': "up"
      of 'B': "down"
      of 'C': "right"
      of 'D': "left"
      of 'H': "home"
      else: "end"
    elif letter == 'Z': "shift+tab"
    else: ""

# --- SS3 sequence decoder ---

proc decodeSS3(s: string): string =
  if s.len < 3 or s[1] != 'O': return ""
  case s[2]
  of 'A': "up"
  of 'B': "down"
  of 'C': "right"
  of 'D': "left"
  of 'H': "home"
  of 'F': "end"
  of 'P': "F1"
  of 'Q': "F2"
  of 'R': "F3"
  of 'S': "F4"
  else: ""

# --- Main decoder ---

proc decode*(raw: string): Key =
  if raw.len == 0: return Key(kind: kRunes)
  let c = raw[0]

  case c
  of Esc:
    if raw.len > 2 and raw[1] == '[' and raw[2] == 'Z':
      return Key(kind: kShift, seq: "shift+tab")
    elif raw.len > 1:
      case raw[1]
      of '[':
        let seq = decodeCSI(raw)
        if seq.len > 0: return Key(kind: kArrow, seq: seq)
        return Key(kind: kEsc, seq: "esc")  # truncated/unknown CSI
      of 'O':
        let seq = decodeSS3(raw)
        if seq.len > 0: return Key(kind: kArrow, seq: seq)
        return Key(kind: kEsc, seq: "esc")  # truncated/unknown SS3
      of 'Z': return Key(kind: kShift, seq: "shift+tab")
      else: return Key(kind: kAlt, rune: raw[1], seq: "alt+" & ($raw[1]))
    else: return Key(kind: kEsc, seq: "esc")

  of '\x08', '\x7f': return Key(kind: kBackspace, seq: "backspace")
  of '\x0d': return Key(kind: kEnter, seq: "enter")
  of '\x09': return Key(kind: kTab, seq: "tab")
  of '\x20': return Key(kind: kRunes, rune: ' ', seq: " ")
  else:
    if c in '\x00'..'\x1f' or c == '\x7f':
      return Key(kind: kCtrl, rune: c, seq: "ctrl+" & ctrlName(c))
    else:
      return Key(kind: kRunes, rune: c, seq: raw)

# --- String formatting ---

proc string*(k: Key): string =
  case k.kind
  of kArrow, kShift: k.seq
  of kDelete: "delete"
  of kInsert: "insert"
  of kHome: "home"
  of kEnd: "end"
  of kPgUp: "pgup"
  of kPgDown: "pgdown"
  of kTab: "tab"
  of kEnter: "enter"
  of kEsc: "esc"
  of kBackspace: "backspace"
  of kCtrl: "ctrl+" & ctrlName(k.rune)
  of kAlt: "alt+" & k.seq[4..^1]
  of kRunes: k.seq
