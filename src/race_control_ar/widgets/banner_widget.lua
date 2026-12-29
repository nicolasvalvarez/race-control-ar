-- Race Control Argentina (@race_control_ar) - v0.1.0
-- Widget Arrastrable: Banner Broadcast F1/FIA + Monitor Velocidad VSC/FCY

local theme   = require('ui.theme')
local anim    = require('core.anim')
local profile = require('core.profile')
local storage = require('core.storage')
local events  = require('core.events')
local race    = require('core.race_state')

local P = theme.PALETTE
local FONTS = theme.FONTS
local fontsize = theme.fontsize
local cfg = storage.data
local EVENT_TYPES = events.EVENT_TYPES
local FLAG_SUBTYPES = events.FLAG_SUBTYPES

local BASE_W = 640
local BASE_H = 74
local MAX_VISIBLE_BANNERS = 3

local INF_DURATION = math.huge

local NOTIFICATION_DURATION = {
  [EVENT_TYPES.INFO]      = 12.0,
  [EVENT_TYPES.FLAG]      = INF_DURATION,
  [EVENT_TYPES.PENALTY]   = 15.0,
  [EVENT_TYPES.SYSTEM]    = 7.0,
  [EVENT_TYPES.FORMATION] = INF_DURATION,
}

local function getDuration(msgType, severity)
  if msgType == EVENT_TYPES.FLAG then
    if severity == FLAG_SUBTYPES.SEMAFORO_VERDE then
      return profile.startLights.greenDuration or 5.0
    elseif severity == FLAG_SUBTYPES.SEMAFORO_ROJO then
      return 15.0 -- Timeout de seguridad si el comisario se desconecta durante la largada
    elseif severity == FLAG_SUBTYPES.VSC_END or severity == FLAG_SUBTYPES.FCY_END then
      if race.endingSequence.active and (race.endingSequence.duration or 0) > 0 then
        return math.max(8.0, race.endingSequence.duration + 0.5)
      end
      return math.max(8.0, (profile.neutralization.endingCountdownMax or 10.0) + 0.5)
    elseif severity == FLAG_SUBTYPES.GREEN or
           severity == FLAG_SUBTYPES.PACE_CAR_END or
           severity == FLAG_SUBTYPES.ALERT then
      return 8.0
    elseif severity == FLAG_SUBTYPES.VUELTA_PREVIA then
      return 120.0
    else
      return INF_DURATION
    end
  end
  return NOTIFICATION_DURATION[msgType] or 8.0
end

local function getStyle(notif)
  local accent = P.blue
  local badge = "DIRECCION DE CARRERA"
  local flash = false
  local iconPath = nil

  if notif.type == EVENT_TYPES.PENALTY then
    accent = P.red
    badge = "PENALIZACION"
  elseif notif.type == EVENT_TYPES.INFO then
    accent = P.blue
    badge = "AVISO DE PISTA"
  elseif notif.type == EVENT_TYPES.SYSTEM then
    accent = P.purple
    badge = "SISTEMA"
  elseif notif.type == EVENT_TYPES.FORMATION then
    accent = notif.severity == 1 and P.amber or P.blue
    badge = "FORMACION"
  elseif notif.type == EVENT_TYPES.FLAG then
    local s = notif.severity
    if s == FLAG_SUBTYPES.YELLOW then
      accent = P.yellow; badge = "BANDERA AMARILLA"
    elseif s == FLAG_SUBTYPES.RED then
      accent = P.red; badge = "BANDERA ROJA"; flash = true
    elseif s == FLAG_SUBTYPES.GREEN then
      accent = P.green; badge = "BANDERA VERDE"
    elseif s == FLAG_SUBTYPES.PACE_CAR then
      accent = P.yellow; badge = "SAFETY CAR"; flash = true
    elseif s == FLAG_SUBTYPES.PACE_CAR_END then
      accent = P.amber; badge = "SAFETY CAR ENTRA ESTA VUELTA"
    elseif s == FLAG_SUBTYPES.VSC_START then
      accent = P.yellow; badge = "VIRTUAL SAFETY CAR"; flash = true; iconPath = "assets/vsc_icon.png"
    elseif s == FLAG_SUBTYPES.VSC_END then
      accent = P.amber; badge = "VSC TERMINANDO"; iconPath = "assets/vsc_icon.png"
    elseif s == FLAG_SUBTYPES.FCY_START then
      accent = P.yellow; badge = "FULL COURSE YELLOW"; flash = true; iconPath = "assets/fcy_icon.png"
    elseif s == FLAG_SUBTYPES.FCY_END then
      accent = P.amber; badge = "FCY TERMINANDO"; iconPath = "assets/fcy_icon.png"
    elseif s == FLAG_SUBTYPES.VUELTA_PREVIA then
      accent = P.blue; badge = "VUELTA PREVIA"
    elseif s == FLAG_SUBTYPES.ALERT then
      accent = P.amber; badge = "ATENCION"
    end
  end

  return accent, badge, flash, iconPath
