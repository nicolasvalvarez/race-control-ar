-- Race Control Argentina (@race_control_ar) - v0.1.0
-- Bus de Eventos de Red, Late-Joiner Sync, Registro de Comisariato y Exportación (.txt / .csv)

local audio   = require('core.audio')
local auth    = require('core.auth')
local profile = require('core.profile')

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

local function isSemaforoSubtype(sev)
  if not sev then return false end
  return (sev == FLAG_SUBTYPES.SEMAFORO_ROJO or
          sev == FLAG_SUBTYPES.SEMAFORO_VERDE or
          sev == FLAG_SUBTYPES.SEMAFORO_APAGADO)
end

local function isPersistentFlag(sev)
  return (sev == FLAG_SUBTYPES.YELLOW or
          sev == FLAG_SUBTYPES.RED or
          sev == FLAG_SUBTYPES.PACE_CAR or
          sev == FLAG_SUBTYPES.VSC_START or
          sev == FLAG_SUBTYPES.FCY_START or
          sev == FLAG_SUBTYPES.VUELTA_PREVIA)
end

-- Variables de estado y upvalues declarados al inicio
local activeNotifications = {}
local sessionLog = {}
local MAX_LOG_ENTRIES = 1000
local myDriverName = ""
local onMessageCallback = nil
local ledgerSummaryProvider = nil

local lastProcessedKey = ""
local lastProcessedTime = 0
local lastSentChatKey = ""
local lastSentChatTime = 0

local peerEventHandler = nil
local serverEventHandler = nil
local syncEventHandler = nil
local serverSyncEventHandler = nil
local serverStartCmdHandler = nil

local serverScriptActive = false
local serverHeartbeatTick = 0
local lastHeartbeatAt = nil
local HB_STALE_AFTER_SEC = 4.0

local syncRequested = false
local serverSyncRequested = false
local serverSyncWindowUntil = 0
local warmupTimer = 0

local function formatTimestamp()
  local ok, ts = pcall(function() return os.date("%H:%M:%S") end)
  return (ok and ts) or "00:00:00"
end

local function formatSessionTime()
  local sec = nil
  pcall(function()
    local sim = ac.getSim()
    if sim and sim.sessionTimeLeft and sim.sessionTimeLeft >= 0 then
      sec = sim.sessionTimeLeft
    end
  end)
  if sec == nil then sec = os.clock() end
  local total = math.max(0, math.floor(sec))
  local m = math.floor(total / 60)
  local s = total % 60
  return string.format("%02d:%02d", m, s)
end

local function resolveTargetMeta(target)
  local lap = 0
  local steamId = ""
  pcall(function()
    local sim = ac.getSim()
    if not sim or not sim.carsCount then return end
    if target and target ~= "" and target ~= "TODOS" and target ~= "SESION" then
      for i = 0, sim.carsCount - 1 do
        if ac.getDriverName(i) == target then
          local c = ac.getCar(i)
          if c and c.lapCount then lap = c.lapCount end
          if ac.getDriverSteamID then
            steamId = tostring(ac.getDriverSteamID(i) or "")
          end
          return
        end
      end
    end
    -- Fallback: vuelta del puntero o del auto local
    local bestPos = math.huge
    for i = 0, sim.carsCount - 1 do
      local c = ac.getCar(i)
      if c and c.isConnected ~= false and c.lapCount then
        local pos = c.racePosition or 0
        if pos > 0 and pos < bestPos then
          bestPos = pos
          lap = c.lapCount
        end
      end
    end
    if lap == 0 then
      local c0 = ac.getCar(0)
      if c0 and c0.lapCount then lap = c0.lapCount end
    end
  end)
  return lap, steamId
end

