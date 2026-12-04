## stdin — read piped input from stdin, mirroring `gum_src/internal/stdin`.
##
## Go's `IsEmpty` uses `os.Stdin.Stat()`: stdin counts as empty when it is not a
## pipe/fifo (e.g. a tty or a regular file with size 0) — i.e. nothing was piped
## in. `Read` reads to EOF, trims surrounding whitespace, and optionally strips
## ANSI escapes and/or returns only the first line.
import std/[posix, strutils]
import ../gloss/ansi

type
  ReadOptions* = object
    ansiStrip*: bool
    singleLine*: bool

proc isEmpty*(input: File = system.stdin): bool =
  ## True when nothing was piped into `input`.
  ##
  ## Mirrors Go: empty when not a fifo/pipe, or when size is 0. A tty therefore
  ## reports empty (gum prompts/read interactively instead of blocking).
  let fd = getFileHandle(input)
  var st: Stat
  if fd < 0 or fstat(fd, st) != 0:
    return true
  S_ISFIFO(st.st_mode) == false and st.st_size == 0

proc readAll*(input: File = system.stdin): string =
  ## Read every byte from `input` until EOF.
  result = newStringOfCap(4096)
  var buf: array[4096, char]
  while true:
    let n = readBuffer(input, addr buf[0], 4096)
    if n <= 0: break
    let prev = result.len
    result.setLen(prev + n)
    copyMem(addr result[prev], addr buf[0], n)

proc read*(opts: ReadOptions = ReadOptions(); input: File = system.stdin): string =
  ## Read stdin like `gum`'s stdin.Read: optionally first line only, then trim
  ## surrounding whitespace and optionally strip ANSI sequences.
  if isEmpty(input):
    raise newException(IOError, "stdin is empty")

  var data = if opts.singleLine: readAll(input).splitLines()[0]
             else: readAll(input)
  data = strutils.strip(data)
  if opts.ansiStrip:
    data = ansi.strip(data)
  data
