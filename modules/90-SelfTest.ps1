# ============================================================================
# ElvisLab - Autotest
# ============================================================================

function Invoke-SelfTest {
    param($Config)

    $ok = $true
    $admin = Test-IsAdmin

    Write-LogLine '=== ElvisLab SelfTest ===' 'INFO'
    Write-LogLine ("PowerShell {0} ({1})" -f $PSVersionTable.PSVersion, $PSVersionTable.PSEdition) 'INFO'
    Write-LogLine ("Proceso de 64 bits: {0}" -f [Environment]::Is64BitProcess) 'INFO'
    Write-LogLine ("Administrador: {0}" -f $admin) 'INFO'
    if ($admin) {
        Write-LogLine 'Modelo de elevacion: interfaz sin privilegios; cada operacion se eleva aparte.' 'INFO'
    } else {
        Write-LogLine 'Modelo de elevacion: sin privilegios; las operaciones pediran elevacion (UAC).' 'INFO'
    }
    Write-LogLine ("Directorio del script: {0}" -f $script:ScriptDir) 'INFO'
    Write-LogLine ("Script de entrada: {0}" -f $script:EntryScriptPath) 'INFO'
    Write-LogLine ("Archivo de registro: {0}" -f $script:LogFile) 'INFO'

    try {
        $launch = Get-HostLaunchCommand
        Write-LogLine ("Host para trabajos: {0} {1}" -f $launch.FileName, ($launch.Prefix -join ' ')) 'INFO'
    } catch {
        Write-LogLine ("No se pudo resolver el host de trabajos: {0}" -f $_.Exception.Message) 'WARN'
    }

    $ps2exe = Get-Command ps2exe -ErrorAction SilentlyContinue
    if (-not $ps2exe) { $ps2exe = Get-Command Invoke-PS2EXE -ErrorAction SilentlyContinue }
    Write-LogLine ("ps2exe disponible: {0}" -f [bool]$ps2exe) 'INFO'

    # RS-10: campos desconocidos en la configuracion (aviso, no error).
    if (@($Config.unknownFields).Count -gt 0) {
        Write-LogLine ("Campos desconocidos en config.json: {0}" -f (@($Config.unknownFields) -join ', ')) 'WARN'
    }
    if ($Config.devCatalogError) {
        Write-LogLine ([string]$Config.devCatalogError) 'WARN'
    } elseif (@($Config.devCatalog).Count -gt 0) {
        Write-LogLine ("Listado de desarrolladores: {0} programa(s)." -f @($Config.devCatalog).Count) 'INFO'
    }
    foreach ($profile in @($Config.profiles)) {
        Write-LogLine ("Perfil '{0}' ({1}): modo '{2}' y {3} ajuste(s)." -f $profile.id, $profile.name, $profile.personalization, @($profile.tweaks).Count) 'INFO'
    }

    # El .exe debe estar mas nuevo que el codigo: si no, se distribuye una
    # version antigua (paso justo con el arreglo de Expand-ConfigPath).
    try {
        $exePath = Join-Path $script:ScriptDir 'ElvisLab.exe'
        if (Test-Path -LiteralPath $exePath) {
            $exeTime = (Get-Item -LiteralPath $exePath).LastWriteTime
            $stale = @()
            if ($script:EntryScriptPath -and (Test-Path -LiteralPath $script:EntryScriptPath)) {
                if ($exeTime -lt (Get-Item -LiteralPath $script:EntryScriptPath).LastWriteTime) { $stale += 'ElvisLab.ps1' }
            }
            $newest = @(Get-ChildItem -LiteralPath (Join-Path $script:ScriptDir 'modules') -Filter '*.ps1' -File -ErrorAction SilentlyContinue |
                Sort-Object LastWriteTime -Descending) | Select-Object -First 1
            if ($newest -and $exeTime -lt $newest.LastWriteTime) { $stale += $newest.Name }
            if ($stale.Count -gt 0) {
                Write-LogLine ("ElvisLab.exe es mas antiguo que {0}; recompila con -Build." -f ($stale -join ', ')) 'WARN'
            } else {
                Write-LogLine ("ElvisLab.exe esta al dia ({0:yyyy-MM-dd HH:mm})." -f $exeTime) 'INFO'
            }
        }
    } catch { }

    # config.json no debe evaluarse como PowerShell: solo %VAR% y ~.
    try {
        $probeValue = 'C:\elvisprobe$(1+1)\x'
        if ((Expand-ConfigPath $probeValue) -ne $probeValue) {
            Write-LogLine 'Expand-ConfigPath evalua expresiones de config.json (riesgo de ejecucion de codigo).' 'ERROR'
            $ok = $false
        }
    } catch { }

    $wingetOk = Test-WingetAvailable
    $wingetVersionText = ''
    if ($wingetOk) {
        try { $wingetVersionText = ((& winget --version 2>&1 | Out-String).Trim()) } catch { }
    }
    Write-LogLine ("winget disponible: {0} {1}" -f $wingetOk, $wingetVersionText) 'INFO'

    $powerPlans = @(Get-PowerPlans)
    Write-LogLine ("Planes de energia detectados: {0}" -f $powerPlans.Count) 'INFO'

    foreach ($file in @($Config.files)) {
        $http = 'sin comprobar'
        try {
            $response = Invoke-WebRequest -Uri $file.source -Method Head -UseBasicParsing -TimeoutSec 20 -MaximumRedirection 5
            $http = [int]$response.StatusCode
        } catch {
            $http = "ERROR: $($_.Exception.Message)"
            $ok = $false
        }

        $verification = @()
        if ($file.wingetOnly) {
            $verification += 'solo motor Winget'
        } else {
            if ($file.sha256) { $verification += 'SHA256' }
            if ($file.publisher) { $verification += "firma ($($file.publisher))" }
            if ($verification.Count -eq 0) { $verification += 'SIN VERIFICACION' }
        }
        if ($verification -contains 'SIN VERIFICACION' -and -not $file.allowUnverified) { $ok = $false }

        $installed = Resolve-InstalledPath -File $file
        Write-LogLine ("{0}: HTTP {1}; verificacion: {2}; instalado: {3}" -f $file.name, $http, ($verification -join ' + '), [bool]$installed) 'INFO'
    }

    foreach ($tweak in @($Config.tweaks)) {
        Write-LogLine ("Tweak '{0}' ({1}), activo por defecto: {2}" -f $tweak.name, $tweak.type, $tweak.enabled) 'INFO'
    }

    if ($Config.personalization) {
        $modes = @(Get-PersonalizationModes -Config $Config)
        Write-LogLine ("Personalizacion: {0} modo(s), reiniciar Explorer: {1}." -f $modes.Count, $Config.personalization.restartExplorer) 'INFO'
        foreach ($mode in $modes) {
            $targets = @(Get-PersonalizationTargetEntries -Config $Config -Mode $mode)
            Write-LogLine ("Modo '{0}': {1} valor(es) de registro." -f $mode.name, $targets.Count) 'INFO'
        }

        $backup = Read-PersonalizationBackup -Config $Config
        Write-LogLine ("Copia de personalizacion: {0}" -f $backup.path) 'INFO'
        if ($backup.appliedMode) {
            Write-LogLine ("Modo aplicado ahora: {0}." -f $backup.appliedMode) 'INFO'
        }
        $hasLast = [bool]$backup.last
        $hasBaseline = [bool]$backup.baseline
        if ($hasLast -or $hasBaseline) {
            Write-LogLine ("Copias disponibles: last={0}, baseline={1}." -f $hasLast, $hasBaseline) 'INFO'
        }

        foreach ($line in @(Format-PersonalizationStateTable -State (Get-PersonalizationState -Config $Config))) {
            Write-LogLine ("  {0}" -f $line) 'INFO'
        }
    } else {
        Write-LogLine 'La configuracion no tiene el bloque personalization.' 'WARN'
    }

    try {
        $programs = @(Get-InstalledPrograms -Config $Config -Force)
        $managed = @($programs | Where-Object { $_.CatalogId })
        Write-LogLine ("Inventario: {0} programa(s) detectado(s); {1} del catalogo." -f $programs.Count, $managed.Count) 'INFO'

        $multi = @($managed | Group-Object -Property CatalogId | Where-Object { $_.Count -gt 1 })
        foreach ($group in $multi) {
            $versions = @($group.Group | ForEach-Object { $_.RawVersion } | Where-Object { $_ }) -join ', '
            Write-LogLine ("Varias versiones de '{0}': {1}." -f $group.Name, $versions) 'INFO'
        }

        $uninstallable = @($managed | Where-Object { (Resolve-ProgramUninstallPlan -Program $_).Method -ne 'none' })
        Write-LogLine ("Del catalogo con desinstalador conocido: {0}." -f $uninstallable.Count) 'INFO'
    } catch {
        Write-LogLine ("No se pudo leer el inventario: {0}" -f $_.Exception.Message) 'WARN'
    }

    foreach ($shortcut in @($Config.shortcuts)) {
        $resolved = ''
        if ($shortcut.fileId) {
            $file = @($Config.files | Where-Object { $_.id -eq $shortcut.fileId }) | Select-Object -First 1
            if ($file) { $resolved = Resolve-InstalledPath -File $file }
        } elseif ($shortcut.target) {
            $resolved = Resolve-LocalPath $shortcut.target
        }
        Write-LogLine ("Acceso '{0}' -> {1} (existe: {2})" -f $shortcut.name, $resolved, [bool]($resolved -and (Test-Path -LiteralPath $resolved))) 'INFO'
    }

    if (-not $admin) {
        Write-LogLine 'Nota: para instalar es necesario ejecutar como Administrador.' 'WARN'
    }

    Write-LogLine ("SelfTest: {0}" -f $(if ($ok) { 'OK' } else { 'con problemas' })) $(if ($ok) { 'OK' } else { 'WARN' })
    if ($ok) { return 0 }
    return 1
}
