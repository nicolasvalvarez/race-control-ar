<div align="center">
  <img src="docs/logo.png" alt="Race Control Argentina" width="170" />
  <h1>Race Control Argentina</h1>
  <p><strong>Suite de Dirección de Carrera, Neutralizaciones y Safety Car para Assetto Corsa (CSP).</strong></p>

  <p>
    <img src="https://img.shields.io/badge/App-v0.2.0-74ACDF?style=for-the-badge" alt="Version 0.2.0" />
    <img src="https://img.shields.io/badge/Assetto%20Corsa-CSP-F6B40E?style=for-the-badge" alt="CSP" />
    <img src="https://img.shields.io/badge/Platform-Windows-0078d6?style=for-the-badge&logo=windows" alt="Windows" />
    <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-D8DEE9?style=for-the-badge" alt="MIT License" /></a>
  </p>
</div>

> **Instalación rápida:** descarga el `.zip` desde Releases, arrástralo dentro de **Content Manager**, presiona **Instalar** y activa **Race Control Argentina** en *Ajustes → Assetto Corsa → Apps*.

---

## Características

| Módulo | Qué incluye | Ventana |
|---|---|---|
| **HUD Broadcast** | Banner arrastrable sin bordes, escala `0.50x – 2.00x`, opacidad ajustable, monitor de velocidad límite en VSC/FCY y perfiles rápidos (`Carrera`, `Comisario`, `Streaming / TV`). | `RCA Banner` / `Race Control AR` |
| **Semáforo de Largada** | Semáforo clásico de 3 estados (apagado → rojo con timer aleatorio → verde) con animación de despliegue y retirada, arrastrable y escalable. | `RCA Semaforo` |
| **Dirección de Carrera** | Banderas rápidas, VSC y FCY con período de gracia, detección de excesos y countdown opcional a Verde, **Steward Ledger** (investigaciones, sanciones acumuladas y pit-tracking DT/S&G), comandos de servidor AC y registro enriquecido con auto-exportación (`.txt` / `.csv`). | `RCA Admin` |
| **Safety Car** | Control integrado de Safety Car físico con auto-detección, telemetría de distancia al líder (*Pelotón agrupado*), audio de radio y asignación nativa de botones de volante, button box o teclado. | `RCA Safety Car` |
| **Servidor CSP (Opcional)** | `server/rca_server.lua` para servidores dedicados: validación autoritativa de SteamID/admin, sync completo a late-joiners y semáforo de largada sin jitter (ver [docs/SERVER_SCRIPT.md](docs/SERVER_SCRIPT.md)). | `ServerScript` |

---

## Instalación

1. Descarga `RaceControlArgentina-v0.2.0-CM.zip` desde **Releases**.
2. Arrastra el archivo `.zip` a **Content Manager** y haz clic en **Instalar**.
3. Activa **Race Control Argentina** en *Ajustes → Assetto Corsa → Apps*.

### Personalización para ligas
Si administras tu propia liga o servidor, copia `league_profile.example.ini` como `league_profile.ini` dentro de `apps/lua/race_control_ar/` para personalizar nombre, colores, catálogo de sanciones, tiempos de semáforo y lista de comisarios.

---

## Licencia

Distribuido bajo licencia **MIT** — ver [LICENSE](LICENSE) y [CREDITS.md](CREDITS.md).
