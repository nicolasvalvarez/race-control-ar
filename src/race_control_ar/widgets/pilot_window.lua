-- Race Control Argentina (@race_control_ar) - v0.1.0
-- Ventana Piloto estilo RSS: Estado, Historial, Presets HUD, Escala CMRT y Audio Unificado

local theme   = require('ui.theme')
local comp    = require('ui.components')
local storage = require('core.storage')
local audio   = require('core.audio')
local events  = require('core.events')
local session = require('core.session')
local ledger  = require('core.ledger')

local P = theme.PALETTE
local cfg = storage.data
local EVENT_TYPES = events.EVENT_TYPES

local activeTab = "STATUS" -- "STATUS" | "SETTINGS"
local showPenaltySummary = true
local saveNotice = ""
local saveNoticeTime = 0

local function drawStatusTab()
  -- Estado de conexión y sesión
  local netTxt = events.isServerScriptActive() and "Servidor CSP: CONECTADO" or "Red: Sync Peer-to-Peer Activa"
  ui.textColored(netTxt, events.isServerScriptActive() and P.green or P.accent)
  ui.textColored(string.format("Sesión: %s   |   Volumen: %s",
    session.getSessionName(),
    cfg.soundMuted and "SILENCIADO" or (tostring(cfg.soundLevel or 6) .. "/10")), P.textSecondary)

  ui.separator()
  local summaries = ledger.getDriverSummaries()
  if #summaries > 0 then
    if ui.checkbox("Mostrar resumen de sanciones e investigaciones", showPenaltySummary) then
      showPenaltySummary = not showPenaltySummary
    end
    if showPenaltySummary then
      for i = 1, math.min(#summaries, 5) do
        local s = summaries[i]
        local parts = {}
        if s.totalTimeSec > 0 then table.insert(parts, string.format("+%ds", s.totalTimeSec)) end
        if s.pendingDT > 0 then table.insert(parts, string.format("DT:%d", s.pendingDT)) end
        if s.pendingSG > 0 then table.insert(parts, string.format("S&G:%d", s.pendingSG)) end
        if s.investigatingCount > 0 then table.insert(parts, string.format("Inv:%d", s.investigatingCount)) end
        if (s.warningsCount or 0) > 0 then table.insert(parts, string.format("Adv:%d", s.warningsCount)) end
        if s.dq then table.insert(parts, "DQ") end
        if #parts > 0 then
          ui.textColored(string.format("  %s — %s", s.driver, table.concat(parts, " | ")),
            s.overdueCount > 0 and P.red or P.amber)
        end
      end
      ui.separator()
    end
  end

  comp.sectionTitle("HISTORIAL DE DIRECCION DE CARRERA", P.yellow)

  local log = events.getSessionLog()
  if #log == 0 then
    ui.textColored("Sin eventos en esta sesión. Las banderas y avisos aparecerán en tu HUD.", P.textMuted)
  else
    local function drawRows()
      for i = 1, math.min(#log, 35) do
        local item = log[i]
        local col = P.textPrimary
        if item.type == EVENT_TYPES.PENALTY then col = P.red
        elseif item.type == EVENT_TYPES.FLAG then col = P.yellow
        elseif item.type == EVENT_TYPES.INFO then col = P.accent
        elseif item.type == EVENT_TYPES.SYSTEM then col = P.textMuted
        end
        ui.textColored("[" .. item.time .. "]", P.textMuted)
        ui.sameLine(0, 6)
        ui.textColored(item.text ~= "" and item.text or "(Limpieza)", col)
      end
    end

    if ui.childWindow then
      pcall(function() ui.childWindow("pilot_hist_v3", vec2(ui.availableSpaceX(), 165), drawRows) end)
    else
      drawRows()
    end
  end
end

local function drawSettingsTab()
  -- 1. Presets de HUD
  comp.sectionTitle("PERFILES DE HUD (PRESETS)", P.accent)
  ui.columns(3, "hudPresetCols", false)
  local presetOrder = { "RACE", "STEWARD", "BROADCAST" }
  for idx, pid in ipairs(presetOrder) do
    local p = storage.HUD_PRESETS[pid]
    local isSel = (cfg.activePreset == pid)
    if comp.button(p.label, vec2(-1, 26), isSel and P.btnTabActive or P.btnTabIdle, P.textPrimary, false) then
      storage.applyPreset(pid)
    end
    if idx < 3 then ui.nextColumn() end
  end
  ui.columns(1)

  comp.safeSpacing(4)
  if ui.checkbox("Modo Posicionar (muestra Banner y Semáforo para arrastrarlos)", storage.runtime.previewMode) then
    storage.runtime.previewMode = not storage.runtime.previewMode
    if storage.runtime.previewMode then
      storage.ensureHudWindowsVisible()
    else
      storage.saveCurrentPositions()
      saveNotice = "Ubicación guardada automáticamente"
      saveNoticeTime = os.clock()
    end
  end

  -- Botones explícitos de ubicación personalizada
  ui.columns(2, "hudPosBtns", false)
  if comp.button("Guardar Ubicación", vec2(-1, 24), P.greenDark, P.textPrimary, false) then
    storage.saveCurrentPositions()
    cfg.activePreset = "CUSTOM"
    saveNotice = string.format("Guardado: Banner (%d,%d) | Semáforo (%d,%d)",
      cfg.bannerPosX, cfg.bannerPosY, cfg.lightsPosX, cfg.lightsPosY)
    saveNoticeTime = os.clock()
  end
  ui.nextColumn()
  if comp.button("Centrar Arriba", vec2(-1, 24), P.btnNeutral, P.textPrimary, false) then
    storage.ensureHudWindowsVisible()
    storage.centerHudWindows()
    saveNotice = "Banner y Semáforo centrados arriba"
    saveNoticeTime = os.clock()
  end
  ui.columns(1)

  if saveNotice ~= "" and (os.clock() - saveNoticeTime) < 4.5 then
    ui.textColored(saveNotice, P.green)
  elseif cfg.bannerPosX >= 0 or cfg.lightsPosX >= 0 then
    ui.textColored(string.format("Ubicación guardada: Banner (%d, %d) | Semáforo (%d, %d)",
      cfg.bannerPosX, cfg.bannerPosY, cfg.lightsPosX, cfg.lightsPosY), P.textMuted)
  end

  -- 2. Escala estilo CMRT + Opacidad (si se editan, pasa a preset CUSTOM sin perder posición)
  comp.safeSpacing(2)
  local prevBScale = cfg.bannerScale
  cfg.bannerScale = comp.scaleControl("bannerScale", "Escala Banner HUD:", cfg.bannerScale, 1.0)
  if math.abs(cfg.bannerScale - prevBScale) > 0.005 then cfg.activePreset = "CUSTOM" end

  local prevLScale = cfg.lightsScale
  cfg.lightsScale = comp.scaleControl("lightsScale", "Escala Semáforo:", cfg.lightsScale, 1.0)
  if math.abs(cfg.lightsScale - prevLScale) > 0.005 then cfg.activePreset = "CUSTOM" end

  ui.textColored(string.format("Opacidad Banner: %d%%", math.floor((cfg.bannerOpacity or 0.94) * 100 + 0.5)), P.textSecondary)
  ui.setNextItemWidth(ui.availableSpaceX() - 34)
  local prevOp = cfg.bannerOpacity
  cfg.bannerOpacity = ui.slider("##bannerOp", cfg.bannerOpacity or 0.94, 0.30, 1.00, "%.2f")
  if math.abs(cfg.bannerOpacity - prevOp) > 0.005 then cfg.activePreset = "CUSTOM" end
  ui.sameLine(0, 6)
  if comp.resetIconButton("rstOp", math.abs((cfg.bannerOpacity or 0.94) - 0.94) < 0.01) then
    cfg.bannerOpacity = 0.94
  end

  comp.safeSpacing(4)
  ui.separator()

  -- 3. Audio Global Unificado y Categorías
  comp.sectionTitle("AUDIO Y VOLUMEN GLOBAL", P.accent)
  if ui.checkbox("Habilitar Avisos de Radio y Voces", not cfg.soundMuted) then
    cfg.soundMuted = not cfg.soundMuted
  end

  if not cfg.soundMuted then
    ui.columns(2, "pilotAudioCats", false)
    if ui.checkbox("Banderas / SC", cfg.soundFlags ~= false) then
      cfg.soundFlags = not (cfg.soundFlags ~= false)
    end
    if ui.checkbox("Sanciones", cfg.soundPenalties ~= false) then
      cfg.soundPenalties = not (cfg.soundPenalties ~= false)
    end
    ui.nextColumn()
    if ui.checkbox("VSC / FCY", cfg.soundVscFcy ~= false) then
      cfg.soundVscFcy = not (cfg.soundVscFcy ~= false)
    end
    if ui.checkbox("Semáforo Largada", cfg.soundStartLights ~= false) then
      cfg.soundStartLights = not (cfg.soundStartLights ~= false)
    end
    ui.columns(1)
  end

  ui.textColored(string.format("Nivel: %d / 10", cfg.soundLevel or 6), P.textSecondary)
  ui.columns(3, "pilotSndCols", false)
  if comp.button("-##pDec", vec2(-1, 24), P.btnNeutral, P.textPrimary, (cfg.soundLevel or 6) <= 0) then
    cfg.soundLevel = math.max(0, (cfg.soundLevel or 6) - 1)
  end
  ui.nextColumn()
  cfg.soundLevel = ui.slider("##pSnd", cfg.soundLevel or 6, 0, 10, "%.0f")
  ui.nextColumn()
  if comp.button("+##pInc", vec2(-1, 24), P.btnNeutral, P.textPrimary, (cfg.soundLevel or 6) >= 10) then
    cfg.soundLevel = math.min(10, (cfg.soundLevel or 6) + 1)
  end
  ui.columns(1)

  comp.safeSpacing(2)
  ui.columns(2, "pilotActCols", false)
  if comp.button("Probar Sonido", vec2(-1, 26), P.blueDark, P.textPrimary, cfg.soundMuted) then
    audio.test()
  end
  ui.nextColumn()
  if comp.button("Restablecer Todo", vec2(-1, 26), P.redDark, P.textPrimary, false) then
    storage.resetDefaults()
  end
  ui.columns(1)
end

local function drawContent(dt)
  comp.drawHeader("RACE CONTROL", "ACTIVO", P.green, false)

  ui.columns(2, "pilotTabs", false)
  if comp.button("Estado e Historial", vec2(-1, 28), activeTab == "STATUS" and P.btnTabActive or P.btnTabIdle) then
    if storage.runtime.previewMode then
      storage.saveCurrentPositions()
      storage.runtime.previewMode = false
    end
    activeTab = "STATUS"
  end
  ui.nextColumn()
  if comp.button("Ajustes HUD y Audio", vec2(-1, 28), activeTab == "SETTINGS" and P.btnTabActive or P.btnTabIdle) then
    activeTab = "SETTINGS"
  end
  ui.columns(1)
  ui.separator()

  if activeTab == "SETTINGS" then
    drawSettingsTab()
  else
    drawStatusTab()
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
