## Terminal primitives: size fallback, raw input mode, and ANSI screen operations.
import std/[os, strutils, terminal]

when not defined(windows):
  import std/[posix, termios]

type
  RawState* = object
    active: bool
    when not defined(windows):
      saved: Termios

proc enterRawMode*(): RawState =
  ## Enable byte-at-a-time input while preserving the exact prior tty settings.
  when not defined(windows):
    if isatty(stdin):
      let fd = getFileHandle(stdin)
      if tcGetAttr(fd, addr result.saved) == 0:
        var raw = result.saved
        raw.c_iflag = raw.c_iflag and not Cflag(BRKINT or ICRNL or INPCK or ISTRIP or IXON)
        raw.c_oflag = raw.c_oflag and not Cflag(OPOST)
        raw.c_cflag = (raw.c_cflag and not Cflag(CSIZE or PARENB)) or CS8
        raw.c_lflag = raw.c_lflag and not Cflag(ECHO or ICANON or IEXTEN or ISIG)
        raw.c_cc[VMIN] = '\x01'
        raw.c_cc[VTIME] = '\x00'
        if tcSetAttr(fd, TCSAFLUSH, addr raw) == 0:
          result.active = true

proc restoreRawMode*(state: RawState) =
  ## Restore the saved tty state. Safe to call repeatedly.
  when not defined(windows):
    if state.active:
      var saved = state.saved
      discard tcSetAttr(getFileHandle(stdin), TCSAFLUSH, addr saved)

proc inputReady*(input: File; timeoutMs: int): bool =
  ## Wait briefly for bytes on a POSIX descriptor; used to disambiguate bare ESC.
  when defined(windows):
    when not defined(nint):
      isatty(input)
    else:
      true
  else:
    var readSet: TFdSet
    FD_ZERO(readSet)
    let fd = getFileHandle(input)
    FD_SET(fd, readSet)
    var timeout = Timeval(tv_sec: Time(timeoutMs div 1000),
                          tv_usec: Suseconds((timeoutMs mod 1000) * 1000))
    select(fd + 1, addr readSet, nil, nil, addr timeout) > 0

proc getWinSize*(): (int, int) =
  ## Return (rows, columns), using ioctl, then env vars, then fallback.
  var rows = 24
  var cols = 80
  when not defined(windows):
    var winsize: IOctl_WinSize
    if ioctl(getFileHandle(stdout).FileHandle, TIOCGWINSZ, addr winsize) == 0:
      let r = int(winsize.ws_row)
      let c = int(winsize.ws_col)
      if r > 0: rows = r
      if c > 0: cols = c
  try:
    let value = getEnv("LINES")
    if value.len > 0: rows = max(1, parseInt(value))
  except ValueError: discard
  try:
    let value = getEnv("COLUMNS")
    if value.len > 0: cols = max(1, parseInt(value))
  except ValueError: discard
  (rows, cols)

proc clearScreen*() =
  stdout.write("\x1b[H\x1b[2J")
  stdout.flushFile()

proc renderFrame*(frame: string; previous: var string; outFile = stdout) =
  ## Draw changed frames from the home position. Empty frames still clear old output.
  if frame == previous: return
  outFile.write("\x1b[H\x1b[2J")
  outFile.write(frame)
  if frame.len == 0 or frame[^1] != '\n': outFile.write('\n')
  outFile.flushFile()
  previous = frame
