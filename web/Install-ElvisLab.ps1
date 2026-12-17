# ============================================================================
# ElvisLab - Bootstrap remoto para irm ... | iex
# ============================================================================
# Ejecuta la app desde el release oficial en modo EN VIVO: se extrae en %TEMP%,
# se ejecuta ahi y se borra al cerrar (no instala el programa en el equipo).
# Con -Persist se instala en %LOCALAPPDATA%\ElvisLab\app-* y la configuracion
# del usuario se conserva en %LOCALAPPDATA%\ElvisLab\config.json.
# Los datos del usuario (deshacer tweaks, personalizacion, logs, inventario)
# se guardan siempre en %LOCALAPPDATA%\ElvisLab.
#
# Repositorio: https://github.com/guiasbasicasrd-pixel/SAGagente
# Release: https://github.com/guiasbasicasrd-pixel/SAGagente/releases/latest/download/ElvisLab.zip
# ============================================================================
[CmdletBinding()]
param(
    [string]$PackageUrl = '',
    [string]$DataDir = "$env:LOCALAPPDATA\ElvisLab",
    [switch]$ResetConfig,
    [switch]$Headless,
    [string]$Install = '',
    [string]$Tweaks = '',
    [switch]$NoTweaks,
    [switch]$Shortcuts,
    [switch]$DryRun,
    [string]$Backend = '',
    [switch]$ApplyOnly,
    [switch]$UndoTweaks,
    [switch]$Upgrade,
    [switch]$UpgradeAll,
    [switch]$WindowsUpdate,
    [switch]$Uninstall,
    [switch]$ListInstalled,
    [switch]$UninstallInstalled,
    [string]$Match = '',
    [string]$InstalledIdsFile = '',
    [string]$Personalization = '',
    [switch]$RestorePersonalization,
    [string]$RestoreKind = 'last',
    [switch]$ListPersonalization,
    [switch]$RestartExplorer,
    [switch]$SelfTest,
    # RS-03: integridad del paquete.
    [string]$PackageSha256 = $(if ($env:ELVISLAB_PACKAGE_SHA256) { $env:ELVISLAB_PACKAGE_SHA256 } else { '' }),
    [switch]$AllowUnverifiedPackage,
    [switch]$AllowMasterFallback,
    # Modo instalado: guarda la app en %LOCALAPPDATA%\ElvisLab\app-*.
    # Sin este switch la app se ejecuta en vivo desde %TEMP% y se borra al cerrar.
    [switch]$Persist
)

$ErrorActionPreference = 'Stop'

# RS-03: release oficial y SHA256 del asset ElvisLab.zip que publica ese release.
# Al publicar un release nuevo hay que actualizar $pinnedReleaseSha256 (ver README).
$pinnedReleaseUrl = 'https://github.com/guiasbasicasrd-pixel/SAGagente/releases/latest/download/ElvisLab.zip'
$pinnedReleaseSha256 = '4A5477B90C3637A93FE049FF6EE39B9A19D0591A56B75E4DF52C90A53DFCAC50'
if (-not $PackageUrl) {
    $PackageUrl = if ($env:ELVISLAB_PACKAGE_URL) { $env:ELVISLAB_PACKAGE_URL } else { $pinnedReleaseUrl }
}

try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
} catch { }

function Test-BootstrapAdmin {
    try {
        $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
        $principal = New-Object Security.Principal.WindowsPrincipal($identity)
        return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    } catch {
        return $false
    }
}

$DataDir = [Environment]::ExpandEnvironmentVariables($DataDir)
try { $DataDir = [System.IO.Path]::GetFullPath($DataDir) } catch { }

$operationRequested = ($Install -or $Tweaks -or $NoTweaks -or $Shortcuts -or $DryRun -or $Backend -or $ApplyOnly -or $UndoTweaks -or $Upgrade -or $UpgradeAll -or $WindowsUpdate -or $Uninstall -or $ListInstalled -or $UninstallInstalled -or $Personalization -or $RestorePersonalization -or $ListPersonalization)
if ($operationRequested -and -not $Headless -and -not $SelfTest) {
    Write-Host 'ElvisLab: argumentos de operacion detectados; se usara modo Headless.' -ForegroundColor Yellow
    $Headless = $true
}