local function getTypeLabel(msgType)
  if msgType == EVENT_TYPES.FLAG then return "BANDERA"
  elseif msgType == EVENT_TYPES.PENALTY then return "SANCION"
  elseif msgType == EVENT_TYPES.INFO then return "AVISO"
  elseif msgType == EVENT_TYPES.SYSTEM then return "SISTEMA"
  elseif msgType == EVENT_TYPES.CLEAR then return "LIMPIEZA"
  elseif msgType == EVENT_TYPES.FORMATION then return "FORMACION"
  end
  return "EVENTO"
end

local function addLogEntry(msgType, severity, target, text, speedLimit, silent, issuer)
  local lap, steamId = resolveTargetMeta(target)
  local resolvedIssuer = issuer
  if not resolvedIssuer or resolvedIssuer == "" then
    resolvedIssuer = "DIRECCION"
  end
  local entry = {
    time        = formatTimestamp(),
    sessionTime = formatSessionTime(),
    clock       = os.clock(),
    lap         = lap,
    type        = msgType,
    typeLabel   = getTypeLabel(msgType),
    severity    = severity or 0,
    issuer      = resolvedIssuer,
    target      = target or "TODOS",
    steamId     = steamId,
    text        = text or "",
    speedLimit  = speedLimit or 0,
    silent      = silent == true,
  }
  table.insert(sessionLog, 1, entry)
  if #sessionLog > MAX_LOG_ENTRIES then
    table.remove(sessionLog)
  end
end

local function addSessionMarker(sessionName)
  addLogEntry(EVENT_TYPES.SYSTEM, 0, "SESION", "--- INICIO DE SESION: " .. tostring(sessionName or "PISTA") .. " ---", 0, true, "SISTEMA")
end

local function sanitizeFileSegment(str, fallback)
  local s = tostring(str or ""):gsub("[^%w_%-]", "_")
  s = s:gsub("_+", "_"):gsub("^_+", ""):gsub("_+$", "")
  if s == "" then return fallback or "file" end
  return s
end

local function escapeCsvField(val)
  local s = tostring(val or ""):gsub("[\r\n]", " ")
  if s:match("^[=+%-@\t]") then
    s = "'" .. s
  end
  return s:gsub('"', '""')
end

