-- Race Control Argentina (@race_control_ar) - v0.2.0
-- Steward Ledger: Investigaciones, Sanciones Acumuladas por Piloto y Pit-Tracking (DT / Stop & Go)

local profile = require('core.profile')
local auth    = require('core.auth')
local events  = require('core.events')
local race    = require('core.race_state')

local EVENT_TYPES = events.EVENT_TYPES
local FLAG_SUBTYPES = events.FLAG_SUBTYPES

local STATUS = {
  INVESTIGATING = "INVESTIGATING",
  PENDING       = "PENDING",
  SERVED        = "SERVED",
  REVOKED       = "REVOKED",
  NFA           = "NFA",
}

local KIND = {
  INVESTIGATION = "INVESTIGATION",
  TIME          = "TIME",
  DT            = "DT",
  SG            = "SG",
  WARNING       = "WARNING",
  DQ            = "DQ",
}

local entries = {}      -- Lista ordenada (más reciente primero)
local pitTrackers = {}  -- [carIndex] = { inPit, wasNeutralized, stopSec }
local nextId = 1

local function parsePenaltyDescriptor(label)
  local up = string.upper(tostring(label or ""))
  if up:find("DRIVE THROUGH", 1, true) or up == "DT" then
    return { kind = KIND.DT, timeSec = 0, stopSec = 0, label = label or "DRIVE THROUGH" }
  end
  if up:find("STOP", 1, true) or up:find("S&G", 1, true) then
    local sec = tonumber(up:match("(%d+)%s*S")) or 10
    return { kind = KIND.SG, timeSec = 0, stopSec = sec, label = label or ("STOP & GO " .. sec .. "s") }
  end
  local plusSec = tonumber(up:match("%+(%d+)"))
  if plusSec and plusSec > 0 then
    return { kind = KIND.TIME, timeSec = plusSec, stopSec = 0, label = label or ("+" .. plusSec .. "s") }
  end
  if up:find("DESCALIF", 1, true) or up:find("DQ", 1, true) then
    return { kind = KIND.DQ, timeSec = 0, stopSec = 0, label = label or "DESCALIFICACION (DQ)" }
  end
  return { kind = KIND.WARNING, timeSec = 0, stopSec = 0, label = label or "ADVERTENCIA" }
end

local function findCarIndexByDriver(driverName)
  if not driverName or driverName == "" or driverName == "TODOS" then return nil end
  local sim = ac.getSim()
  if not sim or not sim.carsCount then return nil end
  for i = 0, sim.carsCount - 1 do
    local n = ac.getDriverName(i)
    if n == driverName then return i end
  end
  return nil
end

local function getDriverMeta(driverName)
  local idx = findCarIndexByDriver(driverName)
  local lap = 0
  local steamId = ""
  if idx ~= nil then
    local c = ac.getCar(idx)
    if c and c.lapCount then lap = c.lapCount end
    if ac.getDriverSteamID then
      local ok, sid = pcall(function() return ac.getDriverSteamID(idx) end)
      if ok and sid then steamId = tostring(sid) end
    end
  end
  return idx, lap, steamId
end

local function findEntryById(id)
  for _, e in ipairs(entries) do
    if e.id == id then return e end
  end
  return nil
end

local function isNeutralizationActive()
  local sev = race.getActiveFlagSeverity()
  return sev == FLAG_SUBTYPES.PACE_CAR or
         sev == FLAG_SUBTYPES.VSC_START or
         sev == FLAG_SUBTYPES.FCY_START
end

local function openInvestigation(driverName, reason)
  if not auth.isAuthorized() then return nil, "No autorizado" end
  if not driverName or driverName == "" or driverName == "TODOS" then
    return nil, "Selecciona un piloto específico para investigar"
  end

  local _, lap, steamId = getDriverMeta(driverName)
  local issuer = ac.getDriverName(0) or "Comisario"
  local cleanReason = (reason and reason ~= "") and reason or "INCIDENTE EN PISTA"

  local entry = {
    id             = nextId,
    driver         = driverName,
    steamId        = steamId,
    issuer         = issuer,
    issuedLap      = lap,
    issuedAt       = os.clock(),
    kind           = KIND.INVESTIGATION,
    label          = "BAJO INVESTIGACION",
    reason         = cleanReason,
    timeSec        = 0,
    stopSec        = 0,
    status         = STATUS.INVESTIGATING,
    overdue        = false,
    overdueAlerted = false,
    servedManual   = false,
  }
  nextId = nextId + 1
  table.insert(entries, 1, entry)

  events.sendMessage(EVENT_TYPES.INFO, driverName,
    "BAJO INVESTIGACION: " .. cleanReason, 0)
  return entry, "Investigación abierta -> " .. driverName
end

