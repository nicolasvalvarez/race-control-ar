-- Race Control Argentina (@race_control_ar) - v0.2.0
-- CSP ServerScript Opcional Autoritativo (SharedNamespace.ServerScript)
-- Despliegue en servidor AC / AssettoServer: ver docs/SERVER_SCRIPT.md
-- 100% opcional: si el servidor no lo instala, la app cliente opera en modo P2P.

local cfgValues = {}
if ac and ac.configValues then
  pcall(function()
    cfgValues = ac.configValues({
      stewardSteamIds = "",
      offDuration = 3.0,
      redMin = 2.0,
      redMax = 4.5,
      greenDuration = 5.0,
      graceSeconds = 5.0,
      speedTolerance = 2.0,
      overspeedDuration = 1.5,
      overspeedCooldown = 10.0,
    }) or {}
  end)
end

local EVENT_TYPES = {
  INFO      = 1,
  FLAG      = 2,
  PENALTY   = 3,
  SYSTEM    = 4,
  CLEAR     = 5,
  FORMATION = 6,
}

local FLAG_SUBTYPES = {
  YELLOW           = 1,
  RED              = 2,
  GREEN            = 3,
  PACE_CAR         = 4,
  PACE_CAR_END     = 5,
  SEMAFORO_ROJO    = 6,
  SEMAFORO_VERDE   = 7,
  VUELTA_PREVIA    = 8,
  SEMAFORO_APAGADO = 9,
  ALERT            = 10,
  VSC_START        = 11,
  VSC_END          = 12,
  FCY_START        = 13,
  FCY_END          = 14,
}

local function isPersistentFlag(sev)
  return (sev == FLAG_SUBTYPES.YELLOW or
          sev == FLAG_SUBTYPES.RED or
          sev == FLAG_SUBTYPES.PACE_CAR or
          sev == FLAG_SUBTYPES.VSC_START or
          sev == FLAG_SUBTYPES.FCY_START or
          sev == FLAG_SUBTYPES.VUELTA_PREVIA)
end

local function parseSteamIdSet(csv)
  local set = {}
  if not csv or csv == "" then return set end
  for part in string.gmatch(tostring(csv), "([^,]+)") do
    local t = (part:gsub("^%s+", ""):gsub("%s+$", ""))
    if t ~= "" then set[t] = true end
  end
  return set
end

local stewardSteamIds = parseSteamIdSet(cfgValues.stewardSteamIds)

-- Estado autoritativo del servidor
local hbTimer = 0
local hbTick = 0
local HB_INTERVAL_SEC = 1.5

local activeFlag = nil       -- { messageType, severity, speedLimit, messageText, startedAt }
local activePenalties = {}   -- últimos 10 eventos de sanción activos para sync de late-joiners
local MAX_SYNC_PENALTIES = 10

local startSeq = {
  active           = false,
  timer            = 0,
  step             = 0,
  redDelay         = tonumber(cfgValues.offDuration) or 3.0,
  randomGreenDelay = 3.0,
  greenDuration    = tonumber(cfgValues.greenDuration) or 5.0,
}

local hbEvent = nil
local rcEvent = nil
local srvSyncEvent = nil
local startCmdEvent = nil
local speedReportEvent = nil

local function isSenderAuthorized(sender)
  if not sender then return false end
  if sender.isAdmin == true then return true end
  if sender.index ~= nil and ac and ac.getDriverSteamID then
    local ok, sid = pcall(function() return ac.getDriverSteamID(sender.index) end)
    if ok and sid and stewardSteamIds[tostring(sid)] then
      return true
    end
  end
  return false
end

local function isSemaforoSubtype(sev)
  return (sev == FLAG_SUBTYPES.SEMAFORO_ROJO or
          sev == FLAG_SUBTYPES.SEMAFORO_VERDE or
          sev == FLAG_SUBTYPES.SEMAFORO_APAGADO)
end

