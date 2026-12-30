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
local mockCars = {
  [0] = { index = 0, isAdmin = false, isConnected = true, speedKmh = 75, splinePosition = 0.25, racePosition = 2, lapCount = 4, isInPitlane = false, carId = "safety_car", carName = "Safety Car" },
  [1] = { index = 1, isAdmin = false, isConnected = true, speedKmh = 75, splinePosition = 0.23, racePosition = 1, lapCount = 5, isInPitlane = false, carId = "gt3_ferrari", carName = "Ferrari GT3" },
}

ac = {
  storage = function(tbl)
    local copy = {}
    for k, v in pairs(tbl or {}) do copy[k] = v end
    return copy
  end,
  getSim = function()
    return { isOnlineRace = mockOnline, isAdmin = mockIsAdmin, windowWidth = 1920, windowHeight = 1080, carsCount = 2, trackLengthM = 5000, sessionTimeLeft = 1234 }
  end,
  isAdmin = function() return mockIsAdmin end,
  getUserSteamID = function() return "76561198000000001" end,
  getDriverSteamID = function(i) return i == 0 and "76561198000000001" or "76561198000000099" end,
  getDriverName = function(i) return i == 0 and "PilotoLocal" or "Piloto2" end,
  getCarID = function(i) local c = mockCars[i or 0]; return (c and c.carId) or "safety_car" end,
  getCarName = function(i) local c = mockCars[i or 0]; return (c and c.carName) or "Safety Car" end,
  getCarSkinID = function() return "default" end,
  getCar = function(i) return mockCars[i or 0] or { index = i or 0, isAdmin = false, isConnected = true, speedKmh = 75, splinePosition = 0.25, racePosition = 0, isInPitlane = false } end,
  getTrackID = function() return mockTrackId end,
  getFolder = function() return "." end,
  FolderID = { ACApps = 1 },
  SharedNamespace = { ServerScript = 1 },
  StructItem = {
    key = function(k) return k end,
    byte = function() return 0 end,
    uint16 = function() return 0 end,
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

  -- Verificar que los 3 archivos WAV existen físicamente en audio/ y que los duplicados/sin uso fueron removidos
  for _, name in ipairs({ "vsc_start.wav", "vsc_ending.wav", "green_flag.wav" }) do
    local f = io.open("src/race_control_ar/audio/" .. name, "rb")
    assert(f ~= nil, "Falta archivo de audio: " .. name)
    f:close()
  end
  for _, removed in ipairs({ "fcy_start.wav", "fcy_ending.wav", "beep_green_light.wav", "beep_start.wav", "verdeverde.wav" }) do
    local f = io.open("src/race_control_ar/audio/" .. removed, "rb")
    assert(f == nil, "Archivo sin uso/duplicado no fue eliminado: " .. removed)
  end
end)

test("audio category toggles mute only the disabled category", function()
  local storage = require('core.storage')
  events.clearAllNotifications()
  mockPlayedAudio = {}
  storage.data.soundVscFcy = false
  storage.data.soundFlags = true

  race.toggleVSC()
  assert(#mockPlayedAudio == 0) -- VSC silenciado por categoría

  race.relaunchGreen()
  assert(#mockPlayedAudio == 1 and mockPlayedAudio[1].filename:match("green_flag%.wav$") ~= nil)

  storage.data.soundVscFcy = true
end)

test("VSC/FCY grace period, overspeed detection, 10s cooldown and SC/pitlane exclusion", function()
  events.clearAllNotifications()
  events.clearSessionLog()
  race.resetForNewSession()

  -- Piloto 1 (GT3) va a 95 km/h bajo VSC 80 km/h; Piloto 0 es Safety Car (debe ignorarse)
  mockCars[0].speedKmh = 110
  mockCars[1].speedKmh = 95
  mockCars[1].isInPitlane = false

  race.toggleVSC()
  local stGrace = race.getNeutralizationStatus()
  assert(stGrace.active == true and stGrace.inGrace == true and stGrace.isOverspeed == false)

  -- Durante los 5s de gracia no debe disparar infracciones
  race.update(4.0)
  assert(#race.getOverspeedAlerts() == 0)

  -- Al cruzar la gracia (4.0 -> 5.5) solo cuenta 0.5s efectivo (< 1.5s), aún no dispara
  race.update(1.5)
  assert(#race.getOverspeedAlerts() == 0)

  -- +1.1s más (1.6s efectivos post-gracia >= 1.5s) -> registra 1 infracción para Piloto2 (no para SC)
  race.update(1.1)
  local alerts = race.getOverspeedAlerts()
  assert(#alerts == 1)
  assert(alerts[1].driver == "Piloto2" and alerts[1].peakKmh == 95)

  -- Durante cooldown de 10s actualiza pico hacia arriba, nunca hacia abajo
  mockCars[1].speedKmh = 104
  race.update(2.0)
  assert(#race.getOverspeedAlerts() == 1 and race.getOverspeedAlerts()[1].peakKmh == 104)
  mockCars[1].speedKmh = 70
  race.update(0.5)
  mockCars[1].speedKmh = 85
  race.update(0.5)
  assert(#race.getOverspeedAlerts() == 1 and race.getOverspeedAlerts()[1].peakKmh == 104)

  -- Si entra a boxes, resetea el acumulador y no registra nuevas infracciones
  mockCars[1].isInPitlane = true
  race.update(10.5)
  assert(#race.getOverspeedAlerts() == 1)

  -- Al finalizar VSC, las alertas permanecen visibles para el comisario hasta limpiarlas
  race.toggleVSC()
  race.update(0.2)
  assert(#race.getOverspeedAlerts() == 1)
  race.clearOverspeedAlerts()
  assert(#race.getOverspeedAlerts() == 0)

  mockCars[0].speedKmh = 75
  mockCars[1].speedKmh = 75
  mockCars[1].isInPitlane = false
end)

test("VSC/FCY dual-mode ending countdown auto-triggers GREEN and supports abort", function()
  events.clearAllNotifications()
  race.resetForNewSession()

  race.toggleVSC()
  assert(race.getActiveFlagSeverity() == events.FLAG_SUBTYPES.VSC_START)

  race.startEndingCountdown("VSC", 6.0)
  assert(race.endingSequence.active == true)
  assert(race.getActiveFlagSeverity() == events.FLAG_SUBTYPES.VSC_END)

  race.update(3.0)
  assert(race.endingSequence.active == true)
  race.update(3.1)
  assert(race.endingSequence.active == false)
  assert(race.getActiveFlagSeverity() == events.FLAG_SUBTYPES.GREEN)

  -- Abortar countdown cancela la transición automática
  race.toggleFCY()
  race.startEndingCountdown("FCY", 5.0)
  assert(race.endingSequence.active == true)
  race.abortEndingCountdown()
  assert(race.endingSequence.active == false)
  race.update(6.0)
  assert(race.getActiveFlagSeverity() == events.FLAG_SUBTYPES.FCY_END)
end)

test("Safety Car auto-detection and P1 gap telemetry (packBunched)", function()
  race.resetForNewSession()
  assert(race.autoDetectSafetyCar() == true)
  assert(race.sc.designatedDriverIndex == 0)

  -- SC en 0.25, P1 en 0.23 -> 2% de 5000m = 100m <= 150m -> pelotón agrupado
  local tel = race.getSafetyCarTelemetry()
  assert(tel.hasLeader == true and tel.leaderName == "Piloto2" and tel.packBunched == true)
  assert(tel.gapMeters >= 99 and tel.gapMeters <= 101)

  -- P1 a 175m (3.5% de 5000m > 150m) -> NO debe marcar pelotón agrupado
  mockCars[1].splinePosition = 0.215
  local telFar = race.getSafetyCarTelemetry()
  assert(telFar.packBunched == false)
  mockCars[1].splinePosition = 0.23
end)

test("banner_widget caps visible banners to 3 with priority Flag > Penalty > Info", function()
  local banner = require('widgets.banner_widget')
  local sample = {
    { type = events.EVENT_TYPES.INFO,    severity = 0, text = "INFO 1", timeReceived = 10 },
    { type = events.EVENT_TYPES.INFO,    severity = 0, text = "INFO 2", timeReceived = 11 },
    { type = events.EVENT_TYPES.PENALTY, severity = 0, text = "PEN 1",  timeReceived = 12 },
    { type = events.EVENT_TYPES.FLAG,    severity = events.FLAG_SUBTYPES.YELLOW, text = "YELLOW", timeReceived = 9 },
    { type = events.EVENT_TYPES.PENALTY, severity = 0, text = "PEN 2",  timeReceived = 13 },
  }
  local vis = banner.selectVisibleBanners(sample, 3)
  assert(#vis == 3)
  assert(vis[1].text == "YELLOW")
  assert(vis[2].text == "PEN 2")
  assert(vis[3].text == "PEN 1")
end)

-- 6. Tests de Fase 2: Steward Ledger, Pit-Tracking y Log Enriquecido
local ledger = require('core.ledger')
events.setLedgerProvider(ledger.getDriverSummaries)

test("ledger: investigation -> penalty transition, cumulative time and revoke/NFA", function()
  events.clearAllNotifications()
  ledger.resetForNewSession()

  local inv = ledger.openInvestigation("Piloto2", "CONTACTO EN CURVA 1")
  assert(inv ~= nil and inv.status == ledger.STATUS.INVESTIGATING)

  local pen = ledger.issuePenalty("Piloto2", "+5 SEGUNDOS", "CAUSAR COLISION", inv.id)
  assert(pen ~= nil and pen.id == inv.id and pen.status == ledger.STATUS.PENDING and pen.timeSec == 5)

  ledger.issuePenalty("Piloto2", "+10 SEGUNDOS", "EXCESO LIMITES")
  local sums = ledger.getDriverSummaries()
  assert(#sums == 1 and sums[1].driver == "Piloto2" and sums[1].totalTimeSec == 15)

  local inv2 = ledger.openInvestigation("Piloto2", "OTRO INCIDENTE")
  ledger.closeInvestigationNFA(inv2.id)
  assert(inv2.status == ledger.STATUS.NFA)

  ledger.revoke(pen.id)
  local sumsAfter = ledger.getDriverSummaries()
  assert(sumsAfter[1].totalTimeSec == 10)

  -- issuePenalty rechaza "TODOS" y no sobrescribe registros ya revocados/NFA
  local badPen = ledger.issuePenalty("TODOS", "+5 SEGUNDOS", "INVALID")
  assert(badPen == nil)
  local newPen = ledger.issuePenalty("Piloto2", "ADVERTENCIA", "AVISO", inv2.id)
  assert(newPen ~= nil and newPen.id ~= inv2.id and inv2.status == ledger.STATUS.NFA)
end)

test("ledger: DT/S&G pit-tracking respects FIA neutralization rule and 3-lap overdue alert", function()
  events.clearAllNotifications()
  race.resetForNewSession()
  ledger.resetForNewSession()
  mockCars[1].lapCount = 5
  mockCars[1].isInPitlane = false
  mockCars[1].speedKmh = 75

  -- Emitir DT en vuelta 5
  local dtPen = ledger.issuePenalty("Piloto2", "DRIVE THROUGH", "SALIDA DE PISTA")
  assert(dtPen.kind == ledger.KIND.DT and dtPen.status == ledger.STATUS.PENDING)

  -- Bajo VSC activo, pasar por boxes NO cumple el DT (regla FIA)
  race.toggleVSC()
  mockCars[1].isInPitlane = true
  ledger.update(1.0)
  mockCars[1].isInPitlane = false
  ledger.update(0.5)
  assert(dtPen.status == ledger.STATUS.PENDING)

  -- Retirar VSC -> pasar por boxes bajo verde SI cumple el DT
  race.relaunchGreen()
  mockCars[1].isInPitlane = true
  ledger.update(1.0)
  mockCars[1].isInPitlane = false
  ledger.update(0.5)
  assert(dtPen.status == ledger.STATUS.SERVED and dtPen.servedManual == false)

  -- Stop & Go 10s: requiere detención >= 9.5s en boxes y alerta de vencimiento tras >3 vueltas
  local sgPen = ledger.issuePenalty("Piloto2", "STOP & GO 10s", "CORTE DE CHICANE")
  mockCars[1].lapCount = 9 -- 9 - 5 = 4 > 3 vueltas -> overdue
  ledger.update(0.2)
  assert(sgPen.overdue == true and sgPen.overdueAlerted == true)

  -- Paso por boxes sin detenerse 10s (solo 2s) NO cumple S&G
  mockCars[1].isInPitlane = true
  mockCars[1].speedKmh = 60
  ledger.update(0.2)
  mockCars[1].speedKmh = 0
  ledger.update(2.0)
  mockCars[1].isInPitlane = false
  mockCars[1].speedKmh = 75
  ledger.update(0.2)
  assert(sgPen.status == ledger.STATUS.PENDING)

  -- Detención de 10s en boxes SI cumple S&G
  mockCars[1].isInPitlane = true
  mockCars[1].speedKmh = 60
  ledger.update(0.2)
  mockCars[1].speedKmh = 0
  ledger.update(10.0)
  mockCars[1].isInPitlane = false
  mockCars[1].speedKmh = 75
  ledger.update(0.2)
  assert(sgPen.status == ledger.STATUS.SERVED)

  mockCars[1].lapCount = 5
end)

test("events: enriched log includes lap, sessionTime, issuer, steamId and exports ledger summary", function()
  events.clearSessionLog()
  ledger.resetForNewSession()
  mockCars[1].lapCount = 7

  ledger.issuePenalty("Piloto2", "+5 SEGUNDOS", "TRACK LIMITS")
  local log = events.getSessionLog()
  assert(#log >= 1)
  assert(log[1].lap == 7)
  assert(log[1].steamId == "76561198000000099")
  assert(log[1].sessionTime == "20:34")

  local okCsv, csvName = events.exportLog("csv")
  assert(okCsv == true and csvName ~= nil)
  local fc = io.open("src/race_control_ar/logs/" .. csvName, "r")
  local csvTxt = fc:read("*a"); fc:close(); os.remove("src/race_control_ar/logs/" .. csvName)
  assert(csvTxt:find("Hora,Vuelta,TiempoSesion,Tipo,Emisor,Destino,SteamID,LimiteKmH,Mensaje", 1, true) ~= nil)
  assert(csvTxt:find("76561198000000099", 1, true) ~= nil)

  local okTxt, txtName = events.exportLog("txt")
  assert(okTxt == true and txtName ~= nil)
  local ft = io.open("src/race_control_ar/logs/" .. txtName, "r")
  local txtBody = ft:read("*a"); ft:close(); os.remove("src/race_control_ar/logs/" .. txtName)
  assert(txtBody:find("RESUMEN DE SANCIONES ACUMULADAS POR PILOTO", 1, true) ~= nil)
  assert(txtBody:find("+5s", 1, true) ~= nil)

  mockCars[1].lapCount = 5
end)

-- 7. Tests de Fase 3: CSP ServerScript Opcional Autoritativo (server/rca_server.lua)
test("server/rca_server: auth enforcement, heartbeat, start-lights timer and late-joiner sync", function()
  local srvBroadcasts = {}
  local srvSyncSent = {}
  local srvHbSent = {}
  local srvHandlers = {}

  -- Salvar handlers/mocks del cliente para aislar el entorno del ServerScript
  local origOnlineEvent = ac.OnlineEvent
  local origConfigValues = ac.configValues

  ac.configValues = function(defaults)
    local out = {}
    for k, v in pairs(defaults or {}) do out[k] = v end
    out.stewardSteamIds = "76561198000000001"
    return out
  end
  ac.OnlineEvent = function(schema, cb, ns)
    local key = schema and schema[1] or "unknown"
    srvHandlers[key] = cb
    return function(payload)
      if key == "rcaHB" then table.insert(srvHbSent, payload)
      elseif key == "rcaRC" then table.insert(srvBroadcasts, payload)
      elseif key == "rcaSrvSync" then table.insert(srvSyncSent, payload)
      end
    end
  end

  local okRun, runErr = pcall(function()
    local chunk, loadErr = loadfile("server/rca_server.lua")
    assert(chunk ~= nil, "Error cargando server/rca_server.lua: " .. tostring(loadErr))
    local srv = chunk()
    srv.init()

    -- Heartbeat inicial emitido
    assert(#srvHbSent == 1 and srvHbSent[1].active == 1 and srvHbSent[1].tick == 1)
    srv.update(1.6)
    assert(#srvHbSent == 2 and srvHbSent[2].tick == 2)

    -- Emisor no autorizado rechazado en rcaRC
    local unauthSender = { index = 1, isAdmin = false }
    srvHandlers["rcaRC"](unauthSender, {
      messageType = srv.EVENT_TYPES.FLAG,
      severity = srv.FLAG_SUBTYPES.RED,
      targetDriver = "TODOS",
      messageText = "FAKE RED",
      speedLimit = 0,
    })
    assert(#srvBroadcasts == 0)

    -- Emisor autorizado por SteamID aceptado en rcaRC (VSC + Sanción)
    local stewardSender = { index = 0, isAdmin = false }
    srvHandlers["rcaRC"](stewardSender, {
      messageType = srv.EVENT_TYPES.FLAG,
      severity = srv.FLAG_SUBTYPES.VSC_START,
      targetDriver = "TODOS",
      messageText = "VSC MAX 80",
      speedLimit = 80,
    })
    srvHandlers["rcaRC"](stewardSender, {
      messageType = srv.EVENT_TYPES.PENALTY,
      severity = 0,
      targetDriver = "Piloto2",
      messageText = "SANCION: +5s",
      speedLimit = 0,
    })
    assert(#srvBroadcasts == 2)
    assert(srv.getActiveFlag() ~= nil and srv.getActiveFlag().severity == srv.FLAG_SUBTYPES.VSC_START)
    assert(#srv.getActivePenalties() == 1)

    -- Sync completo para late-joiner devuelve bandera activa + sanción activa
    srvHandlers["rcaSrvSync"](unauthSender, { isRequest = 1 })
    assert(#srvSyncSent == 2)
    assert(srvSyncSent[1].messageType == srv.EVENT_TYPES.FLAG and srvSyncSent[1].speedLimit == 80)
    assert(srvSyncSent[2].messageType == srv.EVENT_TYPES.PENALTY and srvSyncSent[2].targetDriver == "Piloto2")

    -- Semáforo de largada en servidor (rcaStartCmd) + cancelación ante bandera roja manual
    srvHandlers["rcaStartCmd"](unauthSender, { action = 1 })
    assert(srv.startSeq.active == false)
    srvHandlers["rcaStartCmd"](stewardSender, { action = 1 })
    assert(srv.startSeq.active == true and srv.startSeq.step == 1)
    srv.update(3.1)
    assert(srv.startSeq.step == 2)
    srv.update(5.0)
    assert(srv.startSeq.step == 3)
    srv.update(5.5)
    assert(srv.startSeq.active == false)

    -- Bandera Roja manual cancela un semáforo en curso en el servidor
    srvHandlers["rcaStartCmd"](stewardSender, { action = 1 })
    assert(srv.startSeq.active == true)
    srvHandlers["rcaRC"](stewardSender, {
      messageType = srv.EVENT_TYPES.FLAG,
      severity = srv.FLAG_SUBTYPES.RED,
      targetDriver = "TODOS",
      messageText = "BANDERA ROJA",
      speedLimit = 0,
    })
    assert(srv.startSeq.active == false)
  end)

  -- Restaurar mocks globales siempre, incluso si un assert falló
  ac.OnlineEvent = origOnlineEvent
  ac.configValues = origConfigValues
  assert(okRun, runErr)
end)

print(string.format("\nUNIT TEST SUMMARY: %d PASSED | %d FAILED", passed, failed))
if failed > 0 then os.exit(1) end
