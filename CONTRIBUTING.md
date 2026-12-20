# Contribuir a Race Control Argentina

¡Gracias por tu interés en contribuir a **Race Control Argentina (`@race_control_ar`)**!

## Reglas de seguridad (obligatorio)
Antes de abrir un Pull Request, verificá que tu rama **NO** incluya:
- `src/race_control_ar/league_profile.ini` (solo se versiona `league_profile.example.ini`).
- SteamIDs reales, contraseñas, hashes de administrador, tokens, webhooks de Discord o IPs de servidores.
- Logs de carrera (`logs/*.txt`, `logs/*.csv`) ni paquetes `.zip` generados en `dist/`.
- Archivos de configuración de servidor de Assetto Corsa (`server_cfg.ini`, `entry_list.ini`).

## Desarrollo local y tests
1. Hacé un fork del repositorio y creá una rama descriptiva (`feat/...` o `fix/...`).
2. Ejecutá los tests unitarios desde la raíz del repositorio con LuaJIT:
   ```bash
   luajit tests/run_tests.lua
   ```
3. Para probar el paquete instalable en Content Manager:
   - Windows (PowerShell): `.\scripts\package.ps1`
   - Linux / macOS: `bash scripts/package.sh`
4. Abrí un Pull Request describiendo claramente el cambio y cómo probarlo en Assetto Corsa (CSP).

## Primeras contribuciones (`good first issue`)
Si es tu primera vez contribuyendo al proyecto, buscá issues etiquetados como `good first issue` o `help wanted` (por ejemplo: mejoras de documentación, traducciones, tests unitarios adicionales o mejoras de accesibilidad del HUD).
