-- Race Control Argentina (@race_control_ar) - v0.1.0
-- Consola de Comisariato estilo RSS (4 Pestañas: Pista | Pilotos | Sesión | Log + Exportación)

local theme   = require('ui.theme')
local comp    = require('ui.components')
local profile = require('core.profile')
local storage = require('core.storage')
local auth    = require('core.auth')
local events  = require('core.events')
local race    = require('core.race_state')

local P = theme.PALETTE
local cfg = storage.data
local EVENT_TYPES = events.EVENT_TYPES
local FLAG_SUBTYPES = events.FLAG_SUBTYPES

local activeTab = "TRACK" -- "TRACK" | "DRIVERS" | "SESSION" | "LOG"
local feedbackMsg = ""
local feedbackErr = false
local feedbackTime = 0

local connectedDrivers = { { index = -1, name = "TODOS" } }
local lastDriverRefresh = 0
local selectedTarget = "TODOS"
local selectedType = EVENT_TYPES.PENALTY
local selectedPenalty = profile.penaltiesCatalog[1] or "DRIVE THROUGH"
local messageText = ""
local ballastAmount = 20

local function setFeedback(msg, isErr)
  feedbackMsg = msg
  feedbackErr = isErr == true
  feedbackTime = os.clock()
end

local function refreshDrivers()
  connectedDrivers = { { index = -1, name = "TODOS" } }
  local sim = ac.getSim()
  if not sim then return end
  for i = 0, (sim.carsCount or 1) - 1 do
    local dName = ac.getDriverName(i)
    if dName and dName ~= "" then
      table.insert(connectedDrivers, { index = i, name = dName })
    end
  end
end