local function issuePenalty(driverName, penaltyLabel, reason, fromInvestigationId)
  if not auth.isAuthorized() then return nil, "No autorizado" end
  if not driverName or driverName == "" or driverName == "TODOS" then
    return nil, "Selecciona un piloto específico para sancionar"
  end

  local desc = parsePenaltyDescriptor(penaltyLabel)
  local _, lap, steamId = getDriverMeta(driverName)
  local issuer = ac.getDriverName(0) or "Comisario"
  local cleanReason = (reason and reason ~= "") and reason or ""

  local entry = nil
  if fromInvestigationId then
    local candidate = findEntryById(fromInvestigationId)
    if candidate and candidate.status == STATUS.INVESTIGATING and candidate.driver == driverName then
      entry = candidate
    end
  end

  if entry then
    entry.kind           = desc.kind
    entry.label          = desc.label
    entry.timeSec        = desc.timeSec
    entry.stopSec        = desc.stopSec
    entry.status         = STATUS.PENDING
    entry.issuedLap      = lap
    entry.issuedAt       = os.clock()
    entry.issuer         = issuer
    entry.overdue        = false
    entry.overdueAlerted = false
    if cleanReason ~= "" then entry.reason = cleanReason end
  else
    entry = {
      id             = nextId,
      driver         = driverName,
      steamId        = steamId,
      issuer         = issuer,
      issuedLap      = lap,
      issuedAt       = os.clock(),
      kind           = desc.kind,
      label          = desc.label,
      reason         = cleanReason,
      timeSec        = desc.timeSec,
      stopSec        = desc.stopSec,
      status         = STATUS.PENDING,
      overdue        = false,
      overdueAlerted = false,
      servedManual   = false,
    }
    nextId = nextId + 1
    table.insert(entries, 1, entry)
  end

  local bannerTxt = (cleanReason ~= "")
    and ("SANCION (" .. desc.label .. "): " .. cleanReason)
    or ("SANCION: " .. desc.label)
  events.sendMessage(EVENT_TYPES.PENALTY, driverName, bannerTxt, 0)
  return entry, desc.label .. " -> " .. driverName
end

local function closeInvestigationNFA(id)
  if not auth.isAuthorized() then return false, "No autorizado" end
  local e = findEntryById(id)
  if not e then return false, "Registro no encontrado" end
  e.status = STATUS.NFA
  events.logStewardAlert(e.driver, "INVESTIGACION CERRADA SIN SANCION (NFA): " .. (e.reason or ""), 0)
  return true, "NFA registrado -> " .. e.driver
end

local function markServed(id, manual)
  if not auth.isAuthorized() then return false, "No autorizado" end
  local e = findEntryById(id)
  if not e then return false, "Registro no encontrado" end
  if e.status ~= STATUS.PENDING then return false, "La sanción no está pendiente" end
  e.status = STATUS.SERVED
  e.overdue = false
  e.servedManual = manual == true
  local suffix = manual and "(manual)" or "(detectado en boxes)"
  events.logStewardAlert(e.driver, string.format("SANCION CUMPLIDA %s: %s", suffix, e.label), 0)
  return true, "Marcada cumplida -> " .. e.driver
end

local function revoke(id)
  if not auth.isAuthorized() then return false, "No autorizado" end
  local e = findEntryById(id)
  if not e then return false, "Registro no encontrado" end
  e.status = STATUS.REVOKED
  e.overdue = false
  events.logStewardAlert(e.driver, "SANCION REVOCADA: " .. e.label, 0)
  return true, "Sanción revocada -> " .. e.driver
end

local function findOldestPendingPitPenalty(driverName)
  local oldest = nil
  for i = #entries, 1, -1 do
    local e = entries[i]
    if e.driver == driverName and e.status == STATUS.PENDING and (e.kind == KIND.DT or e.kind == KIND.SG) then
      oldest = e
      break
    end
  end
  return oldest
end

