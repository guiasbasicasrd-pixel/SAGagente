# ============================================================================
# ElvisLab - Modos de personalizacion de Windows (solo HKCU)
# ============================================================================

if (-not $script:Utf8NoBom) { $script:Utf8NoBom = New-Object System.Text.UTF8Encoding($false) }

# Valores que Windows solo recoge al iniciar sesion. Se usan cuando la entrada
# de config.json no indica 'requiresLogoff'.
$script:PersonalizationLogoffValues = @(
    'UserPreferencesMask',
    'MinAnimate',
    'DragFullWindows',
    'MouseSpeed',
    'MouseThreshold1',
    'MouseThreshold2'
)

$script:PersonalizationDesktop = 'HKCU:\Control Panel\Desktop'
$script:PersonalizationAdvanced = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
$script:PersonalizationThemes = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'
$script:PersonalizationDwm = 'HKCU:\Software\Microsoft\Windows\DWM'
$script:PersonalizationVisualEffects = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\VisualEffects'
$script:PersonalizationWindowMetrics = 'HKCU:\Control Panel\Desktop\WindowMetrics'
$script:PersonalizationColors = 'HKCU:\Control Panel\Colors'
$script:PersonalizationMouse = 'HKCU:\Control Panel\Mouse'
$script:PersonalizationSearch = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Search'

# ----------------------------------------------------------------------------
# Configuracion y copias de seguridad
# ----------------------------------------------------------------------------

function Get-PersonalizationNode {
    param($Config)

    if ($Config -and $Config.personalization) { return $Config.personalization }
    return $null
}

function Get-PersonalizationBackupPath {
    param($Config)

    $node = Get-PersonalizationNode -Config $Config
    if ($node -and $node.backupFile) { return (Resolve-LocalPath $node.backupFile) }

    $dir = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'ElvisLab'
    return (Join-Path $dir 'personalization.json')
}

function New-PersonalizationBackup {
    return [pscustomobject]@{
        version     = 1
        baseline    = $null
        last        = $null
        appliedMode = ''
        appliedAt   = ''
        path        = ''
    }
}

function Read-PersonalizationBackup {
    param($Config, [switch]$Force)

    $path = Get-PersonalizationBackupPath -Config $Config

    # La copia se lee en cada refresco de la interfaz; se cachea mientras el
    # archivo no cambie (evita volver a parsear 50 KB de JSON cada vez).
    $stamp = 'missing'
    if (Test-Path -LiteralPath $path) {
        try {
            $item = Get-Item -LiteralPath $path -ErrorAction Stop
            $stamp = '{0}|{1}' -f $item.LastWriteTimeUtc.Ticks, $item.Length
        } catch { }
    }
    $cached = $script:PersonalizationBackupCache
    if (-not $Force -and $cached -and $cached.Path -eq $path -and $cached.Stamp -eq $stamp) {
        return $cached.Backup
    }

    $backup = New-PersonalizationBackup
    $backup.path = $path

    if ($stamp -eq 'missing') {
        $script:PersonalizationBackupCache = [pscustomobject]@{ Path = $path; Stamp = $stamp; Backup = $backup }
        return $backup
    }

    try {
        $raw = [System.IO.File]::ReadAllText($backup.path, $script:Utf8NoBom)
        if ([string]::IsNullOrWhiteSpace($raw)) { return $backup }
        $data = $raw | ConvertFrom-Json
        if ($null -eq $data) { return $backup }

        if ($data.baseline) {
            $backup.baseline = [pscustomobject]@{
                capturedAt = [string]$data.baseline.capturedAt
                entries    = @($data.baseline.entries)
            }
        }
        if ($data.last) {
            $backup.last = [pscustomobject]@{
                capturedAt = [string]$data.last.capturedAt
                fromMode   = [string]$data.last.fromMode
                entries    = @($data.last.entries)
            }
        }
        $backup.appliedMode = [string]$data.appliedMode
        $backup.appliedAt = [string]$data.appliedAt
    } catch {
        Write-LogLine "No se pudo leer la copia de personalizacion: $($_.Exception.Message)" 'WARN'
    }

    $script:PersonalizationBackupCache = [pscustomobject]@{ Path = $path; Stamp = $stamp; Backup = $backup }
    return $backup
}

