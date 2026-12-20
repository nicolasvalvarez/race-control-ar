-- Race Control Argentina (@race_control_ar) - v0.1.0
-- Motor de Animaciones Independientes de FPS (estilo CMRT)

local M = {}

function M.clamp(v, lo, hi)
  if v < lo then return lo end
  if v > hi then return hi end
  return v
end

function M.lerp(a, b, t)
  return a + (b - a) * t
end

function M.remap(value, oldMin, oldMax, newMin, newMax)
  if oldMax == oldMin then return newMin end
  return newMin + (value - oldMin) * (newMax - newMin) / (oldMax - oldMin)
end

-- Amortiguación exponencial independiente de FPS
function M.damp(current, target, lambda, dt)
  local factor = 1 - math.exp(-(lambda or 10) * math.max(0, dt or 0.016))
  return current + (target - current) * factor
end

function M.easeOutCubic(t)
  t = M.clamp(t, 0, 1)
  local inv = 1 - t
  return 1 - (inv * inv * inv)
end

function M.easeInCubic(t)
  t = M.clamp(t, 0, 1)
  return t * t * t
end

function M.easeOutQuad(t)
  t = M.clamp(t, 0, 1)
  return 1 - (1 - t) * (1 - t)
end

function M.easeOutBack(t)
  t = M.clamp(t, 0, 1)
  local c1 = 1.70158
  local c3 = c1 + 1
  local u = t - 1
  return 1 + c3 * (u * u * u) + c1 * (u * u)
end

function M.colorLerp(c1, c2, t)
  t = M.clamp(t, 0, 1)
  return rgbm(
    M.lerp(c1.r, c2.r, t),
    M.lerp(c1.g, c2.g, t),
    M.lerp(c1.b, c2.b, t),
    M.lerp(c1.mult, c2.mult, t)
  )
end

return M
