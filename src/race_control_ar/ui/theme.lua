-- Race Control Argentina (@race_control_ar) - v0.1.0
-- Capa 2 (UI): Paleta Oficial RCA (#0A0F1A, #D8DEE9, #74ACDF, #F6B40E, #FFFFFF)

local profile = require('core.profile')

local celeste = profile.accentColor    or rgbm(116 / 255, 172 / 255, 223 / 255, 1.0) -- #74ACDF
local dorado  = profile.secondaryColor or rgbm(246 / 255, 180 / 255,  14 / 255, 1.0) -- #F6B40E

local PALETTE = {
  -- Superficies oscuras profundas (#0A0F1A Azul Marino RCA)
  bgWindow      = rgbm(10 / 255, 15 / 255, 26 / 255, 0.96), -- #0A0F1A
  bgCard        = rgbm(16 / 255, 24 / 255, 40 / 255, 0.95),
  bgHeader      = rgbm( 7 / 255, 11 / 255, 20 / 255, 0.98),
  borderSubtle  = rgbm(44 / 255, 58 / 255, 82 / 255, 0.78),
  borderActive  = rgbm(celeste.r, celeste.g, celeste.b, 0.85),

  -- Identidad Race Control Argentina
  brand         = celeste,                                    -- #74ACDF Celeste Argentino
  brandDark     = rgbm(celeste.r * 0.42, celeste.g * 0.42, celeste.b * 0.42, 0.92),
  accent        = celeste,                                    -- #74ACDF
  gold          = dorado,                                     -- #F6B40E Sol de Mayo
  white         = rgbm(1.00, 1.00, 1.00, 1.00),               -- #FFFFFF

  -- Estados FIA sobrios (sin neón estridente)
  green         = rgbm(0.14, 0.76, 0.40, 1.00),
  greenDark     = rgbm(0.08, 0.30, 0.18, 0.92),
  yellow        = dorado,                                     -- #F6B40E Sol de Mayo / Precaución
  yellowDark    = rgbm(0.42, 0.31, 0.05, 0.92),
  amber         = rgbm(0.92, 0.54, 0.10, 1.00),
  amberDark     = rgbm(0.42, 0.24, 0.06, 0.92),
  red           = rgbm(0.86, 0.22, 0.24, 1.00),
  redDark       = rgbm(0.42, 0.11, 0.13, 0.92),
  blue          = celeste,
  blueDark      = rgbm(0.12, 0.26, 0.42, 0.92),
  purple        = rgbm(0.56, 0.44, 0.86, 1.00),

  -- Textos (Plata Circuito #D8DEE9)
  textPrimary   = rgbm(216 / 255, 222 / 255, 233 / 255, 1.00), -- #D8DEE9
  textSecondary = rgbm(158 / 255, 170 / 255, 190 / 255, 1.00),
  textMuted     = rgbm(104 / 255, 118 / 255, 140 / 255, 1.00),
  textDark      = rgbm( 10 / 255,  15 / 255,  26 / 255, 1.00),

  -- Controles
  btnNeutral    = rgbm(24 / 255, 34 / 255, 54 / 255, 0.92),
  btnTabIdle    = rgbm(17 / 255, 24 / 255, 39 / 255, 0.92),
  btnTabActive  = rgbm(celeste.r * 0.78, celeste.g * 0.78, celeste.b * 0.78, 0.95),
}

local FONTS = {
  archivo_black  = ui.DWriteFont("Archivo SemiExpanded:/fonts;Weight=Black"),
  archivo_bold   = ui.DWriteFont("Archivo SemiExpanded:/fonts;Weight=Bold"),
  archivo_medium = ui.DWriteFont("Archivo SemiExpanded:/fonts;Weight=Medium"),
}

local function fontsize(px)
  return px * 4 / 3
end

return {
  PALETTE = PALETTE,
  FONTS = FONTS,
  fontsize = fontsize,
}