function Save-PersonalizationBackup {
    param($Config, $Backup)

    $path = Get-PersonalizationBackupPath -Config $Config
    $parent = Split-Path -Parent $path
    try {
        if ($parent -and -not (Test-Path -LiteralPath $parent)) {
            New-Item -ItemType Directory -Path $parent -Force | Out-Null
        }
        $json = ConvertTo-Json -InputObject $Backup -Depth 8
        [System.IO.File]::WriteAllText($path, $json, $script:Utf8NoBom)
        $script:PersonalizationBackupCache = $null
        return $true
    } catch {
        Write-LogLine "No se pudo guardar la copia de personalizacion: $($_.Exception.Message)" 'WARN'
        return $false
    }
}

# ----------------------------------------------------------------------------
# Lectura y escritura de valores
# ----------------------------------------------------------------------------

function ConvertFrom-PersonalizationBinary {
    param($Value)

    if ($null -eq $Value) { return , ([byte[]]@()) }
    if ($Value -is [byte[]]) { return , $Value }
    if ($Value -is [string]) {
        $bytes = @()
        foreach ($part in ($Value -split '\s+' | Where-Object { $_ })) {
            $bytes += [byte][Convert]::ToInt32($part, 16)
        }
        return , ([byte[]]$bytes)
    }

    return , ([byte[]]@($Value | ForEach-Object { [byte]$_ }))
}

function Get-PersonalizationEntrySnapshot {
    # Devuelve el estado actual de un valor: existe, tipo y dato.
    param([string]$Path, [string]$ValueName)

    $result = [pscustomobject]@{
        path      = $Path
        valueName = $ValueName
        exists    = $false
        kind      = 'DWord'
        value     = $null
    }

    $parts = $null
    try {
        $parts = ConvertTo-RegistryKeyParts -Path $Path
    } catch {
        return $result
    }

    $baseKey = $null
    $subKey = $null
    try {
        $baseKey = [Microsoft.Win32.RegistryKey]::OpenBaseKey($parts.Hive, [Microsoft.Win32.RegistryView]::Default)
        $subKey = $baseKey.OpenSubKey($parts.SubKey, $false)
        if ($null -eq $subKey) { return $result }
        if (@($subKey.GetValueNames()) -notcontains $ValueName) { return $result }

        $kind = $subKey.GetValueKind($ValueName)
        $value = $subKey.GetValue($ValueName, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)

        $result.exists = $true
        $result.kind = $kind.ToString()
        if ($kind -eq [Microsoft.Win32.RegistryValueKind]::Binary) {
            $result.value = @($value | ForEach-Object { [int]$_ })
        } elseif ($kind -eq [Microsoft.Win32.RegistryValueKind]::MultiString) {
            $result.value = @($value | ForEach-Object { [string]$_ })
        } else {
            $result.value = $value
        }
    } catch {
        return $result
    } finally {
        if ($subKey) { $subKey.Dispose() }
        if ($baseKey) { $baseKey.Dispose() }
    }

    return $result
}

function Set-PersonalizationEntryValue {
    param(
        [string]$Path,
        [string]$ValueName,
        $Value,
        [string]$Kind = 'DWord',
        [switch]$Quiet
    )

    if ([string]::IsNullOrWhiteSpace($Path)) { throw 'El valor no tiene ruta de registro.' }
    if ([string]::IsNullOrWhiteSpace($ValueName)) { throw 'El valor no tiene nombre.' }
    if ($Path -notmatch '(?i)^(HKCU|HKEY_CURRENT_USER)[:\\]') {
        throw "Solo se permiten claves del usuario actual (HKCU): $Path"
    }

    $data = $Value
    if ($Kind -eq 'Binary') {
        $data = ConvertFrom-PersonalizationBinary -Value $Value
    } else {
        $data = Convert-RegistryValue -Value $Value -Kind $Kind
    }

    Set-RegistryTweakValue -Path $Path -ValueName $ValueName -Value $data -Kind $Kind -Quiet:$Quiet
}