$zipPath = Join-Path $env:TEMP ('ElvisLab-' + [guid]::NewGuid().ToString('N') + '.zip')
$staging = Join-Path $env:TEMP ('ElvisLab-stage-' + [guid]::NewGuid().ToString('N'))
$appDir = $null
$configPath = $null
$live = -not $Persist

function Remove-ElvisTempPath {
    param([string]$Path)
    if (-not $Path) { return }
    for ($i = 0; $i -lt 5; $i++) {
        if (-not (Test-Path -LiteralPath $Path)) { return }
        try { Remove-Item -LiteralPath $Path -Recurse -Force -ErrorAction Stop; return } catch { Start-Sleep -Milliseconds 400 }
    }
}

try {
    New-Item -ItemType Directory -Path $DataDir -Force | Out-Null
    if ($live) {
        # Limpiar restos de ejecuciones en vivo canceladas hace mas de 24 horas.
        Get-ChildItem -Path $env:TEMP -Directory -Filter 'ElvisLab-stage-*' -ErrorAction SilentlyContinue |
            Where-Object { $_.LastWriteTime -lt (Get-Date).AddHours(-24) } |
            ForEach-Object { Remove-Item -LiteralPath $_.FullName -Recurse -Force -ErrorAction SilentlyContinue }
    }
    New-Item -ItemType Directory -Path $staging -Force | Out-Null

    Write-Host 'ElvisLab: descargando paquete...' -ForegroundColor Cyan
    Write-Host ("ElvisLab: origen: {0}" -f $PackageUrl) -ForegroundColor Gray
    if ($PackageSha256) { Write-Host ("ElvisLab: SHA256 esperado: {0}" -f $PackageSha256) -ForegroundColor Gray }

    $fromRemote = ($PackageUrl -match '^https://')
    $downloadUrl = $PackageUrl
    $expectedHash = $PackageSha256
    if ($fromRemote) {
        try {
            Invoke-WebRequest -Uri $downloadUrl -OutFile $zipPath -UseBasicParsing
        } catch {
            if ($PackageUrl -match '^https://github\.com/guiasbasicasrd-pixel/SAGagente/releases/' -and $AllowMasterFallback) {
                # RS-03: el fallback a main deja de ser silencioso.
                $archiveUrl = 'https://github.com/guiasbasicasrd-pixel/SAGagente/archive/refs/heads/main.zip'
                Write-Host 'ElvisLab: no hay release disponible; usando la rama main (-AllowMasterFallback).' -ForegroundColor Yellow
                $downloadUrl = $archiveUrl
                Invoke-WebRequest -Uri $archiveUrl -OutFile $zipPath -UseBasicParsing
            } else {
                throw
            }
        }
        # El release oficial se verifica contra el hash fijado en este script;
        # cualquier otra URL remota exige -PackageSha256 o -AllowUnverifiedPackage.
        if (-not $expectedHash -and $downloadUrl -eq $pinnedReleaseUrl) {
            $expectedHash = $pinnedReleaseSha256
        }
    } elseif ($PackageUrl -match '^http://') {
        throw 'ElvisLab: la URL del paquete debe usar HTTPS.'
    } else {
        Copy-Item -LiteralPath $PackageUrl -Destination $zipPath -Force
    }

    # RS-03: verificar ANTES de extraer y de desbloquear archivos.
    if ($fromRemote) {
        $actualHash = (Get-FileHash -LiteralPath $zipPath -Algorithm SHA256).Hash
        Write-Host ("ElvisLab: SHA256 obtenido: {0}" -f $actualHash) -ForegroundColor Gray
        if ($expectedHash) {
            if ($actualHash -ne $expectedHash.Trim().ToUpperInvariant()) {
                throw ("ElvisLab: el paquete no coincide con el hash esperado. Esperado {0}; obtenido {1}." -f $expectedHash, $actualHash)
            }
            Write-Host 'ElvisLab: integridad del paquete verificada.' -ForegroundColor Green
        } elseif (-not $AllowUnverifiedPackage) {
            throw ('ElvisLab: el paquete remoto no tiene hash. Usa -PackageSha256 <hash> o, si confias en el origen, -AllowUnverifiedPackage.')
        } else {
            Write-Host 'ElvisLab: paquete sin verificar (-AllowUnverifiedPackage).' -ForegroundColor Yellow
        }
    }

    Expand-Archive -Path $zipPath -DestinationPath $staging -Force
    $appFile = Get-ChildItem -Path $staging -Recurse -Filter 'ElvisLab.ps1' -File | Select-Object -First 1
    if (-not $appFile) {
        throw 'El paquete descargado no contiene ElvisLab.ps1.'
    }

    $appSource = $appFile.Directory.FullName
    if ($live) {
        # Modo en vivo: se ejecuta directamente desde la extraccion temporal.
        $appDir = $appSource
        Get-ChildItem -Path $appDir -Recurse -File | Unblock-File -ErrorAction SilentlyContinue
        $packageConfig = Join-Path $appDir 'config.json'
        if (-not (Test-Path -LiteralPath $packageConfig)) {
            throw 'El paquete no contiene config.json.'
        }
        # Se usa la configuracion del paquete; no se guarda copia en LOCALAPPDATA.
        $configPath = $packageConfig
        Write-Host 'ElvisLab: modo en vivo (no se instala en el equipo).' -ForegroundColor Cyan
    } else {
        $appDir = Join-Path $DataDir ('app-' + (Get-Date -Format 'yyyyMMddHHmmss') + '-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
        New-Item -ItemType Directory -Path $appDir -Force | Out-Null
        Copy-Item -Path (Join-Path $appSource '*') -Destination $appDir -Recurse -Force
        Get-ChildItem -Path $appDir -Recurse -File | Unblock-File -ErrorAction SilentlyContinue

        $packageConfig = Join-Path $appDir 'config.json'
        if (-not (Test-Path -LiteralPath $packageConfig)) {
            throw 'El paquete no contiene config.json.'
        }

        $configPath = Join-Path $DataDir 'config.json'
        if ($ResetConfig -or -not (Test-Path -LiteralPath $configPath)) {
            Copy-Item -LiteralPath $packageConfig -Destination $configPath -Force
            Write-Host "ElvisLab: configuracion creada en $configPath" -ForegroundColor Green
        } else {
            Write-Host "ElvisLab: se conserva la configuracion existente en $configPath" -ForegroundColor Gray
        }

        # Mantener solo la version actual y la anterior.
        $oldApps = @(Get-ChildItem -Path $DataDir -Directory -Filter 'app-*' -ErrorAction SilentlyContinue |
            Where-Object { $_.FullName -ne $appDir } |
            Sort-Object LastWriteTime -Descending)
        $oldApps | Select-Object -Skip 1 | ForEach-Object {
            Remove-Item -LiteralPath $_.FullName -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    $appPath = Join-Path $appDir 'ElvisLab.ps1'

    $appArgs = @()
    if ($SelfTest) {
        $appArgs += '-SelfTest'
    } elseif ($Headless) {
        $appArgs += '-Headless'
    }
    if ($Install) { $appArgs += @('-Install', $Install) }
    if ($Tweaks) { $appArgs += @('-Tweaks', $Tweaks) }
    if ($NoTweaks) { $appArgs += '-NoTweaks' }
    if ($Shortcuts) { $appArgs += '-Shortcuts' }
    if ($DryRun) { $appArgs += '-DryRun' }
    if ($Backend) { $appArgs += @('-Backend', $Backend) }
    if ($ApplyOnly) { $appArgs += '-ApplyOnly' }
    if ($UndoTweaks) { $appArgs += '-UndoTweaks' }
    if ($Upgrade) { $appArgs += '-Upgrade' }
    if ($UpgradeAll) { $appArgs += '-UpgradeAll' }
    if ($WindowsUpdate) { $appArgs += '-WindowsUpdate' }
    if ($Uninstall) { $appArgs += '-Uninstall' }
    if ($ListInstalled) { $appArgs += '-ListInstalled' }
    if ($UninstallInstalled) { $appArgs += '-UninstallInstalled' }
    if ($Match) { $appArgs += @('-Match', $Match) }
    if ($InstalledIdsFile) { $appArgs += @('-InstalledIdsFile', $InstalledIdsFile) }
    if ($Personalization) { $appArgs += @('-Personalization', $Personalization) }
    if ($RestorePersonalization) { $appArgs += '-RestorePersonalization' }
    if ($RestoreKind -and $RestoreKind -ne 'last') { $appArgs += @('-RestoreKind', $RestoreKind) }
    if ($ListPersonalization) { $appArgs += '-ListPersonalization' }
    if ($RestartExplorer) { $appArgs += '-RestartExplorer' }
    if (-not $SelfTest -and -not $Headless) { $appArgs += '-HideConsole' }
    $appArgs += @('-ConfigPath', $configPath)

    $quotedArgs = @()
    foreach ($arg in $appArgs) {
        if ($arg -match '\s') { $quotedArgs += ('"{0}"' -f $arg) } else { $quotedArgs += $arg }
    }
    $argString = (@('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"{0}"' -f $appPath)) + $quotedArgs) -join ' '
    $isAdmin = Test-BootstrapAdmin

    if ($SelfTest) {
        Write-Host "ElvisLab: ejecutando SelfTest..." -ForegroundColor Cyan
        & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $appPath @appArgs
        $code = $LASTEXITCODE
        Write-Host "ElvisLab: SelfTest termino con codigo $code." -ForegroundColor $(if ($code -eq 0) { 'Green' } else { 'Yellow' })
        $global:LASTEXITCODE = $code
        return
    }

    if ($Headless) {
        if ($isAdmin) {
            & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $appPath @appArgs
            $code = $LASTEXITCODE
        } else {
            try {
                $process = Start-Process -FilePath 'powershell.exe' -ArgumentList $argString -Verb RunAs -Wait -PassThru
                $code = $process.ExitCode
            } catch {
                Write-Host "ERROR: no se pudo elevar ElvisLab: $($_.Exception.Message)" -ForegroundColor Red
                return
            }
        }

        Write-Host "ElvisLab: operacion terminada con codigo $code." -ForegroundColor $(if ($code -eq 0) { 'Green' } else { 'Yellow' })
        Write-Host "Registro: $env:LOCALAPPDATA\ElvisLab\logs" -ForegroundColor Gray
        $global:LASTEXITCODE = $code
        return
    }

    if ($live) {
        Write-Host 'ElvisLab: iniciando interfaz en vivo...' -ForegroundColor Cyan
        Write-Host 'ElvisLab: cierre la ventana de ElvisLab para eliminar el programa del equipo.' -ForegroundColor Gray
        if ($isAdmin) {
            $process = Start-Process -FilePath 'powershell.exe' -ArgumentList $argString -PassThru
        } else {
            $process = Start-Process -FilePath 'powershell.exe' -ArgumentList $argString -Verb RunAs -PassThru
        }
        if ($process) { $process.WaitForExit() }
        Write-Host 'ElvisLab: aplicacion cerrada; eliminando archivos temporales...' -ForegroundColor Gray
    } else {
        Write-Host "ElvisLab: iniciando interfaz desde $appDir" -ForegroundColor Cyan
        if ($isAdmin) {
            Start-Process -FilePath 'powershell.exe' -ArgumentList $argString | Out-Null
        } else {
            Start-Process -FilePath 'powershell.exe' -ArgumentList $argString -Verb RunAs | Out-Null
        }
        Write-Host 'ElvisLab: listo (modo instalado en %LOCALAPPDATA%\ElvisLab).' -ForegroundColor Green
    }
} catch {
    Write-Host "ERROR: $($_.Exception.Message)" -ForegroundColor Red
} finally {
    Remove-Item -LiteralPath $zipPath -Force -ErrorAction SilentlyContinue
    Remove-ElvisTempPath -Path $staging
}
