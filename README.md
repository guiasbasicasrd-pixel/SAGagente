# ElvisLab

Utilidad gráfica para Windows inspirada en el flujo de trabajo de [WinUtil](https://christitus.com/win):
seleccionar programas, instalarlos, aplicar ajustes del sistema, actualizar y desinstalar con winget,
crear accesos directos y revisar un registro de actividad.

La interfaz imita el estilo de WinUtil: tema oscuro, pestañas, panel lateral de acciones, tarjetas por
categoría, búsqueda y barra de progreso.

---

## Documentación y cumplimiento

- [Especificación de catálogo](spec.md)
- [Seguridad y modelo de confianza](spec-seguridad.md)
- [Calidad, pruebas y release](spec-calidad.md)
- [Cumplimiento legal y comunidad](spec-cumplimiento.md)
- [Seguridad operativa](spec-operacion.md)
- [UX y accesibilidad](spec-ux.md)
- [Política de seguridad](SECURITY.md) · [Privacidad](PRIVACY.md) · [Licencia](LICENSE) · [Contribuir](CONTRIBUTING.md) · [Cambios](CHANGELOG.md)

> ElvisLab no está afiliado, patrocinado ni respaldado por Microsoft. Windows, winget y Microsoft Store
> son marcas de Microsoft Corporation.

---

## Qué hace

- **Instalar** los programas definidos en `config.json`.
  - Motor **Directo**: descarga el instalador oficial, verifica **SHA256** y/o **firma digital** y lo ejecuta en modo silencioso.
  - Motor **Winget**: instala o actualiza desde el catálogo de Windows Package Manager.
- **Aplicar ajustes** del sistema de forma independiente (sin instalar programas), con punto de restauración primero.
- **Deshacer ajustes** reversibles (por ejemplo, eliminar la política de telemetría).
- **Actualizar** los programas gestionados con winget.
- **Actualizar todo** con `winget upgrade --all` (todas las aplicaciones del sistema con actualización disponible).
- **Windows Update**: busca, descarga e instala las actualizaciones pendientes de Windows.
- **Desinstalar**: pestaña con el inventario real del sistema (registro, MSI y winget), una fila por versión,
  para quitar versiones concretas de un mismo programa (por ejemplo, varias versiones de Python a la vez).
- **Personalizar**: tres modos (Mínimo, Equilibrado y Visual) que aplican de golpe el tema, los efectos,
  las animaciones, la barra de tareas, el fondo y el ratón, con copia previa y restauración.
- **Crear accesos directos** en el Escritorio o menú Inicio, apuntando al programa realmente instalado.
- **Herramientas**: panel de control clásico, conexiones de red, sonido, impresoras, programas y características,
  reset de red, reparación de winget, limpieza de temporales y escaneo SFC + DISM.
- **Red**: cambia el DNS de todos los adaptadores físicos activos (Google, Cloudflare, Quad9, AdGuard o DHCP).
- **Energía**: activa o elimina el plan **Ultimate Performance**.
- **Registro** en pantalla y en archivo, con progreso por programa.
- **Modo desatendido** (`-Headless`) y **autotest** (`-SelfTest`).

---

## Requisitos

- Windows 10/11.
- PowerShell 5.1 o superior.
- Ejecutar como **Administrador** (el script se auto-eleva si hace falta).
- Conexión a Internet.
- **winget** (App Installer) para las funciones de actualizar/desinstalar/reparar y para el motor Winget.
- Opcional: módulo **ps2exe** para generar `ElvisLab.exe` (se firma automaticamente al compilar).

---

## Estructura

```
ElvisLab\
│   ElvisLab.ps1        Lanzador: parametros, carga de modulos y arranque
│   ElvisLab.exe        Compilado (modulos empaquetados; se firma automaticamente al compilar)
│   ElvisLab.exe.config DPI PerMonitorV2 generado por ps2exe
│   config.json         Programas, accesos y ajustes
│   config.schema.json  Esquema de config.json (validacion y CI)
│   top100-dev.json     Listado de programas para desarrolladores (solo winget)
│   README.md
├─ modules\
│   manifest.json       Orden de carga de los modulos
│   00-Core.ps1         Utilidades base, rutas, registro y logging
│   10-Config.ps1       Lectura y validacion de config.json
│   20-Install.ps1      Descargas, verificacion, instaladores y winget
│   25-Inventory.ps1    Inventario de instalados y desinstalacion por version
│   30-Tweaks.ps1       Aplicacion y restauracion de tweaks
│   35-Personalization.ps1  Modos de personalizacion (tema, efectos, barra) y copias
│   40-SystemTools.ps1  DNS, energia, temporales y Windows Update
│   50-Shortcuts.ps1    Accesos directos
│   60-Headless.ps1     Modo desatendido y progreso de trabajos
│   70-UiTypes.ps1      Controles WinForms personalizados
│   80-Gui.ps1          Interfaz grafica principal
│   90-SelfTest.ps1     Autotest
│   95-Build.ps1        Empaquetado con ps2exe
│   98-Elevation.ps1    Elevacion y relanzamiento
├─ tests\
│   Unit\               Pruebas Pester de funciones puras
│   Integration\        Tweaks, accesos directos y guardarrailes
├─ web\
│   Install-ElvisLab.ps1  Bootstrap para irm ... | iex
├─ tools\
│   Build-Package.ps1     Genera los ZIP y SHA256SUMS.txt
│   Test-ConfigSchema.ps1 Valida config.json contra el esquema y el contrato
│   Update-DevIcons.ps1   Genera Resources\DevIcons (una sola vez)
└─ Resources\           Iconos y paquete de iconos del listado dev
```

El `.ps1` carga los modulos desde `modules\`. Al compilar con `-Build`, los modulos se concatenan
en un bundle temporal y el `.exe` resultante no necesita la carpeta `modules\`. Si necesita
`config.json` y, para el escalado DPI PerMonitorV2, `ElvisLab.exe.config` junto al ejecutable.
Con `build.sign = true` en `config.json` (valor por defecto), el `.exe` se firma automaticamente
al compilar con un certificado propio (autofirmado si no se indica otro).

Los iconos son opcionales. Si un programa está instalado, la tarjeta usa el icono real del ejecutable.
También puedes indicar un `.ico` o `.png` en el campo `icon` de cada programa.

---

## Uso rápido

1. Abre PowerShell **como Administrador**.
2. Permite la ejecución para esta sesión:
   ```powershell
   Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force
   ```
3. Entra a la carpeta y ejecuta:
   ```powershell
   cd "C:\Users\Docker\Desktop\Archivos\ElvisLab"
   .\ElvisLab.ps1
   ```

La ventana se abre centrada. Si no eres administrador, el script pide elevación y se relanza.

---

## Interfaz

### Ventana y escalado

- La ventana es **redimensionable** y maximizable.
- Tamaño inicial: **1180×740** (cliente), recortado automáticamente al área de trabajo.
- Tamaño mínimo: **1000×640** (cliente), equivalente a 1016×679 con bordes.
- Las tarjetas pasan de **4 a 6 columnas** según el ancho.
- El registro y las listas se estiran con la ventana.
- La barra superior, la barra de estado y el resumen lateral se anclan a los bordes.
- Soporte de DPI: `AutoScaleMode = Font`, geometría de tarjetas escalada por DPI y `.exe` compilado con DPI awareness.

### Barra superior

- **Instalar / Ajustes / Personalizar / Actualizar / Desinstalar / Registro / Config**: cambia de pestaña.
- **Directo / Winget**: motor de instalación (en la pestaña Config).
  - *Directo*: versión fijada en `config.json`, con SHA256 y/o firma verificada antes de ejecutar.
  - *Winget*: última versión del catálogo; no aplica el hash local.
- **Buscar programas...**: filtra las tarjetas por nombre o categoría (está dentro de la pestaña Instalar).

### Panel lateral

- **Instalar**: instala los programas seleccionados y aplica los ajustes marcados.
- **Desinstalar**: abre la pestaña de inventario para quitar programas o versiones concretas.
- **Actualizar instalados**: actualiza con winget los programas gestionados que estén instalados.
- **Crear accesos directos**: crea los `.lnk` definidos en `config.json`.
- **Limpiar descargas**: borra descargas y archivos temporales de ElvisLab. Los accesos ya no dependen de esa carpeta.
- **Abrir registro**: abre el archivo `.log` en Notepad.
- **Seleccionar todo / Quitar selección**.
- **Expandir / Contraer categorías**.
- **Solo instalados**: muestra únicamente los programas detectados como instalados.

### Tarjetas

- Clic en una tarjeta para seleccionarla (círculo verde).
- Muestra estado: `No instalado`, `Instalado`, `Descargando`, `Verificando`, `Instalando`,
  `Actualizando`, `Desinstalando`, `Actualizado`, `Al dia`, `Omitido`, `Error`, `Cancelado`.
- Si el programa está instalado, usa su icono real; si no, un badge con sus iniciales.

### Pestaña Personalizar

Tres modos listos para aplicar de una vez, sin marcar ajustes uno por uno. Solo tocan el usuario actual (`HKCU`).

| Modo | Qué hace |
| --- | --- |
| **Mínimo** | Todo desactivado: tema oscuro plano y sin transparencia, sin animaciones, arrastre solo con contorno, sin sombras ni Aero Peek, barra a la izquierda sin widgets/chat, ratón sin aceleración y fondo negro sólido. |
| **Equilibrado** | Predeterminados de Windows 11: efectos "Windows decide", animaciones y arrastre completos, sombras y Aero Peek, barra centrada con widgets. No cambia tu tema ni tu fondo. |
| **Visual** | Todo activado: mejor aspecto, miniaturas, acento de color en barra y bordes, widgets y chat visibles. |

- Cada tarjeta muestra un resumen y se marca con **MODO APLICADO** cuando es el último modo aplicado.
- **Estado actual** muestra tema, transparencia, perfil de efectos, animaciones, arrastre, efectos de ventana,
  barra, fondo, ratón y el modo aplicado.
- Antes de aplicar se guardan **dos copias** en `%LOCALAPPDATA%\ElvisLab\personalization.json`:
  `baseline` (la primera vez) y `last` (estado anterior al último cambio).
- **Restaurar anterior** vuelve al estado previo al último modo; **Restaurar estado original** vuelve a la primera captura.
- Se crea un punto de restauración antes de aplicar (configurable).
- Al terminar se pregunta si reiniciar Explorer. Las animaciones, el arrastre y el ratón pueden requerir cerrar sesión.
- Los modos **Mínimo** aplica el tema oscuro completo (incluida la paleta clásica); **Equilibrado** y **Visual**
  no cambian el tema ni el fondo. Para recuperar el tema previo usa **Restaurar estado original**.

### Pestaña Ajustes

- Los ajustes están agrupados en **Esenciales**, **Interfaz** y **Avanzados**.
- Presets rápidos:
  - **Recomendado**: marca todos los de la categoría *Esenciales*.
  - **Minimo**: marca solo punto de restauración y telemetría.
  - **Avanzados**: marca los de la categoría *Avanzados*.
  - **Todo / Limpiar**: marca o desmarca todo.
- Por defecto solo vienen marcados **punto de restauración** y **telemetría**; el resto se activa manualmente.
- Cada ajuste tiene un **interruptor**: azul cuando está activo y gris cuando está apagado. Abajo se muestra
  el contador **Ajustes seleccionados**.
- **Ejecutar ajustes marcados** aplica la selección sin instalar programas.
- El punto de restauración se ejecuta primero.
- **Deshacer seleccionados** revierte los ajustes que lo permitan. Los puntos de restauración no se deshacen desde aquí.

Tweaks incluidos:

| Categoría | Tweaks |
| --- | --- |
| Esenciales | Punto de restauración, telemetría, historial de actividad, ubicación, características de consumidor, optimización de entrega, widgets, apps en segundo plano, búsqueda web en Inicio. |
| Interfaz | Tema oscuro completo (aplicaciones, sistema y zonas clásicas de Win32), extensiones de archivo, archivos ocultos, iconos centrados, modo juego, finalizar tarea con clic derecho, desactivar aceleración del ratón, efectos visuales para mejor rendimiento. |
| Avanzados | Rutas largas, inicio de sesión detallado, reloj en UTC, preferir IPv4, desactivar IPv6, hibernación, servicio DiagTrack, informes de errores (WerSvc). |

Notas:

- **Rutas largas**, **UTC**, **IPv6** y **hibernación** requieren reiniciar.
- **Hibernación** desactiva también el inicio rápido.
- **IPv6 - Preferir IPv4** e **IPv6 - Desactivar** son excluyentes; no marques ambas.
- **Reloj en UTC** puede desincronizar el reloj en equipos con arranque dual.
- Los tweaks de servicios detienen el servicio y cambian su tipo de inicio; se pueden restaurar con **Deshacer**.
- Los modos de la pestaña **Personalizar** aplican varios de estos ajustes de golpe. No combines
  `-Personalization` con `-Tweaks` o `-ApplyOnly` en la misma ejecución de línea de comandos.
- Los tweaks de registro se aplican en `HKLM` o `HKCU` según corresponda.
- **Tema oscuro** aplica el tema moderno (`AppsUseLightTheme`/`SystemUsesLightTheme`) y la paleta clásica de Win32 (`HKCU\Control Panel\Colors`), avisa al shell (`WM_SETTINGCHANGE`, `WM_THEMECHANGED`, `WM_SYSCOLORCHANGE`) y reinicia Explorer para que no queden zonas claras. Cierra y reabre los programas clásicos que ya estuvieran abiertos (Panel de control, Administrador de dispositivos, MMC) para ver la paleta nueva.

### Pestaña Actualizar

- Lista el estado de los programas gestionados.
- **Actualizar todos los instalados**: ejecuta `winget upgrade` solo para los programas de `config.json`.
- **Actualizar todo (winget)**: ejecuta `winget upgrade --all` para todas las aplicaciones del sistema que
  tengan actualización disponible (no solo las de `config.json`). Antes de instalar, lista cuántas hay.
- **Instalar actualizaciones pendientes**: usa la API COM de Windows Update para buscar, descargar e instalar
  las actualizaciones pendientes. Se instalan una a una para poder cancelar entre ellas, y se registra el
  resultado y si hace falta reiniciar.
- **Abrir Windows Update / Ver historial**: abre las páginas de Configuración.
- No se modifican las políticas de Windows Update (a diferencia de WinUtil). Es intencional para no dejar
  el sistema sin actualizaciones de seguridad.

### Pestaña Desinstalar

- Lee el inventario real del sistema desde el registro (`HKLM` 64/32 bits y `HKCU`), no solo el catálogo.
- Muestra **una fila por versión**, así puedes desinstalar Python 3.12 sin tocar 3.13 o 3.14.
- Columnas: **Programa**, **Versión**, **Origen** (`Registro`/`MSI`), **ElvisLab** (`Sí` si lo instaló la app,
  `Catálogo` si solo lo reconoce `config.json`), **Método** y **Ubicación**.
- **Solo programas de ElvisLab**: filtro inicial (definido por `uninstall.scopeDefault`). Al desmarcarlo se
  muestra todo el inventario, con los elementos protegidos en gris.
- **Usar selección de Instalar**: marca en la lista las versiones de las tarjetas ya seleccionadas en la
  pestaña Instalar.
- **Desinstalar seleccionados**: pide confirmación con nombre, versión y método exactos.
- Orden por elemento: `winget uninstall --id ... --version ...` (solo si la versión coincide con el id),
  luego `msiexec /x {ProductCode} /qn`, luego `QuietUninstallString` y por último `UninstallString`.
- Si el desinstalador solo funciona con asistente, se marca **Asistente** y se omite salvo que
  `uninstall.allowInteractiveFallback` sea `true`.
- Antes de lotes de 2 o más elementos se crea un punto de restauración (`uninstall.createRestorePoint`).
- Cada desinstalación se verifica después: si la entrada sigue en el registro se informa como **Advertencia**.

### Pestaña Config

- Rutas de configuración y registro, contadores y motor actual.
- Herramientas clásicas de Windows y reparaciones.
- **SFC + DISM** abre una consola aparte y puede tardar mucho.
- **Reset de red** requiere reiniciar el equipo.
- **Limpiar temporales** elimina archivos temporales del usuario y del sistema; los que estén en uso se omiten.
- **DNS**: elige Google, Cloudflare, Cloudflare (malware), Quad9, AdGuard o DHCP y pulsa **Aplicar DNS**.
  Se aplica a todos los adaptadores físicos activos y se vacía la caché DNS.
- **Energía**: **Ultimate Performance** activa el plan; **Quitar plan** vuelve a Equilibrado y elimina los planes
  Ultimate Performance. No se recomienda en laptops.

### Cancelar

- Durante una operación el botón principal cambia a **Cancelar operacion**.
- La cancelación se aplica entre programas y durante la descarga.
- No se interrumpe un instalador o un `winget` que ya está ejecutándose; se detiene al terminar ese paso.

---

## Modo desatendido

Todos los comandos requieren Administrador (se solicita elevación automáticamente).

```powershell
# Instalar todos los programas con el motor directo y los ajustes habilitados
.\ElvisLab.ps1 -Headless

# Instalar solo algunos y aplicar tweaks concretos
.\ElvisLab.ps1 -Headless -Install python,git -Tweaks restorepoint,telemetry

# Instalar sin tweaks
.\ElvisLab.ps1 -Headless -Install notepadpp -NoTweaks

# Descargar y verificar sin instalar (útil para probar)
.\ElvisLab.ps1 -Headless -Install 7zip -NoTweaks -DryRun

# Instalar usando winget
.\ElvisLab.ps1 -Headless -Backend winget -Install notepadpp -NoTweaks

# Aplicar solo ajustes (sin instalar programas)
.\ElvisLab.ps1 -Headless -ApplyOnly -Tweaks telemetry

# Deshacer ajustes reversibles
.\ElvisLab.ps1 -Headless -UndoTweaks -Tweaks telemetry

# Actualizar con winget (todos los gestionados o solo algunos)
.\ElvisLab.ps1 -Headless -Upgrade
.\ElvisLab.ps1 -Headless -Upgrade -Install git,vlc

# Actualizar con winget TODAS las aplicaciones del sistema
.\ElvisLab.ps1 -Headless -UpgradeAll

# Instalar las actualizaciones pendientes de Windows Update
.\ElvisLab.ps1 -Headless -WindowsUpdate

# Solo consultar qué hay pendiente (sin instalar)
.\ElvisLab.ps1 -Headless -WindowsUpdate -DryRun
.\ElvisLab.ps1 -Headless -UpgradeAll -DryRun

# Desinstalar con winget
.\ElvisLab.ps1 -Headless -Uninstall -Install vlc

# Ver el inventario de programas instalados (una fila por versión)
.\ElvisLab.ps1 -Headless -ListInstalled

# Desinstalar por versiones desde el inventario (sin tocar las demás)
.\ElvisLab.ps1 -Headless -UninstallInstalled -Match python
.\ElvisLab.ps1 -Headless -UninstallInstalled -Match "Python 3.12" -DryRun

# Desinstalar exactamente lo elegido en la pestaña Desinstalar (lo usa la GUI)
.\ElvisLab.ps1 -Headless -UninstallInstalled -InstalledIdsFile .\seleccion.json

# Ver los modos de personalizacion y el estado actual de Windows
.\ElvisLab.ps1 -Headless -ListPersonalization

# Comprobar que cambiaria un modo (sin escribir nada)
.\ElvisLab.ps1 -Headless -Personalization minimal -DryRun

# Aplicar un modo y reiniciar Explorer al terminar
.\ElvisLab.ps1 -Headless -Personalization visual -RestartExplorer

# Volver al estado anterior o al original
.\ElvisLab.ps1 -Headless -RestorePersonalization -RestoreKind last
.\ElvisLab.ps1 -Headless -RestorePersonalization -RestoreKind baseline

# Instalar y crear accesos directos
.\ElvisLab.ps1 -Headless -Install python,git -Shortcuts

# Comprobar configuración, URLs y estado del sistema sin instalar nada
.\ElvisLab.ps1 -SelfTest

# Perfil para equipos de bajos recursos (4 GB, HDD): simular, aplicar y revertir
.\ElvisLab.ps1 -Profile lowend -DryRun
.\ElvisLab.ps1 -Profile lowend
.\ElvisLab.ps1 -UndoProfile lowend

# Validar config.json contra el esquema y el contrato
.\tools\Test-ConfigSchema.ps1

# Pruebas automatizadas (Pester 5+; no requieren Administrador ni red)
Invoke-Pester -Path .\tests

# Generar ElvisLab.exe (se firma automaticamente con build.sign = true)
.\ElvisLab.ps1 -Build
```

### Firma y secretos de build

- `build.sign` (por defecto `true`) firma el `.exe` con SHA256.
- `build.trustSelfSigned` (por defecto `false`): si es `true`, el certificado
  autofirmado se añade **solo** a `TrustedPublisher`. Nunca se toca `Root`.
- La contraseña del PFX se lee de la variable de entorno
  `ELVISLAB_PFX_PASSWORD`; no se guarda en `config.json`.
- Versión de `ps2exe` usada y probada: **1.0.18**.

### Códigos de salida del modo headless

| Código | Significado |
| --- | --- |
| 0 | Correcto |
| 1 | Error de configuración o de arranque |
| 2 | La operación terminó con errores |
| 3 | Cancelado por el usuario |

---

## Ejecución remota (`irm ... | iex`)

Repositorio publicado: **https://github.com/guiasbasicasrd-pixel/SAGagente** (rama `main`).

WinUtil es un único script; ElvisLab usa módulos y `config.json`. Para tener el mismo flujo de un solo
comando se usa un **bootstrap**: descarga un ZIP, lo instala en `%LOCALAPPDATA%\ElvisLab` y ejecuta la app.

### Uso directo (en vivo, sin instalar)

El bootstrap descarga el asset `ElvisLab.zip` del último release publicado, verifica su integridad
contra el SHA256 fijado en `web\Install-ElvisLab.ps1` (control RS-03), lo extrae en `%TEMP%` y ejecuta
la app desde ahí. **No instala el programa en el equipo**: al cerrar la ventana de ElvisLab se borran
los archivos temporales (la carpeta `ElvisLab-stage-*` de `%TEMP%`).

Los únicos datos que quedan en `%LOCALAPPDATA%\ElvisLab` son los del usuario (registro para deshacer
tweaks, copia de personalización, inventario y logs), necesarios para poder revertir cambios.

**GUI (en vivo):**
```powershell
irm https://raw.githubusercontent.com/guiasbasicasrd-pixel/SAGagente/main/web/Install-ElvisLab.ps1 | iex
```

Deja abierta la ventana de PowerShell mientras usas ElvisLab: es la que espera a que cierres la app y
elimina los archivos temporales. Si cancelas con `Ctrl+C`, puede quedar la carpeta temporal en `%TEMP%`
(el bootstrap limpia los restos de más de 24 horas en la siguiente ejecución).

**Modo instalado (opcional):** añade `-Persist` para guardar la app en `%LOCALAPPDATA%\ElvisLab\app-*`
y conservar tu configuración entre ejecuciones:
```powershell
& ([scriptblock]::Create((irm https://raw.githubusercontent.com/guiasbasicasrd-pixel/SAGagente/main/web/Install-ElvisLab.ps1))) -Persist
```

Quien prefiera no usar el bootstrap puede descargar `ElvisLab.zip` o `ElvisLab-portable.zip` directamente
desde la página de releases del repositorio.

**Headless / con argumentos** (mismo patrón que WinUtil con `-Config -Run`):
```powershell
& ([scriptblock]::Create((irm https://raw.githubusercontent.com/guiasbasicasrd-pixel/SAGagente/main/web/Install-ElvisLab.ps1))) `
  -Headless -Install python,git -NoTweaks
```

**SelfTest:**
```powershell
& ([scriptblock]::Create((irm https://raw.githubusercontent.com/guiasbasicasrd-pixel/SAGagente/main/web/Install-ElvisLab.ps1))) -SelfTest
```

**Usando otro ZIP remoto, otro release o la rama `main`:**

Los paquetes remotos distintos del release oficial exigen `-PackageSha256 <hash>` (o la variable
`ELVISLAB_PACKAGE_SHA256`) para verificar la integridad; si confías en el origen puedes usar
`-AllowUnverifiedPackage`. Para caer a la rama `main` cuando no haya release hay que indicar
`-AllowMasterFallback` (y `-AllowUnverifiedPackage`, porque el ZIP de `main` cambia con cada push):

```powershell
# Otro ZIP remoto con hash verificado
& ([scriptblock]::Create((irm https://raw.githubusercontent.com/guiasbasicasrd-pixel/SAGagente/main/web/Install-ElvisLab.ps1))) `
  -PackageUrl 'https://.../ElvisLab.zip' -PackageSha256 'ABC123...'

# ZIP remoto sin verificar (solo si confías en el origen)
& ([scriptblock]::Create((irm https://raw.githubusercontent.com/guiasbasicasrd-pixel/SAGagente/main/web/Install-ElvisLab.ps1))) `
  -PackageUrl 'https://.../ElvisLab.zip' -AllowUnverifiedPackage

# Sin release: usar la rama main
& ([scriptblock]::Create((irm https://raw.githubusercontent.com/guiasbasicasrd-pixel/SAGagente/main/web/Install-ElvisLab.ps1))) `
  -AllowMasterFallback -AllowUnverifiedPackage
```

### Publicar un release

El bootstrap usa por defecto `https://github.com/guiasbasicasrd-pixel/SAGagente/releases/latest/download/ElvisLab.zip`.
Si ese release no existe, la descarga falla con 404 (no hay fallback silencioso a `main`: eso requiere
`-AllowMasterFallback`). Pasos para publicar:

1. Genera el paquete:
   ```powershell
   .\tools\Build-Package.ps1
   ```
   Crea `dist\ElvisLab.zip` y `dist\ElvisLab-portable.zip`.

2. Calcula el SHA256 de `dist\ElvisLab.zip`:
   ```powershell
   (Get-FileHash .\dist\ElvisLab.zip -Algorithm SHA256).Hash
   ```

3. Actualiza `$pinnedReleaseSha256` en `web\Install-ElvisLab.ps1` con ese hash (en mayúsculas) y haz
   commit/push. El bootstrap verifica el ZIP contra ese valor.

4. Crea un release público (tag con la versión de `config.json`, p. ej. `v1.9.0`) y sube como assets:
   - `ElvisLab.zip` (con ese nombre exacto; es el que usa el bootstrap)
   - `ElvisLab-portable.zip`
   - `SHA256SUMS.txt` con el hash de cada artefacto

5. Si cambias de repositorio, actualiza también `$pinnedReleaseUrl` en `web\Install-ElvisLab.ps1`.

Para usar otra URL sin tocar el script, define:
```powershell
$env:ELVISLAB_PACKAGE_URL = 'https://.../ElvisLab.zip'
$env:ELVISLAB_PACKAGE_SHA256 = 'ABC123...'
```

### Qué hace el bootstrap

- Descarga el ZIP del release oficial (o de la URL/ruta indicada) y verifica su SHA256 antes de extraer.
- **En vivo (por defecto):** extrae en `%TEMP%\ElvisLab-stage-*`, ejecuta la app desde ahí, espera a que
  se cierre y borra la carpeta temporal. No copia el programa a `%LOCALAPPDATA%` ni crea
  `%LOCALAPPDATA%\ElvisLab\config.json`.
- **Con `-Persist`:** copia la app a `%LOCALAPPDATA%\ElvisLab\app-<fecha>-<id>`, conserva la configuración
  existente en `%LOCALAPPDATA%\ElvisLab\config.json` y mantiene solo la versión actual y la anterior.
- Los datos del usuario (deshacer tweaks, personalización, inventario y logs) viven siempre en
  `%LOCALAPPDATA%\ElvisLab`.
- Desbloquea los archivos descargados.
- Ejecuta la app en modo GUI o Headless.
- Si detecta argumentos de operación (`-Install`, `-Tweaks`, etc.) sin `-Headless`, activa Headless automáticamente.

### Parámetros del bootstrap

| Parámetro | Descripción |
| --- | --- |
| `-PackageUrl` | URL o ruta local del ZIP. Por defecto, el release oficial. |
| `-PackageSha256` | SHA256 esperado del paquete remoto (o variable `ELVISLAB_PACKAGE_SHA256`). El release oficial ya lleva el hash fijado en el script. |
| `-AllowUnverifiedPackage` | Acepta un paquete remoto sin hash (solo si confías en el origen). |
| `-AllowMasterFallback` | Si falla la descarga del release, usa el ZIP de la rama `main`. |
| `-Persist` | Modo instalado: guarda la app en `%LOCALAPPDATA%\ElvisLab\app-*` en vez de ejecutarla en vivo. |
| `-DataDir` | Carpeta de datos del usuario. Por defecto `%LOCALAPPDATA%\ElvisLab`. |
| `-ResetConfig` | Reemplaza la config central por la del paquete (solo con `-Persist`). |
| `-Headless` | Ejecuta sin interfaz. |
| `-Install`, `-Tweaks`, `-NoTweaks` | Selección de programas/tweaks. |
| `-Backend` | `direct` o `winget`. |
| `-ApplyOnly`, `-UndoTweaks` | Solo ajustes. |
| `-Upgrade`, `-Uninstall` | Actualizar/desinstalar con winget. |
| `-ListInstalled` | Muestra el inventario de programas instalados. |
| `-UninstallInstalled`, `-Match` | Desinstala desde el inventario filtrando por nombre o id. |
| `-InstalledIdsFile` | Archivo JSON con claves del inventario (uso interno de la GUI). |
| `-Personalization <id>` | Aplica un modo: `minimal`, `balanced` o `visual`. |
| `-RestorePersonalization` | Restaura la copia de personalización. |
| `-RestoreKind` | `last` (por defecto) o `baseline`. |
| `-ListPersonalization` | Muestra modos disponibles y estado actual. |
| `-RestartExplorer` | Reinicia Explorer al aplicar o restaurar. |
| `-UpgradeAll` | `winget upgrade --all` (todas las aplicaciones del sistema). |
| `-WindowsUpdate` | Busca, descarga e instala actualizaciones de Windows. |
| `-Shortcuts`, `-DryRun` | Accesos directos y modo de prueba (no instala). |
| `-SelfTest` | Diagnóstico sin instalar. |

### Seguridad y notas

- `irm ... | iex` ejecuta código remoto. Usa la URL de tu repositorio y no ejecutes URLs de terceros.
- La rama `main` cambia con cada push. Para producción, usa el release oficial (el bootstrap verifica su SHA256 fijado en el script).
- El repositorio debe ser público para que raw, archive y release funcionen sin autenticación.
- La GUI y las instalaciones requieren Administrador; en sesiones remotas usa una sesión elevada o una tarea programada.
- En modo en vivo, la ventana de PowerShell debe permanecer abierta hasta cerrar ElvisLab para que se
  borren los archivos temporales.
- En modo `-Persist`, cierra la app antes de actualizar; si un archivo está en uso, la actualización puede fallar.
- En modo `-Persist`, al actualizar se conserva la config central. Si quieres los valores nuevos del paquete,
  usa `-ResetConfig` (perderás tus programas personalizados) o edita `%LOCALAPPDATA%\ElvisLab\config.json`.

---

## `config.json`

```json
{
  "appName": "ElvisLab",
  "version": "1.8.1",
  "logDirectory": "%LOCALAPPDATA%\\ElvisLab\\logs",
  "uninstall": {
    "scopeDefault": "catalog",
    "protectPatterns": [ "Microsoft Visual C++*", "Microsoft .NET*", "Microsoft Edge*" ],
    "allowInteractiveFallback": false,
    "createRestorePoint": "auto"
  },
  "personalization": {
    "backupFile": "%LOCALAPPDATA%\\ElvisLab\\personalization.json",
    "createRestorePoint": true,
    "restartExplorer": "ask",
    "modes": [
      {
        "id": "minimal",
        "name": "Mínimo",
        "subtitle": "Todo desactivado",
        "description": "Máximo rendimiento: sin animaciones, sin transparencia y sin adornos.",
        "highlights": [ "Tema oscuro plano", "Sin animaciones", "Barra a la izquierda" ],
        "includeTweaks": [ "darktheme" ],
        "wallpaper": { "mode": "solid", "color": "0 0 0" },
        "values": [
          { "path": "HKCU:\\Control Panel\\Desktop\\WindowMetrics", "valueName": "MinAnimate", "value": "0", "kind": "String" },
          { "path": "HKCU:\\Control Panel\\Desktop", "valueName": "DragFullWindows", "value": "0", "kind": "String" }
        ]
      },
      { "id": "balanced", "name": "Equilibrado", "values": [ ] },
      { "id": "visual", "name": "Visual", "values": [ ] }
    ]
  },
  "files": [
    {
      "id": "python",
      "name": "Python 3.14.10",
      "wingetId": "Python.Python.3.14",
      "category": "Desarrollo",
      "badgeText": "Py",
      "badgeColor": "#3776AB",
      "icon": "",
      "source": "https://.../python-3.14.10-amd64.exe",
      "destination": "python-3.14.10-amd64.exe",
      "sha256": "92480239...",
      "publisher": "Python Software Foundation",
      "allowUnverified": false,
      "installArgs": "/quiet InstallAllUsers=1 PrependPath=1 Include_test=0",
      "installTimeoutSec": 900,
      "downloadTimeoutSec": 600,
      "successExitCodes": [ 0, 3010, 1641 ],
      "installedPath": "%ProgramFiles%\\Python314\\python.exe",
      "alternatePaths": [
        "%LocalAppData%\\Programs\\Python\\Python314\\python.exe"
      ],
      "uninstall": {
        "matchNames": [ "^Python 3\\." ],
        "matchPublisher": "Python Software Foundation"
      }
    }
  ],
  "shortcuts": [
    {
      "name": "Python 3.14.10",
      "fileName": "Python 3.14.10.lnk",
      "location": "Desktop",
      "fileId": "python",
      "arguments": "",
      "description": "Python 3.14.10",
      "icon": ""
    }
  ],
  "tweaks": [
    {
      "id": "telemetry",
      "name": "Telemetria de Windows - Desactivar",
      "type": "registry",
      "category": "Esenciales",
      "enabled": true,
      "path": "HKLM:\\SOFTWARE\\Policies\\Microsoft\\Windows\\DataCollection",
      "valueName": "AllowTelemetry",
      "value": 0,
      "kind": "DWord",
      "undo": { "action": "remove" },
      "description": "Establece AllowTelemetry=0."
    }
  ]
}
```

El ejemplo abrevia los modos `balanced` y `visual`: en `config.json` cada modo lleva su propia lista
`values` (24 valores en los tres modos incluidos).

### Campos de `files`

| Campo | Descripción |
| --- | --- |
| `id` | Identificador único, usado en la CLI y en los accesos. |
| `name` | Nombre mostrado y usado en el registro. |
| `wingetId` | Id exacto del paquete en winget (obligatorio para Winget/actualizar/desinstalar). |
| `category` | Categoría de la tarjeta (`Desarrollo`, `Utilidades`, `Multimedia`, etc.). |
| `badgeText`, `badgeColor` | Personalización visual opcional de la tarjeta. |
| `icon` | PNG o ICO opcional para la tarjeta, relativo al proyecto (por ejemplo `Resources\DevIcons\naps2.png`). Si falta, se usa el icono del `.exe` instalado y, si tampoco hay, las iniciales del badge. |
| `source` | URL **HTTPS** del instalador. |
| `destination` | Nombre del archivo descargado (sin carpetas). |
| `sha256` | Hash SHA256 esperado. Si está vacío, se puede usar la firma. |
| `publisher` | Nombre (CN) u organización (O) exactos del certificado Authenticode. |
| `allowUnverified` | Permite instalar sin hash ni firma (no recomendado). |
| `wingetOnly` | El motor Directo lo omite; se instala con Winget o desde Microsoft Store (App Installer). |
| `installArgs` | Argumentos silenciosos del instalador. |
| `installTimeoutSec` | Tiempo máximo de espera del instalador. |
| `downloadTimeoutSec` | Tiempo máximo de descarga. |
| `successExitCodes` | Códigos de salida aceptados (por defecto 0, 3010, 1641). |
| `installedPath` | Ruta esperada tras instalar (admite variables de entorno). |
| `alternatePaths` | Rutas alternativas para detectar la instalación. |
| `uninstall` | Regla para reconocer sus versiones en el inventario (ver abajo). |

#### `files[].uninstall`

Sirve para reconocer **todas las versiones instaladas** de un programa, no solo la del catálogo:

| Campo | Descripción |
| --- | --- |
| `matchNames` | Lista de expresiones regulares sobre `DisplayName` (por ejemplo `^Python 3\\.`). |
| `matchPublisher` | Expresión regular opcional sobre `Publisher`. |

Sin este bloque se usa el nombre del catálogo al inicio del `DisplayName` con límite de palabra
(`Git` no casa con `GitHub CLI`). El desinstalador de winget solo se usa cuando la versión instalada
coincide con el sufijo del `wingetId` (por ejemplo, `Python.Python.3.14` solo para `3.14.x`).

### Bloque `uninstall`

| Campo | Descripción |
| --- | --- |
| `scopeDefault` | `catalog` (solo programas reconocidos) o `all` (todo el inventario). |
| `protectPatterns` | Patrones (`-like`) de nombre o editor que nunca se desinstalan (gris en la lista). |
| `allowInteractiveFallback` | Permite lanzar desinstaladores que abren asistente. Por defecto `false`. |
| `createRestorePoint` | `auto` (lote de 2+), `always` o `never`. |

### Bloque `personalization`

| Campo | Descripción |
| --- | --- |
| `backupFile` | Ruta del JSON con las copias `baseline` y `last`. |
| `createRestorePoint` | Crea un punto de restauración antes de aplicar un modo. |
| `restartExplorer` | `ask` (pregunta en la GUI), `always` o `never`. |
| `modes` | Lista de modos. Cada uno necesita al menos un `value`. |

Campos de cada modo:

| Campo | Descripción |
| --- | --- |
| `id`, `name`, `subtitle`, `description` | Identificación y textos de la tarjeta. |
| `highlights` | Viñetas que se muestran en la tarjeta y en la confirmación. |
| `values` | Lista de `{ path, valueName, value, kind, optional, requiresLogoff }`. `path` debe ser `HKCU:`. |
| `includeTweaks` | Ids de tweaks cuyo **registro** se reutiliza (solo se copian sus valores, sin su refresco). |
| `wallpaper` | `{ "mode": "solid", "color": "0 0 0" }` para fondo de color; `keep` para no tocarlo. |

`optional: true` marca un valor que Windows puede proteger (por ejemplo `TaskbarDa`, el botón de widgets).
Si no se puede escribir, el modo termina igual con un aviso en el registro en vez de un error.

Reglas del motor:

- Solo escribe en `HKCU`; un `path` de `HKLM` se rechaza al leer la configuración.
- Antes de escribir guarda la copia `baseline` (una vez) y `last` (cada cambio), incluyendo los valores
  que **no existían** para poder borrarlos al restaurar.
- Registra en el log cada cambio `valor anterior -> valor nuevo` y verifica el resultado releyendo el registro.
- `kind`: `DWord`, `QWord`, `String`, `ExpandString`, `Binary`, `MultiString` o `None`. En `Binary` el valor
  se escribe como texto hexadecimal separado por espacios (`"90 12 03 80 10 00 00 00"`).

### Verificación de integridad

- Si hay `sha256`, se compara el hash del archivo descargado.
- Si el hash no coincide pero hay `publisher`, se exige una firma Authenticode válida del editor y se
  registra una advertencia con el hash obtenido. Así el motor no se rompe cuando el fabricante vuelve a
  subir el instalador de la misma versión, pero tampoco acepta un archivo sin firma del editor.
- Si hay `publisher`, se exige firma Authenticode válida y que el CN u O del certificado coincida exactamente con ese texto (sin distinguir mayúsculas).
- Si no hay `sha256` ni `publisher`, el programa **no se instala** salvo que `allowUnverified` sea `true`.
- Si el archivo ya está descargado, se reutiliza cuando el `sha256` coincide o, si solo hay `publisher`,
  cuando la firma digital sigue siendo válida.
- Programas actuales:
  - Python, Notepad++, Git, VLC y Brave: SHA256 + firma.
  - 7-Zip y Visual Studio Code: SHA256 (7-Zip no firma su instalador).
  - Google Chrome y Microsoft Edge: firma del editor (`Google LLC`, `Microsoft Corporation`).
  - NAPS2: SHA256 + firma (`NAPS2 Software`); instalador Inno Setup con `/VERYSILENT`.
  - Winget (App Installer): `wingetOnly`, se instala con el motor Winget o desde Microsoft Store.

### Accesos directos

| Campo | Descripción |
| --- | --- |
| `name` | Nombre visible. |
| `fileName` | Nombre del `.lnk` (se añade `.lnk` si falta). |
| `location` | `Desktop`, `StartMenu` o una carpeta (admite variables). |
| `fileId` | Usa la ruta instalada del programa con ese id. |
| `target` | Ruta directa, si no se usa `fileId`. |
| `arguments`, `description`, `icon` | Opcionales. |

Si el programa no está instalado, el acceso se omite con una advertencia.

### Ajustes (`tweaks`)

| Campo | Descripción |
| --- | --- |
| `id`, `name`, `enabled` | Identificador, texto y estado inicial del checkbox. |
| `category` | Agrupación en la interfaz (`Esenciales`, `Interfaz`, `Avanzados`, etc.). |
| `type` | `registry`, `restorepoint`, `service` o `hibernation`. |
| `description` | Texto de ayuda. |
| `refresh` | Opcional: `none` (por defecto), `shell` o `explorer`. |

Tipos:

- **`registry`**: usa `path`, `valueName`, `value` y `kind` para un solo valor, o un array `values` para varios:
  ```json
  "values": [
    { "path": "HKCU:\\...", "valueName": "A", "value": 1, "kind": "DWord", "undo": { "action": "remove" } },
    { "path": "HKCU:\\...", "valueName": "B", "value": 0, "kind": "DWord", "undo": { "action": "set", "value": 1, "kind": "DWord" } }
  ]
  ```
  Cada valor admite `"optional": true`: si Windows lo bloquea se registra una advertencia y el tweak
  sigue con el resto. Se usa, por ejemplo, en *Widgets*, donde el valor heredado
  `AllowNewsAndInterests` está protegido por UCPD en Windows 11 25H2 o posterior y el ajuste se aplica
  con `DisableWidgetsBoard`.
- **`restorepoint`**: crea un punto de restauración; no tiene undo.
- **`service`**: `serviceName`, `startupType` (`Automatic`, `Manual`, `Disabled`), `stopService`, `undoStartupType`, `undoStartService`.
- **`hibernation`**: `action` = `disable` o `enable`; el undo aplica lo contrario.

El `undo` de un valor de registro puede ser:

- `{"action":"remove"}`: elimina el valor al deshacer.
- `{"action":"set","value":1,"kind":"DWord"}`: lo restaura a un valor concreto.

`refresh` indica qué hacer al aplicar o deshacer el tweak:

- `none`: nada (por defecto).
- `shell`: envía `WM_SETTINGCHANGE` (`ImmersiveColorSet`), `WM_THEMECHANGED`, `WM_SYSCOLORCHANGE` y `SHChangeNotify`, como hace Configuración de Windows, para repintar Explorer, barra de tareas, Start y los controles clásicos.
- `explorer`: además reinicia `explorer.exe` (cierra las ventanas del Explorador abiertas).

El tweak `darktheme` usa `refresh: "explorer"` y aplica el tema completo: los dos valores modernos de
`Themes\Personalize` y la paleta clásica de `HKCU\Control Panel\Colors` (ventanas, botones, menús,
barras de desplazamiento, textos, tooltips y títulos). La paleta se aplica a la sesión actual con
`SetSysColors`, así que no hace falta cerrar sesión; Explorer se reinicia para repintar la barra de
tareas, Start y las ventanas abiertas.

Windows 11 no permite oscurecer por completo algunas superficies que usan controles con tema propio: la
página de inicio del Panel de control, **Programas y características**, el Administrador de dispositivos
y las consolas MMC, y el Editor del Registro pueden seguir en blanco. No hay un valor de registro
compatible que las cambie. Los diálogos Win32, menús, botones, barras y los cuadros de mensaje sí
adoptan la paleta oscura. Algunos programas antiguos que fijan sus propios colores pueden quedar
ilegibles.

Los tweaks `restorepoint` se ejecutan antes que los demás.

---

## Seguridad

- Solo se descargan URLs **HTTPS**, también en el bootstrap remoto.
- `config.json` se trata como datos: no se evalúa como código (solo se expanden `%VAR%` y `~`).
- Los instaladores del motor Directo se verifican con SHA256 y/o firma antes de ejecutarse.
- El modelo de amenazas y los controles pendientes están en [spec-seguridad.md](spec-seguridad.md).
- El motor Winget delega la verificación en los manifiestos y el instalador de winget.
- El script se ejecuta como Administrador; revisa `config.json` antes de añadir programas nuevos.
- `ElvisLab.exe` se firma automaticamente con un certificado propio al compilar con `-Build` (configurable en `config.json`).
- Los tweaks de registro se aplican en `HKLM` y requieren Administrador.
- El punto de restauración depende de que la Protección del sistema esté disponible.

---

## Registro y archivos temporales

- Registro: `%LOCALAPPDATA%\ElvisLab\logs\ElvisLab_AAAAMMDD_HHMMSS.log`
- Descargas: `%TEMP%\ElvisLab\downloads`
- Estado de trabajos: `%TEMP%\ElvisLab\run_*\progress.json`
- El botón **Limpiar temporal** borra `%TEMP%\ElvisLab`; no borra los registros.

---

## Actualizar versiones

1. Cambia `source`, `destination`, `sha256` y, si aplica, `publisher` en `config.json`.
2. Calcula el hash:
   ```powershell
   Get-FileHash -Algorithm SHA256 .\instalador.exe
   ```
3. Comprueba la firma:
   ```powershell
   Get-AuthenticodeSignature .\instalador.exe | Select-Object Status, @{n='Subject';e={$_.SignerCertificate.Subject}}
   ```
4. Ejecuta el autotest:
   ```powershell
   .\ElvisLab.ps1 -SelfTest
   ```
5. Prueba la descarga sin instalar:
   ```powershell
   .\ElvisLab.ps1 -Headless -Install <id> -NoTweaks -DryRun
   ```

Si el fabricante publica una versión nueva, el hash cambia: es normal que la verificación falle hasta
actualizar `config.json`. Si el programa tiene `publisher`, un hash desactualizado ya no impide la
instalación cuando la firma del editor es válida; se registra una advertencia con el hash obtenido.

---

## Generar el `.exe`

```powershell
Install-Module ps2exe -Scope CurrentUser -Force   # una sola vez
.\ElvisLab.ps1 -Build
```

El `.exe` incluye el manifiesto de Administrador y no muestra consola. Se genera a partir de un bundle
de `modules\`, así que no necesita la carpeta `modules`. ps2exe genera además `ElvisLab.exe.config`
para PerMonitorV2; mantenlo junto al `.exe`. Sigue necesitando `config.json`. Con `build.sign = true` se firma automaticamente al compilar.

---

## Solución de problemas

| Problema | Solución |
| --- | --- |
| No se puede ejecutar el script | `Set-ExecutionPolicy -Scope Process Bypass -Force` o ejecuta el `.exe`. |
| No aparece la ventana de UAC | Ejecuta PowerShell como Administrador. |
| Error de hash | El instalador cambió de versión. Actualiza `sha256` con `Get-FileHash`. |
| Error de hash pero la firma es válida | El editor volvió a subir el instalador. Se instala con una advertencia que muestra el hash nuevo; actualiza `sha256` para quitar el aviso. |
| Firma no válida | El editor cambió de certificado. Revisa el nuevo `Subject` y actualiza `publisher`. |
| Widgets: "Attempted to perform an unauthorized operation" | UCPD bloquea `AllowNewsAndInterests` en Windows 11 25H2 o posterior. El tweak aplica `DisableWidgetsBoard` y omite el valor heredado con una advertencia. |
| `winget` no encuentra un paquete | Comprueba el id exacto con `winget search <nombre>`. Por ejemplo, Brave es `Brave.Brave`. |
| `winget` se queda esperando | Cada operación tiene tiempo límite (30 min instalar/actualizar, 10 min desinstalar) y se detiene sola. |
| `winget` no disponible | Instala **App Installer** desde Microsoft Store y comprueba `winget --version`. |
| El tema oscuro deja el Panel de control, Programas y características o el Administrador de dispositivos en blanco | Esas ventanas usan controles con tema propio que ignoran `HKCU\Control Panel\Colors`; Windows no ofrece un ajuste compatible. La barra de tareas, Start, Explorer, los diálogos y los cuadros de mensaje sí cambian. |
| El tema oscuro no se ve hasta reiniciar | El tweak reinicia Explorer al aplicarlo. Cierra y reabre los programas clásicos que ya estuvieran abiertos; si persiste, cierra sesión. |
| Apliqué un modo de personalización y no se ven las animaciones o el ratón | `MinAnimate`, `DragFullWindows`, `UserPreferencesMask` y la aceleración del ratón se leen al iniciar sesión. Cierra sesión y vuelve a entrar. |
| Tras el modo Mínimo el tema sigue oscuro al pasar a Equilibrado | Es intencionado: Equilibrado y Visual no cambian el tema. Usa **Restaurar estado original**. |
| `-Personalization` dice "modo desconocido" | Usa un `id` del bloque `personalization` de `config.json` (por defecto `minimal`, `balanced`, `visual`). |
| "Se omite 'TaskbarDa' (protegido por Windows)" | Windows 11 24H2+ usa el driver **UCPD** (no detenible) para bloquear los botones de widgets y chat desde `HKCU`. El modo se aplica igual; el botón queda como estuviera. Para ocultarlo usa el tweak **Widgets - Desactivar** de la pestaña Ajustes (política `DisableWidgetsBoard`, afecta a todo el equipo). |
| Winget no detecta un programa instalado en modo Directo | Winget solo actualiza/desinstala paquetes que reconoce por ARP o por su propio catálogo. |
| No se crea el punto de restauración | Activa Protección del sistema para la unidad del sistema. |
| Python no está en la ruta esperada | Revisa `installedPath` / `alternatePaths` (instalación por usuario vs. por máquina). |
| SmartScreen bloquea el `.exe` | El `.exe` se firma automaticamente al compilar (`build.sign = true`). El certificado es autofirmado, asi que en otros equipos puede aparecer como editor desconocido; instala el certificado o usa el `.ps1`. |
| SFC + DISM tarda mucho | Es esperado; se ejecuta en una consola separada. |
| Reset de red deja sin conexión | Reinicia el equipo para completar el reset. |

---

## Limitaciones

- No se implementan los modos de Windows Update de WinUtil (retrasar/desactivar actualizaciones) por seguridad.
- No hay creador de ISO (Win11 Creator).
- La desinstalación con winget depende de que winget reconozca el programa; la pestaña Desinstalar usa
  también MSI y el desinstalador del registro, y omite los que solo funcionan con asistente.
- El inventario se lee del registro de Windows: las apps MSIX/Store no aparecen en esta versión.
- La personalización solo toca el usuario actual (`HKCU`). No cambia otros perfiles ni políticas de equipo,
  y no puede quitar el estilo visual de Windows 11 ni ocultar la barra de tareas automáticamente.
- Los botones de **widgets** y **chat** de la barra de tareas están protegidos por el driver UCPD en
  Windows 11 24H2+: se omiten con un aviso. Para ocultarlos usa el tweak **Widgets - Desactivar** (política de equipo).
- El fondo sólido del modo Mínimo sustituye la imagen actual; para recuperarla usa **Restaurar estado original**.
- El motor Directo usa versiones fijadas; no busca automáticamente la última versión.
- La firma digital automática usa un certificado autofirmado. Solo es de confianza en el equipo donde se instala el certificado; en otros equipos aparecerá como editor desconocido.
- El tema oscuro no puede forzar el modo oscuro en programas que no lo soportan (página de inicio del Panel de control, Programas y características, Administrador de dispositivos, consolas MMC, Editor del Registro).
- Los programas y ajustes se definen en `config.json`.
- Los tweaks son un subconjunto curado de WinUtil: no se incluyen eliminación de Edge/OneDrive, AppX, Windows AI, Storage Sense, servicios masivos ni BitLocker.

---

## Archivos principales

- `ElvisLab.ps1`: lanzador; define parámetros, carga `modules\` y ejecuta el arranque.
- `modules\`: código separado por responsabilidad.
- `config.json`: catálogo y ajustes.
- `spec*.md`: especificaciones de catálogo, seguridad, calidad, cumplimiento, operación y UX.
- `SECURITY.md`, `PRIVACY.md`, `LICENSE`: política de seguridad, privacidad y licencia.
- `ElvisLab.exe`: compilado con los módulos empaquetados y firmado digitalmente (autofirmado si no se indica otro certificado).
- `ElvisLab.exe.config`: configuración DPI PerMonitorV2 generada por ps2exe.
