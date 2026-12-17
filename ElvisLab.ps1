# ============================================================================
# ElvisLab - Instalador de programas y ajustes para Windows
# ============================================================================
<#
.SYNOPSIS
    Descarga, verifica e instala programas de forma desatendida y crea accesos
    directos, aplicando ajustes opcionales del sistema.

.DESCRIPTION
    Interfaz grafica (por defecto) y modo desatendido (-Headless) para instalar
    los programas definidos en config.json. Cada instalador se verifica con
    SHA256 y/o firma digital antes de ejecutarse. El proceso se ejecuta en un
    proceso hijo para que la ventana no se bloquee y se pueda cancelar.

.PARAMETER ConfigPath
    Ruta al archivo de configuracion. Por defecto: config.json junto al script.

.PARAMETER Headless
    Ejecuta sin interfaz grafica.

.PARAMETER HideConsole
    Oculta la consola de PowerShell antes de mostrar la interfaz. Lo usa el bootstrap remoto.

.PARAMETER Install
    Lista de ids de programas separados por comas (solo -Headless).
    Si se omite, se instalan todos los definidos en config.json.

.PARAMETER Tweaks
    Lista de ids de tweaks separados por comas (solo -Headless).

.PARAMETER NoTweaks
    No aplica ningun tweak (solo -Headless).

.PARAMETER Shortcuts
    Crea los accesos directos despues de instalar (solo -Headless).

.PARAMETER DryRun
    Descarga y verifica los instaladores, pero no los ejecuta ni aplica tweaks.
    Con -UpgradeAll o -WindowsUpdate solo consulta que hay pendiente, sin instalar.

.PARAMETER Backend
    Motor de instalacion: direct (instalador oficial verificado) o winget.

.PARAMETER ApplyOnly
    Solo aplica los tweaks seleccionados, sin instalar programas.

.PARAMETER UndoTweaks
    Deshace los tweaks seleccionados que lo permitan.

.PARAMETER Upgrade
    Actualiza con winget los programas seleccionados (o todos si no se indica -Install).

.PARAMETER UpgradeAll
    Actualiza con winget TODOS los programas del sistema que tengan actualizacion
    disponible, no solo los gestionados en config.json.

.PARAMETER WindowsUpdate
    Busca, descarga e instala las actualizaciones pendientes de Windows Update.

.PARAMETER Uninstall
    Desinstala con winget los programas seleccionados.

.PARAMETER ListInstalled
    Muestra los programas instalados detectados en el sistema (solo -Headless).

.PARAMETER UninstallInstalled
    Desinstala programas detectados en el inventario del sistema, no solo los del
    catalogo. Permite elegir versiones concretas (por ejemplo, varias versiones
    de Python a la vez). Requiere -Match o -InstalledIdsFile.

.PARAMETER Match
    Texto o id de catalogo para filtrar el inventario con -UninstallInstalled.

.PARAMETER InstalledIdsFile
    Archivo JSON con las claves del inventario a desinstalar (lo usa la interfaz).

.PARAMETER Personalization
    Aplica un modo de personalizacion de Windows (solo -Headless). Los ids salen
    del bloque 'personalization' de config.json: minimal, balanced o visual.

.PARAMETER RestorePersonalization
    Restaura los valores previos a aplicar un modo de personalizacion.

.PARAMETER RestoreKind
    Copia a restaurar: 'last' (estado anterior al ultimo modo) o 'baseline'
    (estado original la primera vez que se aplico un modo).

.PARAMETER ListPersonalization
    Muestra los modos disponibles y el estado actual de personalizacion.

.PARAMETER RestartExplorer
    Reinicia Explorer al terminar de aplicar o restaurar la personalizacion.

.PARAMETER Build
    Genera ElvisLab.exe con ps2exe y termina.

.PARAMETER SelfTest
    Comprueba configuracion, conectividad y estado del sistema sin instalar nada.

.EXAMPLE
    .\ElvisLab.ps1

.EXAMPLE
    .\ElvisLab.ps1 -Headless -Install python,git -Tweaks telemetry

