import std/unittest
import std/strutils
import ngum/extras

proc plain(s: string): string = ansi.strip(s)

suite "extras helpers":
  test "bordered wraps in a border":
    check plain(bordered("body")).find("body") >= 0
    check plain(bordered("body")).find("╭") >= 0 and plain(bordered("body")).find("╰") >= 0

  test "framed stacks header over body":
    let outF = plain(framed("T", "body"))
    check outF.find("T") >= 0 and outF.find("body") >= 0

  test "progressBar renders filled/empty segments":
    let bar = plain(progressBar(5, 10, 20))
    check ansi.stringWidth(bar) == 20
    check bar.find("█") >= 0 and bar.find("░") >= 0

  test "progressBar clamps out of range":
    check ansi.stringWidth(plain(progressBar(-1, 10, 8))) == 8
    check ansi.stringWidth(plain(progressBar(99, 10, 8))) == 8
    check ansi.stringWidth(plain(progressBar(0, 0, 8))) == 8

  test "badge pads text":
    let outBg = plain(badge("HI", parseColor("red")))
    check outBg.find("HI") >= 0