local function update(dt)
  if not auth.isAuthorized() then return end

  local sim = ac.getSim()
  if not sim or not sim.carsCount then return end

  local allowUnderNeut = profile.penalties and profile.penalties.allowServeUnderNeutralization == true
  local maxLaps = (profile.penalties and profile.penalties.maxLapsToServe) or 3
  local neutralized = isNeutralizationActive()

  -- 1. Verificar vencimiento por vueltas (> maxLaps) en DT / S&G pendientes
  for _, e in ipairs(entries) do
    if e.status == STATUS.PENDING and (e.kind == KIND.DT or e.kind == KIND.SG) then
      local idx = findCarIndexByDriver(e.driver)
      if idx ~= nil then
        local c = ac.getCar(idx)
        if c and c.isConnected ~= false and c.lapCount then
          local elapsedLaps = c.lapCount - (e.issuedLap or 0)
          if elapsedLaps > maxLaps then
            e.overdue = true
            if not e.overdueAlerted then
              e.overdueAlerted = true
              events.logStewardAlert(e.driver,
                string.format("ALERTA SANCION VENCIDA (>%d vueltas sin cumplir): %s", maxLaps, e.label), 0)
            end
          end
        end
      end
    end
  end

  -- 2. Seguimiento automático de paso/detención en boxes (DT y Stop & Go)
  for i = 0, sim.carsCount - 1 do
    local drv = ac.getDriverName(i)
    local pending = drv and findOldestPendingPitPenalty(drv) or nil
    local c = ac.getCar(i)

    if pending and c and c.isConnected ~= false then
      local pt = pitTrackers[i]
      local inPitNow = c.isInPitlane == true
      if not pt then
        pt = { inPit = false, wasNeutralized = false, stopSec = 0, ignoreCurrentVisit = inPitNow }
        pitTrackers[i] = pt
      end

      if pt.ignoreCurrentVisit then
        if not inPitNow then
          pt.ignoreCurrentVisit = false
        end
      elseif inPitNow and not pt.inPit then
        pt.inPit = true
        pt.wasNeutralized = neutralized
        pt.stopSec = 0
      elseif inPitNow and pt.inPit then
        if neutralized then pt.wasNeutralized = true end
        if (c.speedKmh or 0) < 1.5 then
          pt.stopSec = pt.stopSec + dt
        end
      elseif (not inPitNow) and pt.inPit then
        -- Salió de boxes: evaluar cumplimiento
        local canServe = allowUnderNeut or (not pt.wasNeutralized)
        if canServe then
          if pending.kind == KIND.DT then
            markServed(pending.id, false)
          elseif pending.kind == KIND.SG then
            local req = math.max(1.0, (pending.stopSec or 10) - 0.5)
            if pt.stopSec >= req then
              markServed(pending.id, false)
            end
          end
        end
        pt.inPit = false
        pt.wasNeutralized = false
        pt.stopSec = 0
      end
    elseif pitTrackers[i] then
      pitTrackers[i] = nil
    end
  end
end

local function getDriverSummaries()
  local byDriver = {}
  local order = {}

  for _, e in ipairs(entries) do
    if e.status ~= STATUS.REVOKED and e.status ~= STATUS.NFA then
      local s = byDriver[e.driver]
      if not s then
        s = {
          driver             = e.driver,
          steamId            = e.steamId or "",
          totalTimeSec       = 0,
          pendingDT          = 0,
          pendingSG          = 0,
          servedCount        = 0,
          investigatingCount = 0,
          warningsCount      = 0,
          overdueCount       = 0,
          dq                 = false,
        }
        byDriver[e.driver] = s
        table.insert(order, s)
      end

      if e.status == STATUS.INVESTIGATING then
        s.investigatingCount = s.investigatingCount + 1
      elseif e.status == STATUS.SERVED then
        s.servedCount = s.servedCount + 1
      elseif e.status == STATUS.PENDING then
        if e.kind == KIND.TIME then
          s.totalTimeSec = s.totalTimeSec + (e.timeSec or 0)
        elseif e.kind == KIND.DT then
          s.pendingDT = s.pendingDT + 1
          if e.overdue then s.overdueCount = s.overdueCount + 1 end
        elseif e.kind == KIND.SG then
          s.pendingSG = s.pendingSG + 1
          if e.overdue then s.overdueCount = s.overdueCount + 1 end
        elseif e.kind == KIND.WARNING then
          s.warningsCount = s.warningsCount + 1
        elseif e.kind == KIND.DQ then
          s.dq = true
        end
      end
    end
  end

  table.sort(order, function(a, b)
    if a.overdueCount ~= b.overdueCount then return a.overdueCount > b.overdueCount end
    local ap = a.pendingDT + a.pendingSG
    local bp = b.pendingDT + b.pendingSG
    if ap ~= bp then return ap > bp end
    if a.totalTimeSec ~= b.totalTimeSec then return a.totalTimeSec > b.totalTimeSec end
    return a.driver < b.driver
  end)

  return order
end

local function resetForNewSession()
  entries = {}
  pitTrackers = {}
  nextId = 1
end

return {
  STATUS = STATUS,
  KIND = KIND,
  parsePenaltyDescriptor = parsePenaltyDescriptor,
  openInvestigation = openInvestigation,
  issuePenalty = issuePenalty,
  closeInvestigationNFA = closeInvestigationNFA,
  markServed = markServed,
  revoke = revoke,
  update = update,
  getEntries = function() return entries end,
  getDriverSummaries = getDriverSummaries,
  resetForNewSession = resetForNewSession,
}
