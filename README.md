# ngum

Gum-inspired shell commands and reusable terminal primitives for Nim.
One package provides both the **`ngum` executable** and **`import ngum`**.
This is an independent project, not an official Charm port or a complete
replacement for every gum command/flag.

## Install from source

Requires Nim 2.0+ and Nimble.

```sh
nimble install -y
ngum --help
```

Nimble installs the executable into its `bin` directory (normally
`~/.nimble/bin`). Add that directory to `PATH` if needed.
`nimble install -d` installs dependencies only; it does not install the CLI.
The package has not yet been registered in the Nimble package index.

## Shell usage

```sh
ngum style --foreground cyan --bold 'Hello'
ngum choose Apple Banana Cherry
printf 'Apple\nBanana\nCherry\n' | ngum filter
name=$(ngum input)
ngum confirm 'Continue?' && echo 'Confirmed'
ngum spin -- sh -c 'sleep 1'
```

Prompts are keyboard-driven: arrow keys move, Enter accepts, Escape cancels.
Interactive UI goes to **stderr**, selected values to **stdout**, so results
can be captured in shell scripts. Use `<command> --help` for supported options.
The initial CLI supports choose, filter, input, write, confirm, style, join,
format, log, and spin. `spin` currently runs a child with a status message,
not an animated spinner. More gum commands remain to be implemented.

## Library usage

```nim
import ngum

# Styling
let styled = newStyle().foreground(parseColor("cyan")).padding(1, 2)
echo styled.render("Hello")

# Compile-time checked colors
const accent = rgb(80, 180, 240)
echo newStyle().foreground(accent).render("Hello")

# Key decoding
echo decode("\x1b[A").string  # up

# ANSI operations
echo strip("\x1b[32mHello\x1b[0m")

# Terminal size
let (rows, cols) = getWinSize()

# Spinner/progress helpers (gloss/app)
let spinner = spinner()
echo spinner.next()  # e.g., ⠋
echo spinner.next()  # e.g., ⠙

# Log helpers
logInfo("Processing...")
logSuccess("Done!")
```

The library provides ANSI-aware styling and slicing, Unicode grapheme width,
layout, terminal control, keyboard decoding, and an event loop. CLI commands
reuse these primitives. Importing the library never starts the CLI.

### Embedding

`ngum` is designed as a dependency-friendly library. Import only the modules
you need:

```nim
import gloss/style
import gloss/color
import gloss/ansi

let s = newStyle().bold()
```

The CLI entry point is only active when the main module is executed
(`when isMainModule`).

## Development

```sh
nimble test        # all test suites; nonzero on failures or compiler errors
nimble build       # build ./ngum
nimble dist        # release build of ./ngum; no dist directory or tarball
nimble check       # package metadata validation
```

CI builds and tests the package on pushes and pull requests. Tags trigger a
GitHub release build; registering a package in Nimble's index is a separate
step from creating a GitHub release.

## License

MIT+