function Test-PersonalizationValueSame {
    param($Snapshot, $Value, [string]$Kind)

    if ($null -eq $Snapshot -or -not $Snapshot.exists) { return $false }

    switch ($Kind) {
        'DWord' {
            try { return ([int64]$Snapshot.value -eq [int64]$Value) } catch { return $false }
        }
        'QWord' {
            try { return ([int64]$Snapshot.value -eq [int64]$Value) } catch { return $false }
        }
        'Binary' {
            $current = @($Snapshot.value | ForEach-Object { [int]$_ })
            $wanted = @((ConvertFrom-PersonalizationBinary -Value $Value) | ForEach-Object { [int]$_ })
            if ($current.Count -ne $wanted.Count) { return $false }
            for ($index = 0; $index -lt $current.Count; $index++) {
                if ($current[$index] -ne $wanted[$index]) { return $false }
            }
            return $true
        }
        default {
            return ([string]$Snapshot.value -ceq [string]$Value)
        }
    }
}

function Format-PersonalizationEntryValue {
    param($Snapshot)

    if ($null -eq $Snapshot) { return '(desconocido)' }
    if (-not $Snapshot.exists) { return '(no existia)' }

    switch ([string]$Snapshot.kind) {
        'Binary' {
            return (@($Snapshot.value | ForEach-Object { '{0:X2}' -f [int]$_ }) -join ' ')
        }
        'MultiString' { return (@($Snapshot.value) -join '; ') }
        default {
            if ($null -eq $Snapshot.value) { return '(vacio)' }
            if ([string]$Snapshot.value -eq '') { return '(vacio)' }
            return [string]$Snapshot.value
        }
    }
}

# ----------------------------------------------------------------------------
# Modos
# ----------------------------------------------------------------------------

function Get-PersonalizationModes {
    param($Config)

    $node = Get-PersonalizationNode -Config $Config
    if (-not $node) { return @() }
    return @($node.modes)
}

function Get-PersonalizationMode {
    param($Config, [string]$Id)

    if ([string]::IsNullOrWhiteSpace($Id)) { return $null }
    $key = $Id.Trim().ToLowerInvariant()
    foreach ($mode in @(Get-PersonalizationModes -Config $Config)) {
        if (([string]$mode.id).ToLowerInvariant() -eq $key) { return $mode }
    }
    return $null
}

function Test-PersonalizationRequiresLogoff {
    param($ValueName, $Explicit)

    if ($null -ne $Explicit) { return [bool]$Explicit }
    return (@($script:PersonalizationLogoffValues) -contains $ValueName)
}

