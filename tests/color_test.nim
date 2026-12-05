import std/unittest
import std/sequtils
import std/strutils
import gloss/color

suite "color parsing":
  test "malformed six-digit hex returns no color":
    for input in ["#gg0000", "#00gg00", "#0000gg"]:
      check parseColor(input).kind == ckNone

  test "compile-time colors render correctly":
    const foreground = rgb(255, 0, 128)
    const background = ansiColor(42)
    check foreground.sgrFg() == "\x1b[38;2;255;0;128m"
    check background.sgrBg() == "\x1b[48;5;42m"

  test "aliases resolve to truecolor":
    let purple = parseColor("purple")
    check purple.kind == ckHex
    check purple.sgrFg() == "\x1b[38;2;167;87;226m"
    check parseColor("PURPLE").kind == ckHex  # case-insensitive
    check parseColor("grey").kind == ckHex    # both spellings

  test "rgb() tuples parse with range checking":
    check parseColor("rgb(1, 2, 3)").sgrFg() == "\x1b[38;2;1;2;3m"
    check parseColor("rgb(300, 0, 0)").kind == ckNone
    check parseColor("rgb(-1, 0, 0)").kind == ckNone
    check parseColor("rgb(1, 2)").kind == ckNone

  test "short hex expands to long hex":
    check parseColor("#a5f").sgrFg() == parseColor("#aa55ff").sgrFg()
    check parseColor("#a5g").kind == ckNone

  test "parseColorStrict raises with swatch grid on invalid":
    try:
      discard parseColorStrict("blurple")
      check false
    except ValueError as e:
      let m = e.msg
      check m.splitLines()[0] == "invalid color 'blurple'"
      check m.contains("purple #a757e2")

  test "parseColorStrict accepts all documented forms":
    for input in ["purple", "#a757e2", "#a5f", "rgb(167,87,226)", "212", ""]:
      discard parseColorStrict(input)

  test "shade darkens channels saturating at zero":
    let c = parseColor("#a757e2")
    let d = shade(c, 70)
    check d.sgrFg() == "\x1b[38;2;97;17;156m"
    check shade(parseColor("#101010"), 70).sgrFg() == "\x1b[38;2;0;0;0m"
    check shade(Color(kind: ckNone), 70).kind == ckNone

  test "swatch grid lists every alias":
    let grid = swatchGrid()
    for (name, c) in baseAliases:
      var found = false
      for line in grid.splitLines():
        if line.find(name) >= 0: found = true
      check found
