# Changelog

Todas las fechas usan el formato `AAAA-MM-DD`.

## [1.9.0] - 2026-11-13

Auditoría completa de las seis especificaciones. Cierra los controles P0 y P1
que estaban pendientes.

### Fixed

- Los paquetes `ElvisLab.zip` y `ElvisLab-portable.zip` ahora incluyen `top100-dev.json`, `LICENSE` y `NOTICE.md`. Antes faltaba el listado y la ventana **Dev 100** mostraba "No se encontro el listado de desarrolladores".
- El bootstrap se ejecuta en vivo por defecto (carpeta temporal en `%TEMP%`, se borra al cerrar la app); con `-Persist` se instala en `%LOCALAPPDATA%\ElvisLab\app-*`.
- El bootstrap verifica el SHA256 del release oficial contra el hash fijado en el script (RS-03).
- CI: el shell de la matriz se aplica con `defaults.run.shell` (GitHub rechazaba `matrix` en el `shell:` de cada paso).

### Security

- **RS-04:** la interfaz ya no se eleva entera. Solo se elevan los trabajos (`Start-ElvisJob` con `-Verb RunAs`) y las acciones de sistema, que se validan contra una allowlist (`network-reset`, `scan-corruption`, `power-ultimate-on/off`, `temp-clean`, `dns-set` con proveedor permitido).
- **RS-07:** el build ya no instala el certificado autofirmado en `Root` (ni en `CurrentUser` ni en `LocalMachine`). Solo añade `TrustedPublisher` si `build.trustSelfSigned = true` (por defecto `false`).
- **RS-07:** la contraseña del PFX se lee de `ELVISLAB_PFX_PASSWORD`; se elimina de `config.json` y se avisa si sigue ahí.
- **RS-05:** el motor Directo solo ejecuta `.exe` y `.msi`; cualquier otra extensión se rechaza antes de lanzarla.
- **RS-05:** `allowUnverified` exige `wingetOnly` (validado al cargar). Se retira de Chrome y Edge, que ya exigen firma de su editor.
- **RS-06:** no se ejecutan desinstaladores que sean intérpretes (`cmd`, `powershell`, `pwsh`, `wscript`, `cscript`, `mshta`, `rundll32`) ni que estén en rutas escribibles por el usuario (`%LOCALAPPDATA%`, `%TEMP%`).
- **RS-06:** las entradas de `HKCU` no se desinstalan desde el proceso elevado salvo `uninstall.allowHiveUser = true`.
- **RS-03:** el bootstrap exige `-PackageSha256` (o `ELVISLAB_PACKAGE_SHA256`) para paquetes remotos y verifica el hash **antes** de extraer; el fallback a `master` requiere `-AllowMasterFallback`.
- **RS-10:** límite de 2 MB al leer `config.json`, rechazo de rutas UNC salvo `allowUncPaths`, validación de `wingetId` y `badgeColor`, y aviso de campos desconocidos en `-SelfTest`.
- **RS-08:** retención de registros de 30 días, redacción de `%USERPROFILE%` y botón para borrarlos desde la app.

### Added

- **Perfil «Equipo de 4 GB»** (`profiles` en `config.json`): modo `ultraminimal` + 14 ajustes de riesgo bajo, con `-Profile lowend`, `-UndoProfile lowend` y botones en *Ajustes*.
- Modo de personalización **`ultraminimal`** (25 valores): efectos al mínimo, barra compacta sin búsqueda, sin widgets ni Task View, sin miniaturas y fondo negro.
- 10 tweaks nuevos de categoría `Extremo`: Game Bar, consejos, recomendaciones de Inicio, Copilot/Recall, Edge en segundo plano, miniaturas, sensor de almacenamiento, OneDrive, indexación y SysMain (estos dos últimos marcados como solo SSD).
- `config.schema.json` y `tools\Test-ConfigSchema.ps1` (valida JSON, esquema y contrato).
- `tests\Unit` y `tests\Integration` con Pester 5: 50 pruebas que no requieren Administrador ni red.
- `PSScriptAnalyzerSettings.psd1` y `.github\workflows\ci.yml` (matriz Windows PowerShell 5.1 y PowerShell 7).
- `NOTICE.md` con avisos de terceros y de marcas.
- Identificador de operación (`run_<id>`) en el registro, con resultado y duración.
- Botones «Copiar registro» y «Borrar registros».
- `tools\Build-Package.ps1` publica `SHA256SUMS.txt`; `-Build` registra el hash del `.exe`.
- NAPS2 en el catálogo (`files`): instalador `.exe` de Inno Setup con `/VERYSILENT`, verificado por SHA256 y firma de `NAPS2 Software`, detección en `%ProgramFiles%\NAPS2` y desinstalación por registro.
- `Resources\ElvisLab.ico` (7 tamaños, de 16 a 256 px) para la ventana y para el `.exe` que genera `-Build`.
- Campo `icon` documentado para las entradas de `files`: `Resources\DevIcons\naps2.png` (64×64) es el primer uso.

