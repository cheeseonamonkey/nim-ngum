## tests.nim — nimble `test` task entrypoint: runs every suite in tests/.
##
## `nimble test` invokes this via the `before test`/`task test` hooks in the
## .nimble file. It compiles+runs each `tests/*_test.nim` with the right search
## paths (src + the external graphemes/unicodedb deps) and aggregates the
## `[OK]`/`[FAILED]` counts, surfacing any compile error as a failure.
import std/[os, osproc, strutils, terminal]

# Resolve the external dependency paths from the nimble package cache so the
# runner works when invoked directly (`nim c -r tests.nim`) as well as via
# `nimble test`.
proc depPath(pkg: string): string =
  let nimbleDir = getEnv("NIMBLE_DIR", getHomeDir() / ".nimble")
  for dir in [nimbleDir / "pkgs2", nimbleDir / "pkgs"]:
    for d in walkDirs(dir / pkg & "-*"):
      return d
  ""

let
  nim = getCurrentCompilerExe()
  gp = depPath("graphemes")
  up = depPath("unicodedb")
  paths = "-p:src" & (if gp.len > 0: " -p:" & gp else: "") &
                        (if up.len > 0: " -p:" & up else: "")

var ok = 0
var failed = 0
for f in walkFiles("tests/*_test.nim"):
  styledEcho(styleDim, "== ", resetStyle, fgCyan, f)
  let (outp, code) = execCmdEx(nim & " c --skipProjCfg --noNimblePath " &
                               paths & " --hints:off --warnings:off -r " & f)
  var sawCheck = false
  for line in outp.splitLines():
    if line.contains("[OK]"): inc ok; sawCheck = true
    elif line.contains("[FAILED]"):
      inc failed; sawCheck = true
      styledEcho(fgRed, "  ", line)
  if code != 0 and not outp.contains("[FAILED]"):
    failed += 1
    styledEcho(fgRed, outp.strip())

styledEcho(styleBright, "\nTOTAL: ", resetStyle,
  (if failed == 0: fgGreen else: fgRed), $ok, " passed, ", $failed, " failed")
if failed > 0: quit(1)
