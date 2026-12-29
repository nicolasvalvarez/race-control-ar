-- Race Control Argentina (@race_control_ar) - Suite de Tests Unitarios (LuaJIT)
-- Ejecutar desde la raíz del repo: luajit tests/run_tests.lua

package.path = "src/race_control_ar/?.lua;src/race_control_ar/?/init.lua;" .. package.path
__dirname = "src/race_control_ar"

-- ── MOCK MINIMALISTA DE CSP (ac / ui / rgbm / vec2) ──────────────────
function rgbm(r, g, b, m) return { r = r or 0, g = g or 0, b = b or 0, mult = m or 1 } end
function vec2(x, y) return { x = x or 0, y = y or 0 } end

local mockOnline = false
local mockIsAdmin = false
local mockChatCallbacks = {}
local mockOnlineHandlers = {}
local mockTrackId = "monza"
local mockPlayedAudio = {}

ac = {
  storage = function(tbl)
    local copy = {}
    for k, v in pairs(tbl or {}) do copy[k] = v end
    return copy
  end,
  getSim = function()
    return { isOnlineRace = mockOnline, isAdmin = mockIsAdmin, windowWidth = 1920, windowHeight = 1080, carsCount = 2 }
  end,
  isAdmin = function() return mockIsAdmin end,
  getUserSteamID = function() return "76561198000000001" end,
  getDriverSteamID = function(i) return i == 0 and "76561198000000001" or "76561198000000099" end,
  getDriverName = function(i) return i == 0 and "PilotoLocal" or "Piloto2" end,
  getCarID = function() return "safety_car" end,
  getCarName = function() return "Safety Car" end,
  getCarSkinID = function() return "default" end,
  getCar = function(i) return { index = i or 0, isAdmin = false, isConnected = true, speedKmh = 75, splinePosition = 0.25 } end,
  getTrackID = function() return mockTrackId end,
  getFolder = function() return "." end,
  FolderID = { ACApps = 1 },
  SharedNamespace = { ServerScript = 1 },
  StructItem = {
    key = function(k) return k end,
    byte = function() return 0 end,
    uint32 = function() return 0 end,
    string = function() return "" end,
  },
  OnlineEvent = function(schema, cb, ns)
    local key = schema and schema[1] or "unknown"
    mockOnlineHandlers[key] = cb
    return function() end
  end,
  onChatMessage = function(cb) table.insert(mockChatCallbacks, cb) end,
  sendChatMessage = function() end,
  log = function() end,
  warn = function() end,
  error = function() end,
  debug = function() end,
  AudioEvent = {
    fromFile = function(opts)
      local fname = opts and opts.filename or ""
      local ev = {
        filename = fname,
        volume = 1.0,
        isValid = function() return true end,
        start = function(self)
          table.insert(mockPlayedAudio, { filename = self.filename, volume = self.volume })
        end,
        stop = function() end,
      }
      return ev
    end,
  },
}

ui = {
  DWriteFont = function(name) return name end,
}

-- ── RUNNER ───────────────────────────────────────────────────────────
local passed, failed = 0, 0
local function test(name, fn)
  local ok, err = pcall(fn)
  if ok then
    passed = passed + 1
    print("[PASS] " .. name)
  else
    failed = failed + 1
    print("[FAIL] " .. name .. " -> " .. tostring(err))
  end
end

-- 1. Tests de core/anim.lua
local anim = require('core.anim')
test("anim.clamp clamps bounds", function()
  assert(anim.clamp(-5, 0, 10) == 0)
  assert(anim.clamp(15, 0, 10) == 10)
  assert(anim.clamp(5, 0, 10) == 5)
end)
test("anim.easeOutCubic & easeInCubic endpoints", function()
  assert(anim.easeOutCubic(0) == 0 and anim.easeOutCubic(1) == 1)
  assert(anim.easeInCubic(0) == 0 and anim.easeInCubic(1) == 1)
end)
test("anim.damp moves smoothly toward target", function()
  local v = anim.damp(0, 100, 10, 0.016)
  assert(v > 0 and v < 100)
end)

