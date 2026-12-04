import std/[unittest, os, strutils]
import ngum/version

suite "version consistency":
  test "VERSION, nimble metadata, and ngumVersion agree":
    let root = currentSourcePath().parentDir().parentDir()
    check readFile(root / "VERSION").strip() == ngumVersion
    var nimbleVersion = ""
    for line in readFile(root / "ngum.nimble").splitLines():
      if line.startsWith("version"):
        nimbleVersion = line.split('"')[1]
        break
    check nimbleVersion == ngumVersion
