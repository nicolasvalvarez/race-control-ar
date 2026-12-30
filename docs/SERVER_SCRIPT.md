# CSP ServerScript Opcional (`server/rca_server.lua`)

**Race Control Argentina** funciona sin configuración de servidor (modo P2P). Sin embargo, para ligas online en servidores dedicados (AssettoServer / AC Server con CSP Extra Options), instalar `server/rca_server.lua` habilita el **modo autoritativo**.

## Qué aporta el ServerScript
- **Validación autoritativa en servidor:** verifica `/admin` nativo o `stewardSteamIds` en el servidor, eliminando spoofing P2P. Cuando el cliente recibe el heartbeat (`rcaHB`), muestra `Servidor CSP: CONECTADO` y rechaza eventos P2P o por chat.
- **Sync completo para late-joiners (`rcaSrvSync`):** al conectarse un piloto tarde, recibe automáticamente la bandera persistente activa (con tiempo transcurrido para sincronizar la gracia VSC/FCY) y las sanciones activas recientes.
- **Semáforo de largada en servidor (`rcaStartCmd`):** el timer de 3 estados (`APAGADO → ROJO aleatorio → VERDE → CLEAR`) corre en el servidor con cero jitter y a prueba de desconexión del comisario.
- **Telemetría de infracciones (`rcaSpeedRpt`):** retransmite reportes autorizados de exceso de velocidad en VSC/FCY entre comisarios.

## Instalación en AssettoServer / `csp_extra_options.ini`
1. Sube `server/rca_server.lua` a una URL accesible o inclúyelo en tu carpeta de scripts del servidor.
2. En tu `csp_extra_options.ini` privado del servidor (nunca lo subas a GitHub con SteamIDs reales), agrega:
   ```ini
   [SCRIPT_...]
   SCRIPT = rca_server.lua
   ; Opcional: SteamID64 de comisarios separados por coma (además de /admin nativo)
   ; stewardSteamIds = 76561198000000001, 76561198000000002
   ; offDuration = 3.0
   ; redMin = 2.0
   ; redMax = 4.5
   ; greenDuration = 5.0
   ```
3. Reinicia el servidor. Los clientes con **Race Control Argentina v0.2.0+** detectarán automáticamente el heartbeat `rcaHB` en menos de 2 segundos.
