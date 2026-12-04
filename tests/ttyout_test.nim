import std/unittest
import gloss/ttyout

suite "color profile downgrade":
  test "cpNone strips styling":
    check stripIfDisabled("\x1b[38;2;255;0;0mhi\x1b[0m", cpNone) == "hi"

  test "cpTrueColor passes truecolor through":
    check stripIfDisabled("\x1b[38;2;255;0;0mhi\x1b[0m", cpTrueColor) ==
      "\x1b[38;2;255;0;0mhi\x1b[0m"

  test "truecolor downgrades to 256":
    check stripIfDisabled("\x1b[38;2;255;0;0mhi\x1b[0m", cpAnsi256) ==
      "\x1b[38;5;196mhi\x1b[0m"
    check stripIfDisabled("\x1b[48;2;0;0;0mhi\x1b[0m", cpAnsi256) ==
      "\x1b[48;5;16mhi\x1b[0m"

  test "truecolor and 256 downgrade to base 16":
    check stripIfDisabled("\x1b[38;2;255;0;0mhi\x1b[0m", cpAnsi16) ==
      "\x1b[31mhi\x1b[0m"
    check stripIfDisabled("\x1b[38;5;196mhi\x1b[0m", cpAnsi16) ==
      "\x1b[31mhi\x1b[0m"
    check stripIfDisabled("\x1b[48;2;0;0;0mhi\x1b[0m", cpAnsi16) ==
      "\x1b[40mhi\x1b[0m"

  test "attributes survive downgrade":
    check stripIfDisabled("\x1b[1;38;2;255;0;0mhi\x1b[0m", cpAnsi16) ==
      "\x1b[1;31mhi\x1b[0m"

  test "non-SGR escapes stay verbatim":
    check stripIfDisabled("\x1b[2Jhi", cpAnsi16) == "\x1b[2Jhi"
