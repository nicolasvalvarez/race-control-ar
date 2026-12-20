# Changelog

Todos los cambios relevantes de **Race Control Argentina** se documentarán en este archivo.

El formato sigue las convenciones de [Keep a Changelog](https://keepachangelog.com/es-ES/1.1.0/) y [Semantic Versioning](https://semver.org/lang/es/).

## [0.1.0] - 2026-12-19

### Added
- **HUD Broadcast (`RCA Banner` / `Race Control AR`)**: banner arrastrable sin bordes, escala `0.50x – 2.00x`, opacidad ajustable, monitor de velocidad en VSC/FCY y perfiles rápidos (`Carrera`, `Comisario`, `Streaming / TV`).
- **Semáforo de Largada (`RCA Semaforo`)**: secuencia automatizada de 3 estados (apagado → rojo aleatorio → verde) con animación de despliegue y retirada.
- **Panel de Dirección de Carrera (`RCA Admin`)**: banderas rápidas, VSC/FCY con límite configurable, sanciones en 1 clic, mensajes personalizados, comandos de servidor AC y exportación de logs (`.txt` / `.csv`).
- **Consola Safety Car (`RCA Safety Car`)**: control integrado con audio de radio, conteo de vueltas y asignación nativa de controles CSP (volante, button box o teclado).
- **Perfil externo de liga (`league_profile.example.ini`)**: personalización de branding, colores, catálogo de sanciones, tiempos de semáforo y lista de comisarios sin modificar el código fuente.
- **CI y empaquetado**: tests unitarios con LuaJIT y generación automática del `.zip` compatible con Content Manager.
