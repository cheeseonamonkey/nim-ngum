## exit — gum-compatible exit-code mapping.
##
## Mirrors `gum_src/internal/exit/exit.go` + the dispatch in `gum_src/main.go`:
##   ExitError(n)  -> n      (like Go `exit.ErrExit(n)`, unwrapped via errors.As)
##   Interrupt     -> 130    (StatusAborted; tea.ErrInterrupted)
##   Timeout/killed-> 124    (StatusTimeout; tea.ErrProgramKilled)
##   anything else -> 1
##
## The mapper is pure: it never calls quit() so tests and library users stay
## alive. The binary dispatcher should call `exitCode(err)` and then
## `applyExit(code)` exactly once, at top level (like main.go).
const
  statusTimeout* = 124  ## Exit code for timed-out / killed programs (Go StatusTimeout).
  statusAborted* = 130  ## Exit code for Ctrl-C interrupted programs (Go StatusAborted).

type
  ExitError* = object of CatchableError
    ## Custom exit error carrying an explicit status (Go `exit.ErrExit int`).
    code*: int

  InterruptError* = object of CatchableError
    ## Raised when the user hits Ctrl-C (maps to 130; tea.ErrInterrupted).

  TimeoutError* = object of CatchableError
    ## Raised when a timeout kills the program (maps to 124; tea.ErrProgramKilled).

proc exitError*(code: int; msg = "exit " & $code): ref ExitError =
  ## Sugar: build an ExitError like Go's `exit.ErrExit(n)`.
  new(result)
  result.code = code
  result.msg = msg

proc interruptError*(msg = "interrupted"): ref InterruptError =
  new(result)
  result.msg = msg

proc timeoutError*(msg = "timed out"): ref TimeoutError =
  new(result)
  result.msg = msg

proc `$`*(e: ExitError): string = "exit " & $e.code

proc exitCode*(err: ref Exception): int =
  ## Pure mapping from a raised exception to the process exit code.
  ## Matches main.go's errors.As/errors.Is chain exactly; Go does not clamp
  ## n, so neither do we (out-of-range codes pass through to quit()).
  if err of InterruptError: return statusAborted
  if err of ExitError: return (ref ExitError)(err).code
  if err of TimeoutError: return statusTimeout
  1

proc exitCode*(err: Exception): int =
  ## Value-version overload of `exitCode`.
  if err of InterruptError: return statusAborted
  if err of ExitError: return ExitError(err).code
  if err of TimeoutError: return statusTimeout
  1

proc applyExit*(code: int) {.noreturn.} =
  ## Terminal side effect: quit the process with `code`.
  ## Intentionally NOT covered by unittest (it would kill the suite);
  ## only the binary dispatcher calls this.
  system.quit(code)
