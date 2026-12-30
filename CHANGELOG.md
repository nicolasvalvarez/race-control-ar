# Changelog

Todos los cambios relevantes de **Race Control Argentina** se documentarán en este archivo.

El formato sigue las convenciones de [Keep a Changelog](https://keepachangelog.com/es-ES/1.1.0/) y [Semantic Versioning](https://semver.org/lang/es/).

## [0.2.0] - 2026-12-29

### Added
- **VSC/FCY Automatizado (`core/race_state.lua`, `widgets/banner_widget.lua`, `widgets/admin_window.lua`)**: período de gracia configurable (`GRACE_SECONDS = 5.0`), cuenta regresiva visual en banner, detección de excesos sostenidos (`> limit + 2 km/h` por `> 1.5s`) con cooldown de `10s` por piloto y reporte al comisario (solo aviso visual al piloto), y modo dual para `VSC/FCY Ending` con countdown automático opcional a Bandera Verde.
- **Steward Ledger y Pit-Tracking (`core/ledger.lua`, `widgets/admin_window.lua`, `widgets/pilot_window.lua`)**: ciclo completo `Bajo Investigación → Sanción → Pendiente / Cumplida / Revocada / NFA`, acumulación de segundos por piloto, detección automática de Drive Through y Stop & Go respetando la regla FIA bajo SC/VSC/FCY (`ALLOW_SERVE_UNDER_NEUTRALIZATION = false`), alerta de vencimiento tras `> 3` vueltas sin cumplir y override manual siempre disponible.
- **Log de auditoría enriquecido y auto-exportación (`core/events.lua`, `race_control_ar.lua`)**: capacidad ampliada a `1000` eventos con vuelta, tiempo de sesión, emisor atribuido correctamente y SteamID, resumen de sanciones acumuladas en reportes `.txt` y auto-exportación `.csv`/`.txt` al cambiar o reiniciar sesión.
- **Safety Car inteligente (`core/race_state.lua`, `widgets/sc_window.lua`)**: auto-detección del vehículo oficial (con reintento para late-joiners) y telemetría de distancia al líder P1 (`PELOTON AGRUPADO`).
- **Audio por categorías (`core/storage.lua`, `core/audio.lua`, `widgets/pilot_window.lua`)**: toggles independientes para `Banderas / SC`, `VSC / FCY`, `Sanciones` y `Semáforo Largada`.
- **CSP ServerScript opcional autoritativo (`server/rca_server.lua`, `docs/SERVER_SCRIPT.md`)**: heartbeat `rcaHB`, validación de SteamID/admin en servidor, sync completo a late-joiners (`rcaSrvSync` con `elapsedSec` y ventana inicial para no re-mostrar alertas a clientes conectados), timer del semáforo de largada en servidor (`rcaStartCmd`) con cancelación automática ante banderas/limpieza, y relay de telemetría `rcaSpeedRpt`.

### Changed
- **Banner Broadcast (`widgets/banner_widget.lua`)**: fix de *click-through* (`ui.dummy(1, 1)` cuando está vacío), tope de `3` banners simultáneos priorizados (`Bandera > Sanción > Aviso`) y duración extendida para `VSC_END`/`FCY_END` durante countdowns.
- **CI (`.github/workflows/tests.yml`)**: verificación de sintaxis LuaJIT extendida a `server/*.lua` y nueva suite de tests unitarios para Fases 1, 2 y 3 en `tests/run_tests.lua`.

### Removed
- Eliminados 3 archivos de audio sin uso (`beep_green_light.wav`, `beep_start.wav`, `verdeverde.wav`).

## [0.1.2] - 2026-12-29

### Changed
- **Procedimiento de largada (`core/events.lua`)**: silenciado el evento `SEMAFORO_VERDE` (no emite audio al pasar de rojo a verde), tanto en la secuencia automática como en el botón individual de semáforo verde. El resto del procedimiento (tiempos, animaciones, imágenes, mensajes y sonido `beep_red_light.wav` en rojo) permanece sin cambios.

## [0.1.1] - 2026-12-29

### Changed
- **Audios de alertas de control de carrera (`src/race_control_ar/audio/`)**: reemplazados `vsc_start.wav` (990 Hz, 3 pulsos limpios), `vsc_ending.wav` (660 Hz continuo) y agregado `green_flag.wav` (1320 Hz para Bandera Verde), todos en WAV PCM 16-bit Mono 44100 Hz sin clipping ni ruido.
- **Unificación sonora VSC / FCY (`core/events.lua`)**: `VSC_START` y `FCY_START` comparten `vsc_start.wav`; `VSC_END` y `FCY_END` comparten `vsc_ending.wav`, manteniendo diferenciada toda la interfaz y lógica de cada neutralización. `GREEN` reproduce `green_flag.wav` (escala `0.30`) y `SEMAFORO_VERDE` conserva `verdeverde.wav`.

### Removed
- Eliminados los audios duplicados `fcy_start.wav` y `fcy_ending.wav`.

## [0.1.0] - 2026-12-19

### Added
- **HUD Broadcast (`RCA Banner` / `Race Control AR`)**: banner arrastrable sin bordes, escala `0.50x – 2.00x`, opacidad ajustable, monitor de velocidad en VSC/FCY y perfiles rápidos (`Carrera`, `Comisario`, `Streaming / TV`).
- **Semáforo de Largada (`RCA Semaforo`)**: secuencia automatizada de 3 estados (apagado → rojo aleatorio → verde) con animación de despliegue y retirada.
- **Panel de Dirección de Carrera (`RCA Admin`)**: banderas rápidas, VSC/FCY con límite configurable, sanciones en 1 clic, mensajes personalizados, comandos de servidor AC y exportación de logs (`.txt` / `.csv`).
- **Consola Safety Car (`RCA Safety Car`)**: control integrado con audio de radio, conteo de vueltas y asignación nativa de controles CSP (volante, button box o teclado).
- **Perfil externo de liga (`league_profile.example.ini`)**: personalización de branding, colores, catálogo de sanciones, tiempos de semáforo y lista de comisarios sin modificar el código fuente.
- **CI y empaquetado**: tests unitarios con LuaJIT y generación automática del `.zip` compatible con Content Manager.
