# ngum — composable TUI toolkit for Nim (grew out of a gum port).
#
# Hybrid package: import ngum in Nim, or install the ngum executable.
version       = "0.4.0"
author        = "adh"
description   = "Composable TUI toolkit for Nim (evolved from a Charm gum port): ANSI styling, layout, nested menus with checkboxes/typeahead, and keyboard/mouse input as library modules plus a gum-style CLI. Source: https://github.com/cheeseonamonkey/nim-ngum"
license       = "MIT+"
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
