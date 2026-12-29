-- Race Control Argentina (@race_control_ar) - v0.1.0
-- Motor de Audio Unificado (volumen global, cero superposición)

local storage = require('core.storage')
local cfg = storage.data

local currentAudioEvent = nil

local function stop()
  if currentAudioEvent then
    pcall(function()
      if currentAudioEvent:isValid() then
        currentAudioEvent:stop()
      end
    end)
    currentAudioEvent = nil
  end
end

local function isCategoryEnabled(category)
  if category == "flags" then return cfg.soundFlags ~= false end
  if category == "vsc_fcy" then return cfg.soundVscFcy ~= false end
  if category == "penalties" then return cfg.soundPenalties ~= false end
  if category == "start_lights" then return cfg.soundStartLights ~= false end
  return true
end

local function play(file, volumeScale, category)
  if not file or #file == 0 then return end
  if cfg.soundMuted or (cfg.soundLevel ~= nil and cfg.soundLevel <= 0) then
    return
  end
  if not isCategoryEnabled(category) then
    return
  end

  pcall(function()
    stop()
    local base = __dirname or "."
    local candidates = {
      base .. '\\audio\\' .. file,
      base .. '\\' .. file,
      ac.getFolder(ac.FolderID.ACApps) .. '/lua/race_control_ar/audio/' .. file,
    }

    local e = nil
    for _, path in ipairs(candidates) do
      local attempt = ac.AudioEvent.fromFile({
        filename = path,
        use3D = false,
        loop = false,
      }, false)
      if attempt and attempt:isValid() then
        e = attempt
        break
      end
    end

    if e and e:isValid() then
      local level = cfg.soundLevel or 6
      local scale = (volumeScale ~= nil) and volumeScale or 1.0
      local volMult = (level / 5.0) * 4.5 * scale
      e.volume = volMult
      e.cameraExteriorMultiplier = 1
      e.cameraInteriorMultiplier = 1
      e.cameraTrackMultiplier = 1
      e:start()
      currentAudioEvent = e
      ac.log(string.format("[RCA_Audio] Play: %s (Nivel %d, Vol %.2f)", file, level, volMult))
    else
      ac.warn("[RCA_Audio] Archivo no encontrado: " .. tostring(file))
    end
  end)
end

local function test()
  play('level_test.wav', 1.0)
end

return {
  play = play,
  stop = stop,
  test = test,
}
