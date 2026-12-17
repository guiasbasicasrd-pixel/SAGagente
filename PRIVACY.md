# Privacidad

> Última revisión: 2026-11-13

ElvisLab es una aplicación local. **No tiene telemetría, no crea cuentas y no envía datos a servidores propios.**

## Datos que se guardan en el equipo

| Dato | Ubicación | Finalidad |
| --- | --- | --- |
| Configuración | `config.json` junto a la app o en `%LOCALAPPDATA%\ElvisLab\config.json` | Catálogo de programas, tweaks y preferencias |
| Logs | `%LOCALAPPDATA%\ElvisLab\logs` | Diagnóstico de instalaciones y errores |
| Journal de instalación | `%LOCALAPPDATA%\ElvisLab` | Recordar qué instaló ElvisLab |
| Copia de personalización | `%LOCALAPPDATA%\ElvisLab\personalization.json` | Restaurar el estado anterior de Windows |
| Descargas temporales | `%TEMP%\ElvisLab\downloads` | Instaladores verificados |
| Estado de trabajos | `%TEMP%\ElvisLab\run_*` | Progreso y cancelación de la GUI |

Los logs pueden incluir rutas de archivo, nombres de programas, versiones y salida de winget. No incluyen contraseñas ni tokens.

## Finalidad

- Ejecutar las acciones que pide el usuario.
- Diagnosticar fallos.
- Poder deshacer cambios de personalización y tweaks.

## Retención y borrado

- Los logs se conservan hasta que el usuario los borra; la retención recomendada es de 30 días.
- El botón **Limpiar descargas** borra `%TEMP%\ElvisLab` y no afecta a los logs.
- Para borrar todos los datos locales, elimina `%LOCALAPPDATA%\ElvisLab` y `%TEMP%\ElvisLab`.

## Terceros

- Los instaladores descargados se rigen por la política de privacidad de su editor.
- `winget` y Windows Update contactan con servidores de Microsoft.
- ElvisLab no redistribuye instaladores ni datos de usuarios.

## Cambios

Cualquier cambio en esta política se reflejará en este archivo y en `CHANGELOG.md`.
