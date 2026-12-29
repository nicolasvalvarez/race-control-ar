-- Race Control Argentina (@race_control_ar) - v0.1.0
-- Almacenamiento Persistente de Usuario, Escala, Posiciones de Ventanas y Perfiles de HUD

local profile = require('core.profile')

local HUD_PRESETS = {
  RACE = {
    id = "RACE",
    label = "Carrera",
    bannerScale = 1.0,
    lightsScale = 1.0,
    bannerOpacity = 0.94,
  },
  STEWARD = {
    id = "STEWARD",
    label = "Comisario",
    bannerScale = 0.85,
    lightsScale = 0.85,
    bannerOpacity = 0.96,
  },
  BROADCAST = {
    id = "BROADCAST",
    label = "Streaming / TV",
    bannerScale = 1.20,
    lightsScale = 1.15,
    bannerOpacity = 0.98,
  },
}

local data = ac.storage({
  soundLevel       = 6,
  soundMuted       = false,
  soundFlags       = true,
  soundVscFcy      = true,
  soundPenalties   = true,
  soundStartLights = true,
  bannerScale      = 1.0,
  lightsScale      = 1.0,
  bannerOpacity    = 0.94,
  bannerPosX       = -1, -- -1 = posición por defecto (centrado arriba)
  bannerPosY       = -1,
  lightsPosX       = -1,
  lightsPosY       = -1,
  vscSpeedLimit    = profile.neutralization.defaultVscLimit or 80,
  fcySpeedLimit    = profile.neutralization.defaultFcyLimit or 80,
  activePreset     = "RACE",
})

-- Sanitización defensiva
if data.soundLevel == nil or data.soundLevel < 0 or data.soundLevel > 10 then data.soundLevel = 6 end
if data.soundMuted == nil then data.soundMuted = false end
if data.soundFlags == nil then data.soundFlags = true end
if data.soundVscFcy == nil then data.soundVscFcy = true end
if data.soundPenalties == nil then data.soundPenalties = true end
if data.soundStartLights == nil then data.soundStartLights = true end
if data.bannerScale == nil or data.bannerScale < 0.5 or data.bannerScale > 2.0 then data.bannerScale = 1.0 end
if data.lightsScale == nil or data.lightsScale < 0.5 or data.lightsScale > 2.0 then data.lightsScale = 1.0 end
if data.bannerOpacity == nil or data.bannerOpacity < 0.30 or data.bannerOpacity > 1.0 then data.bannerOpacity = 0.94 end
if data.bannerPosX == nil then data.bannerPosX = -1 end
if data.bannerPosY == nil then data.bannerPosY = -1 end
if data.lightsPosX == nil then data.lightsPosX = -1 end
if data.lightsPosY == nil then data.lightsPosY = -1 end
if data.vscSpeedLimit == nil or data.vscSpeedLimit < 30 then data.vscSpeedLimit = profile.neutralization.defaultVscLimit or 80 end
if data.fcySpeedLimit == nil or data.fcySpeedLimit < 30 then data.fcySpeedLimit = profile.neutralization.defaultFcyLimit or 80 end
if data.activePreset == nil then data.activePreset = "RACE" end

-- Estado de UI en memoria (no persistido)
local runtime = {
  previewMode = false,
  positionsRestored = false,
}

-- Acceso seguro a ventanas de CSP por título (estilo CMRT)
local function getAppWindowByTitle(title)
  local ok, win = pcall(function()
    if not ac.getAppWindows or not ac.accessAppWindow then return nil end
    local all = ac.getAppWindows()
    for i = 1, #all do
      local app = all[i]
      if app and app.title == title and app.name then
        return ac.accessAppWindow(app.name)
      end
    end
    return nil
  end)
  return ok and win or nil
end

local function ensureHudWindowsVisible()
  local bw = getAppWindowByTitle("RCA Banner")
  if bw then pcall(function() bw:setVisible(true) end) end
  local lw = getAppWindowByTitle("RCA Semaforo")
  if lw then pcall(function() lw:setVisible(true) end) end
end

local function saveCurrentPositions()
  local bw = getAppWindowByTitle("RCA Banner")
  if bw then
    pcall(function()
      local p = bw:position()
      if p and p.x >= 0 and p.y >= 0 then
        data.bannerPosX = math.floor(p.x)
        data.bannerPosY = math.floor(p.y)
      end
    end)
  end
  local lw = getAppWindowByTitle("RCA Semaforo")
  if lw then
    pcall(function()
      local p = lw:position()
      if p and p.x >= 0 and p.y >= 0 then
        data.lightsPosX = math.floor(p.x)
        data.lightsPosY = math.floor(p.y)
      end
    end)
  end
end

local function restoreSavedPositions()
  if runtime.positionsRestored then return end
  runtime.positionsRestored = true

  if data.bannerPosX >= 0 and data.bannerPosY >= 0 then
    local bw = getAppWindowByTitle("RCA Banner")
    if bw then
      pcall(function() bw:move(vec2(data.bannerPosX, data.bannerPosY)) end)
    end
  end
  if data.lightsPosX >= 0 and data.lightsPosY >= 0 then
    local lw = getAppWindowByTitle("RCA Semaforo")
    if lw then
      pcall(function() lw:move(vec2(data.lightsPosX, data.lightsPosY)) end)
    end
  end
end

local function centerHudWindows()
  local sim = ac.getSim()
  local sw = (sim and sim.windowWidth) or 1920
  local sh = (sim and sim.windowHeight) or 1080

  local bx = math.floor((sw - (640 * (data.bannerScale or 1.0))) / 2)
  local by = math.floor(sh * 0.08)
  local lx = math.floor((sw - (420 * (data.lightsScale or 1.0))) / 2)
  local ly = math.floor(sh * 0.16)

  data.bannerPosX, data.bannerPosY = bx, by
  data.lightsPosX, data.lightsPosY = lx, ly

  local bw = getAppWindowByTitle("RCA Banner")
  if bw then pcall(function() bw:move(vec2(bx, by)) end) end
  local lw = getAppWindowByTitle("RCA Semaforo")
  if lw then pcall(function() lw:move(vec2(lx, ly)) end) end
end

local function applyPreset(presetId)
  local preset = HUD_PRESETS[presetId]
  if not preset then return false end
  -- Solo aplica escala y opacidad; NUNCA borra la ubicación personalizada del usuario
  data.bannerScale = preset.bannerScale
  data.lightsScale = preset.lightsScale
  data.bannerOpacity = preset.bannerOpacity
  data.activePreset = preset.id
  return true
end

local function resetDefaults()
  data.soundLevel = 6
  data.soundMuted = false
  data.soundFlags = true
  data.soundVscFcy = true
  data.soundPenalties = true
  data.soundStartLights = true
  applyPreset("RACE")
  data.vscSpeedLimit = profile.neutralization.defaultVscLimit or 80
  data.fcySpeedLimit = profile.neutralization.defaultFcyLimit or 80
  centerHudWindows()
end

return {
  data = data,
  runtime = runtime,
  HUD_PRESETS = HUD_PRESETS,
  applyPreset = applyPreset,
  resetDefaults = resetDefaults,
  ensureHudWindowsVisible = ensureHudWindowsVisible,
  saveCurrentPositions = saveCurrentPositions,
  restoreSavedPositions = restoreSavedPositions,
  centerHudWindows = centerHudWindows,
}
