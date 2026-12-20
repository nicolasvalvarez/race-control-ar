-- Race Control Argentina (@race_control_ar) - v0.1.0
-- Widget Arrastrable: Semáforo Clásico 3 Estados (Animación Despliegue / Repliegue)

local anim    = require('core.anim')
local profile = require('core.profile')
local storage = require('core.storage')
local events  = require('core.events')
local theme   = require('ui.theme')

local cfg = storage.data
local FLAG_SUBTYPES = events.FLAG_SUBTYPES

local BASE_W = 420
local BASE_H = 226

local lastTrackedX, lastTrackedY = -1, -1

local function renderWindow(dt)
  -- Guardar automáticamente la posición si el usuario arrastró el semáforo con el mouse
  if ui.windowPos then
    local wp = ui.windowPos()
    if wp then
      local wx, wy = math.floor(wp.x), math.floor(wp.y)
      if lastTrackedX ~= -1 and (math.abs(wx - lastTrackedX) > 2 or math.abs(wy - lastTrackedY) > 2) then
        cfg.lightsPosX = wx
        cfg.lightsPosY = wy
      end
      lastTrackedX, lastTrackedY = wx, wy
    end
  end

  local scale = anim.clamp(cfg.lightsScale or 1.0, 0.5, 2.0)
  local w = BASE_W * scale
  local h = BASE_H * scale

  -- Reservar área exacta del widget para arrastre fluido en CSP
  ui.dummy(vec2(w, h))

  local notif = events.getActiveSemaforoNotification()

  -- Modo vista previa / posicionar
  if not notif then
    if storage.runtime.previewMode then
      ui.drawImage("assets/SEMAFORO_APAGADO.png", vec2(0, 0), vec2(w, h), rgbm(1, 1, 1, 0.80))
      ui.drawRect(vec2(1, 1), vec2(w - 1, h - 1), theme.PALETTE.brand, 6, 2)
      ui.pushDWriteFont(theme.FONTS.archivo_black)
      local txt = "ARRASTRA EL SEMAFORO PARA UBICARLO"
      local sz = theme.fontsize(9.5 * scale)
      local m = ui.measureDWriteText(txt, sz)
      ui.drawRectFilled(vec2((w - m.x) / 2 - 8, h - m.y - 14), vec2((w + m.x) / 2 + 8, h - 4), rgbm(0, 0, 0, 0.85), 4)
      ui.dwriteDrawText(txt, sz, vec2((w - m.x) / 2, h - m.y - 10), rgbm(1, 1, 1, 1))
      ui.popDWriteFont()
    end
    return
  end

  local s = notif.severity
  local imgPath = nil
  if s == FLAG_SUBTYPES.SEMAFORO_APAGADO then
    imgPath = "assets/SEMAFORO_APAGADO.png"
  elseif s == FLAG_SUBTYPES.SEMAFORO_ROJO then
    imgPath = "assets/SEMAFORO_ROJO.png"
  elseif s == FLAG_SUBTYPES.SEMAFORO_VERDE then
    imgPath = "assets/SEMAFORO_VERDE.png"
  end

  if not imgPath then return end

  local elapsed = math.max(0, os.clock() - (notif.timeReceived or os.clock()))
  local offsetY = 0
  local alpha = 1.0

  if s == FLAG_SUBTYPES.SEMAFORO_APAGADO then
    -- Despliegue suave desde arriba (0.65s cubic ease-out)
    local t = anim.easeOutCubic(elapsed / 0.65)
    offsetY = anim.lerp(-h, 0, t)
    alpha = anim.clamp(t * 1.4, 0, 1)
  elseif s == FLAG_SUBTYPES.SEMAFORO_ROJO then
    -- Timeout de seguridad (15s) por si el comisario se desconecta a mitad de la secuencia
    if elapsed > 15.0 then return end
  elseif s == FLAG_SUBTYPES.SEMAFORO_VERDE then
    -- Repliegue suave hacia arriba en los últimos 0.45s antes de desaparecer
    local greenDur = profile.startLights.greenDuration or 5.0
    local remaining = greenDur - elapsed
    if remaining < 0.45 then
      local t = anim.easeInCubic((0.45 - remaining) / 0.45)
      offsetY = anim.lerp(0, -h, t)
      alpha = anim.clamp(1.0 - t, 0, 1)
    end
  end

  ui.drawImage(imgPath, vec2(0, offsetY), vec2(w, offsetY + h), rgbm(1, 1, 1, alpha))
end

return {
  renderWindow = renderWindow,
}