function Get-PersonalizationTargetEntries {
    param($Config, $Mode)

    if ($null -eq $Mode) { return @() }

    $entries = @()
    foreach ($value in @($Mode.values)) {
        $entries += [pscustomobject]@{
            path           = [string]$value.path
            valueName      = [string]$value.valueName
            value          = $value.value
            kind           = [string]$value.kind
            optional       = [bool]$value.optional
            requiresLogoff = (Test-PersonalizationRequiresLogoff -ValueName ([string]$value.valueName) -Explicit $value.requiresLogoff)
        }
    }

    # Valores de tweaks existentes que el modo reutiliza (solo registro: se
    # copian los valores y el refresco lo controla el propio modo).
    foreach ($tweakId in @($Mode.includeTweaks)) {
        $match = @($Config.tweaks | Where-Object { ([string]$_.id).ToLowerInvariant() -eq ([string]$tweakId).ToLowerInvariant() })
        if ($match.Count -eq 0) { continue }
        $tweak = $match[0]
        if ([string]$tweak.type -ne 'registry') { continue }

        foreach ($value in @($tweak.values)) {
            $valuePath = [string]$value.path
            if ($valuePath -notmatch '(?i)^(HKCU|HKEY_CURRENT_USER)[:\\]') {
                throw "El modo '$($Mode.id)' incluye el tweak '$tweakId', que escribe fuera de HKCU: $valuePath"
            }
            $entries += [pscustomobject]@{
                path           = $valuePath
                valueName      = [string]$value.valueName
                value          = $value.value
                kind           = [string]$value.kind
                optional       = $false
                requiresLogoff = $false
            }
        }
    }

    if ($Mode.wallpaper -and [string]$Mode.wallpaper.mode -eq 'solid') {
        $color = [string]$Mode.wallpaper.color
        $entries += [pscustomobject]@{
            path = $script:PersonalizationColors; valueName = 'Background'
            value = $color; kind = 'String'; optional = $false; requiresLogoff = $false
        }
        $entries += [pscustomobject]@{
            path = $script:PersonalizationDesktop; valueName = 'Wallpaper'
            value = ''; kind = 'String'; optional = $false; requiresLogoff = $false
        }
        $entries += [pscustomobject]@{
            path = $script:PersonalizationDesktop; valueName = 'WallpaperStyle'
            value = '0'; kind = 'String'; optional = $false; requiresLogoff = $false
        }
        $entries += [pscustomobject]@{
            path = $script:PersonalizationDesktop; valueName = 'TileWallpaper'
            value = '0'; kind = 'String'; optional = $false; requiresLogoff = $false
        }
    }

    # Si un valor se define dos veces gana el ultimo (por ejemplo, un tweak
    # reutilizado que el modo corrige despues).
    $map = [ordered]@{}
    foreach ($entry in $entries) {
        $key = '{0}|{1}' -f ([string]$entry.path).ToLowerInvariant(), ([string]$entry.valueName).ToLowerInvariant()
        $map[$key] = $entry
    }

    return @($map.Values)
}

# ----------------------------------------------------------------------------
# Refresco del escritorio y del fondo
# ----------------------------------------------------------------------------

