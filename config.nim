import std/[json, os]

const DefaultConfigExample* = staticRead("config.example.json")

type
  AccountConfig* = object
    username*: string
    authToken*: string
    streamers*: seq[string]
    maxConcurrent*: int

  SettingsConfig* = object
    checkIntervalSeconds*: int
    autoClaimBonus*: bool
    autoJoinRaid*: bool
    followRaids*: bool
    webDashboardPort*: int

  Config* = object
    accounts*: seq[AccountConfig]
    settings*: SettingsConfig

proc defaultSettings*(): SettingsConfig =
  result = SettingsConfig(
    checkIntervalSeconds: 60,
    autoClaimBonus: true,
    autoJoinRaid: true,
    followRaids: true,
    webDashboardPort: 3010
  )

proc parseConfig*(content: string): Config =
  let root = parseJson(content)
  result.settings = defaultSettings()

  if root.hasKey("settings"):
    let s = root["settings"]
    result.settings.checkIntervalSeconds = s{"checkIntervalSeconds"}.getInt(60)
    result.settings.autoClaimBonus = s{"autoClaimBonus"}.getBool(true)
    result.settings.autoJoinRaid = s{"autoJoinRaid"}.getBool(true)
    result.settings.followRaids = s{"followRaids"}.getBool(true)
    result.settings.webDashboardPort = s{"webDashboardPort"}.getInt(3010)

  result.accounts = @[]
  if root.hasKey("accounts"):
    for a in root["accounts"]:
      var acc: AccountConfig
      acc.username = a{"username"}.getStr()
      acc.authToken = a{"authToken"}.getStr()
      acc.maxConcurrent = a{"maxConcurrent"}.getInt(2)
      acc.streamers = @[]
      if a.hasKey("streamers"):
        for sm in a["streamers"]:
          acc.streamers.add(sm.getStr())
      result.accounts.add(acc)
