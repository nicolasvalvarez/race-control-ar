-- Race Control Argentina (@race_control_ar) - v0.1.0
-- Estado Central de Carrera: Banderas, VSC/FCY, Safety Car Físico y Semáforo Clásico 3 Estados

local profile = require('core.profile')
local storage = require('core.storage')
local auth    = require('core.auth')
local events  = require('core.events')

local cfg = storage.data
local EVENT_TYPES = events.EVENT_TYPES
local FLAG_SUBTYPES = events.FLAG_SUBTYPES

-- ── SECUENCIA AUTOMÁTICA DE LARGADA (SEMÁFORO CLÁSICO 3 ESTADOS) ─────
local startSequence = {
  active           = false,
  timer            = 0,
  step             = 0, -- 1=Apagado, 2=Rojo, 3=Verde
  redDelay         = profile.startLights.offDuration or 3.0,
  randomGreenDelay = 3.0,
  greenDuration    = profile.startLights.greenDuration or 5.0,
}

local function startAutomatedSequence()
  pcall(function()
    math.randomseed(os.time() + math.floor(os.clock() * 1000))
    math.random(); math.random()
  end)

  local minR = profile.startLights.redMin or 2.0
  local maxR = profile.startLights.redMax or 4.5
  startSequence.active           = true
  startSequence.timer            = 0
  startSequence.step             = 1
  startSequence.redDelay         = profile.startLights.offDuration or 3.0
  startSequence.randomGreenDelay = minR + (math.random() * math.max(0.5, maxR - minR))
  startSequence.greenDuration    = profile.startLights.greenDuration or 5.0

  events.sendMessage(EVENT_TYPES.FLAG, "TODOS", "SEMAFORO EN POSICION - PREPARARSE PARA LARGADA", FLAG_SUBTYPES.SEMAFORO_APAGADO)
end

local function abortStartSequence()
  if startSequence.active then
    startSequence.active = false
    startSequence.step = 0
    events.sendMessage(EVENT_TYPES.CLEAR, "TODOS", "", 1)
  end
end

local function cancelStartSequenceSilent()
  startSequence.active = false
  startSequence.step = 0
end

local function updateStartSequence(dt)
  if not startSequence.active then return end
  startSequence.timer = startSequence.timer + dt

  if startSequence.step == 1 and startSequence.timer >= startSequence.redDelay then
    events.sendMessage(EVENT_TYPES.FLAG, "TODOS", "SEMAFORO ROJO - ATENTOS A LA LARGADA", FLAG_SUBTYPES.SEMAFORO_ROJO)
    startSequence.step = 2
  elseif startSequence.step == 2 and startSequence.timer >= (startSequence.redDelay + startSequence.randomGreenDelay) then
    events.sendMessage(EVENT_TYPES.FLAG, "TODOS", "¡¡LARGADA!! ¡¡VERDE, VERDE, VERDE!!", FLAG_SUBTYPES.SEMAFORO_VERDE)
    startSequence.step = 3
  elseif startSequence.step == 3 and startSequence.timer >= (startSequence.redDelay + startSequence.randomGreenDelay + startSequence.greenDuration) then
    events.sendMessage(EVENT_TYPES.CLEAR, "TODOS", "", 1)
    startSequence.active = false
    startSequence.step = 0
  end
end

-- ── ESTADO DE SAFETY CAR FÍSICO ──────────────────────────────────────
local sc = {
  active                = false,
  designatedDriverIndex = 0,
  currentRunLaps        = 0,
  totalDeployments      = 0,
  totalLaps             = 0,
  lastProgress          = 0,
  lastActionMsg         = "",
  lastActionTime        = 0,
}

local function setSCFeedback(msg)
  sc.lastActionMsg = msg
  sc.lastActionTime = os.clock()
end

local function isCarSafetyCar(carIdx)
  local ok, res = pcall(function()
    local idx = carIdx or 0
    local carId   = string.lower(ac.getCarID(idx) or "")
    local carName = string.lower(ac.getCarName(idx) or "")
    local skin    = string.lower(ac.getCarSkinID(idx) or "")
    for _, kw in ipairs(profile.safetyCarIds) do
      if carId == kw or carId:find(kw, 1, true) or carName:find(kw, 1, true) or skin:find(kw, 1, true) then
        return true
      end
    end
    return false
  end)
  return ok and res or false
