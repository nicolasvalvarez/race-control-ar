-- Race Control Argentina (@race_control_ar) - v0.1.0
-- Autenticación Open-Source Segura: Admin Nativo AC + SteamIDs + Hash SHA-256 opcional en league_profile.ini
-- Estado de desbloqueo solo en memoria (se bloquea automáticamente al reiniciar o cambiar de sesión).

local profile = require('core.profile')

-- ── SHA-256 puro en LuaJIT (bit.*) como fallback portable cuando ac.checksumSHA256 no existe ──
local sha256Fallback
do
  local okBit, bit = pcall(require, 'bit')
  if okBit and bit then
    local band, bor, bxor, bnot = bit.band, bit.bor, bit.bxor, bit.bnot
    local rshift, lshift, ror = bit.rshift, bit.lshift, bit.ror
    local K = {
      0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
      0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
      0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
      0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
      0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
      0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
      0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
      0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
    }
    local function u32add(a, b) return band(a + b, 0xffffffff) end
    local function toHex32(n)
      if n < 0 then n = n + 4294967296 end
      return string.format("%08x", n)
    end
    sha256Fallback = function(msg)
      local len = #msg
      local bitLen = len * 8
      msg = msg .. "\128" .. string.rep("\0", (55 - len) % 64)
      local hi = math.floor(bitLen / 4294967296)
      local lo = bitLen % 4294967296
      msg = msg .. string.char(
        band(rshift(hi, 24), 0xff), band(rshift(hi, 16), 0xff), band(rshift(hi, 8), 0xff), band(hi, 0xff),
        band(rshift(lo, 24), 0xff), band(rshift(lo, 16), 0xff), band(rshift(lo, 8), 0xff), band(lo, 0xff)
      )
      local h0, h1, h2, h3 = 0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a
      local h4, h5, h6, h7 = 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19
      local w = {}
      for chunk = 1, #msg, 64 do
        for i = 0, 15 do
          local o = chunk + i * 4
          local b1, b2, b3, b4 = string.byte(msg, o, o + 3)
          w[i] = bor(lshift(b1, 24), lshift(b2, 16), lshift(b3, 8), b4)
        end
        for i = 16, 63 do
          local s0 = bxor(ror(w[i - 15], 7), ror(w[i - 15], 18), rshift(w[i - 15], 3))
          local s1 = bxor(ror(w[i - 2], 17), ror(w[i - 2], 19), rshift(w[i - 2], 10))
          w[i] = u32add(u32add(w[i - 16], s0), u32add(w[i - 7], s1))
        end
        local a, b, c, d, e, f, g, h = h0, h1, h2, h3, h4, h5, h6, h7
        for i = 0, 63 do
          local S1 = bxor(ror(e, 6), ror(e, 11), ror(e, 25))
          local ch = bxor(band(e, f), band(bnot(e), g))
          local temp1 = u32add(u32add(u32add(h, S1), ch), u32add(K[i + 1], w[i]))
          local S0 = bxor(ror(a, 2), ror(a, 13), ror(a, 22))
          local maj = bxor(band(a, b), band(a, c), band(b, c))
          local temp2 = u32add(S0, maj)
          h, g, f = g, f, e
          e = u32add(d, temp1)
          d, c, b = c, b, a
          a = u32add(temp1, temp2)
        end
        h0, h1, h2, h3 = u32add(h0, a), u32add(h1, b), u32add(h2, c), u32add(h3, d)
        h4, h5, h6, h7 = u32add(h4, e), u32add(h5, f), u32add(h6, g), u32add(h7, h)
      end
      return toHex32(h0) .. toHex32(h1) .. toHex32(h2) .. toHex32(h3)
          .. toHex32(h4) .. toHex32(h5) .. toHex32(h6) .. toHex32(h7)
    end
  end
end

local function hashPassword(str)
  local salt = (profile.passSalt and profile.passSalt ~= "") and profile.passSalt or "RCA#2026!"
  local salted = salt .. ":" .. tostring(str or "")
  if ac and ac.checksumSHA256 then
    local ok, hex = pcall(ac.checksumSHA256, salted)
    if ok and type(hex) == "string" and #hex == 64 then
      return string.lower(hex)
    end
  end
  if sha256Fallback then
    return sha256Fallback(salted)
  end
  return ""
