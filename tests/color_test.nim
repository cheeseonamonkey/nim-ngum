import std/unittest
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
