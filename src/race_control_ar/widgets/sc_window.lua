-- Race Control Argentina (@race_control_ar) - v0.1.0
-- Consola Safety Car estilo RSS + Controles Nativos CSP (ac.ControlButton: Volante / Button Box / Teclado)

local theme    = require('ui.theme')
local comp     = require('ui.components')
local auth     = require('core.auth')
local race     = require('core.race_state')
local bindings = require('core.bindings')
local storage  = require('core.storage')

local P = theme.PALETTE
local cfg = storage.data

local showBindings = false
local cachedScIdx = -1
local cachedScOfficial = false
local cachedScCheckAt = 0

local function drawBindingsPanel()
  if comp.button("< VOLVER AL CONTROL DE SAFETY CAR", vec2(-1, 30), P.blueDark) then
    showBindings = false
  end
  comp.safeSpacing(4)
  ui.separator()

  comp.sectionTitle("CONTROLES FISICOS (VOLANTE / BUTTON BOX / TECLADO)", P.accent)

  if not bindings.isSupported() then
    ui.textWrapped("Tu versión actual de CSP no soporta ac.ControlButton. Actualiza Custom Shaders Patch para asignar botones de volante.")
    return
  end

  ui.textWrapped("Haz clic en cada botón y pulsa la tecla o botón del volante que quieras asignar:")
  comp.safeSpacing(6)

  for _, def in ipairs(bindings.getDefinitions()) do
    local btn = bindings.getButton(def.action)
    ui.textColored(def.label, P.textSecondary)
    ui.sameLine(185)
    if btn and btn.control then
      pcall(function() btn:control(vec2(155, 22)) end)
    else
      ui.textColored("N/D", P.textMuted)
    end
    comp.safeSpacing(2)
  end

  comp.safeSpacing(6)
  ui.textWrapped("Los controles funcionan incluso con esta ventana cerrada o minimizada.")
end

local function drawContent(dt)
  if not auth.isAuthorized() then
    comp.renderLockScreen("SAFETY CAR",
      "Panel reservado para el piloto oficial del Safety Car y Comisarios de pista.")
    return
  end

  comp.drawHeader("SAFETY CAR", "MASTER", P.green, not auth.isNativeServerAdmin(), auth.lock)

  if showBindings then
    drawBindingsPanel()
    comp.drawFooter()
    return
  end

  local sc = race.sc

  if sc.active then
    comp.statusPill("SAFETY CAR EN PISTA", P.greenDark, P.textPrimary)
  else
    comp.statusPill("SAFETY CAR EN BOXES / EN ESPERA", P.btnTabIdle, P.textSecondary)
  end

  comp.safeSpacing(4)
  local carId = ac.getCarID(sc.designatedDriverIndex) or "safety_car"
  local now = os.clock()
  if cachedScIdx ~= sc.designatedDriverIndex or (now - cachedScCheckAt) > 2.0 then
    cachedScIdx = sc.designatedDriverIndex
    cachedScOfficial = race.isCarSafetyCar(sc.designatedDriverIndex)
    cachedScCheckAt = now
  end
  local isOfficial = cachedScOfficial
  ui.textColored(
    isOfficial and ("Vehículo SC Oficial detectado: " .. carId) or ("Vehículo asignado: " .. carId),
    isOfficial and P.green or P.textMuted
  )

  local sim = ac.getSim()
  local curDrv = ac.getDriverName(sc.designatedDriverIndex) or "Conductor"
  local curLbl = string.format("[%d] %s%s", sc.designatedDriverIndex, curDrv, sc.designatedDriverIndex == 0 and " (TU)" or "")
  if sim and ui.beginCombo("##v3ScDrv", curLbl) then
    for i = 0, (sim.carsCount or 1) - 1 do
      local dName = ac.getDriverName(i) or ("Piloto " .. i)
      local cName = ac.getCarName(i) or ""
      local lbl = string.format("[%d] %s (%s)%s", i, dName, cName, i == 0 and " - TU" or "")
      if ui.selectable(lbl, i == sc.designatedDriverIndex) then
        sc.designatedDriverIndex = i
        sc.manualSelection = true
      end
    end
    ui.endCombo()
  end

  local car = ac.getCar(sc.designatedDriverIndex)
  if car then
    local pct = math.floor(((car.splinePosition or 0) % 1.0) * 100)
    ui.textColored(string.format("Vel: %.0f km/h   |   Pista: %d%%   |   Vueltas SC: %d (Salidas: %d)",
      car.speedKmh or 0, pct, sc.currentRunLaps, sc.totalDeployments), P.textSecondary)
  end

  local tel = race.getSafetyCarTelemetry()
  if tel.hasLeader then
    local gapStr = tel.gapMeters and string.format("~%.0f m", tel.gapMeters) or string.format("%.1f%% pista", tel.gapPct * 100)
    local statusTxt = tel.packBunched and "PELOTON AGRUPADO" or ("Gap a P1: " .. gapStr)
    ui.textColored(string.format("Líder P1: %s   |   %s", tel.leaderName, statusTxt),
      tel.packBunched and P.green or P.amber)
  end

  ui.separator()
  comp.sectionTitle("ACCIONES DE SAFETY CAR (AUDIO + HUD INTEGRADO)", P.yellow)

  ui.columns(2, "sc3Ops1", false)
  if comp.button("DESPLEGAR SC", vec2(-1, 38),
      sc.active and P.green or P.greenDark, sc.active and P.textDark or P.textPrimary) then
    race.deploySC()
  end
  ui.nextColumn()
  if comp.button("SC ENTRA ESTA VUELTA", vec2(-1, 38), P.amberDark, P.textPrimary) then
    race.recallSC()
  end
  ui.columns(1)

  ui.columns(2, "sc3Ops2", false)
  if comp.button("BANDERA VERDE", vec2(-1, 36), P.blueDark, P.textPrimary) then
    race.relaunchGreen()
  end
  ui.nextColumn()
  if comp.button("APAGAR SC", vec2(-1, 36), P.redDark, P.textPrimary) then
    race.deactivateSC()
  end
  ui.columns(1)

  comp.safeSpacing(4)
  ui.columns(2, "sc3Aux", false)
  if comp.button("Vuelta Previa", vec2(-1, 26), P.btnNeutral) then
    race.triggerPreLap()
  end
  ui.nextColumn()
  if comp.button("Alerta General", vec2(-1, 26), P.btnNeutral) then
    race.triggerAlert()
  end
  ui.columns(1)

  if sc.lastActionMsg ~= "" and (os.clock() - sc.lastActionTime) < 4.5 then
    comp.safeSpacing(4)
    ui.textColored(sc.lastActionMsg, P.green)
  end

  comp.safeSpacing(4)
  ui.separator()
  if comp.button("Controles de Volante / Teclado (CSP) >", vec2(-1, 30), P.btnTabIdle) then
    showBindings = true
  end

  ui.textColored(string.format("Volumen global: %d/10 (ajustar en Race Control AR)", cfg.soundLevel or 6), P.textMuted)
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
