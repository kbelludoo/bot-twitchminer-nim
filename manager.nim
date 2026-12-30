import std/[asyncdispatch, tables, strutils, times]
import config, telemetry, twitch_gql
import mini_ia

proc cicloChecagemFuncionou*(checagensOk, errosGql: int): bool =
  ## Sinal real do loop: ciclo de checagem GQL com mais respostas ok
  ## do que erros = bom; empate ou maioria de erro = ruim. Ciclo sem
  ## nenhuma checagem nao tem sinal e nao registra.
  checagensOk > 0 and checagensOk > errosGql

proc medidasChecagem*(errosGql, latenciaGqlMs, canaisAoVivo,
                      checagensOk: float): MedidasTwitchMiner =
  MedidasTwitchMiner(errosGql: errosGql, latenciaGqlMs: latenciaGqlMs,
                     canaisAoVivo: canaisAoVivo, checagensOk: checagensOk)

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

  # Mini IA persistente do loop (molde do bot-template): medidas reais
  # antes do intervalo, registrarResultado com o mesmo vetor quando o
  # ciclo seguinte de checagens GQL mostra se o intervalo funcionou.
  var ia = novaMiniIaTwitchMiner()
  var errosRecentes = 0.0
  var okRecentes = 0.0
  var ultimaLatenciaMs = 0.0
  var pendente = false
  var medidasPendentes = MedidasTwitchMiner()

  while true:
    var cicloOk = 0
    var cicloErros = 0
    var cicloLatenciaTotalMs = 0.0
    for acc in cfg.accounts:
      let uname = acc.username
      let token = acc.authToken
      if token.len == 0 or not state.statuses.hasKey(uname): continue

      var watchingCount = 0
      for s in state.statuses[uname].streamers.values():
        if s.watching: watchingCount += 1

      for sm in acc.streamers:
        let t0 = epochTime()
        try:
          let info = await getChannelInfo(token, sm)
          cicloOk.inc()
          cicloLatenciaTotalMs += (epochTime() - t0) * 1000.0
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
          cicloErros.inc()
          cicloLatenciaTotalMs += (epochTime() - t0) * 1000.0

    # Resultado real do ciclo que rodou apos o intervalo anterior.
    if pendente and cicloOk + cicloErros > 0:
      ia.registrarResultado(medidasPendentes,
                            cicloChecagemFuncionou(cicloOk, cicloErros))
      pendente = false
    errosRecentes = errosRecentes * 0.8 + cicloErros.float
    okRecentes = okRecentes * 0.8 + cicloOk.float
    if cicloOk + cicloErros > 0:
      ultimaLatenciaMs = cicloLatenciaTotalMs / (cicloOk + cicloErros).float
    var canaisAoVivo = 0
    for accStatus in state.statuses.values():
      for s in accStatus.streamers.values():
        if s.isLive: canaisAoVivo.inc()
    let m = medidasChecagem(errosRecentes, ultimaLatenciaMs,
                            canaisAoVivo.float, okRecentes)
    # Mini IA ajusta a checagem a partir do configurado (sem dados: base).
    let baseInterval = if cfg.settings.checkIntervalSeconds > 0: cfg.settings.checkIntervalSeconds else: 60
    let interval = ia.intervaloChecagemCanaisSeg(m, base = baseInterval)
    medidasPendentes = m
    pendente = cicloOk + cicloErros > 0
    await sleepAsync(interval * 1000)