end

-- Estado únicamente en memoria (NUNCA persistido en ac.storage entre sesiones/servidores)
local state = {
  unlocked = false,
  enteredPassword = "",
  errorMsg = "",
  mySteamId = nil,
}

local function hasLocalPasswordConfigured()
  return profile.adminPassHash ~= nil and #profile.adminPassHash == 64
end

local function getLocalSteamId()
  if state.mySteamId ~= nil then return state.mySteamId end
  local ok, id = pcall(function()
    if ac.getUserSteamID then return tostring(ac.getUserSteamID()) end
    return ""
  end)
  state.mySteamId = (ok and id) or ""
  return state.mySteamId
end

local function isNativeServerAdmin()
  local sim = ac.getSim()
  if not sim or not sim.isOnlineRace then
    return true -- Práctica / offline siempre habilitado
  end
  if (ac.isAdmin and ac.isAdmin()) or (sim.isAdmin == true) then
    return true
  end
  local sid = getLocalSteamId()
  if sid ~= "" and profile.stewardSteamIds[sid] then
    return true
  end
  return false
end

local function isAuthorized()
  if isNativeServerAdmin() then return true end
  return hasLocalPasswordConfigured() and state.unlocked == true
end

-- Verifica si un emisor remoto (ac.StateCar o índice de auto) está autorizado a emitir eventos de Race Control
local function isRemoteSenderAuthorized(senderOrIndex)
  local sim = ac.getSim()
  if not sim or not sim.isOnlineRace then
    return true
  end
  if senderOrIndex == nil then
    return false
  end

  local idx = nil
  local car = nil
  if type(senderOrIndex) == "number" then
    idx = senderOrIndex
    if idx < 0 then return false end
    local okC, c = pcall(ac.getCar, idx)
    if okC then car = c end
  elseif type(senderOrIndex) == "table" or type(senderOrIndex) == "cdata" then
    car = senderOrIndex
    idx = car.index
  elseif type(senderOrIndex) == "string" then
    if profile.stewardNames[string.lower(senderOrIndex)] then
      return true
    end
    return not profile.security.requireVerifiedSender
  end

  if idx == 0 then
    return isAuthorized()
  end

  if car and car.isAdmin == true then
    return true
  end

  if idx ~= nil then
    if ac.getDriverSteamID then
      local okS, sid = pcall(ac.getDriverSteamID, idx)
      if okS and sid and profile.stewardSteamIds[tostring(sid)] then
        return true
      end
    end
    if ac.getDriverName then
      local okN, dName = pcall(ac.getDriverName, idx)
      if okN and dName and profile.stewardNames[string.lower(tostring(dName))] then
        return true
      end
    end
  end

  return not profile.security.requireVerifiedSender
end

local function tryUnlock(pass)
  if not hasLocalPasswordConfigured() then
    state.errorMsg = "Clave local deshabilitada. Inicia sesión con /admin en el servidor."
    return false
  end
  if not pass or #pass == 0 then
    state.errorMsg = "Ingrese la clave de administrador."
    return false
  end
  if hashPassword(pass) == profile.adminPassHash then
    state.unlocked = true
    state.errorMsg = ""
    state.enteredPassword = ""
    return true
  end
  state.errorMsg = "Clave incorrecta. Intente nuevamente."
  return false
end

local function lock()
  state.unlocked = false
  state.errorMsg = ""
  state.enteredPassword = ""
end

local function init()
  -- Sin escucha de /admin en chat para evitar reutilización de contraseñas del servidor
end

return {
  init = init,
  hashPassword = hashPassword,
  hasLocalPasswordConfigured = hasLocalPasswordConfigured,
  isAuthorized = isAuthorized,
  isNativeServerAdmin = isNativeServerAdmin,
  isRemoteSenderAuthorized = isRemoteSenderAuthorized,
  tryUnlock = tryUnlock,
  lock = lock,
  getLocalSteamId = getLocalSteamId,
  state = state,
}
