# ============================================================================
# ElvisLab - Utilidades base, rutas, registro y logging
# ============================================================================

function Expand-ConfigPath {
    param([string]$Value)

    if ([string]::IsNullOrWhiteSpace($Value)) { return '' }

    # Solo se expanden variables de entorno (%VAR%) y el prefijo ~. No se
    # evalua la cadena como PowerShell: config.json es escribible por el
    # usuario y la app se ejecuta como Administrador (ver spec-seguridad.md).
    $expanded = [Environment]::ExpandEnvironmentVariables($Value)
    if ($expanded -eq '~') { return $HOME }
    if ($expanded.StartsWith('~\')) { return (Join-Path $HOME $expanded.Substring(2)) }
    return $expanded
}

function Resolve-LocalPath {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) { return '' }
    $resolved = Expand-ConfigPath $Path
    # Rutas de proveedor de PowerShell (HKLM:, HKCU:, Registry::, etc.)
    if ($resolved -match '^[A-Za-z][A-Za-z0-9_]*:') { return $resolved }
    if ($resolved -and -not [System.IO.Path]::IsPathRooted($resolved)) {
        $resolved = Join-Path $script:ScriptDir $resolved
    }
    return $resolved
}

function ConvertTo-UndoSpec {
    param($Node)

    $action = 'remove'
    $value = $null
    $kind = 'DWord'

    if ($Node) {
        if ($Node.action) { $action = ([string]$Node.action).ToLowerInvariant() }
        if ($action -notin @('remove', 'set')) {
            throw "Accion de deshacer desconocida: $action"
        }
        $value = $Node.value
        if ($Node.kind) { $kind = [string]$Node.kind }
    }

    if ($kind -notin @('String', 'ExpandString', 'Binary', 'DWord', 'MultiString', 'QWord', 'None')) {
        throw "Tipo de valor de registro desconocido: $kind"
    }

    return [pscustomobject]@{
        action = $action
        value  = $value
        kind   = $kind
    }
}

function ConvertTo-RegistryBinary {
    # Convierte a byte[] lo que venga de config.json. Se acepta "90 12 03 80",
    # "90,12,03,80", "90120380" y valores ya convertidos a byte[].
    param($Value)

    if ($null -eq $Value) { return , ([byte[]]@()) }
    if ($Value -is [byte[]]) { return , $Value }

    if ($Value -is [string]) {
        $text = $Value.Trim()
        if (-not $text) { return , ([byte[]]@()) }

        $clean = $text -replace '0[xX]', ''
        $clean = $clean -replace '[\s,;:-]', ''
        if ($clean -notmatch '^[0-9A-Fa-f]+$') {
            throw "El valor binario no es hexadecimal: '$Value'."
        }
        if (($clean.Length % 2) -ne 0) {
            throw "El valor binario debe tener un numero par de digitos hexadecimales: '$Value'."
        }

        $bytes = New-Object byte[] ($clean.Length / 2)
        for ($index = 0; $index -lt $bytes.Length; $index++) {
            $bytes[$index] = [Convert]::ToByte($clean.Substring($index * 2, 2), 16)
        }
        return , $bytes
    }

    if ($Value -is [System.Collections.IEnumerable]) {
        return , ([byte[]]@($Value | ForEach-Object { [byte]$_ }))
    }

    return , ([byte[]]@([byte]$Value))
}

function Convert-RegistryValue {
    param($Value, [string]$Kind)

    switch ($Kind) {
        'DWord' { return [int]$Value }
        'QWord' { return [long]$Value }
        'String' { return [string]$Value }
        'ExpandString' { return [string]$Value }
        'Binary' { return , (ConvertTo-RegistryBinary -Value $Value) }
        # RegistryKey.SetValue exige string[] para REG_MULTI_SZ; sin la
        # conversion el valor se rechaza con ArgumentException.
        'MultiString' { return , ([string[]]@($Value)) }
        default { return $Value }
    }
}

function Test-IsAdmin {
    try {
        $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
        $principal = New-Object Security.Principal.WindowsPrincipal($identity)
        return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    } catch {
        return $false
    }
}

function Hide-ElvisConsole {
    try {
        if (-not ('ElvisConsoleWindow' -as [type])) {
            Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public class ElvisConsoleWindow {
    [DllImport("kernel32.dll")] public static extern IntPtr GetConsoleWindow();
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
}
'@
        }
        $handle = [ElvisConsoleWindow]::GetConsoleWindow()
        if ($handle -ne [IntPtr]::Zero) {
            [ElvisConsoleWindow]::ShowWindow($handle, 0) | Out-Null
        }
    } catch { }
}

function Remove-OldLogFiles {
    # RS-08: retencion por defecto de 30 dias.
    param([string]$Directory, [int]$Days = 30)

    if (-not $Directory -or -not (Test-Path -LiteralPath $Directory)) { return 0 }
    $limit = (Get-Date).AddDays(-$Days)
    $removed = 0
    try {
        foreach ($file in @(Get-ChildItem -LiteralPath $Directory -Filter 'ElvisLab_*.log' -File -ErrorAction SilentlyContinue)) {
            if ($file.LastWriteTime -lt $limit) {
                Remove-Item -LiteralPath $file.FullName -Force -ErrorAction SilentlyContinue
                $removed++
            }
        }
    } catch { }
    return $removed
}

function New-LogFile {
    param($Config)

    if (-not [string]::IsNullOrWhiteSpace($LogFile)) {
        $script:LogFile = Resolve-LocalPath $LogFile
    } else {
        $logDir = ''
        if ($Config -and $Config.logDirectory) {
            $logDir = Resolve-LocalPath $Config.logDirectory
        }
        if (-not $logDir) {
            $logDir = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'ElvisLab\logs'
        }
        try {
            New-Item -ItemType Directory -Path $logDir -Force | Out-Null
        } catch {
            $logDir = Join-Path $env:TEMP 'ElvisLab\logs'
            New-Item -ItemType Directory -Path $logDir -Force | Out-Null
        }
        # RS-08: se purgan los registros de mas de 30 dias.
        [void](Remove-OldLogFiles -Directory $logDir -Days 30)
        $script:LogFile = Join-Path $logDir ('ElvisLab_{0}.log' -f (Get-Date -Format 'yyyyMMdd_HHmmss'))
    }

    $parent = Split-Path -Parent $script:LogFile
    if ($parent -and -not (Test-Path -LiteralPath $parent)) {
        New-Item -ItemType Directory -Path $parent -Force | Out-Null
    }
    if (-not (Test-Path -LiteralPath $script:LogFile)) {
        [System.IO.File]::WriteAllText($script:LogFile, '', $script:Utf8NoBom)
    }
}

function Write-LogLine {
    param(
        [string]$Message,
        [ValidateSet('INFO', 'OK', 'WARN', 'ERROR')]
        [string]$Level = 'INFO'
    )

    # RS-08: se redacta la ruta del perfil del usuario en los mensajes.
    $safeMessage = [string]$Message
    if ($env:USERPROFILE) {
        $safeMessage = $safeMessage -replace [regex]::Escape($env:USERPROFILE), '%USERPROFILE%'
    }
    $line = '[{0}] [{1}] {2}' -f (Get-Date -Format 'HH:mm:ss'), $Level, $safeMessage
    if ($script:LogFile) {
        try {
            [System.IO.File]::AppendAllText($script:LogFile, $line + "`r`n", $script:Utf8NoBom)
        } catch { }
    }
    $color = @{ INFO = 'Gray'; OK = 'Green'; WARN = 'Yellow'; ERROR = 'Red' }[$Level]
    if ($script:ShowConsoleOutput) {
        Write-Host $line -ForegroundColor $color
    }
}

function Write-DisplayLine {
    # Texto pensado para leerse (tablas, listas). En el .exe compilado no hay
    # consola, asi que sin esto la salida se perdia: ahora siempre va al log.
    param([string]$Text = '')

    if ($script:ShowConsoleOutput) { Write-Host $Text }
    if ($script:LogFile) {
        try { [System.IO.File]::AppendAllText($script:LogFile, $Text + "`r`n", $script:Utf8NoBom) } catch { }
    }
}

function ConvertTo-WingetFile {
    # Convierte una entrada del listado de desarrolladores (solo id/nombre/
    # wingetId/categoria) en un objeto compatible con el motor de instalacion
    # Winget. No tiene rutas ni hash: por eso solo vale con -Backend winget.
    param($Entry)

    if ($null -eq $Entry) { return $null }

    $badge = ''
    foreach ($word in @(([string]$Entry.name) -split '\s+')) {
        if ($word -match '^[A-Za-z0-9]') { $badge += $word.Substring(0, 1).ToUpperInvariant() }
        if ($badge.Length -ge 2) { break }
    }
    if (-not $badge) { $badge = '?' }

    # Icono del paquete local (lo genera tools\Update-DevIcons.ps1). Si falta,
    # la tarjeta muestra las iniciales.
    $iconPath = ''
    if ($script:ScriptDir) {
        $candidate = Join-Path (Join-Path $script:ScriptDir 'Resources\DevIcons') ([string]$Entry.id + '.png')
        if (Test-Path -LiteralPath $candidate -PathType Leaf) { $iconPath = $candidate }
    }

    return [pscustomobject]@{
        id              = [string]$Entry.id
        name            = [string]$Entry.name
        wingetId        = [string]$Entry.wingetId
        category        = [string]$Entry.category
        badgeText       = $badge
        badgeColor      = ''
        icon            = $iconPath
        source          = ''
        destination     = ''
        sha256          = ''
        publisher       = ''
        installArgs     = ''
        allowUnverified = $false
        wingetOnly      = $true
        installedPath   = ''
        alternatePaths  = @()
        uninstall       = $null
        fromDevCatalog  = $true
    }
}
