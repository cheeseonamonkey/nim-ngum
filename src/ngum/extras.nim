## ngum/extras — one-import facade for building custom TUIs on ngum.
##
## Re-exports everything a library consumer needs to compose new widgets,
## menus, and commands without reaching into internal module paths:
##
##   import ngum/extras
##
##   type MyState = object
##     count: int
##     menu: MenuState
##
##   let w = widget[MyState](
##     proc(s: MyState; ctx: RenderCtx): string =
##       bordered(menuRender(s.menu)),
##     proc(s: var MyState; msg: Msg): Cmd = menuUpdate(s.menu, msg))
##   let final = run(w, MyState())
##
## Everything here is re-exported from `import ngum` too; import `ngum/extras`
## when you want the surface without the CLI-only modules.
import std/[strutils]
import ../gloss/[style, color, border, layout, ansi, width, ttyout]
import ../tea/[runtime, key, term, mouse, timer]
import ../ngum/[widget, menu, components]

export style, color, border, layout, ansi, width, ttyout
export runtime, key, term, mouse, timer
export widget, menu, components

# --- convenience composition helpers -------------------------------------------

proc bordered*(body: string; accent = parseColor("purple")): string =
  ## Wrap a rendered block in a rounded border tinted with `accent`.
  ## The standard container for custom widget output.
  newStyle().border(roundedBorder())
    .borderForeground(accent)
    .padding(0, 1)
    .render(body)

proc framed*(header: string; body: string; accent = parseColor("purple")): string =
  ## Header line (accent, bold) over a bordered body — the common chrome
  ## for interactive screens.
  joinVertical(posLeft,
    newStyle().foreground(accent).bold().render(header),
    bordered(body, accent))

proc progressBar*(value, total: int; width = 20;
                  accent = parseColor("purple")): string =
  ## Minimal `[####----]` progress bar using the accent color.
  let filled = if total <= 0: 0 else: min(width, max(0, value * width div total))
  newStyle().foreground(accent).render("█".repeat(filled)) &
    newStyle().faint().render("░".repeat(width - filled))

proc badge*(text: string; bg, fg = parseColor("white")): string =
  ## Inline pill label: colored background with padded text.
  newStyle().background(bg).foreground(fg).bold()
    .padding(0, 1).render(text)