### Fixed

- El parámetro del perfil pasa a `-DeviceProfile` (alias `-Profile`) para no sombrear la variable automática `$PROFILE` de PowerShell.
- **RU-05:** sin recortes en el tamaño mínimo: «Solo no instalados» pasa a su propia fila en la ventana de desarrolladores y los botones del registro se recolocan al redimensionar.
- **RU-03/RU-01:** las tarjetas exponen rol de lista, nombre accesible y navegación por teclado (flechas, Espacio, Enter, Inicio/Fin) con foco visible; los toggles se anuncian como casilla.
- **RU-09:** estado vacío «No hay programas que coincidan» con acción sugerida.
- **RU-04:** el verde y el rojo de estado cumplen 4.5:1 sobre la tarjeta (antes 4.42:1 y 2.37:1).
- **RU-08:** los 16 diálogos de confirmación usan «No» como botón por defecto.
- **RO-08:** se relee el valor escrito de cada tweak, se verifica el tipo de inicio y estado del servicio y el estado real de la hibernación.
- **RO-07:** una descarga que no pasa la verificación se borra en lugar de quedar en disco.
- **RC-10:** `.gitignore` cubre `*.pfx`, `*.zip`, el `.exe` y los resultados de pruebas.

### Changed

- Versión del proyecto `1.9.0`.
- `tools\Update-DevIcons.ps1` conserva los iconos mantenidos a mano (`naps2.png`) aunque se ejecute con `-Force`.

## [1.8.1] - 2026-11-12

### Security

- `config.json` deja de evaluarse como PowerShell: solo se expanden `%VAR%` y `~` (`modules\00-Core.ps1`).
- El bootstrap remoto rechaza URLs `http://` y exige HTTPS (`web\Install-ElvisLab.ps1`).
- Documentado el modelo de confianza y los controles pendientes en `spec-seguridad.md`.

### Added

- Especificaciones de seguridad, calidad, cumplimiento, operación y UX.
- `LICENSE` (MIT), `SECURITY.md`, `PRIVACY.md` y `CONTRIBUTING.md`.
- Conversión de valores `Binary` desde texto hexadecimal en tweaks de registro.

### Changed

- Catálogo al día con winget: Notepad++ 8.9.9.1 (antes 8.9.8.1) y 7-Zip 26.06 (antes 26.05), con SHA256 recalculado de los instaladores oficiales.
- Versión del proyecto `1.8.1`.

### Documentation

- Índice de documentación y descargo de marcas en `README.md`.

### Fixed

- Los errores de winget se describen por su código HRESULT (con equivalencia en español tomada de `AppInstallerErrors.h`) y la línea de diagnóstico se elige sin buscar palabras en inglés, así que ya no depende del idioma de Windows.
- El `.exe` distribuido se genera con la versión de `config.json` (antes quedaba fija en `1.6.0.0`) y `-SelfTest` avisa si es más antiguo que los módulos.
- `-SelfTest` comprueba que `Expand-ConfigPath` no evalúe expresiones: detecta un `.exe` antiguo con el fallo de ejecución de código.
- Valores `REG_MULTI_SZ` de personalización y tweaks se escriben como `string[]` (antes fallaban con `ArgumentException`).
- Deshacer un tweak restaura el valor real previo del usuario desde `%LOCALAPPDATA%\ElvisLab\tweaks-undo.json`, no un valor fijo del catálogo, e incluye borrar el valor si no existía.
- `-UpgradeAll` cuenta las actualizaciones con el pie de tabla y las filas de winget, en cualquier idioma (antes informaba `0` con winget en español).
- `-WindowsUpdate` ya no falla con "Los tipos de argumentos no coinciden" al materializar la lista de actualizaciones en PowerShell 5.1.
- `-Headless` termina con código 2 si `-Install` o `-Tweaks` reciben un id inexistente (antes salía con 0 sin hacer nada).
- Las tablas del modo headless también se escriben en el archivo de registro cuando no hay consola (`.exe`).
- La personalización exige que los tweaks incluidos escriban solo en `HKCU`; restaurar ya no cuenta como "eliminado" un valor que no se pudo borrar.
- Los accesos directos con `location` personalizada solo pueden crearse dentro del perfil del usuario.
- Desinstalar con winget omite `--version` cuando la versión no es numérica (`< 3.15.2`), que hacía fallar el comando completo.
- La detección del plan de energía "Máximo rendimiento" funciona con acentos y sin depender de la página de códigos de la consola.
- `config.json`: rutas con barras invertidas duplicadas normalizadas (detectaban mal los programas instalados).

## [1.8.0] - 2026-11-11

- Línea base documentada: catálogo de programas, tweaks, personalización, inventario,
  modo headless, autotest, build con firma y bootstrap remoto.
