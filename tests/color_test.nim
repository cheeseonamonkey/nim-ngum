import std/unittest
import gloss/color

suite "color parsing":
  test "malformed six-digit hex returns no color":
    for input in ["#gg0000", "#00gg00", "#0000gg"]:
      check parseColor(input).kind == ckNone
