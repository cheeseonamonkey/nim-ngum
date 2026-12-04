import std/unittest
import ngum/widget
import tea/runtime
import gloss/ttyout

suite "widget scaffolding":
  test "render dispatches and applies the ctx profile":
    let w = widget[string](
      proc(state: string; ctx: RenderCtx): string =
        "\x1b[38;2;255;0;0m" & state & "\x1b[0m",
      proc(state: var string; msg: Msg): Cmd = noCmd())
    check w.render("x", RenderCtx(profile: cpNone)) == "x"
    check w.render("x", RenderCtx(profile: cpAnsi16)) == "\x1b[31mx\x1b[0m"
    check w.render("x", RenderCtx(profile: cpTrueColor)) ==
      "\x1b[38;2;255;0;0mx\x1b[0m"

  test "handle mutates state through the handler":
    var state = 0
    let w = widget[int](
      proc(state: int; ctx: RenderCtx): string = $state,
      proc(state: var int; msg: Msg): Cmd =
        inc state
        noCmd())
    check w.render(state, RenderCtx(profile: cpNone)) == "0"
    discard w.handle(state, Msg(kind: mQuit))
    check state == 1