-- Exportar el Log de Comisariato a logs/ en formato .txt o .csv
local function exportLog(format)
  format = (format == "csv") and "csv" or "txt"
  local stamp = os.date("%Y%m%d_%H%M%S")
  local trackId = "track"
  pcall(function() trackId = ac.getTrackID() or "track" end)
  local safeTag   = sanitizeFileSegment(profile.shortTag, "RCA")
  local safeTrack = sanitizeFileSegment(trackId, "track")
  local fileName = string.format("%s_RaceControl_%s_%s.%s", safeTag, safeTrack, stamp, format)
  local fullPath = (__dirname or ".") .. "/logs/" .. fileName

  local f, err = io.open(fullPath, "w")
  if not f then
    return false, "No se pudo crear archivo: " .. tostring(err)
  end

  if format == "csv" then
    f:write("Hora,Vuelta,TiempoSesion,Tipo,Emisor,Destino,SteamID,LimiteKmH,Mensaje\n")
    for i = #sessionLog, 1, -1 do
      local e = sessionLog[i]
      local cleanTxt = escapeCsvField(e.text or "")
      local cleanTgt = escapeCsvField(e.target or "TODOS")
      local cleanIss = escapeCsvField(e.issuer or "SISTEMA")
      local cleanSid = escapeCsvField(e.steamId or "")
      f:write(string.format('"%s",%d,"%s","%s","%s","%s","%s",%d,"%s"\n',
        escapeCsvField(e.time), e.lap or 0, escapeCsvField(e.sessionTime or "00:00"),
        escapeCsvField(e.typeLabel), cleanIss, cleanTgt, cleanSid, e.speedLimit or 0, cleanTxt))
    end
  else
    f:write("========================================================================\n")
    f:write(string.format("  %s - REPORTE OFICIAL DE DIRECCION DE CARRERA\n", profile.leagueNameUpper))
    f:write(string.format("  Circuito: %s  |  Fecha: %s\n", safeTrack, os.date("%Y-%m-%d %H:%M:%S")))
    f:write("========================================================================\n\n")
    for i = #sessionLog, 1, -1 do
      local e = sessionLog[i]
      local limStr = (e.speedLimit and e.speedLimit > 0) and string.format(" [MAX %d km/h]", e.speedLimit) or ""
      local sidStr = (e.steamId and e.steamId ~= "") and (" (" .. e.steamId .. ")") or ""
      f:write(string.format("[%s] [V%02d | %s] [%-8s] [%-14s -> %-16s%s] %s%s\n",
        e.time, e.lap or 0, e.sessionTime or "00:00", e.typeLabel,
        e.issuer or "SISTEMA", e.target or "TODOS", sidStr, e.text or "", limStr))
    end

    if ledgerSummaryProvider then
      local okL, summaries = pcall(ledgerSummaryProvider)
      if okL and summaries and #summaries > 0 then
        f:write("\n------------------------------------------------------------------------\n")
        f:write("  RESUMEN DE SANCIONES ACUMULADAS POR PILOTO\n")
        f:write("------------------------------------------------------------------------\n")
        for _, s in ipairs(summaries) do
          local parts = {}
          if s.totalTimeSec > 0 then table.insert(parts, string.format("+%ds", s.totalTimeSec)) end
          if s.pendingDT > 0 then table.insert(parts, string.format("DT pend: %d", s.pendingDT)) end
          if s.pendingSG > 0 then table.insert(parts, string.format("S&G pend: %d", s.pendingSG)) end
          if s.servedCount > 0 then table.insert(parts, string.format("Cumplidas: %d", s.servedCount)) end
          if s.investigatingCount > 0 then table.insert(parts, string.format("En inv: %d", s.investigatingCount)) end
          if (s.warningsCount or 0) > 0 then table.insert(parts, string.format("Adv: %d", s.warningsCount)) end
          if s.dq then table.insert(parts, "DQ") end
          if #parts > 0 then
            local sid = (s.steamId and s.steamId ~= "") and (" (" .. s.steamId .. ")") or ""
            f:write(string.format("  %-20s%s : %s\n", s.driver, sid, table.concat(parts, " | ")))
          end
        end
      end
    end
  end

  f:close()
  ac.log("[RCA_Log] Reporte exportado: " .. fullPath)
  return true, fileName
end

local function playAudioForMessage(msgType, severity)
  if msgType == EVENT_TYPES.PENALTY then
    audio.play('penalty.wav', 1.0, "penalties")
    return
  end

  if msgType == EVENT_TYPES.FLAG then
    if severity == FLAG_SUBTYPES.PACE_CAR or severity == FLAG_SUBTYPES.ALERT then
      audio.play('as.wav', 1.0, "flags")
    elseif severity == FLAG_SUBTYPES.PACE_CAR_END then
      audio.play('safety_car_this_lap.wav', 1.0, "flags")
    elseif severity == FLAG_SUBTYPES.SEMAFORO_ROJO then
      audio.play('beep_red_light.wav', 0.08, "start_lights")
    elseif severity == FLAG_SUBTYPES.GREEN then
      audio.play('green_flag.wav', 0.30, "flags")
    elseif severity == FLAG_SUBTYPES.VUELTA_PREVIA then
      audio.play('vuelta_previa.wav', 1.0, "flags")
    elseif severity == FLAG_SUBTYPES.VSC_START or severity == FLAG_SUBTYPES.FCY_START then
      audio.play('vsc_start.wav', 0.30, "vsc_fcy")
    elseif severity == FLAG_SUBTYPES.VSC_END or severity == FLAG_SUBTYPES.FCY_END then
      audio.play('vsc_ending.wav', 0.25, "vsc_fcy")
    end
  end
