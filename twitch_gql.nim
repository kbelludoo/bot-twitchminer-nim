import std/[asyncdispatch, httpclient, json, strutils]

const
  GqlUrl* = "https://gql.twitch.tv/gql"
  ClientId* = "kimne78kx3ncx6brgo4mv6wki5h1ko"
  UserAgent* = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36"

type
  ChannelGqlInfo* = object
    id*: string
    login*: string
    displayName*: string
    isLive*: bool
    title*: string
    viewers*: int64
    points*: int64

proc postGql*(token: string, payload: JsonNode): Future[JsonNode] {.async.} =
  let cleanToken = token.replace("oauth:", "").strip()
  let client = newAsyncHttpClient()
  client.headers = newHttpHeaders({
    "Client-ID": ClientId,
    "Authorization": "OAuth " & cleanToken,
    "Content-Type": "application/json",
    "User-Agent": UserAgent
  })

  try:
    let resp = await client.post(GqlUrl, body = $payload)
    let body = await resp.body
    client.close()

    if not resp.status.startsWith("2"):
      raise newException(IOError, "GQL status " & resp.status & ": " & body)

    result = parseJson(body)
  except Exception as e:
    client.close()
    raise e

proc getCurrentUser*(token: string): Future[(string, string, string)] {.async.} =
  let payload = %*{"query": "query { currentUser { id login displayName } }"}
  let res = await postGql(token, payload)
  if res.hasKey("data") and res["data"].hasKey("currentUser") and res["data"]["currentUser"].kind == JObject:
    let u = res["data"]["currentUser"]
    let id = u{"id"}.getStr()
    let login = u{"login"}.getStr()
    let displayName = u{"displayName"}.getStr()
    return (id, login, displayName)
  raise newException(IOError, "Unauthenticated / invalid token")

proc getChannelInfo*(token: string, streamerLogin: string): Future[ChannelGqlInfo] {.async.} =
  let queryStr = """
  query($login: String!) {
    user(login: $login) {
      id login displayName
      stream { id title viewersCount type }
      channel {
        id
        self { communityPoints { balance } }
      }
    }
  }
  """
  let payload = %*{
    "query": queryStr,
    "variables": %*{"login": streamerLogin.toLowerAscii()}
  }

  let res = await postGql(token, payload)
  if res.hasKey("data") and res["data"].hasKey("user") and res["data"]["user"].kind == JObject:
    let u = res["data"]["user"]
    var info: ChannelGqlInfo
    info.id = u{"id"}.getStr()
    info.login = u{"login"}.getStr(streamerLogin)
    info.displayName = u{"displayName"}.getStr(streamerLogin)
    info.isLive = false
    info.title = ""
    info.viewers = 0
    info.points = 0

    if u.hasKey("stream") and u["stream"].kind == JObject:
      let st = u["stream"]
      let stType = st{"type"}.getStr()
      info.isLive = (stType == "live")
      info.title = st{"title"}.getStr()
      info.viewers = st{"viewersCount"}.getBiggestInt(0)

    if u.hasKey("channel") and u["channel"].kind == JObject:
      let ch = u["channel"]
      if ch.hasKey("self") and ch["self"].kind == JObject:
        let selfNode = ch["self"]
        if selfNode.hasKey("communityPoints") and selfNode["communityPoints"].kind == JObject:
          info.points = selfNode["communityPoints"]{"balance"}.getBiggestInt(0)

    return info

  raise newException(IOError, "Channel '" & streamerLogin & "' not found")