-- 2. Tests de core/profile.lua
local profile = require('core.profile')
test("profile loads branding, start lights and secure defaults", function()
  assert(profile.leagueName == "Race Control Argentina")
  assert(profile.shortTag == "RCA")
  assert(profile.startLights.offDuration == 3.0)
  assert(profile.startLights.greenDuration == 5.0)
  assert(#profile.neutralization.speedPresets >= 3)
  assert(profile.security.requireVerifiedSender == true)
  assert(profile.security.allowChatFallback == false)
end)

-- 3. Tests de core/auth.lua (SHA-256 + sesión en memoria)
local auth = require('core.auth')
test("auth.hashPassword returns deterministic 64-char SHA-256 hex", function()
  local h1 = auth.hashPassword("test123")
  local h2 = auth.hashPassword("test123")
  local h3 = auth.hashPassword("other")
  assert(h1 == h2 and #h1 == 64 and h1:match("^[0-9a-f]+$") ~= nil)
  assert(h1 ~= h3)
end)
test("auth offline is authorized, online non-admin is blocked by default", function()
  mockOnline = false; mockIsAdmin = false
  assert(auth.isAuthorized() == true)
  mockOnline = true; mockIsAdmin = false
  auth.lock()
  assert(auth.isAuthorized() == false)
  mockIsAdmin = true
  assert(auth.isAuthorized() == true)
  mockOnline = false; mockIsAdmin = false
end)

-- 4. Tests de core/events.lua & core/race_state.lua
local events = require('core.events')
local race   = require('core.race_state')
events.init(nil)

test("events deduplicates identical rapid messages", function()
  events.clearAllNotifications()
  assert(events.sendMessage(events.EVENT_TYPES.INFO, "TODOS", "TEST MSG", 0) == true)
  events.sendMessage(events.EVENT_TYPES.INFO, "TODOS", "TEST MSG", 0)
  assert(#events.getActiveNotifications() == 1)
end)

test("selective clear (severity=1) removes flags but preserves penalties", function()
  events.clearAllNotifications()
  events.sendMessage(events.EVENT_TYPES.PENALTY, "TODOS", "SANCION +5s", 0)
  events.sendMessage(events.EVENT_TYPES.FLAG, "TODOS", "AMARILLA", events.FLAG_SUBTYPES.YELLOW)
  assert(#events.getActiveNotifications() == 2)
  events.sendMessage(events.EVENT_TYPES.CLEAR, "TODOS", "", 1)
  assert(#events.getActiveNotifications() == 1)
  assert(events.getActiveNotifications()[1].type == events.EVENT_TYPES.PENALTY)
end)

-- 5. Tests de Seguridad AppSec (Anti-Spoofing y Autorización en core)
test("security: unauthorized online user cannot sendMessage or sendServerCommand", function()
  events.clearAllNotifications()
  mockOnline = true; mockIsAdmin = false
  auth.lock()
  assert(events.sendMessage(events.EVENT_TYPES.FLAG, "TODOS", "FAKE RED", events.FLAG_SUBTYPES.RED) == false)
  assert(race.sendServerCommand("/kick_id 1") == false)
  assert(#events.getActiveNotifications() == 0)
  mockOnline = false; mockIsAdmin = false
end)

test("security: spoofed #RCA_RC# chat message is rejected by default", function()
  events.clearAllNotifications()
  mockOnline = true; mockIsAdmin = false
  for _, cb in ipairs(mockChatCallbacks) do
    cb("#RCA_RC#2|2|0|TODOS|BANDERA ROJA FAKE", 1)
  end
  assert(#events.getActiveNotifications() == 0)
  mockOnline = false; mockIsAdmin = false
end)

test("security: unverified P2P OnlineEvent is rejected, ServerScript is accepted", function()
  events.clearAllNotifications()
  mockOnline = true; mockIsAdmin = false
  local fakeSender = { index = 1, isAdmin = false }
  if mockOnlineHandlers["rcaRC_v3"] then
    mockOnlineHandlers["rcaRC_v3"](fakeSender, {
      messageType = events.EVENT_TYPES.FLAG,
      severity = events.FLAG_SUBTYPES.RED,
      targetDriver = "TODOS",
      messageText = "SPOOFED P2P RED",
      speedLimit = 0,
    })
  end
  assert(#events.getActiveNotifications() == 0)

  if mockOnlineHandlers["rcaRC"] then
    mockOnlineHandlers["rcaRC"](nil, {
      messageType = events.EVENT_TYPES.FLAG,
      severity = events.FLAG_SUBTYPES.YELLOW,
      targetDriver = "TODOS",
      messageText = "OFFICIAL SERVER YELLOW",
      speedLimit = 0,
    })
  end
  assert(#events.getActiveNotifications() == 1)
  mockOnline = false; mockIsAdmin = false
end)

test("security: exportLog sanitizes trackId and neutralizes CSV formula injection", function()
  events.clearSessionLog()
  mockTrackId = "../../evil/track"
  events.sendMessage(events.EVENT_TYPES.PENALTY, "=HYPERLINK(1)", "+5 SEGUNDOS", 0)
  local ok, fname = events.exportLog("csv")
  assert(ok == true and fname ~= nil)
  assert(not fname:find("..", 1, true) and not fname:find("/", 1, true))
  local f = io.open("src/race_control_ar/logs/" .. fname, "r")
  assert(f ~= nil)
  local content = f:read("*a")
  f:close()
  os.remove("src/race_control_ar/logs/" .. fname)
  assert(content:find("'=HYPERLINK", 1, true) ~= nil)
  assert(content:find("'+5 SEGUNDOS", 1, true) ~= nil)
  mockTrackId = "monza"
end)

test("race_state automated 3-state start sequence (3s off -> random red -> 5s green -> clear)", function()
  events.clearAllNotifications()
  mockPlayedAudio = {}
  race.startAutomatedSequence()
  assert(race.startSequence.active == true and race.startSequence.step == 1)
  assert(race.getActiveFlagSeverity() == events.FLAG_SUBTYPES.SEMAFORO_APAGADO)
  assert(#mockPlayedAudio == 0)

  race.update(3.1)
  assert(race.startSequence.step == 2)
  assert(race.getActiveFlagSeverity() == events.FLAG_SUBTYPES.SEMAFORO_ROJO)
  assert(#mockPlayedAudio == 1 and mockPlayedAudio[1].filename:match("beep_red_light%.wav$") ~= nil)

  race.update(5.0)
  assert(race.startSequence.step == 3)
  assert(race.getActiveFlagSeverity() == events.FLAG_SUBTYPES.SEMAFORO_VERDE)
  assert(#mockPlayedAudio == 1) -- SEMAFORO_VERDE no emite sonido

  race.update(5.5)
  assert(race.startSequence.active == false)
  assert(race.getActiveFlagSeverity() == nil)

  -- Botón individual de Semáforo Verde tampoco emite sonido
  events.sendMessage(events.EVENT_TYPES.FLAG, "TODOS", "LARGADA - ¡VERDE, VERDE, VERDE!", events.FLAG_SUBTYPES.SEMAFORO_VERDE)
  assert(race.getActiveFlagSeverity() == events.FLAG_SUBTYPES.SEMAFORO_VERDE)
  assert(#mockPlayedAudio == 1)
end)

test("race_state detects official Safety Car vehicle", function()
  assert(race.isCarSafetyCar(0) == true)
end)

test("audio routing: VSC and FCY share unified vsc_start/vsc_ending and GREEN uses green_flag", function()
  events.clearAllNotifications()
  mockPlayedAudio = {}

  race.toggleVSC()
  assert(race.getActiveFlagSeverity() == events.FLAG_SUBTYPES.VSC_START)
  assert(mockPlayedAudio[#mockPlayedAudio].filename:match("vsc_start%.wav$") ~= nil)

  race.toggleVSC()
  assert(race.getActiveFlagSeverity() == events.FLAG_SUBTYPES.VSC_END)
  assert(mockPlayedAudio[#mockPlayedAudio].filename:match("vsc_ending%.wav$") ~= nil)

  race.toggleFCY()
  assert(race.getActiveFlagSeverity() == events.FLAG_SUBTYPES.FCY_START)
  assert(mockPlayedAudio[#mockPlayedAudio].filename:match("vsc_start%.wav$") ~= nil)

  race.toggleFCY()
  assert(race.getActiveFlagSeverity() == events.FLAG_SUBTYPES.FCY_END)
  assert(mockPlayedAudio[#mockPlayedAudio].filename:match("vsc_ending%.wav$") ~= nil)

  race.relaunchGreen()
  assert(race.getActiveFlagSeverity() == events.FLAG_SUBTYPES.GREEN)
  assert(mockPlayedAudio[#mockPlayedAudio].filename:match("green_flag%.wav$") ~= nil)

  -- Verificar que los 3 archivos WAV existen físicamente en audio/ y que fcy_start/fcy_ending fueron removidos
  for _, name in ipairs({ "vsc_start.wav", "vsc_ending.wav", "green_flag.wav", "verdeverde.wav" }) do
    local f = io.open("src/race_control_ar/audio/" .. name, "rb")
    assert(f ~= nil, "Falta archivo de audio: " .. name)
    f:close()
  end
  for _, removed in ipairs({ "fcy_start.wav", "fcy_ending.wav" }) do
    local f = io.open("src/race_control_ar/audio/" .. removed, "rb")
    assert(f == nil, "Archivo duplicado no fue eliminado: " .. removed)
  end
end)

print(string.format("\nUNIT TEST SUMMARY: %d PASSED | %d FAILED", passed, failed))
if failed > 0 then os.exit(1) end