end

local function deploySC()
  cancelStartSequenceSilent()
  sc.active = true
  sc.totalDeployments = sc.totalDeployments + 1
  sc.currentRunLaps = 0
  local car = ac.getCar(sc.designatedDriverIndex)
  if car then sc.lastProgress = (car.splinePosition or 0) % 1.0 end
  events.sendMessage(EVENT_TYPES.FLAG, "TODOS", "SAFETY CAR EN PISTA - REDUCIR VELOCIDAD", FLAG_SUBTYPES.PACE_CAR)
  setSCFeedback("Safety Car desplegado | Audio emitido")
end

local function recallSC()
  events.sendMessage(EVENT_TYPES.FLAG, "TODOS", "SAFETY CAR ENTRA EN ESTA VUELTA", FLAG_SUBTYPES.PACE_CAR_END)
  setSCFeedback("SC Entra Esta Vuelta | Audio emitido")
end

local function relaunchGreen()
  cancelStartSequenceSilent()
  sc.active = false
  events.sendMessage(EVENT_TYPES.FLAG, "TODOS", "BANDERA VERDE - PISTA LIBRE", FLAG_SUBTYPES.GREEN)
  setSCFeedback("Relanzamiento con Bandera Verde")
end

local function deactivateSC()
  cancelStartSequenceSilent()
  sc.active = false
  events.sendMessage(EVENT_TYPES.CLEAR, "TODOS", "", 1)
  setSCFeedback("Safety Car desactivado y pantalla limpia")
end

local function triggerPreLap()
  cancelStartSequenceSilent()
  events.sendMessage(EVENT_TYPES.FLAG, "TODOS", "VUELTA PREVIA - MANTENER FILA", FLAG_SUBTYPES.VUELTA_PREVIA)
  setSCFeedback("Vuelta Previa activada")
end

local function triggerAlert()
  events.sendMessage(EVENT_TYPES.FLAG, "TODOS", "ATENCION - AVISO DE DIRECCION DE CARRERA", FLAG_SUBTYPES.ALERT)
  setSCFeedback("Alerta sonora emitida")
end

-- ── BANDERAS Y NEUTRALIZACIONES SINCRONIZADAS ────────────────────────
local function getActiveFlagSeverity()
  local f = events.getActiveFlagNotification()
  return f and f.severity or nil
end

local function toggleQuickFlag(flagType)
  cancelStartSequenceSilent()
  local cur = getActiveFlagSeverity()
  if flagType == "GREEN" then
    if cur == FLAG_SUBTYPES.GREEN then
      events.sendMessage(EVENT_TYPES.CLEAR, "TODOS", "", 1)
      return "Bandera Verde retirada"
    else
      sc.active = false
      events.sendMessage(EVENT_TYPES.FLAG, "TODOS", "BANDERA VERDE - PISTA LIBRE", FLAG_SUBTYPES.GREEN)
      return "Bandera Verde emitida"
    end
  elseif flagType == "YELLOW" then
    if cur == FLAG_SUBTYPES.YELLOW then
      events.sendMessage(EVENT_TYPES.CLEAR, "TODOS", "", 1)
      return "Bandera Amarilla retirada"
    else
      events.sendMessage(EVENT_TYPES.FLAG, "TODOS", "BANDERA AMARILLA - PRECAUCION", FLAG_SUBTYPES.YELLOW)
      return "Bandera Amarilla emitida"
    end
  elseif flagType == "RED" then
    if cur == FLAG_SUBTYPES.RED then
      events.sendMessage(EVENT_TYPES.CLEAR, "TODOS", "", 1)
      return "Bandera Roja retirada"
    else
      sc.active = false
      events.sendMessage(EVENT_TYPES.FLAG, "TODOS", "BANDERA ROJA - DETENERSE EN BOXES", FLAG_SUBTYPES.RED)
      return "Bandera Roja emitida"
    end
  end
  return ""
end

