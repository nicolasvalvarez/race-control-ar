-- Race Control Argentina (@race_control_ar) - v0.1.0
-- Lector de Perfil Externo (league_profile.ini -> fallback league_profile.example.ini)

local function trim(s)
  if not s then return "" end
  return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function splitList(str, sep)
  local out = {}
  if not str or str == "" then return out end
  local pattern = "([^" .. sep .. "]+)"
  for part in string.gmatch(str, pattern) do
    local t = trim(part)
    if t ~= "" then table.insert(out, t) end
  end
  return out
end

local function parseIniFile(path)
  local sections = {}
  local file = io.open(path, "r")
  if not file then return nil end
  local currentSection = nil
  for line in file:lines() do
    local clean = trim(line)
    if clean ~= "" and not clean:match("^[;#]") then
      local sec = clean:match("^%[([^%]]+)%]$")
      if sec then
        currentSection = trim(sec)
        sections[currentSection] = sections[currentSection] or {}
      elseif currentSection then
        local k, v = clean:match("^([^=]+)=(.*)$")
        if k then
          sections[currentSection][trim(k)] = trim(v)
        end
      end
    end
  end
  file:close()
  return sections
end

local function parseRGB(str, defR, defG, defB)
  local parts = splitList(str, ",")
  if #parts >= 3 then
    local r = tonumber(parts[1])
    local g = tonumber(parts[2])
    local b = tonumber(parts[3])
    if r and g and b then
      return rgbm(r / 255, g / 255, b / 255, 1.0)
    end
  end
  return rgbm(defR / 255, defG / 255, defB / 255, 1.0)
end

-- Cargar league_profile.ini (privado) o fallback a league_profile.example.ini (público)
local baseDir = __dirname or "."
local raw = {}
local okRead, errRead = pcall(function()
  raw = parseIniFile(baseDir .. "/league_profile.ini")
     or parseIniFile(baseDir .. "/league_profile.example.ini")
     or {}
end)
if not okRead and ac and ac.warn then
  ac.warn("[RCA_Profile] Error leyendo archivo de perfil: " .. tostring(errRead))
end

local function getVal(sec, key, fallback)
  if raw[sec] and raw[sec][key] ~= nil and raw[sec][key] ~= "" then
    return raw[sec][key]
  end
  return fallback
end

local function getNum(sec, key, fallback)
  local v = tonumber(getVal(sec, key, nil))
  return v or fallback
end

local function getBool(sec, key, fallback)
  local v = getVal(sec, key, nil)
  if v == nil then return fallback end
  local lv = string.lower(tostring(v))
  if lv == "true" or lv == "1" or lv == "yes" then return true end
  if lv == "false" or lv == "0" or lv == "no" then return false end
  return fallback
end

local vehicleIds = splitList(getVal("SAFETY_CAR", "VEHICLE_IDS", "safety_car, safety, pace"), ",")
local vehicleIdsLower = {}
for _, v in ipairs(vehicleIds) do
  table.insert(vehicleIdsLower, string.lower(v))
end

local speedPresetsRaw = splitList(getVal("NEUTRALIZATION", "SPEED_PRESETS", "60, 80, 100"), ",")
local speedPresets = {}
for _, s in ipairs(speedPresetsRaw) do
  local n = tonumber(s)
  if n and n >= 30 and n <= 200 then table.insert(speedPresets, math.floor(n)) end
end
if #speedPresets == 0 then speedPresets = { 60, 80, 100 } end

local penaltiesCatalog = splitList(
  getVal("PENALTIES", "CATALOG",
    "DRIVE THROUGH;STOP & GO 10s;+5 SEGUNDOS;+10 SEGUNDOS;+30 SEGUNDOS;DESCALIFICACION (DQ);ADVERTENCIA"),
  ";")

local quickTexts = splitList(
  getVal("PENALTIES", "QUICK_TEXTS",
    "RESPETAR LIMITES DE PISTA;CEDER POSICION INMEDIATAMENTE;INCIDENTE BAJO INVESTIGACION"),
  ";")

