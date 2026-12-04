## ngum/widget — framework-neutral widget scaffolding.
##
## A `Widget[S]` pairs a pure `render` with a message `handle` closure over
## application state `S`. Nothing in this module owns the terminal, installs
## raw mode, or starts a loop: use the bundled runtime or drive `render` and
## `handle` from another event loop or directly from a test.
##
## `RenderCtx` carries the capability and geometry a renderer needs, so
## widgets never read process globals such as `gProfile`/`gWidthOverride`.
import ../gloss/ttyout
import ../tea/runtime
import ../tea/term

type
  RenderCtx* = object
    profile*: ColorProfile
    width*, height*: int

  Widget*[S] = object
    renderFn*: proc(state: S; ctx: RenderCtx): string {.closure.}
    handleFn*: proc(state: var S; msg: Msg): Cmd {.closure.}

proc renderCtx*(profile: ColorProfile = detectProfile()): RenderCtx =
  ## Snapshot the current terminal geometry for a render pass.
  let (rows, cols) = getWinSize()
  RenderCtx(profile: profile, width: cols, height: rows)

proc widget*[S](renderFn: proc(state: S; ctx: RenderCtx): string {.closure.};
                handleFn: proc(state: var S; msg: Msg): Cmd {.closure.}): Widget[S] =
  ## Build a widget from its render/handle pair. Handlers may capture state;
  ## `render` must be side-effect free and `handle` may mutate `state`.
  Widget[S](renderFn: renderFn, handleFn: handleFn)

proc render*[S](w: Widget[S]; state: S; ctx: RenderCtx): string =
  ## Render `state` and downgrade to `ctx.profile` (never reads `gProfile`).
  downgradeSgr(w.renderFn(state, ctx), ctx.profile)

proc handle*[S](w: Widget[S]; state: var S; msg: Msg): Cmd =
  ## Feed one message to the widget's handler.
  w.handleFn(state, msg)

proc run*[S](w: Widget[S]; initial: S; opts = ProgramOpts(rawMode: true)): S =
  ## Drive the widget with the bundled tea runtime (raw mode, stdin, redraw).
  ## Embedders that already own the terminal should call `render`/`handle`
  ## from their own loop instead.
  runtime.run(
    proc(): S = initial,
    proc(state: var S; msg: Msg): Cmd = w.handle(state, msg),
    proc(state: S): string = w.render(state, renderCtx(gProfile)),
    opts)
