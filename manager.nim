import std/[asyncdispatch, tables, strutils]
import config, telemetry, twitch_gql
import mini_ia

proc startManager*(cfg: Config, state: TelemetryState) {.async.} =
  state.addLog("Iniciando Twitch Miner Nim para " & $cfg.accounts.len & " conta(s)...")

  for acc in cfg.accounts:
    let uname = acc.username
    let token = acc.authToken
    if token.len == 0: continue

    var userId = ""
    try:
      let (uid, login, dname) = await getCurrentUser(token)
      userId = uid
      state.addLog("[" & uname & "] ✅ Autenticado com sucesso na Twitch! (ID: " & uid & ", Login: " & login & ")")
      echo "[", uname, "] ✅ Autenticado com sucesso na Twitch! (ID: ", uid, ", Login: ", login, ")"
    except Exception as e:
      state.addLog("[" & uname & "] ⚠️ Falha na autenticação inicial: " & e.msg)
      echo "[", uname, "] ⚠️ Falha na autenticação inicial: ", e.msg

    var accStatus: AccountStatus
    accStatus.username = uname
    accStatus.userId = userId
    accStatus.streamers = initTable[string, StreamerStatus]()

    for sm in acc.streamers:
      accStatus.streamers[sm] = StreamerStatus(
        login: sm,
        displayName: sm,
        isLive: false,
        title: "",
        viewers: 0,
        points: 0,
        watching: false,
        lastClaimAt: ""
      )
    state.statuses[uname] = accStatus

  while true:
    for acc in cfg.accounts:
      let uname = acc.username
      let token = acc.authToken
      if token.len == 0 or not state.statuses.hasKey(uname): continue

      var watchingCount = 0
      for s in state.statuses[uname].streamers.values():
        if s.watching: watchingCount += 1

      for sm in acc.streamers:
        try:
          let info = await getChannelInfo(token, sm)
          if state.statuses[uname].streamers.hasKey(sm):
            var st = state.statuses[uname].streamers[sm]
            st.displayName = info.displayName
            st.isLive = info.isLive
            st.title = info.title
            st.viewers = info.viewers
            st.points = info.points

            if info.isLive and not st.watching:
              if watchingCount < acc.maxConcurrent:
                st.watching = true
                watchingCount += 1
                state.addLog("[" & uname & "] ⭐ Assistindo live de '" & info.displayName & "'! Pontos: " & $info.points)
                echo "[", uname, "] ⭐ Assistindo live de '", info.displayName, "'! Pontos: ", info.points
            elif not info.isLive and st.watching:
              st.watching = false
              if watchingCount > 0: watchingCount -= 1
              state.addLog("[" & uname & "] 📴 Live de '" & info.displayName & "' finalizou; slot liberado.")
              echo "[", uname, "] 📴 Live de '", info.displayName, "' finalizou; slot liberado."

            state.statuses[uname].streamers[sm] = st
        except Exception:
          discard

    # Mini IA deste programa ajusta a checagem a partir do configurado.
    let baseInterval = if cfg.settings.checkIntervalSeconds > 0: cfg.settings.checkIntervalSeconds else: 60
    let interval = novaMiniIaTwitchMiner().intervaloChecagemCanaisSeg(MedidasTwitchMiner(), base = baseInterval)
    await sleepAsync(interval * 1000)