.EXAMPLE
    .\ElvisLab.ps1 -Headless -NoTweaks -DryRun

.EXAMPLE
    .\ElvisLab.ps1 -SelfTest

.EXAMPLE
    .\ElvisLab.ps1 -Headless -UpgradeAll

.EXAMPLE
    .\ElvisLab.ps1 -Headless -ListInstalled

.EXAMPLE
    .\ElvisLab.ps1 -Headless -UninstallInstalled -Match python -DryRun

.EXAMPLE
    .\ElvisLab.ps1 -Headless -ListPersonalization

.EXAMPLE
    .\ElvisLab.ps1 -Headless -Personalization minimal -DryRun

.EXAMPLE
    .\ElvisLab.ps1 -Headless -RestorePersonalization -RestoreKind baseline

.EXAMPLE
    .\ElvisLab.ps1 -Headless -WindowsUpdate

.EXAMPLE
    .\ElvisLab.ps1 -Build
#>
[CmdletBinding()]
param(
    [string]$ConfigPath = '',
    [switch]$Headless,
    [switch]$HideConsole,
    [string[]]$Install = @(),
    [string[]]$Tweaks = @(),
    [switch]$NoTweaks,
    [switch]$Shortcuts,
    [switch]$DryRun,
    [ValidateSet('direct', 'winget')]
    [string]$Backend = 'direct',
    [switch]$ApplyOnly,
    [switch]$UndoTweaks,
    [switch]$Upgrade,
    [switch]$UpgradeAll,
    [switch]$WindowsUpdate,
    [switch]$Uninstall,
    [switch]$ListInstalled,
    [switch]$UninstallInstalled,
    [string[]]$Match = @(),
    [string]$InstalledIdsFile = '',
    [string]$Personalization = '',
    [switch]$RestorePersonalization,
    [ValidateSet('last', 'baseline')]
    [string]$RestoreKind = 'last',
    [switch]$ListPersonalization,
    [switch]$RestartExplorer,
    [switch]$Build,
    [switch]$SelfTest,
    [switch]$DevCatalog,
    # RS-04: acciones de sistema elevadas (allowlist en 40-SystemTools.ps1).
    [string]$SystemAction = '',
    [string]$SystemActionArg = '',
    # Perfil de un clic (config.json -> profiles), por ejemplo "lowend".
    # Se llama DeviceProfile porque $PROFILE es una variable automatica de
    # PowerShell; el alias mantiene el uso -Profile lowend.
    [Alias('Profile')]
    [string]$DeviceProfile = '',
    [string]$UndoProfile = '',
    [string]$ProgressFile = '',
    [string]$CancelFile = '',
    [string]$LogFile = ''
)

$ErrorActionPreference = 'Stop'

# ----------------------------------------------------------------------------
# Utilidades comunes
# ----------------------------------------------------------------------------

$script:Utf8NoBom = New-Object System.Text.UTF8Encoding($false)

try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
} catch { }

