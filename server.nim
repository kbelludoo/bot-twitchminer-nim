import std/[asyncdispatch, asynchttpserver, json, strutils, tables, times]
import telemetry

const DashboardHtml = staticRead("dashboard.html")

type
  WebServer* = ref object
    port*: int
    state*: TelemetryState
    server*: AsyncHttpServer

proc newWebServer*(port: int, state: TelemetryState): WebServer =
  new(result)
  result.port = port
  result.state = state
  result.server = newAsyncHttpServer()

proc handleRequest(self: WebServer, req: Request) {.async, gcsafe.} =
  var headers = newHttpHeaders({
    "Access-Control-Allow-Origin": "*",
    "Access-Control-Allow-Methods": "GET, OPTIONS",
    "Access-Control-Allow-Headers": "Content-Type"
  })

  if req.reqMethod == HttpOptions:
    await req.respond(Http200, "{}", headers)
    return

  let path = req.url.path

  if req.reqMethod == HttpGet and path == "/api/status":
    headers["Content-Type"] = "application/json"
    let uptimeSec = (getTime() - self.state.startTime).inSeconds
    let uptimeStr = formatUptime(uptimeSec)
    let ram = getRamMb()

    var statusesNode = newJObject()
    for uname, acc in self.state.statuses.pairs():
      var streamersNode = newJObject()
      for sm, st in acc.streamers.pairs():
        streamersNode[sm] = %*{
          "displayName": st.displayName,
          "isLive": st.isLive,
          "lastClaimAt": st.lastClaimAt,
          "login": st.login,
          "points": st.points,
          "title": st.title,
          "viewers": st.viewers,
          "watching": st.watching
        }
      statusesNode[uname] = %*{
        "username": acc.username,
        "userId": acc.userId,
        "streamers": streamersNode
      }

    var logsArr = newJArray()
    for l in self.state.logs:
      logsArr.add(newJString(l))

    let respNode = %*{
      "uptime": uptimeStr,
      "ram_mb": ram,
      "statuses": statusesNode,
      "logs": logsArr
    }
    await req.respond(Http200, $respNode, headers)
    return

  if req.reqMethod == HttpGet and path == "/metrics":
    headers["Content-Type"] = "text/plain; version=0.0.4"
    var outText = ""
    outText.add("# HELP twitch_miner_watching Channels currently being watched\n")
    outText.add("# TYPE twitch_miner_watching gauge\n")
    for uname, acc in self.state.statuses.pairs():
      for sm, st in acc.streamers.pairs():
        let w = if st.watching: 1 else: 0
        outText.add("twitch_miner_watching{account=\"" & uname & "\",channel=\"" & sm & "\"} " & $w & "\n")
        outText.add("twitch_miner_points{account=\"" & uname & "\",channel=\"" & sm & "\"} " & $st.points & "\n")
    await req.respond(Http200, outText, headers)
    return

  if req.reqMethod == HttpGet and (path == "/" or path == "/index.html"):
    headers["Content-Type"] = "text/html; charset=utf-8"
    await req.respond(Http200, DashboardHtml, headers)
    return

  await req.respond(Http404, "Not Found", headers)

proc start*(self: WebServer) {.async.} =
  echo "[Web Server] Dashboard Twitch Miner Nim online em http://0.0.0.0:", self.port
  let server = self.server
  let sSelf = self
  await server.serve(Port(self.port), proc(req: Request): Future[void] {.gcsafe.} =
    sSelf.handleRequest(req)
  )