local function broadcastRC(msgType, targetDriver, messageText, severity, speedLimit)
  local pkt = {
    messageType  = msgType or EVENT_TYPES.INFO,
    targetDriver = tostring(targetDriver or "TODOS"),
    messageText  = tostring(messageText or ""),
    severity     = severity or 0,
    speedLimit   = speedLimit or 0,
  }

  -- Actualizar estado autoritativo
  if pkt.messageType == EVENT_TYPES.CLEAR then
    activeFlag = nil
    startSeq.active = false
    startSeq.step = 0
    if pkt.severity ~= 1 then
      activePenalties = {}
    end
  elseif pkt.messageType == EVENT_TYPES.FLAG then
    if not isSemaforoSubtype(pkt.severity) then
      startSeq.active = false
      startSeq.step = 0
    end
    if isPersistentFlag(pkt.severity) then
      activeFlag = {
        messageType = pkt.messageType,
        severity    = pkt.severity,
        speedLimit  = pkt.speedLimit,
        messageText = pkt.messageText,
        startedAt   = os.clock(),
      }
    else
      activeFlag = nil
    end
  elseif pkt.messageType == EVENT_TYPES.PENALTY then
    table.insert(activePenalties, 1, {
      messageType  = pkt.messageType,
      targetDriver = pkt.targetDriver,
      messageText  = pkt.messageText,
      severity     = pkt.severity,
      speedLimit   = pkt.speedLimit,
    })
    if #activePenalties > MAX_SYNC_PENALTIES then
      table.remove(activePenalties)
    end
  end

  if rcEvent then
    pcall(function() rcEvent(pkt) end)
  end
end

local function startServerLights()
  pcall(function()
    math.randomseed(os.time() + math.floor(os.clock() * 1000))
    math.random(); math.random()
  end)
  local minR = tonumber(cfgValues.redMin) or 2.0
  local maxR = tonumber(cfgValues.redMax) or 4.5
  if maxR < minR then maxR = minR + 1.0 end

  startSeq.active           = true
  startSeq.timer            = 0
  startSeq.step             = 1
  startSeq.redDelay         = tonumber(cfgValues.offDuration) or 3.0
  startSeq.randomGreenDelay = minR + math.random() * math.max(0.5, maxR - minR)
  startSeq.greenDuration    = tonumber(cfgValues.greenDuration) or 5.0

  broadcastRC(EVENT_TYPES.FLAG, "TODOS", "SEMAFORO EN POSICION - PREPARARSE PARA LARGADA", FLAG_SUBTYPES.SEMAFORO_APAGADO, 0)
end

local function abortServerLights()
  if not startSeq.active then return end
  startSeq.active = false
  startSeq.step = 0
  broadcastRC(EVENT_TYPES.CLEAR, "TODOS", "", 1, 0)
end

local function pushFullSync()
  if not srvSyncEvent then return end
  if activeFlag then
    local elapsed = math.max(0, math.floor((os.clock() - (activeFlag.startedAt or os.clock())) + 0.5))
    pcall(function()
      srvSyncEvent({
        isRequest    = 0,
        messageType  = activeFlag.messageType,
        severity     = activeFlag.severity,
        speedLimit   = activeFlag.speedLimit or 0,
        elapsedSec   = math.min(65535, elapsed),
        targetDriver = "TODOS",
        messageText  = activeFlag.messageText or "",
      })
    end)
  end
  for i = #activePenalties, 1, -1 do
    local p = activePenalties[i]
    pcall(function()
      srvSyncEvent({
        isRequest    = 0,
        messageType  = p.messageType,
        severity     = p.severity or 0,
        speedLimit   = p.speedLimit or 0,
        elapsedSec   = 0,
        targetDriver = p.targetDriver or "TODOS",
        messageText  = p.messageText or "",
      })
    end)
  end
end

