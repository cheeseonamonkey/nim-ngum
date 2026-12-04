import std/unittest
import tea/mouse

suite "mouse parsing":
  test "SGR press":
    let e = parseMouse("\x1b[<0;10;5M")
    check e.valid
    check e.kind == mePress and e.button == mbLeft
    check e.col == 9 and e.row == 4

  test "SGR release and drag":
    check parseMouse("\x1b[<0;10;5m").kind == meRelease
    let drag = parseMouse("\x1b[<32;10;5M")
    check drag.valid and drag.kind == meDrag and drag.button == mbLeft

  test "SGR wheel":
    check parseMouse("\x1b[<64;1;1M").button == mbScrollUp
    check parseMouse("\x1b[<65;1;1M").button == mbScrollDown

  test "malformed SGR is rejected":
    for bad in ["\x1b[<;1;1M", "\x1b[<0;;1M", "\x1b[<0;1;M",
                "\x1b[<0;1;1X", "\x1b[<0;1M", "\x1b[<0;0;1M",
                "\x1b[<0;1;1Mextra"]:
      check not parseMouse(bad).valid

  test "X10 press and drag":
    let press = parseMouse("\x1b[M" & chr(0) & chr(43) & chr(35))
    check press.valid and press.kind == mePress and press.button == mbLeft
    check press.col == 10 and press.row == 2
    let drag = parseMouse("\x1b[M" & chr(32) & chr(43) & chr(35))
    check drag.valid and drag.kind == meDrag and drag.button == mbLeft

  test "malformed X10 is rejected":
    check not parseMouse("\x1b[M" & chr(0) & chr(1) & chr(1)).valid
    check not parseMouse("\x1b[X" & chr(0) & chr(43) & chr(35)).valid
    check not parseMouse("\x1b[M" & chr(0) & chr(43) & chr(35) & "x").valid