end

local function logStewardAlert(target, text, speedLimit)
  addLogEntry(EVENT_TYPES.SYSTEM, 0, target or "TODOS", text or "", speedLimit or 0, true, "SISTEMA")
end

local function setLedgerProvider(fn)
  ledgerSummaryProvider = fn
end

local function processMessage(data, silent, issuer)
  if not data or not data.messageType then return end

  local msgType    = tonumber(data.messageType) or 0
  local severity   = tonumber(data.severity) or 0
  local target     = data.targetDriver or "TODOS"
  local msgTxt     = data.messageText or ""
  local speedLimit = tonumber(data.speedLimit) or 0

  local isForMe = (target == "TODOS" or
                   target == myDriverName or
                   msgType == EVENT_TYPES.FLAG or
                   msgType == EVENT_TYPES.SYSTEM or
                   msgType == EVENT_TYPES.CLEAR)

  local now = os.clock()
  local dedupKey = string.format("%d|%d|%s|%s|%d", msgType, severity, target, msgTxt, speedLimit)
  if (now - lastProcessedTime) < 0.40 and dedupKey == lastProcessedKey then
    return
  end
  lastProcessedKey = dedupKey
  lastProcessedTime = now

  local isSemaforo = (msgType == EVENT_TYPES.FLAG and isSemaforoSubtype(severity))
  if msgType ~= EVENT_TYPES.CLEAR and not isSemaforo and #msgTxt == 0 then
    return
  end

  if msgType == EVENT_TYPES.CLEAR then
    if severity == 1 then
      for i = #activeNotifications, 1, -1 do
        if activeNotifications[i].type == EVENT_TYPES.FLAG then
          table.remove(activeNotifications, i)
        end
      end
    else
      activeNotifications = {}
    end
    audio.stop()
    if not silent then
      addLogEntry(msgType, severity, "TODOS", "Banderas / Pantalla limpiada", 0, false, issuer)
    end
    if onMessageCallback then onMessageCallback({ type = msgType, severity = severity, text = "" }) end
    return
  end

  if not silent and (isForMe or auth.isAuthorized()) then
    addLogEntry(msgType, severity, target, msgTxt, speedLimit, false, issuer)
  end

  if not isForMe then return end

  if msgType == EVENT_TYPES.FLAG then
    for i = #activeNotifications, 1, -1 do
      if activeNotifications[i].type == EVENT_TYPES.FLAG then
        table.remove(activeNotifications, i)
      end
    end
  elseif msgType == EVENT_TYPES.FORMATION then
    for i = #activeNotifications, 1, -1 do
      if activeNotifications[i].type == EVENT_TYPES.FORMATION then
        table.remove(activeNotifications, i)
      end
    end
  end

  if not silent then
    playAudioForMessage(msgType, severity)
  end

  local message = {
    type         = msgType,
    target       = target,
    text         = msgTxt,
    severity     = severity,
    speedLimit   = speedLimit,
    timeReceived = now - math.max(0, tonumber(data.elapsedSec) or 0),
  }

  table.insert(activeNotifications, message)

  if onMessageCallback then
    onMessageCallback(message)
  end
end

local function getActiveFlagNotification()
  for i = #activeNotifications, 1, -1 do
    if activeNotifications[i].type == EVENT_TYPES.FLAG then
      return activeNotifications[i]
    end
  end
  return nil
end

local function getActiveSemaforoNotification()
  for i = #activeNotifications, 1, -1 do
    local n = activeNotifications[i]
    if n.type == EVENT_TYPES.FLAG and isSemaforoSubtype(n.severity) then
      return n
    end
  end
  return nil
end

