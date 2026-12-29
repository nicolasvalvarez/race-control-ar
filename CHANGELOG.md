# Changelog

Todos los cambios relevantes de **Race Control Argentina** se documentarán en este archivo.

El formato sigue las convenciones de [Keep a Changelog](https://keepachangelog.com/es-ES/1.1.0/) y [Semantic Versioning](https://semver.org/lang/es/).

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
