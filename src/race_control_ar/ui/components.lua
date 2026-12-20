-- Race Control Argentina (@race_control_ar) - v0.1.0
-- Capa 2 (UI): Componentes Corporativos Reutilizables (estilo RSS Settings / CMRT)

local theme   = require('ui.theme')
local profile = require('core.profile')
local auth    = require('core.auth')

local P = theme.PALETTE

local pendingConfirm = {
  id = nil,
  time = 0,
}

local function safeSpacing(h)
  if ui.offsetCursorY then
    ui.offsetCursorY(h or 6)
  elseif ui.dummy then
    ui.dummy(vec2(0, h or 6))
  end
end

-- Dibuja barra superior de acento de marca estilo RSS en ventanas NO_TITLE_BAR
local function drawTopAccentStrip()
  local winSize = ui.windowSize()
  if winSize and winSize.x > 0 then
    ui.drawRectFilled(vec2(0, 0), vec2(winSize.x, 3), P.brand, 0)
  end
end

-- Cabecera formal sin barra de título nativa
local function drawHeader(subtitle, badgeText, badgeColor, showLockBtn, onLockClick)
  drawTopAccentStrip()
  safeSpacing(3)

  ui.textColored(profile.leagueNameUpper, P.brand)
  ui.sameLine(0, 6)
  ui.textColored("/", P.textMuted)
  ui.sameLine(0, 6)
  ui.textColored(subtitle, P.textPrimary)

  if badgeText then
    ui.sameLine(0, 10)
    ui.textColored(badgeText, badgeColor or P.green)
  end

  if showLockBtn and onLockClick then
    ui.sameLine(ui.availableSpaceX() - 72)
    ui.pushStyleColor(ui.StyleColor.Button, P.btnNeutral)
    if ui.button("Bloquear##hdrLock", vec2(72, 20)) then
      onLockClick()
    end
    ui.popStyleColor()
  end

  safeSpacing(2)
  ui.separator()
end

local function sectionTitle(title, color)
  safeSpacing(3)
  if ui.setNextTextBold then ui.setNextTextBold() end
  ui.textColored(title, color or P.accent)
  safeSpacing(2)
end

local function button(label, size, bgColor, textColor, disabled)
  if disabled and ui.pushDisabled then ui.pushDisabled() end
  local pushed = 1
  ui.pushStyleColor(ui.StyleColor.Button, bgColor or P.btnNeutral)
  if textColor then
    ui.pushStyleColor(ui.StyleColor.Text, textColor)
    pushed = 2
  end
  local clicked = ui.button(label, size or vec2(-1, 30))
  ui.popStyleColor(pushed)
  if disabled and ui.popDisabled then ui.popDisabled() end
  return (not disabled) and clicked
end

-- Botón con ícono vectorial nativo de CSP (fallback seguro si ui.iconButton no existe)
local function resetIconButton(id, disabled)
  if disabled and ui.pushDisabled then ui.pushDisabled() end
  local clicked = false
  if ui.iconButton and ui.Icons and ui.Icons.Restart then
    clicked = ui.iconButton(ui.Icons.Restart, vec2(26, 22))
  else
    clicked = ui.button("R##" .. id, vec2(26, 22))
  end
  if disabled and ui.popDisabled then ui.popDisabled() end
  return (not disabled) and clicked
end

-- Control de escala estilo CMRT (slider 0.5x - 2.0x + botón Reset)
local function scaleControl(id, label, value, defaultVal)
  defaultVal = defaultVal or 1.0
  ui.textColored(label, P.textSecondary)
  ui.setNextItemWidth(ui.availableSpaceX() - 34)
  local newVal = ui.slider("##" .. id, value or defaultVal, 0.50, 2.00, "%.2fx")
  ui.sameLine(0, 6)
  local isDefault = math.abs((newVal or defaultVal) - defaultVal) < 0.01
  if resetIconButton("rst_" .. id, isDefault) then
    newVal = defaultVal
  end
  return newVal
end

-- Botón con doble confirmación segura (expira a los 4 segundos)
local function confirmButton(id, label, confirmLabel, size, idleColor)
  local now = os.clock()
  if pendingConfirm.id == id and (now - pendingConfirm.time) < 4.0 then
    if button(confirmLabel, size, P.red, P.textPrimary, false) then
      pendingConfirm.id = nil
      return true
    end
  else
    if pendingConfirm.id == id then pendingConfirm.id = nil end
    if button(label, size, idleColor or P.btnNeutral, P.textPrimary, false) then
      pendingConfirm.id = id
      pendingConfirm.time = now
    end
  end
  return false
end

local function statusPill(text, bgColor, textColor)
  ui.pushStyleColor(ui.StyleColor.Button, bgColor)
  ui.pushStyleColor(ui.StyleColor.ButtonHovered, bgColor)
  ui.pushStyleColor(ui.StyleColor.ButtonActive, bgColor)
  ui.pushStyleColor(ui.StyleColor.Text, textColor or P.textPrimary)
  ui.button(text, vec2(-1, 26))
  ui.popStyleColor(4)
end

local function drawFooter()
  safeSpacing(4)
  ui.separator()
  ui.textColored(string.format("%s Race Control v%s", profile.leagueName, profile.version), P.textMuted)
end

local function renderLockScreen(panelTitle, description)
  drawHeader(panelTitle, "BLOQUEADO", P.red, false)
  safeSpacing(8)

  if ui.setNextTextBold then ui.setNextTextBold() end
  ui.textColored("ACCESO RESTRINGIDO - COMISARIATO", P.red)
  ui.textWrapped(description or "Este módulo requiere permisos de Dirección de Carrera o Comisario autorizado.")
  safeSpacing(8)

  if auth.hasLocalPasswordConfigured() then
    ui.textColored("Clave de Administrador:", P.textSecondary)
    auth.state.enteredPassword = ui.inputText("##rcaLockPass", auth.state.enteredPassword, ui.InputTextFlags.Password)

    safeSpacing(6)
    if button("DESBLOQUEAR PANEL", vec2(-1, 34), P.brand, P.textDark, false) then
      auth.tryUnlock(auth.state.enteredPassword)
    end
  else
    ui.textWrapped("Inicia sesión como administrador del servidor (/admin <clave_server>) o solicita que agreguen tu SteamID a league_profile.ini.")
  end

  if auth.state.errorMsg ~= "" then
    safeSpacing(4)
    ui.textColored(auth.state.errorMsg, P.red)
  end

  safeSpacing(8)
  ui.separator()
  ui.textWrapped("Acceso automático si iniciaste sesión como admin del servidor (/admin) o si tu SteamID figura en league_profile.ini.")
  local sid = auth.getLocalSteamId()
  if sid ~= "" then
    ui.textColored("SteamID local: " .. sid, P.textMuted)
  end
  drawFooter()
end

return {
  safeSpacing = safeSpacing,
  drawTopAccentStrip = drawTopAccentStrip,
  drawHeader = drawHeader,
  sectionTitle = sectionTitle,
  button = button,
  resetIconButton = resetIconButton,
  scaleControl = scaleControl,
  confirmButton = confirmButton,
  statusPill = statusPill,
  drawFooter = drawFooter,
  renderLockScreen = renderLockScreen,
}