local function sendMessage(messageType, targetDriver, messageText, severity, speedLimit)
  if not auth.isAuthorized() then
    if ac and ac.warn then ac.warn("[RCA_Events] Emisión bloqueada: usuario no autorizado") end
    return false
  end

  messageType  = messageType or EVENT_TYPES.INFO
  severity     = severity or 0
  targetDriver = tostring(targetDriver or "TODOS"):gsub("|", "/")
  messageText  = tostring(messageText or ""):gsub("[\r\n]", " ")
  speedLimit   = speedLimit or 0

  local packet = {
    messageType  = messageType,
    targetDriver = targetDriver,
    messageText  = messageText,
    severity     = severity,
    speedLimit   = speedLimit,
  }

  lastSentChatKey  = string.format("%d|%d|%s|%s", messageType, severity, targetDriver, messageText)
  lastSentChatTime = os.clock()

  processMessage(packet, false, myDriverName ~= "" and myDriverName or "COMISARIO")

  local okP, errP = pcall(function() if peerEventHandler then peerEventHandler(packet) end end)
  if not okP and ac and ac.warn then ac.warn("[RCA_Events] Error enviando peerEvent: " .. tostring(errP)) end

  local okS, errS = pcall(function() if serverEventHandler then serverEventHandler(packet) end end)
  if not okS and ac and ac.warn then ac.warn("[RCA_Events] Error enviando serverEvent: " .. tostring(errS)) end

  local sim = ac.getSim()
  if sim and sim.isOnlineRace and profile.security.allowChatFallback and not serverScriptActive then
    local okC, errC = pcall(function()
      local chatPayload = string.format("#RCA_RC#%d|%d|%d|%s|%s",
        messageType, severity, speedLimit, targetDriver, messageText)
      ac.sendChatMessage(chatPayload)
    end)
    if not okC and ac and ac.warn then ac.warn("[RCA_Events] Error enviando chat fallback: " .. tostring(errC)) end
  end

  return true
end

