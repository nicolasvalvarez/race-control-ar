# Guía de Configuración para Ligas y Servidores

**Race Control Argentina** funciona out-of-the-box con la configuración por defecto incluida en `league_profile.example.ini`. Si administrás una liga o servidor propio, podés personalizar la app sin tocar el código Lua.

## 1. Crear tu perfil privado
1. Ubicá la carpeta instalada de la app: `assettocorsa/apps/lua/race_control_ar/`.
2. Copiá `league_profile.example.ini` y renombrá la copia a `league_profile.ini`.
3. Editá los valores según tu liga.

> **Importante:** `league_profile.ini` está ignorado en `.gitignore`. Nunca lo subas a un repositorio público si contiene `STEAM_IDS` o `ADMIN_PASS_HASH`.

## 2. Secciones principales

- **`[BRANDING]`**: nombre de la liga (`LEAGUE_NAME`), sigla (`SHORT_TAG`) y colores RGB (`ACCENT_COLOR`, `SECONDARY_COLOR`).
- **`[SAFETY_CAR]`**: `VEHICLE_IDS` con los IDs o palabras clave del auto oficial de Safety Car.
- **`[START_LIGHTS]`**: duración del semáforo apagado (`OFF_DURATION`), rango aleatorio de rojo (`RED_MIN` / `RED_MAX`) y duración de verde (`GREEN_DURATION`).
- **`[NEUTRALIZATION]`**: límites por defecto de VSC/FCY, presets de velocidad (`SPEED_PRESETS`), período de gracia (`GRACE_SECONDS`), tolerancia y duración para detectar excesos (`SPEED_TOLERANCE`, `OVERSPEED_DURATION`, `OVERSPEED_COOLDOWN`) y rango del countdown automático opcional de Ending → Bandera Verde (`ENDING_COUNTDOWN_MIN`, `ENDING_COUNTDOWN_MAX`).
- **`[PENALTIES]`**: catálogo de sanciones rápidas (`CATALOG`), textos rápidos (`QUICK_TEXTS`) separados por `;`, regla FIA de cumplimiento de DT/S&G bajo SC/VSC/FCY (`ALLOW_SERVE_UNDER_NEUTRALIZATION`), vueltas máximas antes de alerta de vencimiento (`MAX_LAPS_TO_SERVE`) y auto-exportación de logs al cambiar de sesión (`AUTO_EXPORT_ON_RESET`).
- **`[STEWARDS]`**:
  - `STEAM_IDS`: lista de SteamID64 separados por coma con acceso automático de Comisario.
  - `STEWARD_NAMES`: nombres exactos de comisarios para validar eventos P2P en servidores sin `ServerScript`.
  - `PASS_SALT`: sal opcional propia de tu liga para el hash SHA-256 local.
  - `ADMIN_PASS_HASH`: hash SHA-256 opcional de respaldo (64 caracteres hex; vacío = solo Admin nativo AC y `STEAM_IDS`).
- **`[SECURITY]`**:
  - `REQUIRE_VERIFIED_SENDER = true`: exige que el emisor de eventos P2P sea admin o esté en `STEAM_IDS`/`STEWARD_NAMES`.
  - `ALLOW_CHAT_FALLBACK = false`: mantiene deshabilitado el canal de chat `#RCA_RC#` por seguridad (solo habilitar si tu servidor bloquea `OnlineEvent`).

## 3. Empaquetado para Content Manager
Desde la raíz del repositorio:
- **Windows:** `.\scripts\package.ps1` (genera `dist/RaceControlArgentina-v<VERSION>-CM.zip` sin `league_profile.ini` ni logs).
- **Linux / macOS:** `bash scripts/package.sh`