-- ── PESTAÑA 1: PISTA, BANDERAS, VSC/FCY Y SEMÁFORO ──────────────────
local function drawTrackTab()
  local curSev = race.getActiveFlagSeverity()

  comp.sectionTitle("BANDERAS RAPIDAS (TOGGLE)", P.yellow)
  ui.columns(3, "adm3Flags", false)

  local isG = (curSev == FLAG_SUBTYPES.GREEN)
  if comp.button(isG and "VERDE ACTIVA\n(QUITAR)" or "VERDE\n(PISTA LIBRE)", vec2(-1, 38),
      isG and P.green or P.greenDark, isG and P.textDark or P.textPrimary) then
    setFeedback(race.toggleQuickFlag("GREEN"))
  end
  ui.nextColumn()

  local isY = (curSev == FLAG_SUBTYPES.YELLOW)
  if comp.button(isY and "AMARILLA ACTIVA\n(QUITAR)" or "AMARILLA\n(PRECAUCION)", vec2(-1, 38),
      isY and P.yellow or P.yellowDark, isY and P.textDark or P.textPrimary) then
    setFeedback(race.toggleQuickFlag("YELLOW"))
  end
  ui.nextColumn()

  local isR = (curSev == FLAG_SUBTYPES.RED)
  if comp.button(isR and "ROJA ACTIVA\n(QUITAR)" or "ROJA\n(DETENER)", vec2(-1, 38),
      isR and P.red or P.redDark, P.textPrimary) then
    setFeedback(race.toggleQuickFlag("RED"))
  end
  ui.columns(1)

  comp.safeSpacing(3)
  ui.separator()

  -- Neutralizaciones VSC / FCY con presets de league_profile.ini
  comp.sectionTitle("NEUTRALIZACIONES (VSC / FCY)", P.amber)
  ui.textColored("Velocidad máxima:", P.textSecondary)
  ui.sameLine(0, 8)
  for _, spd in ipairs(profile.neutralization.speedPresets) do
    local isSel = (cfg.vscSpeedLimit == spd)
    if comp.button(string.format("%d km/h##v3spd%d", spd, spd), vec2(66, 22),
        isSel and P.accent or P.btnNeutral, isSel and P.textDark or P.textPrimary) then
      cfg.vscSpeedLimit = spd
      cfg.fcySpeedLimit = spd
    end
    ui.sameLine(0, 4)
  end
  ui.newLine()

  comp.safeSpacing(2)
  ui.columns(2, "adm3Neut", false)
  local isVSC = (curSev == FLAG_SUBTYPES.VSC_START)
  if comp.button(isVSC and "VSC ACTIVO\n(TERMINAR MANUAL)" or string.format("ACTIVAR VSC\n(Max %d km/h)", cfg.vscSpeedLimit),
      vec2(-1, 36), isVSC and P.yellow or P.amberDark, isVSC and P.textDark or P.textPrimary) then
    setFeedback(race.toggleVSC())
  end
  ui.nextColumn()
  local isFCY = (curSev == FLAG_SUBTYPES.FCY_START)
  if comp.button(isFCY and "FCY ACTIVO\n(TERMINAR MANUAL)" or string.format("ACTIVAR FCY\n(Max %d km/h)", cfg.fcySpeedLimit),
      vec2(-1, 36), isFCY and P.yellow or P.amberDark, isFCY and P.textDark or P.textPrimary) then
    setFeedback(race.toggleFCY())
  end
  ui.columns(1)

  -- Modo dual: countdown sincronizado VSC/FCY Ending -> Bandera Verde
  if race.endingSequence.active then
    local rem = math.max(0, race.endingSequence.duration - race.endingSequence.timer)
    if comp.button(string.format("ABORTAR %s ENDING -> VERDE (%.1fs)", race.endingSequence.mode or "VSC", rem),
        vec2(-1, 26), P.red, P.textPrimary) then
      setFeedback(race.abortEndingCountdown())
    end
  elseif isVSC or isFCY then
    local mode = isVSC and "VSC" or "FCY"
    local minD = profile.neutralization.endingCountdownMin or 5.0
    local maxD = profile.neutralization.endingCountdownMax or 10.0
    if comp.button(string.format("TERMINAR %s CON COUNTDOWN -> VERDE (%.0f-%.0fs)", mode, minD, maxD),
        vec2(-1, 26), P.greenDark, P.textPrimary) then
      setFeedback(race.startEndingCountdown(mode))
    end
  end

  -- Alerta rápida de excesos de velocidad detectados en VSC/FCY (se conserva hasta limpiar o nueva neutralización)
  local alerts = race.getOverspeedAlerts()
  if #alerts > 0 then
    local latest = alerts[1]
    ui.textColored(string.format("EXCESO %s (%d): %s — Pico %d km/h (Lim %d)",
      latest.mode, #alerts, latest.driver, latest.peakKmh, latest.speedLimit), P.red)
    ui.sameLine(ui.availableSpaceX() - 62)
    if comp.button("Limpiar##clrSpd", vec2(62, 18), P.btnNeutral) then
      race.clearOverspeedAlerts()
    end
  end

  comp.safeSpacing(3)
  ui.separator()

  -- Semáforo Clásico 3 Estados
  comp.sectionTitle("PROCEDIMIENTO DE LARGADA (SEMAFORO)", P.accent)
  if not race.startSequence.active then
    if comp.button("INICIAR LARGADA AUTOMATICA (APAGADO -> ROJO -> VERDE)", vec2(-1, 34), P.greenDark, P.textPrimary) then
      race.startAutomatedSequence()
      setFeedback("Semáforo desplegado (3s -> Rojo aleatorio -> Verde)")
    end
  else
    local st = race.startSequence.step
    local stTxt = "En curso..."
    if st == 1 then
      stTxt = string.format("Apagado -> Rojo en %.1fs", math.max(0, race.startSequence.redDelay - race.startSequence.timer))
    elseif st == 2 then
      stTxt = "ROJO (Timer aleatorio...)"
    elseif st == 3 then
      stTxt = "VERDE"
    end
    if comp.button("ABORTAR LARGADA (" .. stTxt .. ")", vec2(-1, 34), P.red, P.textPrimary) then
      race.abortStartSequence()
      setFeedback("Largada abortada")
    end
  end

  comp.safeSpacing(2)
  ui.columns(4, "adm3StartMan", false)
  if comp.button("Apagado", vec2(-1, 24), P.btnNeutral) then
    race.cancelStartSequenceSilent()
    events.sendMessage(EVENT_TYPES.FLAG, "TODOS", "SEMAFORO EN POSICION - PREPARARSE PARA LARGADA", FLAG_SUBTYPES.SEMAFORO_APAGADO)
    setFeedback("Semáforo desplegado (Apagado)")
  end
  ui.nextColumn()
  if comp.button("Rojo", vec2(-1, 24), P.redDark) then
    race.cancelStartSequenceSilent()
    events.sendMessage(EVENT_TYPES.FLAG, "TODOS", "SEMAFORO ROJO - ATENTOS A LA LARGADA", FLAG_SUBTYPES.SEMAFORO_ROJO)
    setFeedback("Semáforo Rojo activado")
  end
  ui.nextColumn()
  if comp.button("Verde", vec2(-1, 24), P.greenDark) then
    race.cancelStartSequenceSilent()
    events.sendMessage(EVENT_TYPES.FLAG, "TODOS", "LARGADA - ¡VERDE, VERDE, VERDE!", FLAG_SUBTYPES.SEMAFORO_VERDE)
    setFeedback("Semáforo Verde activado")
  end
  ui.nextColumn()
  if comp.button("Limpiar", vec2(-1, 24), P.btnNeutral) then
    race.cancelStartSequenceSilent()
    events.sendMessage(EVENT_TYPES.CLEAR, "TODOS", "", 0)
    setFeedback("Pantalla limpiada para todos")
  end
  ui.columns(1)
end

-- ── PESTAÑA 2: PILOTOS Y SANCIONES ───────────────────────────────────
local function drawDriversTab()
  ui.textColored("SANCIONES RAPIDAS (1 CLIC)", P.accent)
  ui.sameLine(ui.availableSpaceX() - 84)
  if comp.button("Actualizar", vec2(84, 22), P.btnNeutral) then
    refreshDrivers()
  end

  local count = #connectedDrivers - 1
  if count > 0 then
    local function renderRows()
      for i = 2, #connectedDrivers do
        local d = connectedDrivers[i]
        local shortName = #d.name > 14 and (string.sub(d.name, 1, 12) .. "..") or d.name
        ui.textColored(string.format("[%d] %s", d.index, shortName), P.textPrimary)
        ui.sameLine(142)

        if comp.button("DT##v3dt" .. i, vec2(34, 20), P.amberDark) then
          events.sendMessage(EVENT_TYPES.PENALTY, d.name, "SANCION: DRIVE THROUGH - CUMPLIR EN BOXES", 0)
          setFeedback("Drive Through -> " .. d.name)
        end
        ui.sameLine(0, 3)
        if comp.button("+5s##v3p5" .. i, vec2(36, 20), P.yellowDark) then
          events.sendMessage(EVENT_TYPES.PENALTY, d.name, "SANCION: +5 SEGUNDOS POR LIMITES DE PISTA", 0)
          setFeedback("+5s -> " .. d.name)
        end
        ui.sameLine(0, 3)
        if comp.button("S&G##v3sg" .. i, vec2(38, 20), P.redDark) then
          events.sendMessage(EVENT_TYPES.PENALTY, d.name, "SANCION: STOP & GO 10s - ENTRAR A BOXES", 0)
          setFeedback("Stop & Go -> " .. d.name)
        end
        ui.sameLine(0, 3)
        if comp.button("Adv##v3av" .. i, vec2(36, 20), P.blueDark) then
          events.sendMessage(EVENT_TYPES.INFO, d.name, "ADVERTENCIA: RESPETAR LIMITES DE PISTA", 0)
          setFeedback("Advertencia -> " .. d.name)
        end
      end
    end

    local childH = math.min(count, 5) * 26 + 6
    if ui.childWindow then
      pcall(function() ui.childWindow("adm3_drv_list", vec2(ui.availableSpaceX(), childH), renderRows) end)
    else
      renderRows()
    end
  else
    ui.textColored("No hay pilotos conectados en pista.", P.textMuted)
  end

  comp.safeSpacing(3)
  ui.separator()
  comp.sectionTitle("MENSAJE / SANCION PERSONALIZADA", P.yellow)

  ui.columns(2, "adm3Comp", false)
  ui.textColored("Destino:", P.textSecondary)
  if ui.beginCombo("##v3Target", selectedTarget) then
    for _, d in ipairs(connectedDrivers) do
      if ui.selectable(d.name, d.name == selectedTarget) then selectedTarget = d.name end
    end
    ui.endCombo()
  end
  ui.nextColumn()

  ui.textColored("Tipo:", P.textSecondary)
  local typeNames = { [EVENT_TYPES.PENALTY] = "SANCION", [EVENT_TYPES.INFO] = "INFORMACION", [EVENT_TYPES.SYSTEM] = "SISTEMA" }
  if ui.beginCombo("##v3Type", typeNames[selectedType] or "INFO") then
    if ui.selectable("SANCION", selectedType == EVENT_TYPES.PENALTY) then selectedType = EVENT_TYPES.PENALTY end
    if ui.selectable("INFORMACION", selectedType == EVENT_TYPES.INFO) then selectedType = EVENT_TYPES.INFO end
    if ui.selectable("SISTEMA", selectedType == EVENT_TYPES.SYSTEM) then selectedType = EVENT_TYPES.SYSTEM end
    ui.endCombo()
  end
  ui.columns(1)

  if selectedType == EVENT_TYPES.PENALTY then
    ui.textColored("Catálogo de Penalización:", P.textSecondary)
    if ui.beginCombo("##v3Pen", selectedPenalty) then
      for _, p in ipairs(profile.penaltiesCatalog) do
        if ui.selectable(p, p == selectedPenalty) then selectedPenalty = p end
      end
      ui.endCombo()
    end
  end

  ui.textColored("Motivo / Texto:", P.textSecondary)
  messageText = ui.inputText("##v3Msg", messageText, ui.InputTextFlags.None)

  local qtCount = math.min(#profile.quickTexts, 3)
  if qtCount > 0 then
    ui.columns(qtCount, "adm3Quick", false)
    for i = 1, qtCount do
      local q = profile.quickTexts[i]
      local lbl = #q > 18 and (string.sub(q, 1, 16) .. "..") or q
      if comp.button(lbl .. "##qt" .. i, vec2(-1, 22), P.btnNeutral) then
        messageText = q
      end
      if i < qtCount then ui.nextColumn() end
    end
    ui.columns(1)
  end

  comp.safeSpacing(4)
  if comp.button("TRANSMITIR A PISTA", vec2(-1, 32), P.brand, P.textPrimary) then
    local txt = messageText
    if selectedType == EVENT_TYPES.PENALTY then
      txt = (txt == "") and ("SANCION: " .. selectedPenalty) or ("SANCION (" .. selectedPenalty .. "): " .. txt)
    end
    if txt ~= "" then
      events.sendMessage(selectedType, selectedTarget, txt, 0)
      setFeedback("Enviado a " .. selectedTarget)
      messageText = ""
    else
      setFeedback("Escribe un mensaje antes de transmitir.", true)
    end
  end
end

-- ── PESTAÑA 3: COMANDOS DE SERVIDOR AC ───────────────────────────────
local function drawSessionTab()
  comp.sectionTitle("COMANDOS DE SERVIDOR AC (DOBLE CONFIRMACION)", P.accent)
  ui.textWrapped("Envía comandos administrativos al servidor (requiere haber hecho /admin). Los comandos críticos solicitan doble clic.")
  comp.safeSpacing(4)

  ui.columns(2, "adm3Srv", false)
  if comp.confirmButton("v3_restart", "Reiniciar Sesión", "¿CONFIRMAR REINICIO?", vec2(-1, 34), P.amberDark) then
    race.sendServerCommand("/restart_session")
    setFeedback("Comando /restart_session enviado")
  end
  ui.nextColumn()
  if comp.confirmButton("v3_next", "Siguiente Sesión", "¿CONFIRMAR SIGUIENTE?", vec2(-1, 34), P.blueDark) then
    race.sendServerCommand("/next_session")
    setFeedback("Comando /next_session enviado")
  end
  ui.columns(1)

  comp.safeSpacing(4)
  ui.separator()
  comp.sectionTitle("LASTRE (/ballast) Y EXPULSION (/kick_id)", P.yellow)
  ballastAmount = ui.slider("##v3Ballast", ballastAmount, 0, 150, "Lastre: %.0f kg")

  local count = #connectedDrivers - 1
  if count > 0 then
    local function renderSrv()
      for i = 2, #connectedDrivers do
        local d = connectedDrivers[i]
        local shortName = #d.name > 15 and (string.sub(d.name, 1, 13) .. "..") or d.name
        ui.textColored(string.format("[%d] %s", d.index, shortName), P.textPrimary)
        ui.sameLine(155)
        if comp.button(string.format("+%dkg##v3b%d", math.floor(ballastAmount), d.index), vec2(62, 20), P.blueDark) then
          race.sendServerCommand(string.format("/ballast %d %d", d.index, math.floor(ballastAmount)))
          setFeedback(string.format("/ballast %d %d (%s)", d.index, math.floor(ballastAmount), d.name))
        end
        ui.sameLine(0, 6)
        if comp.confirmButton("v3_kick_" .. d.index, "Kick##v3k" .. d.index, "¿KICK?##v3kc" .. d.index, vec2(62, 20), P.redDark) then
          race.sendServerCommand(string.format("/kick_id %d", d.index))
          setFeedback(string.format("/kick_id %d (%s)", d.index, d.name))
        end
      end
    end

    local childH = math.min(count, 6) * 26 + 6
    if ui.childWindow then
      pcall(function() ui.childWindow("adm3_srv_list", vec2(ui.availableSpaceX(), childH), renderSrv) end)
    else
      renderSrv()
    end
  else
    ui.textColored("Sin pilotos conectados.", P.textMuted)
  end
end

-- ── PESTAÑA 4: LOG DE COMISARIATO + EXPORTACIÓN (.TXT / .CSV) ────────
local function drawLogTab()
  local log = events.getSessionLog()
  ui.textColored(string.format("REGISTRO DE COMISARIATO (%d eventos)", #log), P.accent)

  comp.safeSpacing(2)
  ui.columns(3, "adm3LogBtns", false)
  if comp.button("Exportar .TXT", vec2(-1, 24), P.blueDark, P.textPrimary, #log == 0) then
    local ok, res = events.exportLog("txt")
    setFeedback(ok and ("Exportado: logs/" .. res) or res, not ok)
  end
  ui.nextColumn()
  if comp.button("Exportar .CSV", vec2(-1, 24), P.blueDark, P.textPrimary, #log == 0) then
    local ok, res = events.exportLog("csv")
    setFeedback(ok and ("Exportado: logs/" .. res) or res, not ok)
  end
  ui.nextColumn()
  if comp.button("Limpiar Log", vec2(-1, 24), P.btnNeutral, P.textPrimary, #log == 0) then
    events.clearSessionLog()
    setFeedback("Registro limpiado")
  end
  ui.columns(1)

  comp.safeSpacing(4)
  if #log == 0 then
    ui.textColored("Todavía no se emitieron eventos en esta sesión.", P.textMuted)
    return
  end

  local function renderLog()
    for _, item in ipairs(log) do
      local col = P.textPrimary
      if item.type == EVENT_TYPES.PENALTY then col = P.red
      elseif item.type == EVENT_TYPES.FLAG then col = P.yellow
      elseif item.type == EVENT_TYPES.CLEAR then col = P.textMuted
      elseif item.type == EVENT_TYPES.INFO then col = P.accent
      elseif item.type == EVENT_TYPES.SYSTEM then col = P.purple
      end
      local tgt = (item.target and item.target ~= "TODOS" and item.target ~= "SESION") and ("[" .. item.target .. "] ") or ""
      ui.textColored("[" .. item.time .. "]", P.textMuted)
      ui.sameLine(0, 6)
      ui.textColored(tgt .. (item.text or ""), col)
    end
  end

  if ui.childWindow then
    pcall(function() ui.childWindow("adm3_log_scroll", vec2(ui.availableSpaceX(), 245), renderLog) end)
  else
    renderLog()
  end
end

-- ── RENDER PRINCIPAL ─────────────────────────────────────────────────
local function drawContent(dt)
  if os.clock() - lastDriverRefresh > 3.0 then
    refreshDrivers()
    lastDriverRefresh = os.clock()
  end

  if not auth.isAuthorized() then
    comp.renderLockScreen("DIRECCION DE CARRERA",
      "Control de banderas, VSC/FCY, semáforo de largada, sanciones y comandos del servidor.")
    return
  end

  comp.drawHeader("DIRECCION DE CARRERA", "ADMIN", P.green, not auth.isNativeServerAdmin(), auth.lock)

  ui.columns(4, "adm3Tabs", false)
  local tabs = {
    { id = "TRACK",   label = "Pista" },
    { id = "DRIVERS", label = string.format("Pilotos (%d)", math.max(0, #connectedDrivers - 1)) },
    { id = "SESSION", label = "Sesión" },
    { id = "LOG",     label = "Log" },
  }
  for idx, t in ipairs(tabs) do
    if comp.button(t.label, vec2(-1, 28), activeTab == t.id and P.btnTabActive or P.btnTabIdle) then
      activeTab = t.id
      if t.id == "DRIVERS" or t.id == "SESSION" then refreshDrivers() end
    end
    if idx < 4 then ui.nextColumn() end
  end
  ui.columns(1)
  ui.separator()

  if activeTab == "TRACK" then drawTrackTab()
  elseif activeTab == "DRIVERS" then drawDriversTab()
  elseif activeTab == "SESSION" then drawSessionTab()
  elseif activeTab == "LOG" then drawLogTab()
  end

  if feedbackMsg ~= "" and (os.clock() - feedbackTime) < 5.0 then
    comp.safeSpacing(4)
    ui.textColored(feedbackMsg, feedbackErr and P.red or P.green)
  end

  comp.drawFooter()
end

local function renderWindow(dt)
  ui.pushStyleVar(ui.StyleVar.ItemSpacing, vec2(8, 6))
  drawContent(dt)
  ui.popStyleVar()
end

return {
  renderWindow = renderWindow,
}
