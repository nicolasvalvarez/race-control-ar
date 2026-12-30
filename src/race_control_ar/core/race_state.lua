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
  if not auth.isAuthorized() then return false end
  -- Si hay ServerScript autoritativo conectado, delegar el timer al servidor (cero jitter)
  if events.isServerScriptActive() and events.sendServerStartCommand(1) then
    startSequence.active = false
    startSequence.step = 0
    return true
  end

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
  return true
end

local function abortStartSequence()
  if events.isServerScriptActive() and events.sendServerStartCommand(2) then
    startSequence.active = false
    startSequence.step = 0
    return
  end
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
  manualSelection       = false,
  autoDetected          = false,
  detectTimer           = 0,
  currentRunLaps        = 0,
  totalDeployments      = 0,
  totalLaps             = 0,
  lastProgress          = 0,
  lastActionMsg         = "",
  lastActionTime        = 0,
}

-- ── COUNTDOWN OPCIONAL DE VSC/FCY ENDING -> BANDERA VERDE ────────────
local endingSequence = {
  active   = false,
  mode     = nil, -- "VSC" | "FCY"
  timer    = 0,
  duration = 0,
}

local function cancelEndingSequenceSilent()
  endingSequence.active = false
  endingSequence.mode = nil
  endingSequence.timer = 0
  endingSequence.duration = 0
end

-- ── MONITOR DE GRACIA Y EXCESO DE VELOCIDAD EN VSC/FCY ───────────────
local neutState = {
  flagKey        = "",
  elapsed        = 0,
  cars           = {}, -- [carIndex] = { exceedSec, peakKmh, lastReportAt, lastAlertRef }
  alerts         = {}, -- últimos 20 reportes de infracción para comisarios
}

local function resetNeutralizationTimers()
  neutState.flagKey = ""
  neutState.elapsed = 0
  neutState.cars = {}
end

local function resetNeutralizationMonitor()
  resetNeutralizationTimers()
  neutState.alerts = {}
end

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
  cancelEndingSequenceSilent()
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
  cancelEndingSequenceSilent()
  sc.active = false
  events.sendMessage(EVENT_TYPES.FLAG, "TODOS", "BANDERA VERDE - PISTA LIBRE", FLAG_SUBTYPES.GREEN)
  setSCFeedback("Relanzamiento con Bandera Verde")
end

local function deactivateSC()
  cancelStartSequenceSilent()
  cancelEndingSequenceSilent()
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
  cancelEndingSequenceSilent()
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
  cancelEndingSequenceSilent()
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
  cancelEndingSequenceSilent()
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

local function startEndingCountdown(mode, customDuration)
  if not auth.isAuthorized() then
    return "Acción bloqueada: usuario no autorizado"
  end
  cancelStartSequenceSilent()
  local cur = getActiveFlagSeverity()
  local resolvedMode = mode
  if not resolvedMode then
    if cur == FLAG_SUBTYPES.VSC_START then resolvedMode = "VSC"
    elseif cur == FLAG_SUBTYPES.FCY_START then resolvedMode = "FCY"
    else return "No hay VSC ni FCY activo" end
  end
  if resolvedMode ~= "VSC" and resolvedMode ~= "FCY" then
    return "Modo de neutralización inválido"
  end

  local dur = tonumber(customDuration)
  if not dur then
    pcall(function()
      math.randomseed(os.time() + math.floor(os.clock() * 1000))
      math.random()
    end)
    local minD = profile.neutralization.endingCountdownMin or 5.0
    local maxD = profile.neutralization.endingCountdownMax or 10.0
    dur = minD + math.random() * math.max(0.0, maxD - minD)
  end

  endingSequence.active = true
  endingSequence.mode = resolvedMode
  endingSequence.timer = 0
  endingSequence.duration = math.max(1.0, dur)

  if resolvedMode == "VSC" then
    events.sendMessage(EVENT_TYPES.FLAG, "TODOS",
      string.format("VIRTUAL SAFETY CAR TERMINANDO - VERDE EN %.0FS", endingSequence.duration),
      FLAG_SUBTYPES.VSC_END, 0)
    return string.format("VSC Ending -> Verde en %.1fs", endingSequence.duration)
  else
    events.sendMessage(EVENT_TYPES.FLAG, "TODOS",
      string.format("FULL COURSE YELLOW TERMINANDO - VERDE EN %.0FS", endingSequence.duration),
      FLAG_SUBTYPES.FCY_END, 0)
    return string.format("FCY Ending -> Verde en %.1fs", endingSequence.duration)
  end
end

