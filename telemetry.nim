import std/[tables, times, strutils, os]

type
  StreamerStatus* = object
    login*: string
    displayName*: string
    isLive*: bool
    title*: string
    viewers*: int64
    points*: int64
    watching*: bool
    lastClaimAt*: string

  AccountStatus* = object
    username*: string
    userId*: string
    streamers*: Table[string, StreamerStatus]

  TelemetryState* = ref object
    startTime*: Time
    statuses*: Table[string, AccountStatus]
    logs*: seq[string]

proc newTelemetryState*(): TelemetryState =
  new(result)
  result.startTime = getTime()
  result.statuses = initTable[string, AccountStatus]()
  result.logs = @[]

proc formatUptime*(sec: int64): string =
  let h = sec div 3600
  let m = (sec mod 3600) div 60
  let s = sec mod 60
  result = align($h, 2, '0') & ":" & align($m, 2, '0') & ":" & align($s, 2, '0')

proc getRamMb*(): float =
  result = 7.0
  when defined(posix):
    try:
      if fileExists("/proc/self/statm"):
        let content = readFile("/proc/self/statm").strip()
        let parts = content.splitWhitespace()
        if parts.len >= 2:
          let residentPages = parseBiggestInt(parts[1])
          result = (residentPages.float * 4096.0) / (1024.0 * 1024.0)
    except CatchableError:
      discard

proc addLog*(self: TelemetryState, msg: string) =
  let ts = now().format("HH:mm:ss")
  let formatted = "[" & ts & "] " & msg
  self.logs.add(formatted)
  if self.logs.len > 150:
    self.logs = self.logs[^150..^1]