local stewardSteamIds = {}
for _, sid in ipairs(splitList(getVal("STEWARDS", "STEAM_IDS", ""), ",")) do
  stewardSteamIds[sid] = true
end

local stewardNames = {}
for _, name in ipairs(splitList(getVal("STEWARDS", "STEWARD_NAMES", ""), ",")) do
  stewardNames[string.lower(name)] = true
end

local redMin = getNum("START_LIGHTS", "RED_MIN", 2.0)
local redMax = getNum("START_LIGHTS", "RED_MAX", 4.5)
if redMax < redMin then redMax = redMin + 1.0 end

local graceSeconds = math.max(0.0, getNum("NEUTRALIZATION", "GRACE_SECONDS", 5.0))
local speedTolerance = math.max(0.0, getNum("NEUTRALIZATION", "SPEED_TOLERANCE", 2.0))
local overspeedDuration = math.max(0.2, getNum("NEUTRALIZATION", "OVERSPEED_DURATION", 1.5))
local overspeedCooldown = math.max(2.0, getNum("NEUTRALIZATION", "OVERSPEED_COOLDOWN", 10.0))
local endingMin = math.max(2.0, getNum("NEUTRALIZATION", "ENDING_COUNTDOWN_MIN", 5.0))
local endingMax = getNum("NEUTRALIZATION", "ENDING_COUNTDOWN_MAX", 10.0)
if endingMax < endingMin then endingMax = endingMin end

local leagueName = getVal("BRANDING", "LEAGUE_NAME", "Race Control Argentina")

local profile = {
  version = "0.1.2",
  leagueName = leagueName,
  leagueNameUpper = string.upper(leagueName),
  shortTag = getVal("BRANDING", "SHORT_TAG", "RCA"),
  -- Celeste Argentino (#74ACDF) y Sol de Mayo (#F6B40E) por defecto
  accentColor = parseRGB(getVal("BRANDING", "ACCENT_COLOR", "116, 172, 223"), 116, 172, 223),
  secondaryColor = parseRGB(getVal("BRANDING", "SECONDARY_COLOR", "246, 180, 14"), 246, 180, 14),

  safetyCarIds = vehicleIdsLower,

  startLights = {
    offDuration = getNum("START_LIGHTS", "OFF_DURATION", 3.0),
    redMin = redMin,
    redMax = redMax,
    greenDuration = getNum("START_LIGHTS", "GREEN_DURATION", 5.0),
  },

  neutralization = {
    defaultVscLimit = math.floor(getNum("NEUTRALIZATION", "DEFAULT_VSC_LIMIT", 80)),
    defaultFcyLimit = math.floor(getNum("NEUTRALIZATION", "DEFAULT_FCY_LIMIT", 80)),
    speedPresets = speedPresets,
    graceSeconds = graceSeconds,
    speedTolerance = speedTolerance,
    overspeedDuration = overspeedDuration,
    overspeedCooldown = overspeedCooldown,
    endingCountdownMin = endingMin,
    endingCountdownMax = endingMax,
  },

  penaltiesCatalog = penaltiesCatalog,
  quickTexts = quickTexts,
  penalties = {
    allowServeUnderNeutralization = getBool("PENALTIES", "ALLOW_SERVE_UNDER_NEUTRALIZATION", false),
    maxLapsToServe = math.max(1, math.floor(getNum("PENALTIES", "MAX_LAPS_TO_SERVE", 3))),
    autoExportOnReset = getBool("PENALTIES", "AUTO_EXPORT_ON_RESET", true),
  },
  stewardSteamIds = stewardSteamIds,
  stewardNames = stewardNames,
  passSalt = getVal("STEWARDS", "PASS_SALT", "RCA#2026!"),
  adminPassHash = string.lower(getVal("STEWARDS", "ADMIN_PASS_HASH", "")),

  security = {
    requireVerifiedSender = getBool("SECURITY", "REQUIRE_VERIFIED_SENDER", true),
    allowChatFallback     = getBool("SECURITY", "ALLOW_CHAT_FALLBACK", false),
  },
}

return profile
