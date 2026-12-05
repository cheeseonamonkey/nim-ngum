import std/unittest
import tea/key
import tea/runtime

suite "tea input decoding":
  test "decode maps arrow sequences to keys":
    check decode("\x1b[A").string == "up"
    check decode("\x1b[B").string == "down"
    check decode("\x1b[C").string == "right"
    check decode("\x1b[D").string == "left"
    check decode("\r").string == "enter"
    check decode("\x1b").string == "esc"
    check decode("x").string == "x"

  test "msg constructors tag the right kind":
    let m = key(decode("\x1b[B"))
    check m.kind == mKey
    check m.keyMsg.string == "down"
    let w = windowSize(80, 24)
    check w.kind == mWindowSize
    check w.windowSize.width == 80
    check w.windowSize.height == 24

  test "commands compose":
    check noCmd().kind == cmdNone
    check quitCmd().kind == cmdQuit
    check interruptCmd().kind == cmdInterrupt
    var seen = 0
    let cmd = batch(command(proc(): Msg =
        seen = seen + 1
        Msg(kind: mCustom, custom: "c")))
    check cmd.kind == cmdBatch
    check cmd.tasks.len == 1
