-- Race Control Argentina (@race_control_ar) - Suite v0.1.0
-- Orquestador Principal en 3 Capas (core/ + ui/ + widgets/) con aislamiento xpcall

if ui and not ui.spacing then
  pcall(function()
    ui.spacing = function(h)
      if ui.offsetCursorY then ui.offsetCursorY(h or 6)
      elseif ui.dummy then ui.dummy(vec2(0, h or 6)) end
    end
  end)
end

local profile      = require('core.profile')
local storage      = require('core.storage')
local auth         = require('core.auth')
local events       = require('core.events')
local session      = require('core.session')
local bindings     = require('core.bindings')
local raceState    = require('core.race_state')
local ledger       = require('core.ledger')

local bannerWidget = require('widgets.banner_widget')
local lightsWidget = require('widgets.lights_widget')
local pilotWindow  = require('widgets.pilot_window')
local adminWindow  = require('widgets.admin_window')
local scWindow     = require('widgets.sc_window')

local initialized = false
local errCount = 0
local initElapsed = 0

-- Wrapper zero-GC (sin crear tablas en cada frame) con aislamiento xpcall
local function safeCall(tag, fn, a1, a2)
  local ok, err = xpcall(function()
    return fn(a1, a2)
  end, function(e)
    return tostring(e) .. "\n" .. (debug and debug.traceback and debug.traceback() or "")
  end)
  if not ok then
    errCount = errCount + 1
    ac.debug("RCA_ERR_" .. tag .. "_" .. errCount, err)
    ac.error("[RCA_" .. tag .. "] " .. tostring(err))
  end
  return ok, err
end

local function onMessageReceived(msg)
  ac.debug("RCA_Event", tostring(msg and msg.text or ""))
end

local function init()
  if initialized then return end
  initialized = true

  ac.log(string.format("[%s_RC] Inicializando Suite v%s...", profile.shortTag, profile.version))

  safeCall("AuthInit", auth.init)
  safeCall("EventsInit", events.init, onMessageReceived)
  events.setLedgerProvider(ledger.getDriverSummaries)
  safeCall("SessionInit", session.init)

  -- Limpieza automática al cambiar o reiniciar sesión (Práctica -> Qualy -> Carrera)
  session.onSessionReset(function(sessionName)
    -- Auto-exportar el log antes de reiniciar si hubo eventos registrados
    if profile.penalties and profile.penalties.autoExportOnReset and auth.isAuthorized() then
      local log = events.getSessionLog()
      if log and #log > 0 then
        safeCall("AutoExpCSV", events.exportLog, "csv")
        safeCall("AutoExpTXT", events.exportLog, "txt")
      end
    end
    auth.lock()
    ledger.resetForNewSession()
    raceState.resetForNewSession()
    events.resetForNewSession(sessionName)
  end)

  -- Controles físicos nativos CSP (Volante / Button Box / Teclado)
  safeCall("BindingsInit", bindings.init, {
    sc_deploy = function() raceState.deploySC() end,
    sc_recall = function() raceState.recallSC() end,
    green     = function() raceState.relaunchGreen() end,
    yellow    = function() raceState.toggleQuickFlag("YELLOW") end,
    vsc       = function() raceState.toggleVSC() end,
    clear     = function() events.sendMessage(events.EVENT_TYPES.CLEAR, "TODOS", "", 1) end,
  })

  ac.log(string.format("[%s_RC] Suite v%s lista", profile.shortTag, profile.version))
end

function script.update(dt)
  errCount = 0
  if not initialized then
    init()
  end

  if not storage.runtime.positionsRestored then
    initElapsed = initElapsed + dt
    if initElapsed >= 0.4 then
      safeCall("RestorePos", storage.restoreSavedPositions)
    end
  end

  safeCall("SessionUpd", session.update, dt)
  safeCall("EventsUpd", events.update, dt)
  safeCall("RaceUpd", raceState.update, dt)
  safeCall("LedgerUpd", ledger.update, dt)
  safeCall("BannerUpd", bannerWidget.update, dt)
end

-- Widget 1: Banner Broadcast arrastrable sin bordes
function script.windowBanner(dt)
  safeCall("BannerUI", bannerWidget.renderWindow, dt)
end

-- Widget 2: Semáforo Clásico arrastrable sin bordes
function script.windowLights(dt)
  safeCall("LightsUI", lightsWidget.renderWindow, dt)
end

-- Ventana 3: Piloto (Estado, Historial, Presets HUD y Audio)
function script.windowPilot(dt)
  local ok, err = safeCall("PilotUI", pilotWindow.renderWindow, dt)
  if not ok then
    ui.textColored("Error Pilot UI: " .. tostring(err), rgbm(1, 0.25, 0.25, 1))
  end
end

-- Ventana 4: Comisarios / Dirección de Carrera
function script.windowAdmin(dt)
  local ok, err = safeCall("AdminUI", adminWindow.renderWindow, dt)
  if not ok then
    ui.textColored("Error Admin UI: " .. tostring(err), rgbm(1, 0.25, 0.25, 1))
  end
end

-- Ventana 5: Consola Safety Car + Controles Volante/Teclado
function script.windowSafetyCar(dt)
  local ok, err = safeCall("SCUI", scWindow.renderWindow, dt)
  if not ok then
    ui.textColored("Error SC UI: " .. tostring(err), rgbm(1, 0.25, 0.25, 1))
  end
end