local function init(callback)
  onMessageCallback = callback
  myDriverName = ac.getDriverName(0) or "Piloto"

  pcall(function()
    ac.OnlineEvent({
      ac.StructItem.key("rcaHB"),
      active = ac.StructItem.byte(),
      tick   = ac.StructItem.uint32(),
    }, function(_, data)
      serverScriptActive = (data.active == 1)
      serverHeartbeatTick = data.tick or 0
      lastHeartbeatAt = os.clock()
    end, ac.SharedNamespace.ServerScript)
  end)

  local function makeRCStruct(keyStr)
    return {
      ac.StructItem.key(keyStr),
      messageType  = ac.StructItem.byte(),
      targetDriver = ac.StructItem.string(40),
      messageText  = ac.StructItem.string(120),
      severity     = ac.StructItem.byte(),
      speedLimit   = ac.StructItem.byte(),
    }
  end

  pcall(function()
    peerEventHandler = ac.OnlineEvent(makeRCStruct("rcaRC_v3"), function(sender, data)
      -- Si hay ServerScript activo, rechazar eventos P2P no autoritativos
      if serverScriptActive then return end
      if not auth.isRemoteSenderAuthorized(sender) then
        if ac and ac.warn then ac.warn("[RCA_Security] Evento P2P rechazado: emisor no autorizado") end
        return
      end
      local remoteIssuer = (sender and sender.index and ac.getDriverName(sender.index)) or "DIRECCION"
      processMessage(data, false, remoteIssuer)
    end)
  end)

  pcall(function()
    serverEventHandler = ac.OnlineEvent(makeRCStruct("rcaRC"), function(_, data)
      processMessage(data, false, "SERVIDOR")
    end, ac.SharedNamespace.ServerScript)
  end)

  -- Sync completo de late-joiners desde ServerScript (bandera + tiempo transcurrido + sanciones activas)
  pcall(function()
    serverSyncEventHandler = ac.OnlineEvent({
      ac.StructItem.key("rcaSrvSync"),
      isRequest    = ac.StructItem.byte(),
      messageType  = ac.StructItem.byte(),
      severity     = ac.StructItem.byte(),
      speedLimit   = ac.StructItem.byte(),
      elapsedSec   = ac.StructItem.uint16(),
      targetDriver = ac.StructItem.string(40),
      messageText  = ac.StructItem.string(120),
    }, function(_, data)
      if not data or data.isRequest == 1 then return end
      -- Solo aceptar paquetes de sync durante la ventana inicial de conexión de este cliente
      if os.clock() > serverSyncWindowUntil then return end
      if data.messageType == EVENT_TYPES.FLAG and isPersistentFlag(data.severity) then
        if not getActiveFlagNotification() then
          processMessage({
            messageType  = data.messageType,
            severity     = data.severity,
            speedLimit   = data.speedLimit or 0,
            elapsedSec   = data.elapsedSec or 0,
            targetDriver = data.targetDriver or "TODOS",
            messageText  = data.messageText or "",
          }, true, "SERVIDOR")
        end
      elseif data.messageType == EVENT_TYPES.PENALTY then
        processMessage({
          messageType  = data.messageType,
          severity     = data.severity or 0,
          speedLimit   = data.speedLimit or 0,
          targetDriver = data.targetDriver or "TODOS",
          messageText  = data.messageText or "",
        }, true, "SERVIDOR")
      end
    end, ac.SharedNamespace.ServerScript)
  end)

  -- Comando de semáforo de largada delegado al ServerScript (cuando está activo)
  pcall(function()
    serverStartCmdHandler = ac.OnlineEvent({
      ac.StructItem.key("rcaStartCmd"),
      action = ac.StructItem.byte(), -- 1 = START, 2 = ABORT
    }, function() end, ac.SharedNamespace.ServerScript)
  end)

  pcall(function()
    syncEventHandler = ac.OnlineEvent({
      ac.StructItem.key("rcaSync_v3"),
      isRequest   = ac.StructItem.byte(),
      messageType = ac.StructItem.byte(),
      severity    = ac.StructItem.byte(),
      speedLimit  = ac.StructItem.byte(),
      messageText = ac.StructItem.string(120),
    }, function(sender, data)
      if not data then return end
      if data.isRequest == 1 then
        if auth.isAuthorized() then
          local activeFlag = getActiveFlagNotification()
          if activeFlag and isPersistentFlag(activeFlag.severity) then
            pcall(function()
              syncEventHandler({
                isRequest   = 0,
                messageType = activeFlag.type,
                severity    = activeFlag.severity,
                speedLimit  = activeFlag.speedLimit or 0,
                messageText = activeFlag.text or "",
              })
            end)
          end
        end
      else
        if serverScriptActive then return end
        if not auth.isRemoteSenderAuthorized(sender) then
          if ac and ac.warn then ac.warn("[RCA_Security] Respuesta Sync P2P rechazada: emisor no autorizado") end
          return
        end
        if not getActiveFlagNotification() and data.messageType == EVENT_TYPES.FLAG and isPersistentFlag(data.severity) then
          processMessage({
            messageType  = data.messageType,
            severity     = data.severity,
            speedLimit   = data.speedLimit or 0,
            targetDriver = "TODOS",
            messageText  = data.messageText or "",
          }, true)
        end
      end
    end)
  end)

  ac.onChatMessage(function(message, senderParam)
    if not message then return false end
    if string.find(message, "#RCA_RC#", 1, true) then
      -- El canal de chat está deshabilitado por defecto y siempre deshabilitado cuando hay ServerScript
      if serverScriptActive or not profile.security.allowChatFallback then
        return true
      end
      if not auth.isRemoteSenderAuthorized(senderParam) then
        if ac and ac.warn then ac.warn("[RCA_Security] Mensaje #RCA_RC# por chat rechazado: emisor no autorizado") end
        return true
      end
      local raw = message:match("#RCA_RC#(.*)")
      if raw then
        local mType, mSev, mLim, mTarget, mText = raw:match("^(%d+)|(%d+)|(%d+)|([^|]*)|(.*)$")
        if not mType then
          mLim = "0"
          mType, mSev, mTarget, mText = raw:match("^(%d+)|(%d+)|([^|]*)|(.*)$")
        end

        if mType then
          local isOwn = (senderParam == nil or senderParam == 0)
          if type(senderParam) == "string" and senderParam == myDriverName then
            isOwn = true
          elseif type(senderParam) == "number" and (senderParam == 0 or ac.getDriverName(senderParam) == myDriverName) then
            isOwn = true
          end
          local key = string.format("%s|%s|%s|%s", mType, mSev, mTarget or "", mText or "")
          if key == lastSentChatKey and (os.clock() - lastSentChatTime) < 2.5 then
            isOwn = true
          end
          if isOwn then return true end

          processMessage({
            messageType  = tonumber(mType),
            severity     = tonumber(mSev) or 0,
            speedLimit   = tonumber(mLim) or 0,
            targetDriver = mTarget or "TODOS",
            messageText  = mText or "",
          }, false)
          return true
        end
      end
    end
    return false
  end)