local function abortEndingCountdown()
  if not endingSequence.active then return "Sin countdown activo" end
  cancelEndingSequenceSilent()
  return "Countdown a Bandera Verde cancelado"
end

local function autoDetectSafetyCar()
  if sc.manualSelection then return false end
  local sim = ac.getSim()
  if not sim or not sim.carsCount or sim.carsCount <= 0 then return false end
  for i = 0, sim.carsCount - 1 do
    local car = ac.getCar(i)
    if car and car.isConnected ~= false and isCarSafetyCar(i) then
      sc.designatedDriverIndex = i
      sc.autoDetected = true
      return true
    end
  end
  return false
end

local function getSafetyCarTelemetry()
  local sim = ac.getSim()
  local scCar = ac.getCar(sc.designatedDriverIndex)
  if not sim or not scCar then
    return { hasLeader = false, packBunched = false }
  end

  local leaderIdx = nil
  local bestPos = math.huge
  for i = 0, (sim.carsCount or 1) - 1 do
    if i ~= sc.designatedDriverIndex then
      local c = ac.getCar(i)
      if c and c.isConnected ~= false and not isCarSafetyCar(i) then
        local pos = c.racePosition or 0
        if pos > 0 and pos < bestPos then
          bestPos = pos
          leaderIdx = i
        end
      end
    end
  end

  if leaderIdx == nil then
    return { hasLeader = false, packBunched = false }
  end

  local p1Car = ac.getCar(leaderIdx)
  if not p1Car then return { hasLeader = false, packBunched = false } end

  local scSpline = (scCar.splinePosition or 0) % 1.0
  local p1Spline = (p1Car.splinePosition or 0) % 1.0
  -- Distancia que le falta a P1 para alcanzar al SC (0..1)
  local gapPct = (scSpline - p1Spline) % 1.0
  if gapPct > 0.5 then gapPct = 1.0 - gapPct end

  local trackLen = sim.trackLengthM or 0
  local gapMeters = (trackLen > 0) and (gapPct * trackLen) or nil
  local packBunched
  if gapMeters ~= nil then
    packBunched = (gapMeters <= 150.0)
  else
    packBunched = (gapPct <= 0.04)
  end

  return {
    hasLeader = true,
    leaderIndex = leaderIdx,
    leaderName = ac.getDriverName(leaderIdx) or ("Piloto " .. leaderIdx),
    gapPct = gapPct,
    gapMeters = gapMeters,
    packBunched = packBunched,
  }
end

local function getNeutralizationStatus()
  local flagNotif = events.getActiveFlagNotification()
  if not flagNotif then
    return { active = false, inGrace = false, graceRemaining = 0, isOverspeed = false, speedLimit = 0 }
  end
  local sev = flagNotif.severity
  if sev ~= FLAG_SUBTYPES.VSC_START and sev ~= FLAG_SUBTYPES.FCY_START then
    return { active = false, inGrace = false, graceRemaining = 0, isOverspeed = false, speedLimit = 0 }
  end

  local lim = flagNotif.speedLimit or 0
  local grace = profile.neutralization.graceSeconds or 5.0
  local tol = profile.neutralization.speedTolerance or 2.0
  local elapsed = math.max(neutState.elapsed, os.clock() - (flagNotif.timeReceived or os.clock()))
  local graceRem = math.max(0.0, grace - elapsed)
  local inGrace = graceRem > 0.0

  local localCar = ac.getCar(0)
  local curSpd = (localCar and localCar.speedKmh) or 0
  local isOverspeed = (not inGrace) and (lim > 0) and (curSpd > (lim + tol))

  return {
    active = true,
    mode = (sev == FLAG_SUBTYPES.VSC_START) and "VSC" or "FCY",
    speedLimit = lim,
    graceRemaining = graceRem,
    inGrace = inGrace,
    currentSpeed = curSpd,
    isOverspeed = isOverspeed,
  }
end

