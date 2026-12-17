# ============================================================================
# ElvisLab - Inventario de programas instalados y desinstalacion
# ============================================================================

$script:InventoryCache = $null
$script:InventoryCacheSeconds = 30
$script:InstallJournalPath = ''

# ----------------------------------------------------------------------------
# Journal de instalaciones propias
# ----------------------------------------------------------------------------

function Get-InstallJournalPath {
    if ($script:InstallJournalPath) { return $script:InstallJournalPath }

    $dir = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'ElvisLab'
    try {
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
    } catch {
        $dir = Join-Path $env:TEMP 'ElvisLab'
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
    }
    $script:InstallJournalPath = Join-Path $dir 'installed.json'
    return $script:InstallJournalPath
}

function Read-InstallJournal {
    $path = Get-InstallJournalPath
    if (-not (Test-Path -LiteralPath $path)) { return @() }

    try {
        $raw = [System.IO.File]::ReadAllText($path, $script:Utf8NoBom)
        if ([string]::IsNullOrWhiteSpace($raw)) { return @() }
        $data = $raw | ConvertFrom-Json
        return @($data)
    } catch {
        Write-LogLine "El journal de instalaciones no se pudo leer: $($_.Exception.Message)" 'WARN'
        return @()
    }
}

function Write-InstallJournal {
    param([object[]]$Entries)

    $path = Get-InstallJournalPath
    $list = @($Entries | Where-Object { $null -ne $_ -and $_ -and $_.id })
    try {
        if ($list.Count -eq 0) {
            if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue }
            return
        }
        $json = ConvertTo-Json -InputObject @($list) -Depth 6
        [System.IO.File]::WriteAllText($path, $json, $script:Utf8NoBom)
    } catch {
        Write-LogLine "No se pudo guardar el journal de instalaciones: $($_.Exception.Message)" 'WARN'
    }
}

function Get-InstalledFileVersion {
    param([string]$Path)

    if ([string]::IsNullOrWhiteSpace($Path)) { return '' }
    try {
        $info = [System.Diagnostics.FileVersionInfo]::GetVersionInfo($Path)
        if ($info -and $info.FileVersion) { return ([string]$info.FileVersion).Trim() }
    } catch { }
    return ''
}

function Add-InstallJournalEntry {
    param($File, [string]$Backend = 'direct')

    if ($null -eq $File) { return }

    $installed = Resolve-InstalledPath -File $File
    $version = Get-InstalledFileVersion -Path $installed

    $entries = @(Read-InstallJournal | Where-Object { $_ -and ([string]$_.id).ToLowerInvariant() -ne ([string]$File.id).ToLowerInvariant() })
    $entries += [pscustomobject]@{
        id          = [string]$File.id
        name        = [string]$File.name
        version     = $version
        backend     = $Backend
        wingetId    = [string]$File.wingetId
        installPath = $installed
        installedAt = (Get-Date).ToString('o')
    }
    Write-InstallJournal -Entries $entries
}

function Remove-InstallJournalEntry {
    param([string]$Id)

    if ([string]::IsNullOrWhiteSpace($Id)) { return }
    $key = $Id.ToLowerInvariant()
    $entries = @(Read-InstallJournal | Where-Object { $_ -and ([string]$_.id).ToLowerInvariant() -ne $key })
    Write-InstallJournal -Entries $entries
}

# ----------------------------------------------------------------------------
# Lectura del registro
# ----------------------------------------------------------------------------

