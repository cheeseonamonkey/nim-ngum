# ngum — a Nim port of Charm gum: TUI primitives as a library.
#
# Hybrid package: import ngum in Nim, or install the ngum executable.
version       = "0.3.0"
author        = "adh"
description   = "Charm gum for Nim: ANSI-aware styling, layout, input (keys + mouse), and terminal control — as composable library modules."
license       = "MIT (soul clause)"
srcDir        = "src"
installExt    = @["nim"]
bin           = @["ngum"]

# Unicode building blocks (small, swappable):
#   graphemes — TR29 grapheme cluster segmentation
#   unicodedb — East Asian Width / UCD property tables
requires "nim >= 2.0.0"
requires "graphemes >= 0.12.0"
requires "unicodedb >= 0.14.0"

# `nimble test` runs every suite under tests/ via the aggregator.
task test, "Run all tests/*_test.nim suites":
  exec "nim c --skipProjCfg --noNimblePath -p:src --hints:off --warnings:off -r tests.nim"

# `nimble dist` builds the release executable.
task dist, "Build the release executable":
  exec "nimble build -d:release"