local function updateNeutralizationMonitor(dt)
  local flagNotif = events.getActiveFlagNotification()
  if not flagNotif or
     (flagNotif.severity ~= FLAG_SUBTYPES.VSC_START and flagNotif.severity ~= FLAG_SUBTYPES.FCY_START) or
     (flagNotif.speedLimit or 0) <= 0 then
    if neutState.flagKey ~= "" then
      -- Conservar neutState.alerts al terminar VSC/FCY para que el comisario pueda revisarlos
      resetNeutralizationTimers()
    end
    return
  end

  local key = string.format("%d|%.3f|%d", flagNotif.severity, flagNotif.timeReceived or 0, flagNotif.speedLimit or 0)
  if neutState.flagKey ~= key then
    resetNeutralizationMonitor()
    neutState.flagKey = key
  end

  neutState.elapsed = neutState.elapsed + dt
  local grace = profile.neutralization.graceSeconds or 5.0
  if neutState.elapsed < grace then return end

  local effectiveDt = math.min(dt, neutState.elapsed - grace)
  if effectiveDt <= 0 then return end

  if not auth.isAuthorized() then return end

  local sim = ac.getSim()
  if not sim or not sim.carsCount then return end

  local lim = flagNotif.speedLimit
  local tol = profile.neutralization.speedTolerance or 2.0
  local minDur = profile.neutralization.overspeedDuration or 1.5
  local cooldown = profile.neutralization.overspeedCooldown or 10.0
  local modeLabel = (flagNotif.severity == FLAG_SUBTYPES.VSC_START) and "VSC" or "FCY"
  local now = neutState.elapsed

  for i = 0, sim.carsCount - 1 do
    local car = ac.getCar(i)
    if car and car.isConnected ~= false and not car.isInPitlane and not isCarSafetyCar(i) then
      local spd = car.speedKmh or 0
      local st = neutState.cars[i]
      if not st then
        st = { exceedSec = 0, peakKmh = 0, lastReportAt = -999, lastAlertRef = nil }
        neutState.cars[i] = st
      end

      if spd > (lim + tol) then
        st.exceedSec = st.exceedSec + effectiveDt
        if spd > st.peakKmh then
          st.peakKmh = spd
        end
        if st.lastAlertRef and (now - st.lastReportAt) < cooldown then
          local curPeakInt = math.floor(spd + 0.5)
          if curPeakInt > (st.lastAlertRef.peakKmh or 0) then
            st.lastAlertRef.peakKmh = curPeakInt
          end
        end

        if st.exceedSec >= minDur and (now - st.lastReportAt) >= cooldown then
          local drv = ac.getDriverName(i) or ("Piloto " .. i)
          local peakInt = math.floor(st.peakKmh + 0.5)
          local msg = string.format("EXCESO %s: %s (Pico %d km/h | Lim %d km/h)", modeLabel, drv, peakInt, lim)
          events.logStewardAlert(drv, msg, lim)

          local entry = {
            driver = drv,
            carIndex = i,
            mode = modeLabel,
            peakKmh = peakInt,
            speedLimit = lim,
            time = os.clock(),
          }
          table.insert(neutState.alerts, 1, entry)
          if #neutState.alerts > 20 then
            table.remove(neutState.alerts)
          end
          st.lastAlertRef = entry
          st.lastReportAt = now
          st.exceedSec = 0
          st.peakKmh = spd
        end
      else
        st.exceedSec = 0
        st.peakKmh = 0
      end
    elseif neutState.cars[i] then
      -- Resetear acumulador si el auto entra a boxes o se desconecta
      neutState.cars[i].exceedSec = 0
      neutState.cars[i].peakKmh = 0
    end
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
  cancelEndingSequenceSilent()
  resetNeutralizationMonitor()
  sc.active = false
  sc.manualSelection = false
  sc.autoDetected = false
  sc.detectTimer = 0
  sc.currentRunLaps = 0
  sc.totalDeployments = 0
  sc.totalLaps = 0
  sc.lastProgress = 0
end

local function update(dt)
  updateStartSequence(dt)

  if endingSequence.active then
    endingSequence.timer = endingSequence.timer + dt
    if endingSequence.timer >= endingSequence.duration then
      cancelEndingSequenceSilent()
      relaunchGreen()
    end
  end

  updateNeutralizationMonitor(dt)

  if not sc.autoDetected and not sc.manualSelection then
    sc.detectTimer = sc.detectTimer - dt
    if sc.detectTimer <= 0 then
      autoDetectSafetyCar()
      sc.detectTimer = 3.0
    end
  end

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
  endingSequence = endingSequence,
  startEndingCountdown = startEndingCountdown,
  abortEndingCountdown = abortEndingCountdown,
  cancelEndingSequenceSilent = cancelEndingSequenceSilent,
  getNeutralizationStatus = getNeutralizationStatus,
  getOverspeedAlerts = function() return neutState.alerts end,
  clearOverspeedAlerts = function() neutState.alerts = {} end,
  sc = sc,
  isCarSafetyCar = isCarSafetyCar,
  autoDetectSafetyCar = autoDetectSafetyCar,
  getSafetyCarTelemetry = getSafetyCarTelemetry,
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