function Get-ScriptDirectory {
    try {
        $exe = [System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
        if ($exe) {
            $hostName = [System.IO.Path]::GetFileNameWithoutExtension($exe).ToLowerInvariant()
            if ($hostName -notin @('powershell', 'pwsh', 'powershell_ise')) {
                return (Split-Path -Parent $exe)
            }
        }
    } catch { }
    if ($PSScriptRoot) { return $PSScriptRoot }
    return (Get-Location).Path
}

$script:ScriptDir = Get-ScriptDirectory

try {
    $mainModule = [System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
    $hostName = [System.IO.Path]::GetFileNameWithoutExtension($mainModule).ToLowerInvariant()
    $script:IsCompiledExe = $hostName -notin @('powershell', 'pwsh')
} catch {
    $script:IsCompiledExe = $false
}
$script:ShowConsoleOutput = -not $script:IsCompiledExe

# ----------------------------------------------------------------------------
# Carga de modulos
# ----------------------------------------------------------------------------
# >>> ELVISLAB MODULES
$script:ModuleDir = Join-Path $script:ScriptDir 'modules'
$script:ModuleManifest = Join-Path $script:ModuleDir 'manifest.json'
if (-not (Test-Path -LiteralPath $script:ModuleManifest)) {
    throw "No se encontro el manifiesto de modulos: $script:ModuleManifest"
}
$script:ModuleFiles = @()
$moduleData = Get-Content -LiteralPath $script:ModuleManifest -Raw -Encoding UTF8 | ConvertFrom-Json
$script:ModuleFiles = @($moduleData)
foreach ($moduleFile in $script:ModuleFiles) {
    $modulePath = Join-Path $script:ModuleDir $moduleFile
    if (-not (Test-Path -LiteralPath $modulePath)) {
        throw "No se encontro el modulo: $modulePath"
    }
    . $modulePath
}
# <<< ELVISLAB MODULES

$script:EntryScriptPath = $PSCommandPath
# ----------------------------------------------------------------------------
# Arranque
# ----------------------------------------------------------------------------

if (-not $ConfigPath) {
    $ConfigPath = Join-Path $script:ScriptDir 'config.json'
}
$ConfigPath = Expand-ConfigPath $ConfigPath
try { $ConfigPath = [System.IO.Path]::GetFullPath($ConfigPath) } catch { }

if ($SelfTest) {
    try {
        $Config = Read-ConfigFile -Path $ConfigPath
    } catch {
        if ($script:ShowConsoleOutput) { Write-Host "ERROR: $($_.Exception.Message)" -ForegroundColor Red }
        exit 1
    }
    New-LogFile -Config $Config
    exit (Invoke-SelfTest -Config $Config)
}

if ($Build) {
    try {
        $Config = Read-ConfigFile -Path $ConfigPath
    } catch {
        if ($script:ShowConsoleOutput) { Write-Host "ERROR: $($_.Exception.Message)" -ForegroundColor Red }
        exit 1
    }
    New-LogFile -Config $Config
    exit (Invoke-BuildExe -Config $Config)
}

if ($DeviceProfile -and -not $Headless) {
    # Un perfil es una operacion: se ejecuta sin interfaz.
    $Headless = $true
}
if ($UndoProfile -and -not $Headless) {
    $Headless = $true
}

if (-not (Test-IsAdmin)) {
    # RS-04: la interfaz grafica ya no se eleva entera. Solo se eleva el modo
    # headless (operaciones) y cada accion de sistema, que revalida la peticion.
    if ($Headless -or $SystemAction -or $SelfTest -or $Build) {
        if ($script:ShowConsoleOutput) { Write-Host 'Se requieren privilegios de Administrador. Solicitando elevacion...' -ForegroundColor Yellow }
        try {
            Start-ElevatedProcess
        } catch {
            if ($script:ShowConsoleOutput) { Write-Host "ERROR: no se pudo elevar el proceso: $($_.Exception.Message)" -ForegroundColor Red }
            exit 1
        }
        exit 0
    }
}

try {
    $Config = Read-ConfigFile -Path $ConfigPath
} catch {
    if ($script:ShowConsoleOutput) { Write-Host "ERROR: $($_.Exception.Message)" -ForegroundColor Red }
    exit 1
}

New-LogFile -Config $Config
Write-LogLine ("{0} {1} iniciado. Configuracion: {2}" -f $Config.appName, $Config.version, $ConfigPath) 'INFO'
if ($Config.devCatalogError) { Write-LogLine ([string]$Config.devCatalogError) 'WARN' }

if ($SystemAction) {
    # RS-04: allowlist de acciones elevadas; el hijo valida nombre y argumento.
    exit (Invoke-SystemActionMain -Config $Config -Action $SystemAction -Argument $SystemActionArg)
}

if ($Headless) {
    if ($UndoProfile) {
        exit (Invoke-UndoProfileMain -Config $Config)
    }
    if ($DeviceProfile) {
        exit (Invoke-ProfileMain -Config $Config)
    }
    exit (Invoke-HeadlessMain -Config $Config)
}

if ($HideConsole) {
    Hide-ElvisConsole
}

Show-Gui -Config $Config -OpenDevCatalog:$DevCatalog
exit 0