end

local function update(dt)
  if lastHeartbeatAt and (os.clock() - lastHeartbeatAt) > HB_STALE_AFTER_SEC then
    serverScriptActive = false
  end

  if serverScriptActive and not serverSyncRequested and serverSyncEventHandler then
    serverSyncRequested = true
    serverSyncWindowUntil = os.clock() + 4.0
    pcall(function()
      serverSyncEventHandler({
        isRequest = 1, messageType = 0, severity = 0, speedLimit = 0, elapsedSec = 0, targetDriver = "", messageText = "",
      })
    end)
  end

  if not syncRequested then
    warmupTimer = warmupTimer + dt
    if warmupTimer >= 2.5 then
      syncRequested = true
      local sim = ac.getSim()
      if sim and sim.isOnlineRace and not serverScriptActive and syncEventHandler then
        pcall(function()
          syncEventHandler({
            isRequest = 1, messageType = 0, severity = 0, speedLimit = 0, messageText = "",
          })
        end)
      end
    end
  end
end

local function sendServerStartCommand(action)
  if not auth.isAuthorized() then return false end
  if not serverScriptActive or not serverStartCmdHandler then return false end
  local ok = pcall(function()
    serverStartCmdHandler({ action = action })
  end)
  return ok
end

local function clearNotification(index)
  if activeNotifications[index] then
    table.remove(activeNotifications, index)
  end
end

local function clearAllNotifications()
  activeNotifications = {}
  audio.stop()
end

local function resetForNewSession(sessionName)
  clearAllNotifications()
  syncRequested = false
  serverSyncRequested = false
  serverSyncWindowUntil = 0
  warmupTimer = 0
  addSessionMarker(sessionName)
end

return {
  init = init,
  update = update,
  sendMessage = sendMessage,
  sendServerStartCommand = sendServerStartCommand,
  processMessage = processMessage,
  getActiveNotifications = function() return activeNotifications end,
  getActiveFlagNotification = getActiveFlagNotification,
  getActiveSemaforoNotification = getActiveSemaforoNotification,
  getSessionLog = function() return sessionLog end,
  clearSessionLog = function() sessionLog = {} end,
  logStewardAlert = logStewardAlert,
  setLedgerProvider = setLedgerProvider,
  exportLog = exportLog,
  clearNotification = clearNotification,
  clearAllNotifications = clearAllNotifications,
  resetForNewSession = resetForNewSession,
  isServerScriptActive = function() return serverScriptActive end,
  getServerHeartbeatTick = function() return serverHeartbeatTick end,
  EVENT_TYPES = EVENT_TYPES,
  FLAG_SUBTYPES = FLAG_SUBTYPES,
  isSemaforoSubtype = isSemaforoSubtype,
  isPersistentFlag = isPersistentFlag,
}