local function toggleVSC()
  cancelStartSequenceSilent()
  local cur = getActiveFlagSeverity()
  if cur == FLAG_SUBTYPES.VSC_START then
    events.sendMessage(EVENT_TYPES.FLAG, "TODOS", "VIRTUAL SAFETY CAR TERMINANDO - ATENTOS A VERDE", FLAG_SUBTYPES.VSC_END, 0)
    return "Fin de VSC emitido"
  else
    local lim = math.floor(cfg.vscSpeedLimit or 80)
    events.sendMessage(EVENT_TYPES.FLAG, "TODOS",
      string.format("VIRTUAL SAFETY CAR - VELOCIDAD MAXIMA %d KM/H", lim),
      FLAG_SUBTYPES.VSC_START, lim)
    return string.format("VSC activado (Max %d km/h)", lim)
  end
end

local function toggleFCY()
  cancelStartSequenceSilent()
  local cur = getActiveFlagSeverity()
  if cur == FLAG_SUBTYPES.FCY_START then
    events.sendMessage(EVENT_TYPES.FLAG, "TODOS", "FULL COURSE YELLOW TERMINANDO", FLAG_SUBTYPES.FCY_END, 0)
    return "Fin de FCY emitido"
  else
    local lim = math.floor(cfg.fcySpeedLimit or 80)
    events.sendMessage(EVENT_TYPES.FLAG, "TODOS",
      string.format("FULL COURSE YELLOW - VELOCIDAD MAXIMA %d KM/H", lim),
      FLAG_SUBTYPES.FCY_START, lim)
    return string.format("FCY activado (Max %d km/h)", lim)
  end
end

local function sendServerCommand(cmdString)
  if not auth.isAuthorized() then
    if ac and ac.warn then ac.warn("[RCA_ServerCmd] Comando bloqueado: usuario no autorizado") end
    return false
  end
  if not cmdString or #cmdString == 0 then return false end
  local ok, err = pcall(function() ac.sendChatMessage(cmdString) end)
  if ok then
    ac.log("[RCA_ServerCmd] Enviado: " .. cmdString)
  elseif ac and ac.warn then
    ac.warn("[RCA_ServerCmd] Error enviando comando: " .. tostring(err))
  end
  return ok
end

local function resetForNewSession()
  cancelStartSequenceSilent()
  sc.active = false
  sc.currentRunLaps = 0
  sc.totalDeployments = 0
  sc.totalLaps = 0
  sc.lastProgress = 0
end

local function update(dt)
  updateStartSequence(dt)

  local activeSev = getActiveFlagSeverity()
  if activeSev == FLAG_SUBTYPES.PACE_CAR then
    sc.active = true
  elseif activeSev == FLAG_SUBTYPES.GREEN or activeSev == FLAG_SUBTYPES.RED or activeSev == nil then
    sc.active = false
  end

  if sc.active then
    local car = ac.getCar(sc.designatedDriverIndex)
    if car and car.isConnected ~= false then
      local currentProgress = (car.splinePosition or 0) % 1.0
      if sc.lastProgress > 0.85 and currentProgress < 0.15 then
        sc.currentRunLaps = sc.currentRunLaps + 1
        sc.totalLaps = sc.totalLaps + 1
      end
      sc.lastProgress = currentProgress
    end
  end
end

return {
  update = update,
  startSequence = startSequence,
  startAutomatedSequence = startAutomatedSequence,
  abortStartSequence = abortStartSequence,
  cancelStartSequenceSilent = cancelStartSequenceSilent,
  sc = sc,
  isCarSafetyCar = isCarSafetyCar,
  deploySC = deploySC,
  recallSC = recallSC,
  relaunchGreen = relaunchGreen,
  deactivateSC = deactivateSC,
  triggerPreLap = triggerPreLap,
  triggerAlert = triggerAlert,
  getActiveFlagSeverity = getActiveFlagSeverity,
  toggleQuickFlag = toggleQuickFlag,
  toggleVSC = toggleVSC,
  toggleFCY = toggleFCY,
  sendServerCommand = sendServerCommand,
  resetForNewSession = resetForNewSession,
}
