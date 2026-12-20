-- Race Control Argentina (@race_control_ar) - v0.1.0
-- Ciclo de Vida de Sesión (estilo CMRT: ac.onSessionStart + detección de reinicio online)

local listeners = {}
local lastSessionIndex = -1
local lastSessionTime = -999999

local function getSessionName()
  local ok, name = pcall(function()
    local s = ac.getSession(ac.getSim().currentSessionIndex)
    if s and s.name and s.name ~= "" then return s.name end
    local t = ac.getSim().raceSessionType
    if t == ac.SessionType.Practice then return "PRACTICA"
    elseif t == ac.SessionType.Qualify then return "CLASIFICACION"
    elseif t == ac.SessionType.Race then return "CARRERA"
    end
    return "SESION"
  end)
  return (ok and name) or "SESION"
end

local function notifySessionStart()
  local sName = getSessionName()
  ac.log("[RCA_Session] Cambio/Inicio de sesión detectado: " .. sName)
  for _, cb in ipairs(listeners) do
    pcall(cb, sName)
  end
end

local function onSessionReset(callback)
  if type(callback) == "function" then
    table.insert(listeners, callback)
  end
end

local function init()
  local sim = ac.getSim()
  if sim then
    lastSessionIndex = sim.currentSessionIndex or -1
    lastSessionTime = sim.currentSessionTime or 0
    if not sim.isOnlineRace and ac.onSessionStart then
      pcall(function()
        ac.onSessionStart(function()
          notifySessionStart()
        end)
      end)
    end
  end
end

local function update(dt)
  local sim = ac.getSim()
  if not sim then return end

  local curIdx = sim.currentSessionIndex or -1
  local curTime = sim.currentSessionTime or 0

  -- En online (o cambio de sesión), detectar salto de índice o reinicio de tiempo
  if lastSessionIndex ~= -1 and curIdx ~= lastSessionIndex then
    lastSessionIndex = curIdx
    lastSessionTime = curTime
    notifySessionStart()
    return
  end

  if sim.isOnlineRace and lastSessionTime > 5.0 and curTime < (lastSessionTime - 5.0) then
    lastSessionTime = curTime
    notifySessionStart()
    return
  end

  lastSessionIndex = curIdx
  lastSessionTime = curTime
end

return {
  init = init,
  update = update,
  onSessionReset = onSessionReset,
  getSessionName = getSessionName,
}