function Get-UninstallRegistryEntries {
    $sources = @(
        @{ Path = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall'; Hive = 'HKLM64'; Rank = 0 },
        @{ Path = 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall'; Hive = 'HKLM32'; Rank = 1 },
        @{ Path = 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall'; Hive = 'HKCU'; Rank = 2 }
    )

    $entries = @()

    foreach ($source in $sources) {
        if (-not (Test-Path -LiteralPath $source.Path)) { continue }

        $keys = @()
        try {
            $keys = @(Get-ChildItem -LiteralPath $source.Path -ErrorAction SilentlyContinue)
        } catch {
            continue
        }

        foreach ($key in $keys) {
            $props = $null
            try {
                $props = Get-ItemProperty -LiteralPath $key.PSPath -ErrorAction SilentlyContinue
            } catch {
                continue
            }
            if ($null -eq $props) { continue }

            $displayName = ([string]$props.DisplayName).Trim()
            if ([string]::IsNullOrWhiteSpace($displayName)) { continue }

            # Actualizaciones y componentes ocultos del sistema.
            if ($null -ne $props.SystemComponent -and [int]$props.SystemComponent -eq 1) { continue }
            if (-not [string]::IsNullOrWhiteSpace([string]$props.ParentKeyName)) { continue }
            $releaseType = ([string]$props.ReleaseType).Trim()
            if ($releaseType -match '^(Update|Hotfix|Security Update|ServicePack|Service Pack)$') { continue }

            $uninstallString = ([string]$props.UninstallString).Trim()
            $quietString = ([string]$props.QuietUninstallString).Trim()
            $windowsInstaller = ($null -ne $props.WindowsInstaller -and [int]$props.WindowsInstaller -eq 1)

            if (-not $uninstallString -and -not $quietString -and -not $windowsInstaller) { continue }

            $keyName = [string]$key.PSChildName
            $productCode = ''
            if ($windowsInstaller -and $keyName -match '^\{[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}\}$') {
                $productCode = $keyName.ToUpperInvariant()
            }

            $sizeKb = 0
            if ($null -ne $props.EstimatedSize) {
                try { $sizeKb = [int64]$props.EstimatedSize } catch { $sizeKb = 0 }
            }

            $entries += [pscustomobject]@{
                Key                 = ('{0}|{1}' -f $source.Hive, $keyName)
                Hive                = $source.Hive
                Rank                = [int]$source.Rank
                RegistryPath        = [string]$key.PSPath
                ProductCode         = $productCode
                DisplayName         = $displayName
                RawVersion          = ([string]$props.DisplayVersion).Trim()
                Publisher           = ([string]$props.Publisher).Trim()
                InstallLocation     = ([string]$props.InstallLocation).Trim()
                UninstallString     = $uninstallString
                QuietUninstallString = $quietString
                WindowsInstaller    = $windowsInstaller
                SizeMB              = [math]::Round(($sizeKb / 1024.0), 1)
                InstallDate         = ([string]$props.InstallDate).Trim()
            }
        }
    }

    return $entries
}

# ----------------------------------------------------------------------------
# Correlacion con el catalogo
# ----------------------------------------------------------------------------

function Get-ProgramMatchRule {
    param($File)

    $rule = $null
    if ($File -and $File.uninstall) { $rule = $File.uninstall }
    if (-not $rule -and $File) {
        # Coincidencia por defecto: el nombre del catalogo al inicio del
        # DisplayName y con un limite de palabra ("Git" no debe casar
        # con "GitHub CLI").
        $rule = [pscustomobject]@{
            matchNames     = @(('^' + [regex]::Escape([string]$File.name) + '($|[^\p{L}\p{N}])'))
            matchPublisher = ''
        }
    }
    return $rule
}

function Test-ProgramMatchRule {
    param([string]$DisplayName, [string]$Publisher, $Rule)

    if ($null -eq $Rule) { return $false }

    $patterns = @($Rule.matchNames | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) })
    if ($patterns.Count -gt 0) {
        $matched = $false
        foreach ($pattern in $patterns) {
            try {
                if ($DisplayName -match [string]$pattern) { $matched = $true; break }
            } catch { }
        }
        if (-not $matched) { return $false }
    }

    if (-not [string]::IsNullOrWhiteSpace([string]$Rule.matchPublisher)) {
        if ($Publisher -notmatch [string]$Rule.matchPublisher) { return $false }
    }

    return $true
}

function Test-ProtectedProgram {
    param([string]$DisplayName, [string]$Publisher, [string[]]$Patterns)

    foreach ($pattern in @($Patterns)) {
        if ([string]::IsNullOrWhiteSpace($pattern)) { continue }
        if ($DisplayName -like $pattern) { return $true }
        if ($Publisher -and $Publisher -like $pattern) { return $true }
    }
    return $false
}

function Test-WingetIdVersionMatch {
    param([string]$WingetId, [string]$Version)

    if ([string]::IsNullOrWhiteSpace($WingetId) -or [string]::IsNullOrWhiteSpace($Version)) { return $false }
    if ($WingetId -notmatch '\.(\d+(?:\.\d+)*)$') { return $true }

    $prefix = $Matches[1]
    return ($Version -eq $prefix -or $Version.StartsWith($prefix + '.') -or $Version.StartsWith($prefix + '-'))
}

# ----------------------------------------------------------------------------
# Inventario
# ----------------------------------------------------------------------------

function Get-InstalledPrograms {
    param($Config, [switch]$Force)

    if (-not $Force -and $script:InventoryCache) {
        $age = ((Get-Date) - $script:InventoryCache.At).TotalSeconds
        if ($age -lt $script:InventoryCacheSeconds) { return $script:InventoryCache.Items }
    }

    $options = $null
    if ($Config) { $options = $Config.uninstall }
    $protectPatterns = @()
    if ($options) { $protectPatterns = @($options.protectPatterns) }

    $catalog = @()
    if ($Config) {
        foreach ($file in @($Config.files)) {
            $catalog += [pscustomobject]@{
                File = $file
                Rule = Get-ProgramMatchRule -File $file
            }
        }
    }

    $journalIds = @{}
    foreach ($entry in @(Read-InstallJournal)) {
        if ($entry -and $entry.id) { $journalIds[([string]$entry.id).ToLowerInvariant()] = $entry }
    }

    $entries = @(Get-UninstallRegistryEntries | Sort-Object -Property Rank)
    $programs = @()
    $seen = @{}

    foreach ($entry in $entries) {
        $dedupeKey = ('{0}|{1}|{2}' -f $entry.DisplayName.ToLowerInvariant(), $entry.RawVersion, $entry.Publisher.ToLowerInvariant())
        if ($seen.ContainsKey($dedupeKey)) {
            $existing = $seen[$dedupeKey]
            # Si la entrada conservada no se puede desinstalar y esta si, se sustituye.
            if (-not $existing.UninstallString -and -not $existing.QuietUninstallString -and -not $existing.WindowsInstaller) {
                $programs = @($programs | Where-Object { $_.Key -ne $existing.Key })
                $seen.Remove($dedupeKey)
            } else {
                continue
            }
        }

        $catalogId = ''
        $wingetId = ''
        foreach ($item in $catalog) {
            if (Test-ProgramMatchRule -DisplayName $entry.DisplayName -Publisher $entry.Publisher -Rule $item.Rule) {
                $catalogId = [string]$item.File.id
                if ($item.File.wingetId -and (Test-WingetIdVersionMatch -WingetId ([string]$item.File.wingetId) -Version $entry.RawVersion)) {
                    $wingetId = [string]$item.File.wingetId
                }
                break
            }
        }

        $hasJournal = $false
        if ($catalogId -and $journalIds.ContainsKey($catalogId.ToLowerInvariant())) { $hasJournal = $true }

        $source = if ($entry.WindowsInstaller) { 'MSI' } else { 'Registro' }

        $program = [pscustomobject]@{
            Key                  = $entry.Key
            CatalogId            = $catalogId
            DisplayName          = $entry.DisplayName
            RawVersion           = $entry.RawVersion
            Publisher            = $entry.Publisher
            Source               = $source
            Hive                 = $entry.Hive
            RegistryPath         = $entry.RegistryPath
            ProductCode          = $entry.ProductCode
            WindowsInstaller     = $entry.WindowsInstaller
            UninstallString      = $entry.UninstallString
            QuietUninstallString = $entry.QuietUninstallString
            InstallLocation      = $entry.InstallLocation
            SizeMB               = $entry.SizeMB
            InstallDate          = $entry.InstallDate
            WingetId             = $wingetId
            ManagedByApp         = $hasJournal
            IsProtected          = (Test-ProtectedProgram -DisplayName $entry.DisplayName -Publisher $entry.Publisher -Patterns $protectPatterns)
        }

        $seen[$dedupeKey] = $program
        $programs += $program
    }

    $sorted = @($programs | Sort-Object -Property @{ Expression = { $_.DisplayName.ToLowerInvariant() } }, @{ Expression = { $_.RawVersion }; Descending = $true })

    $script:InventoryCache = [pscustomobject]@{
        At    = Get-Date
        Items = $sorted
    }

    return $sorted
}

function Clear-InventoryCache {
    $script:InventoryCache = $null
}

# ----------------------------------------------------------------------------
# Plan y ejecucion de la desinstalacion
# ----------------------------------------------------------------------------

function Split-UninstallCommandLine {
    param([string]$CommandLine)

    $result = [pscustomobject]@{ FilePath = ''; Arguments = '' }
    if ([string]::IsNullOrWhiteSpace($CommandLine)) { return $result }

    $text = $CommandLine.Trim()
    if ($text.StartsWith('"')) {
        $end = $text.IndexOf('"', 1)
        if ($end -gt 0) {
            $result.FilePath = $text.Substring(1, $end - 1)
            $result.Arguments = $text.Substring($end + 1).Trim()
            return $result
        }
    }

    $space = $text.IndexOf(' ')
    if ($space -gt 0) {
        $result.FilePath = $text.Substring(0, $space)
        $result.Arguments = $text.Substring($space + 1).Trim()
    } else {
        $result.FilePath = $text
    }
    return $result
}

function Resolve-ProgramUninstallPlan {
    param($Program, [switch]$SkipWinget)

    $plan = [pscustomobject]@{
        Method              = 'none'
        FilePath            = ''
        Arguments           = ''
        WingetId            = ''
        ProductCode         = ''
        Version             = ''
        RequiresInteraction = $false
        Hive                = ''
        BlockReason         = ''
    }

    if ($null -eq $Program) { return $plan }
    $plan.Hive = [string]$Program.Hive

    if (-not $SkipWinget -and $Program.WingetId) {
        $plan.Method = 'winget'
        $plan.WingetId = [string]$Program.WingetId
        $plan.Version = [string]$Program.RawVersion
        return $plan
    }

    if ($Program.ProductCode) {
        $plan.Method = 'msi'
        $plan.ProductCode = [string]$Program.ProductCode
        return $plan
    }

    # UninstallString de tipo msiexec: se convierte en desinstalacion silenciosa.
    foreach ($candidate in @($Program.QuietUninstallString, $Program.UninstallString)) {
        if ([string]::IsNullOrWhiteSpace($candidate)) { continue }
        $parsed = Split-UninstallCommandLine -CommandLine $candidate
        if ($parsed.FilePath -match '(?i)msiexec(\.exe)?$') {
            $code = ''
            if ($candidate -match '(?i)\{[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}\}') {
                $code = $Matches[0].ToUpperInvariant()
            }
            if ($code) {
                $plan.Method = 'msi'
                $plan.ProductCode = $code
                return $plan
            }
        }
    }

    if (-not [string]::IsNullOrWhiteSpace($Program.QuietUninstallString)) {
        $parsed = Split-UninstallCommandLine -CommandLine $Program.QuietUninstallString
        $plan.Method = 'exe'
        $plan.FilePath = $parsed.FilePath
        $plan.Arguments = $parsed.Arguments
        return $plan
    }

    if (-not [string]::IsNullOrWhiteSpace($Program.UninstallString)) {
        $parsed = Split-UninstallCommandLine -CommandLine $Program.UninstallString
        $plan.Method = 'exe'
        $plan.FilePath = $parsed.FilePath
        $plan.Arguments = $parsed.Arguments
        $plan.RequiresInteraction = $true
        return $plan
    }

    return $plan
}

function Invoke-UninstallProcess {
    param(
        [string]$FilePath,
        [string]$Arguments,
        [int]$TimeoutSec = 900
    )

    if ([string]::IsNullOrWhiteSpace($FilePath)) { throw 'No hay ejecutable de desinstalacion.' }
    if (-not (Test-Path -LiteralPath $FilePath)) { throw "No se encontro el desinstalador '$FilePath'." }

    $startParams = @{ FilePath = $FilePath; PassThru = $true }
    if (-not [string]::IsNullOrWhiteSpace($Arguments)) { $startParams['ArgumentList'] = $Arguments }

    Write-LogLine ("Ejecutando: {0} {1}" -f $FilePath, $Arguments) 'INFO'

    $process = Start-Process @startParams
    if ($process) { $null = $process.Handle }

    $watch = [System.Diagnostics.Stopwatch]::StartNew()
    $timeout = [Math]::Max(30, $TimeoutSec)

    while (-not $process.HasExited) {
        if (Test-CancelRequested) {
            try { & taskkill.exe /PID $process.Id /T /F 2>$null | Out-Null } catch { }
            if (-not $process.HasExited) { try { $process.Kill() } catch { } }
            try { [void]$process.WaitForExit(5000) } catch { }
            throw (New-Object System.OperationCanceledException('Cancelado por el usuario'))
        }
        if ($watch.Elapsed.TotalSeconds -gt $timeout) {
            try { & taskkill.exe /PID $process.Id /T /F 2>$null | Out-Null } catch { }
            if (-not $process.HasExited) { try { $process.Kill() } catch { } }
            try { [void]$process.WaitForExit(5000) } catch { }
            throw ("El desinstalador supero el tiempo limite de {0} segundos y se detuvo." -f $timeout)
        }
        Start-Sleep -Milliseconds 400
    }

    $process.Refresh()
    return [int]$process.ExitCode
}

function Test-ProgramStillInstalled {
    param($Program)

    if ($null -eq $Program) { return $false }
    if ($Program.RegistryPath) {
        try { return (Test-Path -LiteralPath $Program.RegistryPath) } catch { }
    }
    return $false
}

function Test-UninstallerBlocked {
    # RS-06: no se ejecuta un desinstalador que sea un interprete de scripts ni
    # que viva en una ruta escribible por el usuario (se podria reemplazar).
    param([string]$FilePath)

    if ([string]::IsNullOrWhiteSpace($FilePath)) { return 'sin ejecutable' }

    $name = [System.IO.Path]::GetFileNameWithoutExtension($FilePath).ToLowerInvariant()
    if ($name -in @('cmd', 'powershell', 'pwsh', 'wscript', 'cscript', 'mshta', 'rundll32')) {
        return ("interpretes no permitidos ({0})" -f $name)
    }

    $full = ''
    try { $full = [System.IO.Path]::GetFullPath($FilePath) } catch { return '' }

    $writableRoots = @()
    foreach ($variable in @('%LOCALAPPDATA%', '%TEMP%', '%TMP%')) {
        $value = [Environment]::ExpandEnvironmentVariables($variable)
        if ($value -and (Test-Path -LiteralPath $value)) { $writableRoots += ([System.IO.Path]::GetFullPath($value).TrimEnd('\') + '\') }
    }
    foreach ($root in $writableRoots) {
        if ($full.StartsWith($root, [System.StringComparison]::OrdinalIgnoreCase)) {
            return ("ruta escribible por el usuario ({0})" -f $root)
        }
    }
    return ''
}

function Invoke-UninstallPlan {
    param($Plan, [int]$TimeoutSec = 900)

    # RS-06: guardarrailes antes de ejecutar nada.
    $options = $script:UninstallOptions
    if ($Plan.Hive -eq 'HKCU' -and (Test-IsAdmin) -and -not ($options -and $options.allowHiveUser)) {
        throw ("Se omite '{0}': las entradas de HKCU no se desinstalan desde un proceso elevado (uninstall.allowHiveUser = false)." -f $Plan.WingetId)
    }

    if ($Plan.Method -eq 'exe') {
        $blocked = Test-UninstallerBlocked -FilePath $Plan.FilePath
        if ($blocked) {
            throw ("Desinstalador bloqueado por seguridad: {0} ({1})" -f $Plan.FilePath, $blocked)
        }
    }

    switch ($Plan.Method) {
        'winget' {
            if (-not (Test-WingetAvailable)) { throw 'winget no esta disponible.' }

            $wingetArgs = @(
                'uninstall',
                '--id', $Plan.WingetId,
                '--exact',
                '--silent',
                '--accept-source-agreements',
                '--disable-interactivity'
            )
            # --version con valores no numericos ("< 3.15.2", "1.0 Beta") hace
            # fallar el comando entero; en ese caso basta con --id --exact.
            if ($Plan.Version -match '^[0-9][0-9A-Za-z.+-]*$') { $wingetArgs += @('--version', $Plan.Version) }

            $wingetResult = Invoke-WingetCommand -Arguments $wingetArgs
            if ($wingetResult.ExitCode -eq 0) { return 0 }
            # Sin paquete instalado que winget reconozca: se puede probar el
            # desinstalador del registro antes de darlo por omitido.
            if (@(-1978335135, -1978334963, -1978335212) -contains $wingetResult.ExitCode) { return -1978335212 }
            throw (Get-WingetFailureMessage -Result $wingetResult)
        }
        'msi' {
            if ([string]::IsNullOrWhiteSpace($Plan.ProductCode)) { throw 'No se pudo determinar el codigo de producto MSI.' }
            $msiexec = Join-Path $env:SystemRoot 'System32\msiexec.exe'
            return (Invoke-UninstallProcess -FilePath $msiexec -Arguments ('/x {0} /qn /norestart' -f $Plan.ProductCode) -TimeoutSec $TimeoutSec)
        }
        'exe' {
            return (Invoke-UninstallProcess -FilePath $Plan.FilePath -Arguments $Plan.Arguments -TimeoutSec $TimeoutSec)
        }
    }

    throw 'Metodo de desinstalacion no soportado.'
}

function Invoke-ProgramUninstall {
    param(
        $Program,
        [int]$TimeoutSec = 900,
        [switch]$AllowInteractive
    )

    $result = [pscustomobject]@{
        Status  = 'error'
        Message = ''
        Method  = 'none'
    }

    if ($null -eq $Program) {
        $result.Message = 'Programa no encontrado.'
        return $result
    }

    if ($Program.IsProtected) {
        $result.Status = 'skipped'
        $result.Message = 'Protegido por configuracion.'
        return $result
    }

    # Plan principal y, si winget falla, el desinstalador del registro.
    $plans = @(Resolve-ProgramUninstallPlan -Program $Program)
    if ($plans[0].Method -eq 'winget') {
        $plans += @(Resolve-ProgramUninstallPlan -Program $Program -SkipWinget)
    }
    $plans = @($plans | Where-Object { $_.Method -ne 'none' })

    if ($plans.Count -eq 0) {
        $result.Status = 'skipped'
        $result.Message = 'Sin desinstalador conocido.'
        return $result
    }

    $lastError = ''
    foreach ($plan in $plans) {
        if ($plan.RequiresInteraction -and -not $AllowInteractive) {
            $result.Status = 'skipped'
            $result.Message = 'Requiere asistente interactivo.'
            return $result
        }

        $result.Method = $plan.Method

        $exitCode = $null
        try {
            $exitCode = Invoke-UninstallPlan -Plan $plan -TimeoutSec $TimeoutSec
        } catch [System.OperationCanceledException] {
            throw
        } catch {
            $lastError = $_.Exception.Message
            if ($plan.Method -eq 'winget' -and $plans.Count -gt 1) {
                Write-LogLine ("winget no pudo desinstalar '{0}': {1}. Se prueba el desinstalador del registro." -f $Program.DisplayName, $lastError) 'WARN'
                continue
            }
            throw
        }

        # winget no reconoce el paquete como instalado.
        if ($exitCode -eq -1978335212) {
            $lastError = 'winget no encontro el paquete instalado.'
            if ($plan.Method -eq 'winget' -and $plans.Count -gt 1) {
                Write-LogLine ("winget no encontro '{0}' instalado; se prueba el desinstalador del registro." -f $Program.DisplayName) 'WARN'
                continue
            }
            $result.Status = 'skipped'
            $result.Message = 'Ya no estaba instalado.'
            return $result
        }

        # 1605/1614: el producto ya no estaba instalado.
        if (@(1605, 1614) -contains $exitCode) {
            $result.Status = 'skipped'
            $result.Message = 'Ya no estaba instalado.'
            return $result
        }

        if (@(0, 3010, 1641) -notcontains $exitCode) {
            $lastError = ("El desinstalador termino con codigo {0}." -f $exitCode)
            if ($plan.Method -eq 'winget' -and $plans.Count -gt 1) {
                Write-LogLine ("winget termino con codigo {0}; se prueba el desinstalador del registro." -f $exitCode) 'WARN'
                continue
            }
            throw $lastError
        }

        Clear-InventoryCache

        if (Test-ProgramStillInstalled -Program $Program) {
            $result.Status = 'warn'
            $result.Message = 'El desinstalador termino pero la entrada sigue en el registro.'
            return $result
        }

        if ($Program.CatalogId) { Remove-InstallJournalEntry -Id $Program.CatalogId }

        $result.Status = 'uninstalled'
        $result.Message = 'Desinstalado'
        return $result
    }

    $result.Status = 'error'
    $result.Message = if ($lastError) { $lastError } else { 'No se pudo desinstalar el programa.' }
    return $result
}

function Format-InstalledProgramTable {
    param([object[]]$Programs)

    $lines = @()
    $header = '{0,-46} {1,-14} {2,-10} {3}' -f 'Programa', 'Version', 'Origen', 'ElvisLab'
    $lines += $header
    $lines += ('-' * $header.Length)
    foreach ($program in @($Programs)) {
        $managed = if ($program.ManagedByApp) { 'si' } else { '' }
        $name = [string]$program.DisplayName
        if ($name.Length -gt 46) { $name = $name.Substring(0, 43) + '...' }
        $version = if ($program.RawVersion) { [string]$program.RawVersion } else { '-' }
        $lines += ('{0,-46} {1,-14} {2,-10} {3}' -f $name, $version, $program.Source, $managed)
    }
    return $lines
}