end

local lastExpireCheck = 0
local function update(dt)
  lastExpireCheck = lastExpireCheck + dt
  if lastExpireCheck < 0.20 then return end
  lastExpireCheck = 0

  local activeNotifs = events.getActiveNotifications()
  local now = os.clock()
  for i = #activeNotifs, 1, -1 do
    local n = activeNotifs[i]
    local dur = getDuration(n.type, n.severity)
    if dur < INF_DURATION and (now - n.timeReceived) > dur then
      events.clearNotification(i)
    end
  end
end

local function drawBroadcastCard(x, y, w, h, scale, notif, opacityMult, duration)
  local accent, badge, shouldFlash, iconPath = getStyle(notif)
  local now = os.clock()
  local pulse = shouldFlash and (math.sin(now * 6.5) * 0.5 + 0.5) or 0

  -- Monitor de velocidad límite en VSC / FCY (con período de gracia configurable)
  local speedLimit = notif.speedLimit or 0
  local isSpeedZone = (notif.type == EVENT_TYPES.FLAG and
    (notif.severity == FLAG_SUBTYPES.VSC_START or notif.severity == FLAG_SUBTYPES.FCY_START) and
    speedLimit > 0)
  local currentSpeed = 0
  local isSpeeding = false
  local inGrace = false
  local graceRemaining = 0
  if isSpeedZone then
    local neut = race.getNeutralizationStatus()
    local tol = profile.neutralization.speedTolerance or 2.0
    local car = ac.getCar(0)
    currentSpeed = (car and car.speedKmh) or 0
    if notif._isPreview then
      inGrace = false
      isSpeeding = currentSpeed > (speedLimit + tol)
    else
      inGrace = neut.active and neut.inGrace
      graceRemaining = neut.graceRemaining or 0
      isSpeeding = (not inGrace) and (currentSpeed > (speedLimit + tol))
    end
  end

  local bgCol = rgbm(10 / 255, 15 / 255, 26 / 255, 0.95 * opacityMult) -- #0A0F1A Azul Marino RCA
  if isSpeeding and math.floor(now * 5) % 2 == 0 then
    bgCol = rgbm(0.32, 0.05, 0.06, 0.96 * opacityMult)
  end

  local accentBoost = shouldFlash and (0.65 + 0.35 * pulse) or 1.0
  local accentCol = rgbm(accent.r * accentBoost, accent.g * accentBoost, accent.b * accentBoost, opacityMult)
  local borderCol = isSpeeding
    and rgbm(1.0, 0.16, 0.16, opacityMult)
    or rgbm(accent.r, accent.g, accent.b, (0.40 + 0.45 * pulse) * opacityMult)

  local radius = 6 * scale
  local barW = math.max(5, 8 * scale)

  ui.drawRectFilled(vec2(x, y), vec2(x + w, y + h), bgCol, radius)
  ui.drawRectFilled(vec2(x, y), vec2(x + barW, y + h), accentCol, radius)
  ui.drawRect(vec2(x, y), vec2(x + w, y + h), borderCol, radius, isSpeeding and 2.5 or 1.5)

  local contentLeft = x + barW + 12 * scale
  if iconPath then
    local iconSz = math.min(h - 18 * scale, 44 * scale)
    local iconY = y + (h - iconSz) / 2
    ui.drawImage(iconPath, vec2(contentLeft, iconY), vec2(contentLeft + iconSz, iconY + iconSz))
    contentLeft = contentLeft + iconSz + 10 * scale
  end

  local rightReserved = 14 * scale
  if isSpeedZone then
    local pillW = 144 * scale
    local pillH = h - 16 * scale
    local pillX = x + w - pillW - 10 * scale
    local pillY = y + 8 * scale
    local pillBg = isSpeeding
      and rgbm(0.88, 0.10, 0.12, 0.95 * opacityMult)
      or (inGrace and rgbm(0.42, 0.28, 0.04, 0.95 * opacityMult) or rgbm(0.11, 0.14, 0.20, 0.95 * opacityMult))

    ui.drawRectFilled(vec2(pillX, pillY), vec2(pillX + pillW, pillY + pillH), pillBg, 4 * scale)
    ui.drawRect(vec2(pillX, pillY), vec2(pillX + pillW, pillY + pillH),
      isSpeeding and rgbm(1, 0.4, 0.4, opacityMult) or accentCol, 4 * scale, 1.5)

    ui.pushDWriteFont(FONTS.archivo_black)
    local topTxt
    if isSpeeding then
      topTxt = "EXCESO VEL."
    elseif inGrace then
      topTxt = string.format("GRACIA %.1fs", graceRemaining)
    else
      topTxt = string.format("MAX %d KM/H", speedLimit)
    end
    local topSz = fontsize(8.5 * scale)
    local tm = ui.measureDWriteText(topTxt, topSz)
    ui.dwriteDrawText(topTxt, topSz, vec2(pillX + (pillW - tm.x) / 2, pillY + 4 * scale), rgbm(1, 1, 1, opacityMult))

    local spdTxt = isSpeeding
      and string.format("+%.0f KM/H", currentSpeed - speedLimit)
      or string.format("%.0f km/h", currentSpeed)
    local spdSz = fontsize(12 * scale)
    local sm = ui.measureDWriteText(spdTxt, spdSz)
    ui.dwriteDrawText(spdTxt, spdSz,
      vec2(pillX + (pillW - sm.x) / 2, pillY + pillH - sm.y - 4 * scale),
      isSpeeding and rgbm(1, 1, 0.3, opacityMult) or (inGrace and rgbm(1.0, 0.86, 0.35, opacityMult) or rgbm(0.25, 0.95, 0.45, opacityMult)))
    ui.popDWriteFont()
    rightReserved = pillW + 20 * scale
  elseif duration < INF_DURATION then
    local remaining = math.max(0, duration - (now - notif.timeReceived))
    local timerTxt = string.format("%.1fs", remaining)
    local tSz = fontsize(9.5 * scale)
    ui.pushDWriteFont(FONTS.archivo_bold)
    local tMeasure = ui.measureDWriteText(timerTxt, tSz)
    ui.dwriteDrawText(timerTxt, tSz,
      vec2(x + w - tMeasure.x - 12 * scale, y + 7 * scale),
      rgbm(0.80, 0.84, 0.90, 0.90 * opacityMult))
    ui.popDWriteFont()
    rightReserved = tMeasure.x + 22 * scale
  end

  -- Micro-cabecera corporativa dinámica
  local hdrStr = profile.leagueNameUpper .. "  •  " .. badge
  if notif.target and notif.target ~= "TODOS" then
    hdrStr = hdrStr .. "  ->  " .. string.upper(notif.target)
  end
  ui.pushDWriteFont(FONTS.archivo_black)
  ui.dwriteDrawText(hdrStr, fontsize(8.5 * scale), vec2(contentLeft, y + 7 * scale), accentCol)
  ui.popDWriteFont()

  -- Texto principal con auto-ajuste cacheado por notificación/escala/ancho (evita bucles por frame)
  local maxTextW = math.max(80, (x + w - rightReserved) - contentLeft)
  local cacheKey = string.format("%.2f|%.0f", scale, maxTextW)
  local displayText, mainFontSz, textSize

  ui.pushDWriteFont(FONTS.archivo_bold)
  if notif._fitKey == cacheKey and notif._fitText and notif._fitSize and notif._fitMeasure then
    displayText = notif._fitText
    mainFontSz  = notif._fitSize
    textSize    = notif._fitMeasure
  else
    displayText = notif.text or ""
    mainFontSz = fontsize(12.5 * scale)
    local minFontSz = fontsize(8 * scale)

    textSize = ui.measureDWriteText(displayText, mainFontSz)
    while textSize.x > maxTextW and mainFontSz > minFontSz do
      mainFontSz = mainFontSz - 0.5
      textSize = ui.measureDWriteText(displayText, mainFontSz)
    end
    if textSize.x > maxTextW then
      while textSize.x > maxTextW and #displayText > 4 do
        displayText = string.sub(displayText, 1, #displayText - 1)
        textSize = ui.measureDWriteText(displayText .. "...", mainFontSz)
      end
      displayText = displayText .. "..."
      textSize = ui.measureDWriteText(displayText, mainFontSz)
    end

    notif._fitKey     = cacheKey
    notif._fitText    = displayText
    notif._fitSize    = mainFontSz
    notif._fitMeasure = textSize
  end

  local mainY = y + 24 * scale + ((h - 30 * scale) - textSize.y) / 2
  ui.dwriteDrawText(displayText, mainFontSz, vec2(contentLeft, mainY), rgbm(0.97, 0.98, 1.0, opacityMult))
  ui.popDWriteFont()

  -- Barra de progreso inferior animada
  if duration < INF_DURATION then
    local elapsed = now - notif.timeReceived
    local ratio = anim.clamp(1.0 - (elapsed / duration), 0, 1)
    local barH = math.max(2.5, 3.5 * scale)
    local barY = y + h - barH
    ui.drawRectFilled(vec2(x + barW, barY), vec2(x + w, y + h), rgbm(1, 1, 1, 0.10 * opacityMult), 0)
    ui.drawRectFilled(vec2(x + barW, barY), vec2(x + barW + (w - barW) * ratio, y + h), accentCol, 0)
  end
end

local function getBannerPriority(notif)
  if notif.type == EVENT_TYPES.FLAG then return 3 end
  if notif.type == EVENT_TYPES.PENALTY or notif.type == EVENT_TYPES.FORMATION then return 2 end
  return 1
end

local function selectVisibleBanners(allNotifs, maxCount)
  local list = {}
  for _, n in ipairs(allNotifs or {}) do
    if not (n.type == EVENT_TYPES.FLAG and events.isSemaforoSubtype(n.severity)) and n.text and #n.text > 0 then
      table.insert(list, n)
    end
  end
  table.sort(list, function(a, b)
    local pa, pb = getBannerPriority(a), getBannerPriority(b)
    if pa ~= pb then return pa > pb end
    return (a.timeReceived or 0) > (b.timeReceived or 0)
  end)
  local cap = maxCount or MAX_VISIBLE_BANNERS
  if #list > cap then
    local trimmed = {}
    for i = 1, cap do trimmed[i] = list[i] end
    return trimmed
  end
  return list
end

local lastTrackedX, lastTrackedY = -1, -1

local function renderWindow(dt)
  -- Guardar automáticamente la posición si el usuario arrastró el banner con el mouse
  if ui.windowPos then
    local wp = ui.windowPos()
    if wp then
      local wx, wy = math.floor(wp.x), math.floor(wp.y)
      if lastTrackedX ~= -1 and (math.abs(wx - lastTrackedX) > 2 or math.abs(wy - lastTrackedY) > 2) then
        cfg.bannerPosX = wx
        cfg.bannerPosY = wy
      end
      lastTrackedX, lastTrackedY = wx, wy
    end
  end

  local scale = anim.clamp(cfg.bannerScale or 1.0, 0.5, 2.0)
  local w = BASE_W * scale
  local h = BASE_H * scale
  local spacing = 8 * scale
  local pad = 4

  -- Seleccionar hasta MAX_VISIBLE_BANNERS priorizados (Bandera > Sanción > Aviso)
  local banners = selectVisibleBanners(events.getActiveNotifications(), MAX_VISIBLE_BANNERS)

  if #banners == 0 then
    if storage.runtime.previewMode then
      local sample = {
        type = EVENT_TYPES.FLAG,
        severity = FLAG_SUBTYPES.VSC_START,
        target = "TODOS",
        text = "ARRASTRA ESTE BANNER CON EL MOUSE PARA UBICARLO",
        speedLimit = cfg.vscSpeedLimit or 80,
        timeReceived = os.clock() - 2.0,
        _isPreview = true,
      }
      ui.dummy(vec2(w + pad * 2, h + pad * 2))
      drawBroadcastCard(pad, pad, w, h, scale, sample, cfg.bannerOpacity or 0.94, 10.0)
    else
      -- Tamaño mínimo 1x1 cuando está vacío para evitar bloquear clics (click-through)
      ui.dummy(vec2(1, 1))
    end
    return
  end

  local totalH = (#banners * h) + ((#banners - 1) * spacing) + pad * 2
  ui.dummy(vec2(w + pad * 2, totalH))

  local now = os.clock()
  for idx, notif in ipairs(banners) do
    local dur = getDuration(notif.type, notif.severity)
    local elapsed = now - notif.timeReceived
    local alpha = 1.0
    if elapsed < 0.25 then
      alpha = anim.easeOutCubic(elapsed / 0.25)
    elseif dur < INF_DURATION and (dur - elapsed) < 0.45 then
      alpha = anim.clamp((dur - elapsed) / 0.45, 0, 1)
    end
    local slideOffset = (elapsed < 0.28) and ((1.0 - anim.easeOutCubic(elapsed / 0.28)) * -12 * scale) or 0
    local yPos = pad + (idx - 1) * (h + spacing) + slideOffset
    drawBroadcastCard(pad, yPos, w, h, scale, notif, (cfg.bannerOpacity or 0.94) * alpha, dur)
  end
end

return {
  update = update,
  renderWindow = renderWindow,
  getDuration = getDuration,
  selectVisibleBanners = selectVisibleBanners,
}
