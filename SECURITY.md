# Política de Seguridad

## Versiones soportadas
Se brinda soporte de seguridad para la última versión publicada en [Releases](../../releases).

## Reportar una vulnerabilidad
Si encontrás un problema de seguridad (por ejemplo, bypass de autorización de comisarios, exposición de credenciales o ejecución no deseada de comandos):

1. **No** publiques el detalle en un Issue público.
2. Reportalo de forma privada mediante **GitHub Security Advisories** (pestaña *Security → Report a vulnerability*) o contactando directamente a los mantenedores de `@race_control_ar`.

## Modelo de confianza y buenas prácticas para administradores de ligas
- **Modo recomendado (autoritativo):** utilizar un `ServerScript` de CSP (`SharedNamespace.ServerScript`). Cuando la app detecta el heartbeat del servidor, rechaza automáticamente cualquier evento P2P o por chat.
- **Modo P2P (sin ServerScript):** por defecto `REQUIRE_VERIFIED_SENDER = true` y `ALLOW_CHAT_FALLBACK = false` en `[SECURITY]` de `league_profile.example.ini`, por lo que los clientes rechazan eventos provenientes de pilotos no verificados. Para operar en P2P, configurá `STEAM_IDS` o `STEWARD_NAMES` en tu `league_profile.ini` privado.
- **Credenciales:** nunca subas tu `league_profile.ini` a un repositorio público. Preferí `/admin` nativo de Assetto Corsa o `STEAM_IDS`; si usás `ADMIN_PASS_HASH`, generá un hash SHA-256 con un `PASS_SALT` propio de tu liga. El desbloqueo local vive únicamente en memoria y se bloquea automáticamente al cambiar de sesión.
