import std/[asyncdispatch, os, strutils, tables, times]
import config, telemetry, manager, server

proc tickerLoop(state: TelemetryState) {.async.} =
  while true:
    await sleepAsync(5000)
    let uptimeSec = (getTime() - state.startTime).inSeconds
    let uptimeStr = formatUptime(uptimeSec)

    var watchingList: seq[string] = @[]
    var totalPts: int64 = 0

    for _, acc in state.statuses.pairs():
      for sm, st in acc.streamers.pairs():
        totalPts += st.points
        if st.watching:
          watchingList.add("\"" & sm & " (" & $st.points & " pts)\"")

    let watchingStr = if watchingList.len > 0: "[" & watchingList.join(", ") & "]" else: "[\"Nenhum canal ao vivo\"]"
    echo "[Ticker] Uptime: ", uptimeStr, " | Canais: ", watchingList.len, " | Total Pontos: ", totalPts, " | Assistindo: ", watchingStr

proc main() {.async.} =
  echo "================================================================================"
  echo "      ⚡ TWITCH MINER NATIVE NIM BOT (ARC/ORC ZERO-GC & ALTA PERFORMANCE) ⚡"
  echo "================================================================================"

  let configPath = "config.json"
  var content = ""
  if fileExists(configPath):
    content = readFile(configPath)
  else:
    echo "⚠️ Arquivo config.json não encontrado. Criando template padrão..."
    writeFile(configPath, DefaultConfigExample)
    content = DefaultConfigExample

  let cfg = parseConfig(content)
  let state = newTelemetryState()

  # Iniciar Manager de Streams
  asyncCheck startManager(cfg, state)

  # Iniciar Web Dashboard
  let port = if cfg.settings.webDashboardPort > 0: cfg.settings.webDashboardPort else: 3010
  let webServer = newWebServer(port, state)
  asyncCheck webServer.start()

  # Iniciar Console Ticker
  asyncCheck tickerLoop(state)

  echo "Bot operacional na porta ", port, ". Pressione Ctrl+C para encerrar."
  runForever()

waitFor main()