local function init()
  local ns = ac.SharedNamespace.ServerScript

  hbEvent = ac.OnlineEvent({
    ac.StructItem.key("rcaHB"),
    active = ac.StructItem.byte(),
    tick   = ac.StructItem.uint32(),
  }, function() end, ns)

  rcEvent = ac.OnlineEvent({
    ac.StructItem.key("rcaRC"),
    messageType  = ac.StructItem.byte(),
    targetDriver = ac.StructItem.string(40),
    messageText  = ac.StructItem.string(120),
    severity     = ac.StructItem.byte(),
    speedLimit   = ac.StructItem.byte(),
  }, function(sender, data)
    if not data then return end
    if not isSenderAuthorized(sender) then
      if ac and ac.warn then ac.warn("[RCA_Server] Evento rcaRC rechazado: emisor no autorizado") end
      return
    end
    broadcastRC(data.messageType, data.targetDriver, data.messageText, data.severity, data.speedLimit)
  end, ns)

  srvSyncEvent = ac.OnlineEvent({
    ac.StructItem.key("rcaSrvSync"),
    isRequest    = ac.StructItem.byte(),
    messageType  = ac.StructItem.byte(),
    severity     = ac.StructItem.byte(),
    speedLimit   = ac.StructItem.byte(),
    elapsedSec   = ac.StructItem.uint16(),
    targetDriver = ac.StructItem.string(40),
    messageText  = ac.StructItem.string(120),
  }, function(_, data)
    if data and data.isRequest == 1 then
      pushFullSync()
    end
  end, ns)

  startCmdEvent = ac.OnlineEvent({
    ac.StructItem.key("rcaStartCmd"),
    action = ac.StructItem.byte(), -- 1 = START, 2 = ABORT
  }, function(sender, data)
    if not data then return end
    if not isSenderAuthorized(sender) then
      if ac and ac.warn then ac.warn("[RCA_Server] Comando rcaStartCmd rechazado: emisor no autorizado") end
      return
    end
    if data.action == 1 then
      startServerLights()
    elseif data.action == 2 then
      abortServerLights()
    end
  end, ns)

  speedReportEvent = ac.OnlineEvent({
    ac.StructItem.key("rcaSpeedRpt"),
    mode       = ac.StructItem.byte(), -- 1 = VSC, 2 = FCY
    peakKmh    = ac.StructItem.uint16(),
    speedLimit = ac.StructItem.byte(),
    driver     = ac.StructItem.string(40),
  }, function(sender, data)
    if not sender or not data or not isSenderAuthorized(sender) then return end
    -- Re-difundir telemetría de infracción a otros comisarios conectados
    pcall(function() speedReportEvent(data) end)
  end, ns)

  -- Emitir heartbeat inicial inmediato
  hbTick = 1
  if hbEvent then
    pcall(function() hbEvent({ active = 1, tick = hbTick }) end)
  end
end

local function update(dt)
  hbTimer = hbTimer + dt
  if hbTimer >= HB_INTERVAL_SEC then
    hbTimer = 0
    hbTick = hbTick + 1
    if hbEvent then
      pcall(function() hbEvent({ active = 1, tick = hbTick }) end)
    end
  end

  if startSeq.active then
    startSeq.timer = startSeq.timer + dt
    if startSeq.step == 1 and startSeq.timer >= startSeq.redDelay then
      broadcastRC(EVENT_TYPES.FLAG, "TODOS", "SEMAFORO ROJO - ATENTOS A LA LARGADA", FLAG_SUBTYPES.SEMAFORO_ROJO, 0)
      startSeq.step = 2
    elseif startSeq.step == 2 and startSeq.timer >= (startSeq.redDelay + startSeq.randomGreenDelay) then
      broadcastRC(EVENT_TYPES.FLAG, "TODOS", "¡¡LARGADA!! ¡¡VERDE, VERDE, VERDE!!", FLAG_SUBTYPES.SEMAFORO_VERDE, 0)
      startSeq.step = 3
    elseif startSeq.step == 3 and startSeq.timer >= (startSeq.redDelay + startSeq.randomGreenDelay + startSeq.greenDuration) then
      broadcastRC(EVENT_TYPES.CLEAR, "TODOS", "", 1, 0)
      startSeq.active = false
      startSeq.step = 0
    end
  end
end

local function resetState()
  activeFlag = nil
  activePenalties = {}
  startSeq.active = false
  startSeq.step = 0
  startSeq.timer = 0
end

-- Auto-inicialización al cargar como ServerScript de CSP
if script then
  init()
  function script.update(dt)
    update(dt)
  end
end

return {
  init = init,
  update = update,
  resetState = resetState,
  startServerLights = startServerLights,
  abortServerLights = abortServerLights,
  pushFullSync = pushFullSync,
  isSenderAuthorized = isSenderAuthorized,
  getActiveFlag = function() return activeFlag end,
  getActivePenalties = function() return activePenalties end,
  startSeq = startSeq,
  EVENT_TYPES = EVENT_TYPES,
  FLAG_SUBTYPES = FLAG_SUBTYPES,
}
