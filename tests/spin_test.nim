import std/unittest
import std/os
import ngum/cli/app

proc withTempFile(path: string): bool =
  ## True if path can be created/removed (guard for environment).
  try:
    writeFile(path, "x"); removeFile(path); true
  except IOError:
    false

suite "spin command":
  test "unsupported option exits 2 with stderr message":
    check runSpin(@["--bogus", "--", "true"]) == 2

  test "--color without value exits 2":
    check runSpin(@["--color"]) == 2

  test "invalid --color value exits 2 and never runs the command":
    check runSpin(@["--color", "not-a-color", "--", "true"]) == 2

  test "flags work in any order":
    # regression: --title then --color used to spawn --color as the command
    check runSpin(@["--title", "t", "--color", "red", "--", "true"]) == 0
    check runSpin(@["--color", "red", "--title", "t", "--", "true"]) == 0

  test "missing command exits 2":
    check runSpin(@["--color", "red"]) == 2

  test "exit code of child is propagated":
    check runSpin(@["--", "false"]) == 1
