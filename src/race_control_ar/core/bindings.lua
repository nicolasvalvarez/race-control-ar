-- Race Control Argentina (@race_control_ar) - v0.1.0
-- Sistema Nativo de Controles CSP (ac.ControlButton: Volante, Button Box y Teclado)

local auth = require('core.auth')

local M = {}

local DEFINITIONS = {
  { id = "rca_sc_deploy", action = "sc_deploy", label = "Desplegar Safety Car" },
  { id = "rca_sc_recall", action = "sc_recall", label = "SC Entra Esta Vuelta" },
  { id = "rca_green",     action = "green",     label = "Bandera Verde / Relanzar" },
  { id = "rca_yellow",    action = "yellow",    label = "Bandera Amarilla (Toggle)" },
  { id = "rca_vsc",       action = "vsc",       label = "Activar / Terminar VSC" },
  { id = "rca_clear",     action = "clear",     label = "Limpiar Banderas" },
}

local buttons = {}
local actionHandlers = {}
local nativeSupported = false

function M.init(handlers)
  actionHandlers = handlers or {}
  nativeSupported = (ac and ac.ControlButton ~= nil)
  if not nativeSupported then
    ac.warn("[RCA_Bindings] ac.ControlButton no disponible en esta versión de CSP")
    return
  end

  for _, def in ipairs(DEFINITIONS) do
    local ok, btn = pcall(function()
      return ac.ControlButton(def.id)
    end)
    if ok and btn then
      buttons[def.action] = btn
      pcall(function()
        btn:onPressed(function()
          if not auth.isAuthorized() then return end
          local fn = actionHandlers[def.action]
          if fn then fn() end
        end)
      end)
    end
  end
end

function M.isSupported()
  return nativeSupported
end

function M.getDefinitions()
  return DEFINITIONS
end

function M.getButton(action)
  return buttons[action]
end

return M