function Update-PersonalizationWallpaper {
    # Fuerza a Windows a releer el fondo (color solido o imagen) sin reiniciar.
    try {
        if (-not ('ElvisWallpaperNative' -as [type])) {
            Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;

public static class ElvisWallpaperNative {
    [DllImport("user32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    public static extern bool SystemParametersInfo(uint uiAction, uint uiParam, string pvParam, uint fWinIni);
}
'@
        }

        $wallpaper = ''
        try {
            $value = (Get-ItemProperty -LiteralPath $script:PersonalizationDesktop -Name 'Wallpaper' -ErrorAction Stop).Wallpaper
            if ($value) { $wallpaper = [string]$value }
        } catch { }

        # SPI_SETDESKWALLPAPER = 0x0014; SPIF_UPDATEINIFILE | SPIF_SENDCHANGE = 3
        $ok = [ElvisWallpaperNative]::SystemParametersInfo(0x0014, 0, $wallpaper, 3)
        if (-not $ok) { return $false }
        return $true
    } catch {
        Write-LogLine "No se pudo refrescar el fondo de pantalla: $($_.Exception.Message)" 'WARN'
        return $false
    }
}

# ----------------------------------------------------------------------------
# Aplicar y restaurar
# ----------------------------------------------------------------------------

function Invoke-PersonalizationApply {
    param(
        $Config,
        [string]$ModeId,
        [switch]$DryRun
    )

    $mode = Get-PersonalizationMode -Config $Config -Id $ModeId
    if ($null -eq $mode) { throw "Modo de personalizacion desconocido: $ModeId" }

    $targets = @(Get-PersonalizationTargetEntries -Config $Config -Mode $mode)
    if ($targets.Count -eq 0) { throw "El modo '$ModeId' no tiene valores configurados." }

    $previous = @()
    foreach ($target in $targets) {
        $previous += Get-PersonalizationEntrySnapshot -Path $target.path -ValueName $target.valueName
    }

    $changes = @()
    for ($index = 0; $index -lt $targets.Count; $index++) {
        $target = $targets[$index]
        $snapshot = $previous[$index]
        if (Test-PersonalizationValueSame -Snapshot $snapshot -Value $target.value -Kind $target.kind) { continue }
        $changes += [pscustomobject]@{
            Target = $target
            Before = $snapshot
        }
    }

    $result = [pscustomobject]@{
        Mode         = $mode
        ModeId       = [string]$mode.id
        DryRun       = [bool]$DryRun
        Changed      = $changes.Count
        Total        = $targets.Count
        NeedsLogoff  = $false
        Failed       = 0
        Skipped      = 0
        Unverified   = 0
    }

    if ($DryRun) {
        foreach ($change in $changes) {
            Write-LogLine ("DryRun: {0}\{1}: {2} -> {3}" -f $change.Target.path, $change.Target.valueName, (Format-PersonalizationEntryValue -Snapshot $change.Before), [string]$change.Target.value) 'INFO'
        }
        Write-LogLine ("DryRun: el modo '{0}' cambiaria {1} de {2} valor(es)." -f $mode.name, $changes.Count, $targets.Count) 'WARN'
        return $result
    }

    # Copia de seguridad antes de tocar nada.
    $backup = Read-PersonalizationBackup -Config $Config
    if ($null -eq $backup.baseline) {
        $backup.baseline = [pscustomobject]@{
            capturedAt = (Get-Date).ToString('o')
            entries    = @($previous)
        }
    }
    $backup.last = [pscustomobject]@{
        capturedAt = (Get-Date).ToString('o')
        fromMode   = [string]$backup.appliedMode
        entries    = @($previous)
    }
    [void](Save-PersonalizationBackup -Config $Config -Backup $backup)

    foreach ($change in $changes) {
        $target = $change.Target
        Write-LogLine ("{0}\{1}: {2} -> {3}" -f $target.path, $target.valueName, (Format-PersonalizationEntryValue -Snapshot $change.Before), [string]$target.value) 'INFO'
        if ($target.requiresLogoff) { $result.NeedsLogoff = $true }
    }

    $blocked = @{}
    foreach ($target in $targets) {
        try {
            Set-PersonalizationEntryValue -Path $target.path -ValueName $target.valueName -Value $target.value -Kind $target.kind -Quiet:$target.optional
        } catch {
            $message = $_.Exception.Message
            $targetKey = '{0}|{1}' -f ([string]$target.path).ToLowerInvariant(), ([string]$target.valueName).ToLowerInvariant()

            if ($target.optional) {
                # Windows 11 24H2+ protege algunos valores (UCPD): se omite con aviso.
                $result.Skipped++
                $blocked[$targetKey] = $true
                Write-LogLine ("Se omite '{0}' (protegido por Windows): {1}" -f $target.valueName, $message) 'WARN'
            } else {
                $result.Failed++
                Write-LogLine ("ERROR al escribir '{0}' en '{1}': {2}" -f $target.valueName, $target.path, $message) 'ERROR'
            }
        }
    }

    # Avisos al shell y paleta clasica aplicada a la sesion actual.
    [void](Send-ShellThemeChange)
    if ($mode.wallpaper -and [string]$mode.wallpaper.mode -eq 'solid') {
        [void](Update-PersonalizationWallpaper)
    }

    # Verificacion: se releen los valores escritos (los omitidos ya avisaron).
    foreach ($target in $targets) {
        $targetKey = '{0}|{1}' -f ([string]$target.path).ToLowerInvariant(), ([string]$target.valueName).ToLowerInvariant()
        if ($blocked.ContainsKey($targetKey)) { continue }

        $check = Get-PersonalizationEntrySnapshot -Path $target.path -ValueName $target.valueName
        if (-not (Test-PersonalizationValueSame -Snapshot $check -Value $target.value -Kind $target.kind)) {
            $result.Unverified++
            Write-LogLine ("ADVERTENCIA: '{0}' no quedo con el valor esperado (actual: {1})." -f $target.valueName, (Format-PersonalizationEntryValue -Snapshot $check)) 'WARN'
        }
    }

    $backup.appliedMode = [string]$mode.id
    $backup.appliedAt = (Get-Date).ToString('o')
    [void](Save-PersonalizationBackup -Config $Config -Backup $backup)

    if ($result.Failed -eq 0) {
        $result.Changed = [Math]::Max(0, $changes.Count - $result.Skipped)
        Write-LogLine ("Modo '{0}' aplicado: {1} valor(es) cambiado(s), {2} omitido(s)." -f $mode.name, $result.Changed, $result.Skipped) 'OK'
    } else {
        Write-LogLine ("Modo '{0}' aplicado con {1} error(es) y {2} omitido(s)." -f $mode.name, $result.Failed, $result.Skipped) 'WARN'
    }

    return $result
}

function Invoke-PersonalizationRestore {
    param(
        $Config,
        [ValidateSet('last', 'baseline')]
        [string]$Kind = 'last',
        [switch]$DryRun
    )

    $backup = Read-PersonalizationBackup -Config $Config
    $snapshot = $null
    if ($Kind -eq 'baseline') { $snapshot = $backup.baseline } else { $snapshot = $backup.last }

    if ($null -eq $snapshot -or @($snapshot.entries).Count -eq 0) {
        throw "No hay copia de seguridad '$Kind' que restaurar."
    }

    $entries = @($snapshot.entries | Where-Object { $null -ne $_ })
    $restored = 0
    $removed = 0
    $failed = 0
    $unchanged = 0

    foreach ($entry in $entries) {
        $path = [string]$entry.path
        $valueName = [string]$entry.valueName
        $valueKind = [string]$entry.kind
        if ([string]::IsNullOrWhiteSpace($valueKind)) { $valueKind = 'DWord' }

        try {
            # Si el valor ya esta como estaba, no se toca (evita fallos en
            # valores protegidos que nunca llegaron a cambiar).
            $current = Get-PersonalizationEntrySnapshot -Path $path -ValueName $valueName
            if ($entry.exists) {
                if (Test-PersonalizationValueSame -Snapshot $current -Value $entry.value -Kind $valueKind) {
                    $unchanged++
                    continue
                }
            } elseif (-not $current.exists) {
                $unchanged++
                continue
            }

            if ($entry.exists) {
                if ($DryRun) {
                    Write-LogLine ("DryRun: restauraria '{0}' en '{1}'." -f $valueName, $path) 'INFO'
                } else {
                    Set-PersonalizationEntryValue -Path $path -ValueName $valueName -Value $entry.value -Kind $valueKind
                }
                $restored++
            } else {
                if ($DryRun) {
                    Write-LogLine ("DryRun: borraria '{0}' de '{1}'." -f $valueName, $path) 'INFO'
                } elseif (Remove-RegistryTweakValue -Path $path -ValueName $valueName) {
                    $removed++
                } else {
                    $unchanged++
                }
            }
        } catch {
            $failed++
            Write-LogLine ("No se pudo restaurar '{0}' en '{1}': {2}" -f $valueName, $path, $_.Exception.Message) 'WARN'
        }
    }

    $result = [pscustomobject]@{
        Kind      = $Kind
        DryRun    = [bool]$DryRun
        Restored  = $restored
        Removed   = $removed
        Unchanged = $unchanged
        Failed    = $failed
        Total     = $entries.Count
    }

    if ($DryRun) {
        Write-LogLine ("DryRun: se restaurarian {0} valor(es)." -f $entries.Count) 'WARN'
        return $result
    }

    if ($Kind -eq 'baseline') {
        $backup.appliedMode = ''
        $backup.appliedAt = ''
    } else {
        $backup.appliedMode = [string]$snapshot.fromMode
        $backup.appliedAt = (Get-Date).ToString('o')
    }
    $backup.last = $null
    [void](Save-PersonalizationBackup -Config $Config -Backup $backup)

    [void](Send-ShellThemeChange)
    [void](Update-PersonalizationWallpaper)

    if ($failed -eq 0) {
        Write-LogLine ("Restauracion '{0}' completada: {1} restaurado(s), {2} eliminado(s), {3} sin cambios." -f $Kind, $restored, $removed, $unchanged) 'OK'
    } else {
        Write-LogLine ("Restauracion '{0}': {1} restaurado(s), {2} eliminado(s), {3} sin cambios, {4} problema(s)." -f $Kind, $restored, $removed, $unchanged, $failed) 'WARN'
    }

    return $result
}

# ----------------------------------------------------------------------------
# Estado actual
# ----------------------------------------------------------------------------

function Get-PersonalizationRawValue {
    param([string]$Path, [string]$ValueName)

    $snapshot = Get-PersonalizationEntrySnapshot -Path $Path -ValueName $ValueName
    if (-not $snapshot.exists) { return $null }
    return $snapshot.value
}

function Get-PersonalizationEffectsLabel {
    $setting = Get-PersonalizationRawValue -Path $script:PersonalizationVisualEffects -ValueName 'VisualFXSetting'

    if ($null -ne $setting) {
        try {
            switch ([int]$setting) {
                0 { return 'Equilibrado (Windows decide)' }
                1 { return 'Mejor aspecto' }
                2 { return 'Mejor rendimiento' }
            }
        } catch { }
    }

    $mask = Get-PersonalizationRawValue -Path $script:PersonalizationDesktop -ValueName 'UserPreferencesMask'
    if ($null -ne $mask) {
        $text = (@($mask | ForEach-Object { '{0:X2}' -f [int]$_ }) -join '')
        switch ($text) {
            '9012038010000000' { return 'Mejor rendimiento' }
            '9E1E078012000000' { return 'Equilibrado (Windows decide)' }
            '9E3E078012000000' { return 'Mejor aspecto' }
        }
    }

    return 'Personalizado'
}

function Get-PersonalizationState {
    param($Config)

    $appsLight = Get-PersonalizationRawValue -Path $script:PersonalizationThemes -ValueName 'AppsUseLightTheme'
    $systemLight = Get-PersonalizationRawValue -Path $script:PersonalizationThemes -ValueName 'SystemUsesLightTheme'
    $theme = 'Sin definir'
    if ($null -ne $appsLight -and $null -ne $systemLight) {
        if ([int]$appsLight -eq 0 -and [int]$systemLight -eq 0) { $theme = 'Oscuro' }
        elseif ([int]$appsLight -eq 1 -and [int]$systemLight -eq 1) { $theme = 'Claro' }
        else { $theme = 'Mixto' }
    }

    $transparency = Get-PersonalizationRawValue -Path $script:PersonalizationThemes -ValueName 'EnableTransparency'
    $transparencyLabel = if ($null -eq $transparency) { 'Sin definir' } elseif ([int]$transparency -eq 1) { 'Activada' } else { 'Desactivada' }

    $minAnimate = Get-PersonalizationRawValue -Path $script:PersonalizationWindowMetrics -ValueName 'MinAnimate'
    $animations = if ($null -eq $minAnimate) { 'Sin definir' } elseif ([string]$minAnimate -eq '1') { 'Activadas' } else { 'Desactivadas' }

    $drag = Get-PersonalizationRawValue -Path $script:PersonalizationDesktop -ValueName 'DragFullWindows'
    $dragLabel = if ($null -eq $drag) { 'Sin definir' } elseif ([string]$drag -eq '1') { 'Contenido completo' } else { 'Solo contorno' }

    $windowEffects = @()
    if ([string]$animations -eq 'Desactivadas') { $windowEffects += 'sin animaciones' }
    $aeroPeek = Get-PersonalizationRawValue -Path $script:PersonalizationDwm -ValueName 'EnableAeroPeek'
    if ($null -ne $aeroPeek -and [int]$aeroPeek -eq 0) { $windowEffects += 'sin Aero Peek' }
    $shadows = Get-PersonalizationRawValue -Path $script:PersonalizationAdvanced -ValueName 'ListviewShadow'
    if ($null -ne $shadows -and [int]$shadows -eq 0) { $windowEffects += 'sin sombras' }
    $thumbs = Get-PersonalizationRawValue -Path $script:PersonalizationDwm -ValueName 'AlwaysHibernateThumbnails'
    if ($null -ne $thumbs -and [int]$thumbs -eq 1) { $windowEffects += 'miniaturas activas' }
    $windowEffectsLabel = if ($windowEffects.Count -eq 0) { 'Predeterminados' } else { $windowEffects -join ', ' }

    $taskbarAl = Get-PersonalizationRawValue -Path $script:PersonalizationAdvanced -ValueName 'TaskbarAl'
    $taskbar = if ($null -eq $taskbarAl) { 'Centrada' } elseif ([int]$taskbarAl -eq 1) { 'Centrada' } else { 'Izquierda' }
    $widgets = Get-PersonalizationRawValue -Path $script:PersonalizationAdvanced -ValueName 'TaskbarDa'
    if ($null -ne $widgets -and [int]$widgets -eq 0) { $taskbar += ', sin widgets' }
    $search = Get-PersonalizationRawValue -Path $script:PersonalizationSearch -ValueName 'SearchboxTaskbarMode'
    if ($null -ne $search) {
        if ([int]$search -eq 1) { $taskbar += ', busqueda icono' }
        elseif ([int]$search -eq 0) { $taskbar += ', sin busqueda' }
    }

    $wallpaper = Get-PersonalizationRawValue -Path $script:PersonalizationDesktop -ValueName 'Wallpaper'
    $wallpaperLabel = 'Sin definir'
    if ($null -ne $wallpaper) {
        if ([string]::IsNullOrWhiteSpace([string]$wallpaper)) {
            $background = Get-PersonalizationRawValue -Path $script:PersonalizationColors -ValueName 'Background'
            if ($background) { $wallpaperLabel = "Color solido ($background)" } else { $wallpaperLabel = 'Color solido' }
        } else {
            $wallpaperLabel = [System.IO.Path]::GetFileName([string]$wallpaper)
        }
    }

    $mouseSpeed = Get-PersonalizationRawValue -Path $script:PersonalizationMouse -ValueName 'MouseSpeed'
    $mouse = 'Sin definir'
    if ($null -ne $mouseSpeed) {
        if ([string]$mouseSpeed -eq '0') { $mouse = 'Sin aceleracion' } else { $mouse = 'Aceleracion activa' }
    }

    $appliedMode = ''
    if ($Config) {
        $backup = Read-PersonalizationBackup -Config $Config
        $mode = Get-PersonalizationMode -Config $Config -Id ([string]$backup.appliedMode)
        if ($mode) { $appliedMode = [string]$mode.name }
    }
    $appliedLabel = 'Ninguno'
    if ($appliedMode) { $appliedLabel = $appliedMode }

    return @(
        [pscustomobject]@{ Label = 'Tema'; Value = $theme }
        [pscustomobject]@{ Label = 'Transparencia'; Value = $transparencyLabel }
        [pscustomobject]@{ Label = 'Perfil de efectos'; Value = (Get-PersonalizationEffectsLabel) }
        [pscustomobject]@{ Label = 'Animaciones'; Value = $animations }
        [pscustomobject]@{ Label = 'Arrastrar ventanas'; Value = $dragLabel }
        [pscustomobject]@{ Label = 'Efectos de ventana'; Value = $windowEffectsLabel }
        [pscustomobject]@{ Label = 'Barra de tareas'; Value = $taskbar }
        [pscustomobject]@{ Label = 'Fondo'; Value = $wallpaperLabel }
        [pscustomobject]@{ Label = 'Raton'; Value = $mouse }
        [pscustomobject]@{ Label = 'Modo aplicado'; Value = $appliedLabel }
    )
}

function Format-PersonalizationStateTable {
    param([object[]]$State)

    $lines = @()
    foreach ($item in @($State)) {
        $lines += ('{0,-20} {1}' -f ($item.Label + ':'), $item.Value)
    }
    return $lines
}
