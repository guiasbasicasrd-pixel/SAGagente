# ============================================================================
# ElvisLab - Aplicacion y restauracion de tweaks
# ============================================================================

function Test-RegistryValueSame {
    param($Previous, $New)

    if ($null -eq $Previous -and $null -eq $New) { return $true }
    if ($null -eq $Previous -or $null -eq $New) { return $false }

    if ($Previous -is [byte[]] -or $New -is [byte[]]) {
        return ([string]::Join(',', @($Previous)) -eq [string]::Join(',', @($New)))
    }

    return ([string]$Previous -eq [string]$New)
}

function Set-ClassicSystemColors {
    # Windows solo lee HKCU\Control Panel\Colors al iniciar sesion. Para que
    # los dialogos y controles clasicos (menus, botones, barras, cuadros de
    # mensaje) cambien al instante hay que aplicar la paleta con SetSysColors.
    try {
        if (-not ('ElvisClassicColors' -as [type])) {
            Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;

public static class ElvisClassicColors {
    [DllImport("user32.dll")]
    public static extern bool SetSysColors(int cElements, int[] lpaElements, int[] lpaRgbValues);
}
'@
        }

        $colorMap = [ordered]@{
            Scrollbar              = 0
            Background             = 1
            ActiveTitle            = 2
            InactiveTitle          = 3
            Menu                   = 4
            Window                 = 5
            WindowFrame            = 6
            MenuText               = 7
            WindowText             = 8
            TitleText              = 9
            ActiveBorder           = 10
            InactiveBorder         = 11
            AppWorkspace           = 12
            Hilight                = 13
            HilightText            = 14
            ButtonFace             = 15
            ButtonShadow           = 16
            GrayText               = 17
            ButtonText             = 18
            InactiveTitleText      = 19
            ButtonHilight          = 20
            ButtonDkShadow         = 21
            ButtonLight            = 22
            InfoText               = 23
            InfoWindow             = 24
            HotTrackingColor       = 26
            GradientActiveTitle    = 27
            GradientInactiveTitle  = 28
            MenuHilight            = 29
            MenuBar                = 30
        }

        $key = Get-Item -LiteralPath 'HKCU:\Control Panel\Colors' -ErrorAction Stop
        $indices = New-Object System.Collections.Generic.List[int]
        $rgbValues = New-Object System.Collections.Generic.List[int]

        foreach ($name in $colorMap.Keys) {
            $raw = $key.GetValue($name, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
            if ($null -eq $raw) { continue }

            $parts = ([string]$raw).Trim() -split '\s+'
            if ($parts.Count -ne 3) { continue }

            $red = 0; $green = 0; $blue = 0
            if (-not [int]::TryParse($parts[0], [ref]$red)) { continue }
            if (-not [int]::TryParse($parts[1], [ref]$green)) { continue }
            if (-not [int]::TryParse($parts[2], [ref]$blue)) { continue }

            $indices.Add([int]$colorMap[$name])
            $rgbValues.Add((($red -band 0xFF)) -bor (($green -band 0xFF) -shl 8) -bor (($blue -band 0xFF) -shl 16))
        }

        if ($indices.Count -eq 0) { return $false }
        return [ElvisClassicColors]::SetSysColors($indices.Count, $indices.ToArray(), $rgbValues.ToArray())
    } catch {
        Write-LogLine "No se pudieron aplicar los colores clasicos: $($_.Exception.Message)" 'WARN'
        return $false
    }
}

function Send-ShellThemeChange {
    # Notifica al shell que el tema cambio (equivale a lo que hace Configuracion
    # de Windows) para que Explorer, la barra de tareas y Start se repinten.
    try {
        if (-not ('ElvisThemeNative' -as [type])) {
            Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;

public static class ElvisThemeNative {
    [DllImport("user32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    public static extern IntPtr SendMessageTimeout(IntPtr hWnd, uint Msg, UIntPtr wParam, string lParam, uint fuFlags, uint uTimeout, out UIntPtr lpdwResult);

    [DllImport("shell32.dll")]
    public static extern void SHChangeNotify(int wEventId, uint uFlags, IntPtr dwItem1, IntPtr dwItem2);
}
'@
        }

        # Aplica la paleta clasica a la sesion actual antes de avisar.
        [void](Set-ClassicSystemColors)

        $result = [UIntPtr]::Zero
        # WM_SETTINGCHANGE (0x001A) a HWND_BROADCAST (0xFFFF), SMTO_ABORTIFHUNG (0x0002)
        $sent = [ElvisThemeNative]::SendMessageTimeout([IntPtr]0xFFFF, 0x001A, [UIntPtr]::Zero, 'ImmersiveColorSet', 0x0002, 3000, [ref]$result)
        # WM_THEMECHANGED (0x031A) y WM_SYSCOLORCHANGE (0x0012): hacen que los
        # controles clasicos (botones, menus, barras y dialogos Win32) recojan
        # los nuevos colores de HKCU\Control Panel\Colors sin esperar a reiniciar.
        [void][ElvisThemeNative]::SendMessageTimeout([IntPtr]0xFFFF, 0x031A, [UIntPtr]::Zero, $null, 0x0002, 3000, [ref]$result)
        [void][ElvisThemeNative]::SendMessageTimeout([IntPtr]0xFFFF, 0x0012, [UIntPtr]::Zero, $null, 0x0002, 3000, [ref]$result)
        # SHCNE_ASSOCCHANGED + SHCNF_IDLIST: refresca iconos y vistas del shell
        [ElvisThemeNative]::SHChangeNotify(0x08000000, 0, [IntPtr]::Zero, [IntPtr]::Zero)
        return ($sent -ne [IntPtr]::Zero)
    } catch {
        Write-LogLine "No se pudo notificar el cambio de tema al shell: $($_.Exception.Message)" 'WARN'
        return $false
    }
}

function Restart-ExplorerShell {
    try {
        $explorer = @(Get-Process -Name 'explorer' -ErrorAction SilentlyContinue)
        if ($explorer.Count -eq 0) {
            Write-LogLine 'Explorer no esta en ejecucion; el tema se aplicara al iniciar sesion.' 'WARN'
            return $false
        }

        Stop-Process -Id @($explorer | Select-Object -ExpandProperty Id) -Force -ErrorAction SilentlyContinue

        # Windows suele reiniciar el shell solo. Se espera un momento antes de
        # lanzarlo a mano para no acabar con dos instancias de Explorer.
        $deadline = (Get-Date).AddSeconds(8)
        while ((Get-Date) -lt $deadline) {
            if (@(Get-Process -Name 'explorer' -ErrorAction SilentlyContinue).Count -gt 0) { break }
            Start-Sleep -Milliseconds 250
        }

        if (@(Get-Process -Name 'explorer' -ErrorAction SilentlyContinue).Count -eq 0) {
            Start-Process -FilePath (Join-Path $env:SystemRoot 'explorer.exe')
            Start-Sleep -Milliseconds 800
        }

        Write-LogLine 'Explorer reiniciado para aplicar el tema.' 'OK'
        return $true
    } catch {
        Write-LogLine "No se pudo reiniciar Explorer: $($_.Exception.Message)" 'WARN'
        return $false
    }
}

function Invoke-TweakRefresh {
    param($Tweak, [switch]$Changed)

    $mode = [string]$Tweak.refresh
    if ([string]::IsNullOrWhiteSpace($mode) -or $mode -eq 'none') { return }

    # La paleta clasica y los avisos al shell se aplican siempre, aunque los
    # valores ya estuvieran escritos. Asi el tema en vivo queda correcto tras
    # actualizar ElvisLab o tras un inicio de sesion.
    if ($mode -eq 'shell' -or $mode -eq 'explorer') {
        if (-not (Send-ShellThemeChange)) {
            Write-LogLine 'Cierra sesion o reinicia Explorer para ver el cambio por completo.' 'WARN'
        }
    }

    # Explorer solo se reinicia cuando algo cambio de verdad: reaplicar un tema
    # ya activo no debe cerrar las ventanas del usuario.
    if ($mode -eq 'explorer' -and $Changed) {
        [void](Restart-ExplorerShell)
    }
}

function ConvertTo-RegistryKeyParts {
    param([string]$Path)

    $normalized = ([string]$Path).Trim()
    $normalized = $normalized -replace '^Microsoft\.PowerShell\.Core\\Registry::', ''
    $normalized = $normalized -replace '^Registry::', ''

    if ($normalized -match '^(HKLM|HKEY_LOCAL_MACHINE)[:\\]*(.*)$') {
        return [pscustomobject]@{
            Hive   = [Microsoft.Win32.RegistryHive]::LocalMachine
            SubKey = $matches[2].Trim('\')
        }
    }
    if ($normalized -match '^(HKCU|HKEY_CURRENT_USER)[:\\]*(.*)$') {
        return [pscustomobject]@{
            Hive   = [Microsoft.Win32.RegistryHive]::CurrentUser
            SubKey = $matches[2].Trim('\')
        }
    }

    throw "Ruta de registro no soportada: $Path"
}

function ConvertTo-RegistryValueKind {
    param([string]$Kind)

    switch ($Kind) {
        'String' { return [Microsoft.Win32.RegistryValueKind]::String }
        'ExpandString' { return [Microsoft.Win32.RegistryValueKind]::ExpandString }
        'Binary' { return [Microsoft.Win32.RegistryValueKind]::Binary }
        'MultiString' { return [Microsoft.Win32.RegistryValueKind]::MultiString }
        'QWord' { return [Microsoft.Win32.RegistryValueKind]::QWord }
        'None' { return [Microsoft.Win32.RegistryValueKind]::None }
        default { return [Microsoft.Win32.RegistryValueKind]::DWord }
    }
}

function Get-InnermostExceptionMessage {
    param($Exception)
    if (-not $Exception) { return '' }
    while ($Exception.InnerException) { $Exception = $Exception.InnerException }
    return $Exception.Message
}

function Set-RegistryTweakValue {
    # Escribe un valor usando la API de registro de .NET. Algunas claves de
    # directiva (por ejemplo ...\Policies\Microsoft\Dsh) rechazan la escritura
    # mientras la directiva de grupo las esta procesando, asi que se reintenta.
    param(
        [string]$Path,
        [string]$ValueName,
        $Value,
        [string]$Kind = 'DWord',
        [int]$Attempts = 3,
        [switch]$Quiet
    )

    $parts = ConvertTo-RegistryKeyParts -Path $Path
    $registryKind = ConvertTo-RegistryValueKind -Kind $Kind
    $data = Convert-RegistryValue -Value $Value -Kind $Kind
    $attempts = [Math]::Max(1, $Attempts)
    $lastError = $null

    for ($attempt = 1; $attempt -le $attempts; $attempt++) {
        $baseKey = $null
        $subKey = $null
        try {
            $baseKey = [Microsoft.Win32.RegistryKey]::OpenBaseKey($parts.Hive, [Microsoft.Win32.RegistryView]::Default)
            $subKey = $baseKey.CreateSubKey($parts.SubKey, $true)
            if ($null -eq $subKey) { throw "No se pudo abrir la clave '$Path'." }
            $subKey.SetValue($ValueName, $data, $registryKind)
            return
        } catch {
            $lastError = $_.Exception
            if ($attempt -lt $attempts) {
                if (-not $Quiet) {
                    Write-LogLine ("Reintentando escribir '{0}' en '{1}' ({2}/{3})..." -f $ValueName, $Path, ($attempt + 1), $attempts) 'WARN'
                }
                Start-Sleep -Milliseconds (400 * $attempt)
            }
        } finally {
            if ($subKey) { $subKey.Dispose() }
            if ($baseKey) { $baseKey.Dispose() }
        }
    }

    throw ("No se pudo escribir '{0}' en '{1}': {2}" -f $ValueName, $Path, (Get-InnermostExceptionMessage -Exception $lastError))
}

function Remove-RegistryTweakValue {
    # Devuelve $true si el valor existia y se elimino.
    param(
        [string]$Path,
        [string]$ValueName,
        [int]$Attempts = 3
    )

    $parts = ConvertTo-RegistryKeyParts -Path $Path
    $attempts = [Math]::Max(1, $Attempts)
    $lastError = $null

    for ($attempt = 1; $attempt -le $attempts; $attempt++) {
        $baseKey = $null
        $subKey = $null
        try {
            $baseKey = [Microsoft.Win32.RegistryKey]::OpenBaseKey($parts.Hive, [Microsoft.Win32.RegistryView]::Default)
            $subKey = $baseKey.OpenSubKey($parts.SubKey, $true)
            if ($null -eq $subKey) { return $false }
            if (@($subKey.GetValueNames()) -notcontains $ValueName) { return $false }
            $subKey.DeleteValue($ValueName, $false)
            return $true
        } catch {
            $lastError = $_.Exception
            if ($attempt -lt $attempts) {
                Write-LogLine ("Reintentando borrar '{0}' en '{1}' ({2}/{3})..." -f $ValueName, $Path, ($attempt + 1), $attempts) 'WARN'
                Start-Sleep -Milliseconds (400 * $attempt)
            }
        } finally {
            if ($subKey) { $subKey.Dispose() }
            if ($baseKey) { $baseKey.Dispose() }
        }
    }

    throw ("No se pudo borrar '{0}' en '{1}': {2}" -f $ValueName, $Path, (Get-InnermostExceptionMessage -Exception $lastError))
}

function Get-TweakUndoStorePath {
    $dir = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'ElvisLab'
    try {
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
    } catch {
        $dir = Join-Path $env:TEMP 'ElvisLab'
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
    }
    return (Join-Path $dir 'tweaks-undo.json')
}

function Read-TweakUndoStore {
    # Copia del estado previo a la primera aplicacion de cada tweak, para que
    # "deshacer" restaure lo que el usuario tenia y no un valor fijo.
    $store = @{}
    $path = Get-TweakUndoStorePath
    if (-not (Test-Path -LiteralPath $path)) { return $store }

    try {
        $data = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
    } catch {
        return $store
    }
    if ($null -eq $data) { return $store }

    foreach ($property in $data.PSObject.Properties) {
        # @($null) crea un elemento nulo: se descartan para no ensuciar el JSON.
        $store[$property.Name] = @($property.Value | Where-Object { $null -ne $_ })
    }
    return $store
}

function Save-TweakUndoStore {
    param($Store)

    $path = Get-TweakUndoStorePath
    $object = [ordered]@{}
    foreach ($key in @($Store.Keys)) {
        # Se filtran los nulos que puede dejar un ConvertFrom-Json antiguo.
        $object[[string]$key] = @($Store[$key] | Where-Object { $null -ne $_ })
    }
    $json = $object | ConvertTo-Json -Depth 8
    [System.IO.File]::WriteAllText($path, $json, $script:Utf8NoBom)
}

function Get-RegistryTweakSnapshot {
    param([string]$Path, [string]$ValueName)

    $result = [pscustomobject]@{
        exists = $false
        kind   = 'DWord'
        value  = $null
    }

    $parts = ConvertTo-RegistryKeyParts -Path $Path
    $baseKey = $null
    $subKey = $null
    try {
        $baseKey = [Microsoft.Win32.RegistryKey]::OpenBaseKey($parts.Hive, [Microsoft.Win32.RegistryView]::Default)
        $subKey = $baseKey.OpenSubKey($parts.SubKey, $false)
        if ($null -eq $subKey) { return $result }
        if (@($subKey.GetValueNames()) -notcontains $ValueName) { return $result }

        $kind = $subKey.GetValueKind($ValueName)
        $raw = $subKey.GetValue($ValueName, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)

        $result.exists = $true
        $result.kind = $kind.ToString()
        if ($kind -eq [Microsoft.Win32.RegistryValueKind]::Binary) {
            $result.value = (@($raw | ForEach-Object { ([int]$_).ToString('X2') }) -join '')
        } elseif ($kind -eq [Microsoft.Win32.RegistryValueKind]::MultiString) {
            $result.value = @($raw | ForEach-Object { [string]$_ })
        } else {
            $result.value = $raw
        }
    } catch {
        return $result
    } finally {
        if ($subKey) { $subKey.Dispose() }
        if ($baseKey) { $baseKey.Dispose() }
    }

    return $result
}

function Set-TweakUndoSnapshot {
    # Registra el estado previo solo la primera vez (linea base real).
    param($Tweak, [string]$Path, [string]$ValueName)

    $store = Read-TweakUndoStore
    $storeKey = [string]$Tweak.id
    $snapshotKey = ('{0}|{1}' -f $Path.ToLowerInvariant(), $ValueName.ToLowerInvariant())

    $entries = @($store[$storeKey] | Where-Object { $null -ne $_ })
    foreach ($entry in $entries) {
        if ([string]$entry.key -eq $snapshotKey) { return }
    }

    $snapshot = Get-RegistryTweakSnapshot -Path $Path -ValueName $ValueName
    $entries += [pscustomobject]@{
        key       = $snapshotKey
        path      = $Path
        valueName = $ValueName
        exists    = [bool]$snapshot.exists
        kind      = [string]$snapshot.kind
        value     = $snapshot.value
    }

    $store[$storeKey] = $entries
    try {
        Save-TweakUndoStore -Store $store
    } catch {
        Write-LogLine ("No se pudo guardar la copia del tweak '{0}': {1}" -f $Tweak.id, $_.Exception.Message) 'WARN'
    }
}

function Get-TweakUndoSnapshot {
    param($Tweak, [string]$Path, [string]$ValueName)

    $store = Read-TweakUndoStore
    $storeKey = [string]$Tweak.id
    $snapshotKey = ('{0}|{1}' -f $Path.ToLowerInvariant(), $ValueName.ToLowerInvariant())

    foreach ($entry in @($store[$storeKey] | Where-Object { $null -ne $_ })) {
        if ([string]$entry.key -eq $snapshotKey) { return $entry }
    }
    return $null
}

function Restore-TweakUndoSnapshot {
    param($Snapshot, [string]$Path, [string]$ValueName)

    if (-not $Snapshot.exists) {
        return (Remove-RegistryTweakValue -Path $Path -ValueName $ValueName)
    }

    $value = $Snapshot.value
    if ([string]$Snapshot.kind -eq 'MultiString') { $value = @([string[]]@($Snapshot.value)) }
    Set-RegistryTweakValue -Path $Path -ValueName $ValueName -Value $value -Kind ([string]$Snapshot.kind)
    return $true
}

function Invoke-RegistryTweak {
    param($Tweak)

    if (-not $Tweak.values -or @($Tweak.values).Count -eq 0) {
        throw "El tweak '$($Tweak.id)' no tiene valores de registro."
    }

    $changed = $false
    $applied = 0
    $lastError = $null

    foreach ($item in @($Tweak.values)) {
        $path = Resolve-LocalPath $item.path

        $value = Convert-RegistryValue -Value $item.value -Kind $item.kind

        $previous = $null
        $hasPrevious = $false
        try {
            $key = Get-Item -LiteralPath $path -ErrorAction Stop
            if (@($key.GetValueNames()) -contains $item.valueName) {
                $previous = $key.GetValue($item.valueName, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
                $hasPrevious = $true
            }
        } catch { }

        if (-not $hasPrevious -or -not (Test-RegistryValueSame -Previous $previous -New $value)) {
            $changed = $true
            # Guarda el valor real antes de sobrescribirlo: el "deshacer" debe
            # restaurar lo que tenia el usuario, no un valor fijo del catalogo.
            try { Set-TweakUndoSnapshot -Tweak $Tweak -Path $path -ValueName $item.valueName } catch { }
        }

        try {
            # Crea la clave si falta y escribe el valor; reintenta si Windows la
            # bloquea temporalmente (directiva de grupo, antivirus).
            Set-RegistryTweakValue -Path $path -ValueName $item.valueName -Value $item.value -Kind $item.kind -Quiet:$item.optional
            $applied++

            # RO-08: no se declara exito por haber escrito; se relee el valor.
            if (-not (Test-TweakValueWritten -Path $path -ValueName $item.valueName -Value $item.value -Kind $item.kind)) {
                Write-LogLine ("Verificacion: '{0}' en '{1}' no coincide con lo escrito." -f $item.valueName, $path) 'WARN'
            }
        } catch {
            $lastError = $_.Exception
            if (-not $item.optional) { throw }
            # Valores heredados que Windows puede proteger (por ejemplo UCPD).
            Write-LogLine ("Se omitio el valor opcional '{0}' en '{1}': {2}" -f $item.valueName, $item.path, $_.Exception.Message) 'WARN'
        }
    }

    if ($applied -eq 0) {
        $hint = 'Espera unos segundos y reintenta.'
        if (-not (Test-IsAdmin)) { $hint = 'Ejecuta ElvisLab como Administrador.' }
        throw ("No se pudo aplicar ningun valor del tweak '{0}': {1} {2}" -f $Tweak.name, $lastError.Message, $hint)
    }

    if ($changed) {
        Write-LogLine "Tweak aplicado: $($Tweak.name)" 'OK'
    } else {
        Write-LogLine "Tweak ya estaba aplicado: $($Tweak.name)" 'OK'
    }

    # Se llama siempre para que la paleta clasica se aplique a la sesion
    # aunque los valores ya estuvieran escritos (por ejemplo, tras actualizar
    # ElvisLab). Explorer solo se reinicia si algo cambio de verdad.
    Invoke-TweakRefresh -Tweak $Tweak -Changed:$changed
}

function Test-TweakValueWritten {
    # RO-08: comprueba que el valor quedo realmente escrito, comparando con la
    # representacion que usa la copia de seguridad.
    param([string]$Path, [string]$ValueName, $Value, [string]$Kind)

    $snapshot = Get-RegistryTweakSnapshot -Path $Path -ValueName $ValueName
    if (-not $snapshot.exists) { return $false }

    switch ($Kind) {
        'Binary' {
            $bytes = ConvertTo-RegistryBinary -Value $Value
            $expectedHex = (@($bytes | ForEach-Object { ([int]$_).ToString('X2') }) -join '')
            return ([string]$snapshot.value -eq $expectedHex)
        }
        'MultiString' {
            $expected = @([string[]]@($Value))
            $actual = @($snapshot.value)
            return ((($expected -join "`n") -eq ($actual -join "`n")))
        }
        default {
            $expected = Convert-RegistryValue -Value $Value -Kind $Kind
            return ([string]$snapshot.value -eq [string]$expected)
        }
    }
}

function Invoke-ServiceTweak {
    param($Tweak)

    $service = Get-Service -Name $Tweak.serviceName -ErrorAction SilentlyContinue
    if (-not $service) {
        Write-LogLine "El servicio '$($Tweak.serviceName)' no existe; se omite '$($Tweak.name)'." 'WARN'
        return
    }

    Set-Service -Name $Tweak.serviceName -StartupType $Tweak.startupType -ErrorAction Stop

    if ($Tweak.stopService) {
        $service.Refresh()
        if ($service.Status -eq 'Running') {
            Stop-Service -Name $Tweak.serviceName -Force -ErrorAction Stop
        }
    }

    # RO-08: se verifica el estado final (tipo de inicio y, si aplica, parada).
    $expectedStart = switch ([string]$Tweak.startupType) { 'Automatic' { 2 } 'Manual' { 3 } 'Disabled' { 4 } default { -1 } }
    $actualStart = -1
    try {
        $actualStart = [int](Get-ItemProperty -LiteralPath ("HKLM:\SYSTEM\CurrentControlSet\Services\{0}" -f $Tweak.serviceName) -Name 'Start' -ErrorAction Stop).Start
    } catch { }
    $service.Refresh()
    if ($expectedStart -ge 0 -and $actualStart -ne $expectedStart) {
        Write-LogLine ("Verificacion: el servicio '{0}' quedo con tipo de inicio {1} (esperado {2})." -f $Tweak.serviceName, $actualStart, $expectedStart) 'WARN'
    } elseif ($Tweak.stopService -and $service.Status -eq 'Running') {
        Write-LogLine ("Verificacion: el servicio '{0}' sigue en ejecucion." -f $Tweak.serviceName) 'WARN'
    } else {
        Write-LogLine "Servicio $($Tweak.serviceName) configurado como $($Tweak.startupType)." 'OK'
    }
}

function Invoke-HibernationTweak {
    param($Tweak)

    $setting = if ($Tweak.hibernationAction -eq 'enable') { 'on' } else { 'off' }
    $output = (& powercfg.exe /hibernate $setting 2>&1 | Out-String).Trim()
    if ($LASTEXITCODE -ne 0) {
        throw "powercfg fallo (codigo $LASTEXITCODE): $output"
    }

    # RO-08: se comprueba el estado real, no solo el codigo de salida.
    $expected = if ($setting -eq 'on') { 1 } else { 0 }
    $actual = $null
    try {
        $actual = [int](Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\Power' -Name 'HibernateEnabled' -ErrorAction Stop).HibernateEnabled
    } catch { }
    if ($null -ne $actual -and $actual -ne $expected) {
        Write-LogLine ("Verificacion: la hibernacion quedo en {0} (esperado {1})." -f $actual, $expected) 'WARN'
    } else {
        Write-LogLine "Hibernacion: $setting." 'OK'
    }
}

function Invoke-RestorePointTweak {
    param($Tweak)

    Write-LogLine "Creando punto de restauracion: $($Tweak.name)..." 'INFO'

    try {
        Enable-ComputerRestore -Drive "$env:SystemDrive\" -ErrorAction Stop
    } catch {
        Write-LogLine "No se pudo habilitar la proteccion del sistema: $($_.Exception.Message)" 'WARN'
    }

    $regPath = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore'
    $previousFrequency = $null
    $hadFrequency = $false
    try {
        $previousFrequency = (Get-ItemProperty -Path $regPath -Name 'SystemRestorePointCreationFrequency' -ErrorAction Stop).SystemRestorePointCreationFrequency
        $hadFrequency = $true
    } catch { }

    try {
        if (-not (Test-Path -LiteralPath $regPath)) { New-Item -Path $regPath -Force | Out-Null }
        New-ItemProperty -Path $regPath -Name 'SystemRestorePointCreationFrequency' -Value 0 -PropertyType DWord -Force | Out-Null
        Checkpoint-Computer -Description ("ElvisLab: {0}" -f $Tweak.name) -RestorePointType 'MODIFY_SETTINGS' -ErrorAction Stop
        Write-LogLine 'Punto de restauracion creado correctamente.' 'OK'
    } catch {
        Write-LogLine "No se pudo crear el punto de restauracion: $($_.Exception.Message)" 'WARN'
    } finally {
        try {
            if ($hadFrequency) {
                Set-ItemProperty -Path $regPath -Name 'SystemRestorePointCreationFrequency' -Value $previousFrequency
            } else {
                Remove-ItemProperty -Path $regPath -Name 'SystemRestorePointCreationFrequency' -ErrorAction SilentlyContinue
            }
        } catch { }
    }
}

function Invoke-UndoRegistryTweak {
    param($Tweak)

    if (-not $Tweak.values -or @($Tweak.values).Count -eq 0) { return $false }

    $changed = $false
    foreach ($item in @($Tweak.values)) {
        $path = Resolve-LocalPath $item.path
        if (-not (Test-Path -LiteralPath $path)) { continue }

        try {
            $snapshot = Get-TweakUndoSnapshot -Tweak $Tweak -Path $path -ValueName $item.valueName
            if ($snapshot) {
                # Restaura exactamente lo que habia antes de aplicar el tweak
                # (incluido borrar el valor si no existia).
                if (Restore-TweakUndoSnapshot -Snapshot $snapshot -Path $path -ValueName $item.valueName) {
                    $changed = $true
                }
            } elseif ($item.undoAction -eq 'set') {
                Set-RegistryTweakValue -Path $path -ValueName $item.valueName -Value $item.undoValue -Kind $item.undoKind
                $changed = $true
            } else {
                if (Remove-RegistryTweakValue -Path $path -ValueName $item.valueName) {
                    $changed = $true
                }
            }
        } catch {
            if (-not $item.optional) { throw }
            Write-LogLine ("Se omitio restaurar '{0}' en '{1}': {2}" -f $item.valueName, $item.path, $_.Exception.Message) 'WARN'
        }
    }

    if ($changed) {
        Write-LogLine "Ajuste restaurado: $($Tweak.name)" 'OK'
        Invoke-TweakRefresh -Tweak $Tweak -Changed
    } else {
        Write-LogLine "Nada que deshacer en '$($Tweak.name)'." 'WARN'
    }

    return $changed
}

function Invoke-UndoServiceTweak {
    param($Tweak)

    $service = Get-Service -Name $Tweak.serviceName -ErrorAction SilentlyContinue
    if (-not $service) {
        Write-LogLine "El servicio '$($Tweak.serviceName)' no existe; se omite." 'WARN'
        return $false
    }

    Set-Service -Name $Tweak.serviceName -StartupType $Tweak.undoStartupType -ErrorAction Stop

    if ($Tweak.undoStartService) {
        $service.Refresh()
        if ($service.Status -ne 'Running') {
            Start-Service -Name $Tweak.serviceName -ErrorAction Stop
        }
    }

    Write-LogLine "Servicio $($Tweak.serviceName) restaurado a $($Tweak.undoStartupType)." 'OK'
    return $true
}

function Invoke-UndoHibernationTweak {
    param($Tweak)

    $setting = if ($Tweak.hibernationAction -eq 'enable') { 'off' } else { 'on' }
    $output = (& powercfg.exe /hibernate $setting 2>&1 | Out-String).Trim()
    if ($LASTEXITCODE -ne 0) {
        throw "powercfg fallo (codigo $LASTEXITCODE): $output"
    }

    Write-LogLine "Hibernacion restaurada: $setting." 'OK'
    return $true
}

function Invoke-UndoTweak {
    param($Tweak)

    switch ([string]$Tweak.type) {
        'restorepoint' {
            Write-LogLine "El punto de restauracion no se puede deshacer desde aqui: $($Tweak.name)" 'WARN'
            return $false
        }
        'registry' {
            return (Invoke-UndoRegistryTweak -Tweak $Tweak)
        }
        'service' {
            return (Invoke-UndoServiceTweak -Tweak $Tweak)
        }
        'hibernation' {
            return (Invoke-UndoHibernationTweak -Tweak $Tweak)
        }
        default {
            throw "Tipo de tweak desconocido: $($Tweak.type)"
        }
    }
}

function Invoke-Tweak {
    param($Tweak)

    switch ([string]$Tweak.type) {
        'restorepoint' { Invoke-RestorePointTweak -Tweak $Tweak }
        'registry' { Invoke-RegistryTweak -Tweak $Tweak }
        'service' { Invoke-ServiceTweak -Tweak $Tweak }
        'hibernation' { Invoke-HibernationTweak -Tweak $Tweak }
        default { throw "Tipo de tweak desconocido: $($Tweak.type)" }
    }
}
