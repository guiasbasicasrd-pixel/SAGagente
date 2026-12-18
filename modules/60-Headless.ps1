# ============================================================================
# ElvisLab - Modo desatendido y progreso de trabajos
# ============================================================================

function Write-ProgressState {
    if ($null -eq $script:Progress) { return }
    # RO-10: el identificador viaja en cada escritura del progreso, no solo al
    # terminar, para que la interfaz pueda correlacionar con el registro.
    try { $script:Progress.runId = [string]$script:RunId } catch { }
    if (-not [string]::IsNullOrWhiteSpace($script:ProgressFile)) {
        try {
            $script:Progress.items = @($script:ProgressItems.Values)
            $json = $script:Progress | ConvertTo-Json -Depth 6
            $tempFile = "$($script:ProgressFile).tmp"
            [System.IO.File]::WriteAllText($tempFile, $json, $script:Utf8NoBom)
            Move-Item -LiteralPath $tempFile -Destination $script:ProgressFile -Force
        } catch { }
    }
}

function Initialize-Progress {
    param($Files)

    $script:ProgressItems = [ordered]@{}
    foreach ($file in @($Files)) {
        $script:ProgressItems[$file.id] = [ordered]@{
            id      = $file.id
            name    = $file.name
            status  = 'pending'
            message = ''
        }
    }

    $script:Progress = [ordered]@{
        percent   = 0
        status    = 'Iniciando...'
        current   = ''
        done      = $false
        success   = $true
        cancelled = $false
        startedAt = (Get-Date).ToString('o')
        items     = @()
    }
    Write-ProgressState
}

function Set-ProgressItem {
    param([string]$Id, [string]$Status, [string]$Message)

    if (-not $script:ProgressItems.Contains($Id)) { return }
    $script:ProgressItems[$Id].status = $Status
    $script:ProgressItems[$Id].message = $Message
    Write-ProgressState
}

function Update-DownloadProgress {
    param([double]$Fraction, [string]$Name)

    if ($script:HeadlessTotal -le 0) { return }
    $index = [int]$script:HeadlessIndex
    $percent = [int](100 * (($index - 1 + $Fraction) / $script:HeadlessTotal))
    if ($percent -lt 0) { $percent = 0 }
    if ($percent -gt 100) { $percent = 100 }

    if ($percent -ne $script:LastProgressPercent) {
        $script:LastProgressPercent = $percent
        $script:Progress.percent = $percent
        $script:Progress.status = "Descargando {0}... {1}%" -f $Name, [int]($Fraction * 100)
        Write-ProgressState
    }
}

function Resolve-CatalogFile {
    # Resuelve un id contra el catalogo propio y, si no esta, contra el listado
    # de desarrolladores (que se convierte en un objeto solo-winget).
    param($Config, [string]$Id)

    if ([string]::IsNullOrWhiteSpace($Id)) { return $null }
    $key = $Id.ToLowerInvariant()

    foreach ($file in @($Config.files)) {
        if (([string]$file.id).ToLowerInvariant() -eq $key) { return $file }
    }

    foreach ($entry in @($Config.devCatalog)) {
        if (([string]$entry.id).ToLowerInvariant() -eq $key) { return (ConvertTo-WingetFile -Entry $entry) }
    }

    return $null
}

function Get-FilesForRun {
    param($Config, [string[]]$Ids = @())

    $idList = @($Ids | ForEach-Object { ([string]$_ -split ',') } | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    if ($idList.Count -eq 0) { return @($Config.files) }

    $result = @()
    foreach ($id in $idList) {
        $file = Resolve-CatalogFile -Config $Config -Id $id
        if ($file) {
            $result += $file
        } else {
            Write-LogLine "Programa desconocido en -Install: $id" 'WARN'
        }
    }
    return $result
}

function Get-UnknownRequestedIds {
    # Valida -Install/-Tweaks antes de hacer nada: un id mal escrito no debe
    # terminar en "exit 0" sin haber instalado/aplicado nada.
    param($Config, [string[]]$Ids = @(), [string[]]$TweakIds = @(), [switch]$NoneTweaks)

    $unknown = @()

    $list = @($Ids | ForEach-Object { ([string]$_ -split ',') } | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    if ($list.Count -gt 0) {
        foreach ($id in $list) {
            # Incluye el listado de desarrolladores: sus ids tambien son validos.
            if (-not (Resolve-CatalogFile -Config $Config -Id $id)) { $unknown += "programa '$id'" }
        }
    }

    if (-not $NoneTweaks) {
        $list = @($TweakIds | ForEach-Object { ([string]$_ -split ',') } | ForEach-Object { $_.Trim() } | Where-Object { $_ })
        if ($list.Count -gt 0) {
            $known = @{}
            foreach ($tweak in @($Config.tweaks)) { $known[([string]$tweak.id).ToLowerInvariant()] = $true }
            foreach ($id in $list) {
                if (-not $known.ContainsKey($id.ToLowerInvariant())) { $unknown += "tweak '$id'" }
            }
        }
    }

    return $unknown
}

function Get-TweaksForRun {
    param($Config, [string[]]$Ids = @(), [switch]$None)

    if ($None) { return @() }

    $idList = @($Ids | ForEach-Object { ([string]$_ -split ',') } | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    if ($idList.Count -eq 0) {
        return @($Config.tweaks | Where-Object { $_.enabled })
    }

    $map = @{}
    foreach ($tweak in @($Config.tweaks)) { $map[$tweak.id.ToLowerInvariant()] = $tweak }

    $result = @()
    foreach ($id in $idList) {
        $key = $id.ToLowerInvariant()
        if ($map.ContainsKey($key)) {
            $result += $map[$key]
        } else {
            Write-LogLine "Tweak desconocido en -Tweaks: $id" 'WARN'
        }
    }
    return $result
}

function Initialize-HeadlessContext {
    $script:ProgressFile = if ($ProgressFile) { Resolve-LocalPath $ProgressFile } else { '' }
    $script:CancelFile = if ($CancelFile) { Resolve-LocalPath $CancelFile } else { '' }
    $script:HeadlessTotal = 0
    $script:HeadlessIndex = 0
    $script:LastProgressPercent = -1

    # RO-10: identificador de operacion. La GUI ya crea 'run_<guid>' para el
    # proceso hijo; en consola se genera uno.
    $script:RunId = 'run_' + [guid]::NewGuid().ToString('N').Substring(0, 8)
    if ($script:ProgressFile) {
        try {
            # La GUI ya crea una carpeta 'run_<guid>' para el proceso hijo; se
            # reutiliza ese identificador para correlacionar con el registro.
            $parent = Split-Path -Parent $script:ProgressFile
            $leaf = Split-Path -Leaf $parent
            if ($leaf -like 'run_*') { $script:RunId = $leaf }
        } catch { }
    }
    $script:RunStartedAt = Get-Date
    Write-LogLine ("Operacion {0} iniciada ({1})." -f $script:RunId, (Get-Date -Format 'yyyy-MM-dd HH:mm:ss')) 'INFO'
}

function Complete-HeadlessRun {
    param(
        [bool]$Success,
        [string]$Status,
        [int]$ExitCode,
        [switch]$Cancelled
    )

    # RO-10: se registra resultado y duracion de la operacion.
    $elapsed = ''
    if ($script:RunStartedAt) {
        $seconds = [int]((Get-Date) - $script:RunStartedAt).TotalSeconds
        $elapsed = " en ${seconds}s"
    }
    $level = if ($Success) { 'OK' } else { 'ERROR' }
    Write-LogLine ("Operacion {0} terminada{1}: {2} (codigo {3})." -f $script:RunId, $elapsed, $Status, $ExitCode) $level

    if ($Cancelled) { $script:Progress.cancelled = $true }
    $script:Progress.success = $Success
    if ($Success) { $script:Progress.percent = 100 }
    $script:Progress.status = $Status
    $script:Progress.runId = $script:RunId
    $script:Progress.done = $true
    Write-ProgressState
    return $ExitCode
}

function Invoke-ApplyTweaksMain {
    param($Config)

    $selectedTweaks = @(Get-TweaksForRun -Config $Config -Ids $Tweaks -None:$NoTweaks)
    Initialize-Progress -Files @()

    if ($selectedTweaks.Count -eq 0) {
        Write-LogLine 'No hay ajustes seleccionados.' 'WARN'
        return (Complete-HeadlessRun -Success $true -Status 'No hay ajustes seleccionados.' -ExitCode 0)
    }

    Write-LogLine ("Aplicando {0} ajuste(s)..." -f $selectedTweaks.Count) 'INFO'
    if ($DryRun) {
        Write-LogLine 'DryRun: no se aplican ajustes.' 'WARN'
        return (Complete-HeadlessRun -Success $true -Status 'DryRun: ajustes omitidos.' -ExitCode 0)
    }
    $ordered = @(@($selectedTweaks | Where-Object { $_.type -eq 'restorepoint' }) + @($selectedTweaks | Where-Object { $_.type -ne 'restorepoint' }))

    $applied = 0
    $failed = $false
    $cancelled = $false
    $index = 0

    foreach ($tweak in $ordered) {
        if (Test-CancelRequested) { $cancelled = $true; break }

        $index++
        $script:Progress.percent = [int](100 * ($index - 1) / [Math]::Max(1, $ordered.Count))
        $script:Progress.status = "Aplicando: $($tweak.name)..."
        Write-ProgressState

        try {
            Invoke-Tweak -Tweak $tweak
            $applied++
        } catch {
            $failed = $true
            Write-LogLine "ERROR al aplicar '$($tweak.name)': $($_.Exception.Message)" 'ERROR'
        }
    }

    $script:Progress.percent = [int](100 * $index / [Math]::Max(1, $ordered.Count))
    Write-ProgressState

    if ($cancelled) {
        Write-LogLine 'Aplicacion de ajustes cancelada.' 'WARN'
        return (Complete-HeadlessRun -Success $false -Status 'Cancelado por el usuario.' -ExitCode 3 -Cancelled)
    }
    if ($failed) {
        Write-LogLine 'La aplicacion de ajustes termino con errores.' 'ERROR'
        return (Complete-HeadlessRun -Success $false -Status 'Ajustes aplicados con errores.' -ExitCode 2)
    }

    Write-LogLine ("Ajustes aplicados: {0}." -f $applied) 'OK'
    return (Complete-HeadlessRun -Success $true -Status ("Ajustes aplicados: {0}." -f $applied) -ExitCode 0)
}

function Invoke-UndoTweaksMain {
    param($Config)

    $selectedTweaks = @(Get-TweaksForRun -Config $Config -Ids $Tweaks -None:$NoTweaks)
    Initialize-Progress -Files @()

    if ($selectedTweaks.Count -eq 0) {
        Write-LogLine 'No hay ajustes seleccionados para deshacer.' 'WARN'
        return (Complete-HeadlessRun -Success $true -Status 'No hay ajustes seleccionados.' -ExitCode 0)
    }

    $undoable = @($selectedTweaks | Where-Object { $_.type -ne 'restorepoint' })
    if ($undoable.Count -ne $selectedTweaks.Count) {
        Write-LogLine 'Los puntos de restauracion no se pueden deshacer desde aqui.' 'WARN'
    }
    if ($undoable.Count -eq 0) {
        return (Complete-HeadlessRun -Success $true -Status 'No hay ajustes reversibles seleccionados.' -ExitCode 0)
    }

    if ($DryRun) {
        Write-LogLine 'DryRun: no se deshacen ajustes.' 'WARN'
        return (Complete-HeadlessRun -Success $true -Status 'DryRun: restauracion omitida.' -ExitCode 0)
    }

    [array]::Reverse($undoable)

    $undone = 0
    $skipped = 0
    $failed = $false
    $cancelled = $false
    $index = 0

    foreach ($tweak in $undoable) {
        if (Test-CancelRequested) { $cancelled = $true; break }

        $index++
        $script:Progress.percent = [int](100 * ($index - 1) / [Math]::Max(1, $undoable.Count))
        $script:Progress.status = "Restaurando: $($tweak.name)..."
        Write-ProgressState

        try {
            $changed = Invoke-UndoTweak -Tweak $tweak
            if ($changed) { $undone++ } else { $skipped++ }
        } catch {
            $failed = $true
            Write-LogLine "ERROR al deshacer '$($tweak.name)': $($_.Exception.Message)" 'ERROR'
        }
    }

    $script:Progress.percent = [int](100 * $index / [Math]::Max(1, $undoable.Count))
    Write-ProgressState

    if ($cancelled) {
        Write-LogLine 'Restauracion de ajustes cancelada.' 'WARN'
        return (Complete-HeadlessRun -Success $false -Status 'Cancelado por el usuario.' -ExitCode 3 -Cancelled)
    }
    if ($failed) {
        Write-LogLine 'La restauracion termino con errores.' 'ERROR'
        return (Complete-HeadlessRun -Success $false -Status 'Ajustes restaurados con errores.' -ExitCode 2)
    }

    $status = "Ajustes restaurados: $undone; sin cambios: $skipped."
    Write-LogLine $status 'OK'
    return (Complete-HeadlessRun -Success $true -Status $status -ExitCode 0)
}

function Invoke-UpgradeMain {
    param($Config)

    $selectedFiles = @(Get-FilesForRun -Config $Config -Ids $Install)
    Initialize-Progress -Files $selectedFiles

    if (-not (Test-WingetAvailable)) {
        Write-LogLine 'winget no esta disponible; no se pueden actualizar aplicaciones.' 'ERROR'
        return (Complete-HeadlessRun -Success $false -Status 'winget no esta disponible.' -ExitCode 2)
    }

    if ($selectedFiles.Count -eq 0) {
        Write-LogLine 'No hay programas seleccionados para actualizar.' 'WARN'
        return (Complete-HeadlessRun -Success $true -Status 'No hay programas seleccionados.' -ExitCode 0)
    }

    Write-LogLine ("Actualizando {0} programa(s) con winget..." -f $selectedFiles.Count) 'INFO'
    if ($DryRun) {
        Write-LogLine 'DryRun: no se actualizan programas.' 'WARN'
        return (Complete-HeadlessRun -Success $true -Status 'DryRun: actualizaciones omitidas.' -ExitCode 0)
    }

    $updated = 0
    $uptodate = 0
    $skipped = 0
    $failed = $false
    $cancelled = $false
    $index = 0

    foreach ($file in $selectedFiles) {
        if (Test-CancelRequested) { $cancelled = $true; break }

        $index++
        $script:HeadlessTotal = $selectedFiles.Count
        $script:HeadlessIndex = $index
        $script:Progress.current = $file.id
        $script:Progress.status = "Actualizando $($file.name)..."
        Set-ProgressItem -Id $file.id -Status 'upgrading' -Message ''

        if (-not $file.wingetId) {
            $skipped++
            Set-ProgressItem -Id $file.id -Status 'skipped' -Message 'Sin wingetId'
            Write-LogLine "Se omite $($file.name): no tiene wingetId configurado." 'WARN'
            $script:Progress.percent = [int](100 * $index / [Math]::Max(1, $selectedFiles.Count))
            Write-ProgressState
            continue
        }

        try {
            $result = Invoke-WingetUpgradeFile -File $file
            switch ($result) {
                'updated' {
                    $updated++
                    Set-ProgressItem -Id $file.id -Status 'updated' -Message 'Actualizado'
                    Write-LogLine "OK: $($file.name) actualizado." 'OK'
                }
                'uptodate' {
                    $uptodate++
                    Set-ProgressItem -Id $file.id -Status 'uptodate' -Message 'Al dia'
                    Write-LogLine "OK: $($file.name) ya esta al dia." 'OK'
                }
                'skipped' {
                    $skipped++
                    Set-ProgressItem -Id $file.id -Status 'skipped' -Message 'No instalado'
                    Write-LogLine "Se omite $($file.name): winget no lo tiene instalado." 'WARN'
                }
                'unsupported' {
                    $skipped++
                    Set-ProgressItem -Id $file.id -Status 'skipped' -Message 'Requiere reinstalacion'
                    Write-LogLine "Se omite $($file.name): winget no puede actualizarlo porque la tecnologia de instalacion cambio; desinstala e instala de nuevo." 'WARN'
                }
            }
        } catch {
            $failed = $true
            Set-ProgressItem -Id $file.id -Status 'error' -Message $_.Exception.Message
            Write-LogLine "ERROR al actualizar $($file.name): $($_.Exception.Message)" 'ERROR'
        }

        $script:Progress.percent = [int](100 * $index / [Math]::Max(1, $selectedFiles.Count))
        Write-ProgressState
    }

    if ($cancelled) {
        Write-LogLine 'Actualizacion cancelada.' 'WARN'
        return (Complete-HeadlessRun -Success $false -Status 'Cancelado por el usuario.' -ExitCode 3 -Cancelled)
    }
    if ($failed) {
        Write-LogLine 'La actualizacion termino con errores.' 'ERROR'
        return (Complete-HeadlessRun -Success $false -Status 'Actualizacion con errores.' -ExitCode 2)
    }

    $status = "Actualizaciones: $updated actualizado(s), $uptodate al dia, $skipped omitido(s)."
    Write-LogLine $status 'OK'
    return (Complete-HeadlessRun -Success $true -Status $status -ExitCode 0)
}

function Invoke-UninstallMain {
    param($Config)

    $selectedFiles = @(Get-FilesForRun -Config $Config -Ids $Install)
    Initialize-Progress -Files $selectedFiles

    if (-not (Test-WingetAvailable)) {
        Write-LogLine 'winget no esta disponible; no se pueden desinstalar aplicaciones.' 'ERROR'
        return (Complete-HeadlessRun -Success $false -Status 'winget no esta disponible.' -ExitCode 2)
    }

    if ($selectedFiles.Count -eq 0) {
        Write-LogLine 'No hay programas seleccionados para desinstalar.' 'WARN'
        return (Complete-HeadlessRun -Success $true -Status 'No hay programas seleccionados.' -ExitCode 0)
    }

    Write-LogLine ("Desinstalando {0} programa(s) con winget..." -f $selectedFiles.Count) 'INFO'
    if ($DryRun) {
        Write-LogLine 'DryRun: no se desinstalan programas.' 'WARN'
        return (Complete-HeadlessRun -Success $true -Status 'DryRun: desinstalacion omitida.' -ExitCode 0)
    }

    $uninstalled = 0
    $skipped = 0
    $failed = $false
    $cancelled = $false
    $index = 0

    foreach ($file in $selectedFiles) {
        if (Test-CancelRequested) { $cancelled = $true; break }

        $index++
        $script:HeadlessTotal = $selectedFiles.Count
        $script:HeadlessIndex = $index
        $script:Progress.current = $file.id
        $script:Progress.status = "Desinstalando $($file.name)..."
        Set-ProgressItem -Id $file.id -Status 'uninstalling' -Message ''

        try {
            $done = Invoke-WingetUninstallFile -File $file
            if ($done) {
                $uninstalled++
                Set-ProgressItem -Id $file.id -Status 'uninstalled' -Message 'Desinstalado'
                Write-LogLine "OK: $($file.name) desinstalado." 'OK'
            } else {
                $skipped++
                Set-ProgressItem -Id $file.id -Status 'skipped' -Message 'No encontrado'
            }
        } catch {
            $failed = $true
            Set-ProgressItem -Id $file.id -Status 'error' -Message $_.Exception.Message
            Write-LogLine "ERROR al desinstalar $($file.name): $($_.Exception.Message)" 'ERROR'
        }

        $script:Progress.percent = [int](100 * $index / [Math]::Max(1, $selectedFiles.Count))
        Write-ProgressState
    }

    if ($cancelled) {
        Write-LogLine 'Desinstalacion cancelada.' 'WARN'
        return (Complete-HeadlessRun -Success $false -Status 'Cancelado por el usuario.' -ExitCode 3 -Cancelled)
    }
    if ($failed) {
        Write-LogLine 'La desinstalacion termino con errores.' 'ERROR'
        return (Complete-HeadlessRun -Success $false -Status 'Desinstalacion con errores.' -ExitCode 2)
    }

    $status = "Desinstalados: $uninstalled; omitidos: $skipped."
    Write-LogLine $status 'OK'
    return (Complete-HeadlessRun -Success $true -Status $status -ExitCode 0)
}

function Resolve-UninstallTargets {
    param($Config)

    $programs = @(Get-InstalledPrograms -Config $Config -Force)

    $keys = @()
    if (-not [string]::IsNullOrWhiteSpace($InstalledIdsFile)) {
        $path = Resolve-LocalPath $InstalledIdsFile
        if (-not (Test-Path -LiteralPath $path)) { throw "No se encontro el archivo de seleccion: $path" }
        try {
            $data = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
            $keys = @($data | ForEach-Object { [string]$_ } | Where-Object { $_ })
        } catch {
            throw "El archivo de seleccion no es un JSON valido: $($_.Exception.Message)"
        }
    }

    if ($keys.Count -gt 0) {
        $set = @{}
        foreach ($key in $keys) { $set[$key] = $true }
        $selected = @($programs | Where-Object { $set.ContainsKey($_.Key) })
        if ($selected.Count -ne $keys.Count) {
            Write-LogLine ("Se seleccionaron {0} elemento(s) y el inventario reconoce {1}." -f $keys.Count, $selected.Count) 'WARN'
        }
        return $selected
    }

    $patterns = @($Match | ForEach-Object { ([string]$_ -split ',') } | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    if ($patterns.Count -gt 0) {
        return @($programs | Where-Object {
            $hit = $false
            foreach ($pattern in $patterns) {
                if ($_.DisplayName -like ('*{0}*' -f $pattern)) { $hit = $true; break }
                if ($_.CatalogId -and $_.CatalogId -eq $pattern.ToLowerInvariant()) { $hit = $true; break }
            }
            $hit
        })
    }

    return @()
}

function Invoke-ListInstalledMain {
    param($Config)

    $programs = @(Get-InstalledPrograms -Config $Config -Force)
    Write-LogLine ("Inventario: {0} programa(s) instalado(s)." -f $programs.Count) 'OK'

    foreach ($line in @(Format-InstalledProgramTable -Programs $programs)) {
        Write-DisplayLine $line
    }

    $managed = @($programs | Where-Object { $_.CatalogId })
    if ($managed.Count -gt 0) {
        Write-LogLine ("Reconocidos por el catalogo: {0}." -f $managed.Count) 'INFO'
    }

    $duplicates = @($programs | Where-Object { $_.CatalogId } | Group-Object -Property CatalogId | Where-Object { $_.Count -gt 1 })
    foreach ($group in $duplicates) {
        $versions = @($group.Group | ForEach-Object { $_.RawVersion } | Where-Object { $_ }) -join ', '
        Write-LogLine ("Varias versiones de '{0}': {1}." -f $group.Name, $versions) 'INFO'
    }

    return 0
}

function Invoke-UninstallInstalledMain {
    param($Config)

    $targets = @(Resolve-UninstallTargets -Config $Config)
    if ($targets.Count -eq 0) {
        Write-LogLine 'No hay programas que coincidan con la seleccion. Usa -Match o -InstalledIdsFile.' 'ERROR'
        return 2
    }

    $items = @($targets | ForEach-Object {
        [pscustomobject]@{
            id   = $_.Key
            name = ('{0} {1}' -f $_.DisplayName, $_.RawVersion).Trim()
        }
    })
    Initialize-Progress -Files $items

    Write-LogLine ("Desinstalando {0} programa(s) instalado(s)..." -f $targets.Count) 'INFO'
    foreach ($target in $targets) {
        Write-LogLine ("- {0} {1} [{2}]" -f $target.DisplayName, $target.RawVersion, (Resolve-ProgramUninstallPlan -Program $target).Method) 'INFO'
    }

    if ($DryRun) {
        Write-LogLine 'DryRun: no se desinstala nada.' 'WARN'
        return (Complete-HeadlessRun -Success $true -Status 'DryRun: desinstalacion omitida.' -ExitCode 0)
    }

    $mode = 'never'
    if ($Config.uninstall) { $mode = [string]$Config.uninstall.createRestorePoint }
    if ($mode -eq 'always' -or ($mode -eq 'auto' -and $targets.Count -ge 2)) {
        try {
            Invoke-RestorePointTweak -Tweak ([pscustomobject]@{ name = ('Desinstalacion de {0} programa(s)' -f $targets.Count) })
        } catch {
            Write-LogLine "No se pudo crear el punto de restauracion: $($_.Exception.Message)" 'WARN'
        }
    }

    $allowInteractive = $false
    if ($Config.uninstall) { $allowInteractive = [bool]$Config.uninstall.allowInteractiveFallback }

    $script:HeadlessTotal = $targets.Count
    $uninstalled = 0
    $skipped = 0
    $warned = 0
    $failed = $false
    $cancelled = $false
    $index = 0

    foreach ($target in $targets) {
        if (Test-CancelRequested) { $cancelled = $true; break }

        $index++
        $script:HeadlessIndex = $index
        $script:Progress.current = $target.Key
        $script:Progress.status = "Desinstalando $($target.DisplayName)..."
        Set-ProgressItem -Id $target.Key -Status 'uninstalling' -Message ''
        Write-ProgressState

        try {
            $result = Invoke-ProgramUninstall -Program $target -AllowInteractive:$allowInteractive
            switch ($result.Status) {
                'uninstalled' {
                    $uninstalled++
                    Set-ProgressItem -Id $target.Key -Status 'uninstalled' -Message 'Desinstalado'
                    Write-LogLine "OK: $($target.DisplayName) $($target.RawVersion) desinstalado." 'OK'
                }
                'warn' {
                    $warned++
                    Set-ProgressItem -Id $target.Key -Status 'warn' -Message $result.Message
                    Write-LogLine "ADVERTENCIA: $($target.DisplayName): $($result.Message)" 'WARN'
                }
                'skipped' {
                    $skipped++
                    Set-ProgressItem -Id $target.Key -Status 'skipped' -Message $result.Message
                    Write-LogLine "Se omite $($target.DisplayName): $($result.Message)" 'WARN'
                }
                default {
                    $failed = $true
                    $detail = if ($result.Message) { $result.Message } else { 'Error' }
                    Set-ProgressItem -Id $target.Key -Status 'error' -Message $detail
                    Write-LogLine "ERROR al desinstalar $($target.DisplayName): $detail" 'ERROR'
                }
            }
        } catch [System.OperationCanceledException] {
            $cancelled = $true
            Set-ProgressItem -Id $target.Key -Status 'cancelled' -Message 'Cancelado'
            break
        } catch {
            if (Test-CancelRequested) {
                $cancelled = $true
                Set-ProgressItem -Id $target.Key -Status 'cancelled' -Message 'Cancelado'
                break
            }
            $failed = $true
            Set-ProgressItem -Id $target.Key -Status 'error' -Message $_.Exception.Message
            Write-LogLine "ERROR al desinstalar $($target.DisplayName): $($_.Exception.Message)" 'ERROR'
        }

        $script:Progress.percent = [int](100 * $index / [Math]::Max(1, $targets.Count))
        Write-ProgressState
    }

    Clear-InventoryCache

    if ($cancelled) {
        Write-LogLine 'Desinstalacion cancelada.' 'WARN'
        return (Complete-HeadlessRun -Success $false -Status 'Cancelado por el usuario.' -ExitCode 3 -Cancelled)
    }
    if ($failed) {
        Write-LogLine 'La desinstalacion termino con errores.' 'ERROR'
        return (Complete-HeadlessRun -Success $false -Status 'Desinstalacion con errores.' -ExitCode 2)
    }

    $status = "Desinstalados: $uninstalled; omitidos: $skipped; avisos: $warned."
    Write-LogLine $status 'OK'
    return (Complete-HeadlessRun -Success $true -Status $status -ExitCode 0)
}

function Invoke-ListPersonalizationMain {
    param($Config)

    $modes = @(Get-PersonalizationModes -Config $Config)
    if ($modes.Count -eq 0) {
        Write-LogLine 'La configuracion no tiene modos de personalizacion.' 'WARN'
        return 0
    }

    Write-LogLine ("Modos de personalizacion: {0}." -f $modes.Count) 'OK'
    foreach ($mode in $modes) {
        Write-DisplayLine ('{0,-12} {1,-28} {2} valor(es)' -f $mode.id, $mode.name, @($mode.values).Count)
    }

    Write-DisplayLine ''
    Write-LogLine 'Estado actual de Windows:' 'INFO'
    foreach ($line in @(Format-PersonalizationStateTable -State (Get-PersonalizationState -Config $Config))) {
        Write-DisplayLine $line
    }

    $backup = Read-PersonalizationBackup -Config $Config
    Write-LogLine ("Copia de personalizacion: {0}" -f $backup.path) 'INFO'
    if ($backup.last) {
        Write-LogLine ("Hay una copia 'last' del {0} (modo previo: '{1}')." -f $backup.last.capturedAt, $backup.last.fromMode) 'INFO'
    }
    if ($backup.baseline) {
        Write-LogLine ("Copia 'baseline' capturada el {0}." -f $backup.baseline.capturedAt) 'INFO'
    }

    return 0
}

function Get-PersonalizationRestartMode {
    param($Config)

    if ($Config -and $Config.personalization -and $Config.personalization.restartExplorer) {
        return [string]$Config.personalization.restartExplorer
    }
    return 'ask'
}

function Complete-PersonalizationRefresh {
    param($Config)

    $mode = Get-PersonalizationRestartMode -Config $Config
    if ($RestartExplorer -or $mode -eq 'always') {
        [void](Restart-ExplorerShell)
    } elseif ($mode -eq 'ask') {
        Write-LogLine 'Los cambios se ven al reiniciar Explorer (la interfaz puede hacerlo) o al cerrar sesion.' 'WARN'
    }
}

function Invoke-PersonalizationMain {
    param($Config)

    $mode = Get-PersonalizationMode -Config $Config -Id ([string]$Personalization)
    if ($null -eq $mode) {
        $valid = (@(Get-PersonalizationModes -Config $Config) | ForEach-Object { $_.id }) -join ', '
        Write-LogLine ("Modo de personalizacion desconocido: '{0}'. Validos: {1}" -f $Personalization, $valid) 'ERROR'
        Initialize-Progress -Files @()
        return (Complete-HeadlessRun -Success $false -Status 'Modo de personalizacion desconocido.' -ExitCode 2)
    }

    Initialize-Progress -Files @()
    Write-LogLine ("Aplicando modo de personalizacion '{0}' ({1})." -f $mode.name, $mode.id) 'INFO'

    if ($DryRun) {
        $dry = Invoke-PersonalizationApply -Config $Config -ModeId $mode.id -DryRun
        return (Complete-HeadlessRun -Success $true -Status ("DryRun: {0} valor(es) cambiarian." -f $dry.Changed) -ExitCode 0)
    }

    if ($Config.personalization -and $Config.personalization.createRestorePoint) {
        try {
            Invoke-RestorePointTweak -Tweak ([pscustomobject]@{ name = ("Personalizacion: {0}" -f $mode.name) })
        } catch {
            Write-LogLine "No se pudo crear el punto de restauracion: $($_.Exception.Message)" 'WARN'
        }
    }

    $script:Progress.status = "Aplicando modo $($mode.name)..."
    Write-ProgressState

    try {
        $result = Invoke-PersonalizationApply -Config $Config -ModeId $mode.id
    } catch {
        Write-LogLine "ERROR al aplicar el modo '$($mode.name)': $($_.Exception.Message)" 'ERROR'
        return (Complete-HeadlessRun -Success $false -Status 'No se pudo aplicar el modo.' -ExitCode 2)
    }

    Complete-PersonalizationRefresh -Config $Config
    if ($result.NeedsLogoff) {
        Write-LogLine 'Algunos cambios (animaciones, arrastre o raton) se aplican al cerrar sesion.' 'WARN'
    }

    if ($result.Failed -gt 0) {
        return (Complete-HeadlessRun -Success $false -Status ("Modo {0} con {1} error(es)." -f $mode.name, $result.Failed) -ExitCode 2)
    }

    $status = "Modo {0} aplicado ({1} valor(es) cambiado(s))." -f $mode.name, $result.Changed
    if ($result.Skipped -gt 0) {
        $status = "Modo {0} aplicado ({1} cambiado(s), {2} omitido(s) por Windows)." -f $mode.name, $result.Changed, $result.Skipped
        Write-LogLine 'Algunos valores de la barra de tareas estan protegidos por UCPD y no se pueden cambiar desde HKCU.' 'WARN'
    }
    Write-LogLine $status 'OK'
    return (Complete-HeadlessRun -Success $true -Status $status -ExitCode 0)
}

function Invoke-RestorePersonalizationMain {
    param($Config)

    Initialize-Progress -Files @()

    Write-LogLine ("Restaurando personalizacion ({0})..." -f $RestoreKind) 'INFO'

    try {
        $result = Invoke-PersonalizationRestore -Config $Config -Kind $RestoreKind -DryRun:$DryRun
    } catch {
        Write-LogLine "ERROR al restaurar la personalizacion: $($_.Exception.Message)" 'ERROR'
        return (Complete-HeadlessRun -Success $false -Status $_.Exception.Message -ExitCode 2)
    }

    if ($DryRun) {
        return (Complete-HeadlessRun -Success $true -Status ("DryRun: se restaurarian {0} valor(es)." -f $result.Total) -ExitCode 0)
    }

    Complete-PersonalizationRefresh -Config $Config

    if ($result.Failed -gt 0) {
        return (Complete-HeadlessRun -Success $false -Status ("Restauracion con {0} error(es)." -f $result.Failed) -ExitCode 2)
    }

    $status = "Restauracion '{0}': {1} restaurado(s), {2} eliminado(s), {3} sin cambios." -f $RestoreKind, $result.Restored, $result.Removed, $result.Unchanged
    Write-LogLine $status 'OK'
    return (Complete-HeadlessRun -Success $true -Status $status -ExitCode 0)
}

function Invoke-WindowsUpdateMain {
    param($Config)

    Initialize-Progress -Files @()
    $script:Progress.status = 'Buscando actualizaciones de Windows...'
    Write-ProgressState

    if ($DryRun) {
        Write-LogLine 'DryRun: solo se buscan actualizaciones de Windows.' 'WARN'
    }

    try {
        $summary = Invoke-ElvisWindowsUpdate -DryRun:$DryRun -OnProgress {
            param([int]$Percent, [string]$Status)
            $script:Progress.percent = $Percent
            $script:Progress.status = $Status
            Write-ProgressState
        } -ShouldCancel { Test-CancelRequested }
    } catch {
        Write-LogLine ("Windows Update: {0}" -f $_.Exception.Message) 'ERROR'
        return (Complete-HeadlessRun -Success $false -Status 'Windows Update con errores.' -ExitCode 2)
    }

    if ($summary.Cancelled) {
        return (Complete-HeadlessRun -Success $false -Status 'Cancelado por el usuario.' -ExitCode 3 -Cancelled)
    }

    if ($summary.DryRun) {
        $status = "Windows Update: $($summary.Pending) actualizacion(es) pendiente(s)."
        Write-LogLine $status 'OK'
        return (Complete-HeadlessRun -Success $true -Status $status -ExitCode 0)
    }

    if ($summary.Pending -eq 0) {
        $status = 'Windows Update: no hay actualizaciones pendientes.'
        Write-LogLine $status 'OK'
        return (Complete-HeadlessRun -Success $true -Status $status -ExitCode 0)
    }

    $status = "Windows Update: $($summary.Installed) instalada(s), $($summary.Failed) fallida(s)."
    if ($summary.RebootRequired) { $status += ' Reinicio requerido.' }
    $success = ($summary.Failed -eq 0)
    Write-LogLine $status $(if ($success) { 'OK' } else { 'ERROR' })
    return (Complete-HeadlessRun -Success $success -Status $status -ExitCode $(if ($success) { 0 } else { 2 }))
}

function Invoke-WingetUpgradeAllMain {
    param($Config)

    Initialize-Progress -Files @()
    $script:Progress.status = 'Buscando actualizaciones con winget...'
    Write-ProgressState

    if (-not (Test-WingetAvailable)) {
        Write-LogLine 'winget no esta disponible; no se pueden actualizar aplicaciones.' 'ERROR'
        return (Complete-HeadlessRun -Success $false -Status 'winget no esta disponible.' -ExitCode 2)
    }

    if (Test-CancelRequested) {
        return (Complete-HeadlessRun -Success $false -Status 'Cancelado por el usuario.' -ExitCode 3 -Cancelled)
    }

    try {
        $summary = Invoke-ElvisWingetUpgradeAll -DryRun:$DryRun -OnProgress {
            param([int]$Percent, [string]$Status)
            $script:Progress.percent = $Percent
            $script:Progress.status = $Status
            Write-ProgressState
        }
    } catch {
        Write-LogLine ("winget: {0}" -f $_.Exception.Message) 'ERROR'
        return (Complete-HeadlessRun -Success $false -Status 'Actualizacion con errores.' -ExitCode 2)
    }

    if ($summary.DryRun) {
        $status = "winget: $($summary.Pending) actualizacion(es) disponible(s)."
        Write-LogLine $status 'OK'
        return (Complete-HeadlessRun -Success $true -Status $status -ExitCode 0)
    }

    if ($summary.Pending -eq 0) {
        $status = 'winget: no hay actualizaciones pendientes.'
        Write-LogLine $status 'OK'
        return (Complete-HeadlessRun -Success $true -Status $status -ExitCode 0)
    }

    $status = "winget: $($summary.Pending) actualizacion(es) procesada(s)."
    Write-LogLine $status 'OK'
    return (Complete-HeadlessRun -Success $true -Status $status -ExitCode 0)
}

function Set-InstallResult {
    param($File)

    $installed = Resolve-InstalledPath -File $File
    if ($File.installedPath -and -not $installed) {
        Set-ProgressItem -Id $File.id -Status 'warn' -Message 'Instalado, ruta no encontrada'
        Write-LogLine "ADVERTENCIA: $($File.name) se instalo, pero no se encontro '$($File.installedPath)'." 'WARN'
    } else {
        Set-ProgressItem -Id $File.id -Status 'ok' -Message 'Instalado'
        if ($installed) {
            Write-LogLine "OK: $($File.name) instalado en $installed." 'OK'
        } else {
            Write-LogLine "OK: $($File.name) instalado." 'OK'
        }
    }

    # Registra la instalacion para reconocerla despues en el inventario.
    try {
        Add-InstallJournalEntry -File $File -Backend $Backend
    } catch {
        Write-LogLine "No se pudo registrar '$($File.name)' en el journal: $($_.Exception.Message)" 'WARN'
    }
    Clear-InventoryCache
}

function Invoke-InstallMain {
    param($Config)

    $selectedFiles = @(Get-FilesForRun -Config $Config -Ids $Install)
    $selectedTweaks = @(Get-TweaksForRun -Config $Config -Ids $Tweaks -None:$NoTweaks)

    Write-LogLine ("Modo headless ({0}): {1} programa(s), {2} tweak(s)." -f $Backend, $selectedFiles.Count, $selectedTweaks.Count) 'INFO'
    if ($DryRun) { Write-LogLine 'Modo DryRun: solo se descarga y verifica; no se instala nada.' 'WARN' }

    Initialize-Progress -Files $selectedFiles

    if ($Backend -eq 'winget' -and -not (Test-WingetAvailable)) {
        Write-LogLine 'winget no esta disponible; instala App Installer desde Microsoft Store o usa el motor Directo.' 'ERROR'
        return (Complete-HeadlessRun -Success $false -Status 'winget no esta disponible.' -ExitCode 2)
    }

    $downloadDir = Join-Path $env:TEMP 'ElvisLab\downloads'
    New-Item -ItemType Directory -Path $downloadDir -Force | Out-Null

    $script:HeadlessTotal = $selectedFiles.Count
    $script:HeadlessIndex = 0
    $script:LastProgressPercent = -1
    $failed = $false
    $cancelled = $false
    $tweakFailures = 0
    $skippedDev = 0

    # Los tweaks se aplican antes de instalar. El punto de restauracion va primero.
    if (-not $DryRun -and $selectedTweaks.Count -gt 0) {
        $orderedTweaks = @(@($selectedTweaks | Where-Object { $_.type -eq 'restorepoint' }) + @($selectedTweaks | Where-Object { $_.type -ne 'restorepoint' }))
        foreach ($tweak in $orderedTweaks) {
            if (Test-CancelRequested) { $cancelled = $true; break }
            $script:Progress.status = "Aplicando ajuste: $($tweak.name)..."
            Write-ProgressState
            try {
                Invoke-Tweak -Tweak $tweak
            } catch {
                $tweakFailures++
                Write-LogLine "ERROR al aplicar '$($tweak.name)': $($_.Exception.Message)" 'ERROR'
            }
        }
    }

    $index = 0
    foreach ($file in $selectedFiles) {
        if ($cancelled -or (Test-CancelRequested)) { $cancelled = $true; break }

        $index++
        $script:HeadlessIndex = $index
        $script:Progress.current = $file.id

        try {
            if ($Backend -ne 'winget' -and $file.wingetOnly) {
                Set-ProgressItem -Id $file.id -Status 'skipped' -Message 'Requiere motor Winget'
                if ($file.fromDevCatalog) {
                    # Este listado no tiene hash ni firma: solo vale con winget.
                    Write-LogLine "Se omite $($file.name): es del listado de desarrolladores y necesita -Backend winget." 'WARN'
                    $skippedDev++
                } else {
                    Write-LogLine "Se omite $($file.name): solo se instala con el motor Winget o desde la Store." 'WARN'
                }
            } elseif ($Backend -eq 'winget') {
                if (-not $file.wingetId) {
                    throw "No hay wingetId configurado para '$($file.name)'."
                }

                if ($DryRun) {
                    Set-ProgressItem -Id $file.id -Status 'skipped' -Message 'DryRun'
                    Write-LogLine "DryRun: se omite winget install de $($file.name)." 'WARN'
                } else {
                    Set-ProgressItem -Id $file.id -Status 'installing' -Message ''
                    $script:Progress.status = "Instalando $($file.name) con winget..."
                    Write-ProgressState
                    Invoke-WingetInstallOrUpgrade -File $file | Out-Null
                    Set-InstallResult -File $file
                }
            } else {
                $destination = Join-Path $downloadDir $file.destination
                Set-ProgressItem -Id $file.id -Status 'downloading' -Message ''
                $script:Progress.status = "Preparando $($file.name)..."
                Write-ProgressState

                $cached = $false
                if (Test-Path -LiteralPath $destination) {
                    if ($file.sha256) {
                        $existingHash = (Get-FileHash -LiteralPath $destination -Algorithm SHA256).Hash
                        if ($existingHash -eq $file.sha256) { $cached = $true }
                    } elseif ($file.publisher) {
                        # Sin hash fijo (por ejemplo Chrome o Edge): se reutiliza solo
                        # si la firma digital sigue siendo la del editor esperado.
                        try {
                            $cached = Test-TrustedPublisherSignature -File $file -Path $destination
                        } catch {
                            $cached = $false
                        }
                    }

                    if ($cached) {
                        Write-LogLine "Se reutiliza la descarga verificada de $($file.name)." 'OK'
                    }
                }

                if (-not $cached) {
                    Write-LogLine "Descargando $($file.name)..." 'INFO'
                    $progressCallback = {
                        param([double]$fraction)
                        Update-DownloadProgress -Fraction $fraction -Name $file.name
                    }
                    Invoke-HttpDownload -Url $file.source -Destination $destination -TimeoutSec $file.downloadTimeoutSec -OnPercent $progressCallback
                }

                Set-ProgressItem -Id $file.id -Status 'verifying' -Message ''
                $script:Progress.status = "Verificando $($file.name)..."
                Write-ProgressState

                # El archivo se mantiene bloqueado en lectura desde la verificacion
                # hasta el arranque del instalador para evitar que se reemplace (TOCTOU).
                $verifiedFile = $null
                try {
                    $verifiedFile = [System.IO.File]::Open(
                        $destination,
                        [System.IO.FileMode]::Open,
                        [System.IO.FileAccess]::Read,
                        [System.IO.FileShare]::Read
                    )
                    Test-FileIntegrity -File $file -Path $destination

                    if ($DryRun) {
                        Set-ProgressItem -Id $file.id -Status 'downloaded' -Message 'Descargado y verificado'
                        Write-LogLine "OK: $($file.name) descargado y verificado (DryRun)." 'OK'
                    } else {
                        Set-ProgressItem -Id $file.id -Status 'installing' -Message ''
                        $script:Progress.status = "Instalando $($file.name)..."
                        Write-ProgressState
                        Invoke-Installer -File $file -Path $destination
                        Set-InstallResult -File $file
                    }
                } catch {
                    # RO-07: una descarga que no pasa la verificacion no se deja
                    # en disco (podria reutilizarse sin ser confiable).
                    if ($verifiedFile) { $verifiedFile.Dispose(); $verifiedFile = $null }
                    Remove-Item -LiteralPath $destination -Force -ErrorAction SilentlyContinue
                    throw
                } finally {
                    if ($verifiedFile) { $verifiedFile.Dispose() }
                }
            }

            $script:Progress.percent = [int](100 * $index / [Math]::Max(1, $selectedFiles.Count))
            Write-ProgressState
        } catch {
            if (Test-CancelRequested) {
                $cancelled = $true
                Set-ProgressItem -Id $file.id -Status 'cancelled' -Message 'Cancelado'
                break
            }
            $failed = $true
            Set-ProgressItem -Id $file.id -Status 'error' -Message $_.Exception.Message
            Write-LogLine "ERROR con $($file.name): $($_.Exception.Message)" 'ERROR'
            $script:Progress.percent = [int](100 * $index / [Math]::Max(1, $selectedFiles.Count))
            Write-ProgressState
        }
    }

    if ($Shortcuts -and -not $cancelled -and -not $DryRun) {
        $script:Progress.status = 'Creando accesos directos...'
        Write-ProgressState
        $created = 0
        foreach ($shortcut in @($Config.shortcuts)) {
            try {
                if (New-ShortcutItem -Shortcut $shortcut -Config $Config) { $created++ }
            } catch {
                Write-LogLine "ERROR al crear el acceso '$($shortcut.name)': $($_.Exception.Message)" 'ERROR'
            }
        }
        Write-LogLine ("Accesos directos creados: {0}" -f $created) 'OK'
    }

    $statuses = @($script:ProgressItems.Values)
    $errorCount = @($statuses | Where-Object { $_.status -eq 'error' }).Count
    $okCount = @($statuses | Where-Object { $_.status -in @('ok', 'downloaded') }).Count
    $warnCount = @($statuses | Where-Object { $_.status -eq 'warn' }).Count
    $totalErrors = $errorCount + $tweakFailures

    if ($cancelled) {
        $script:Progress.cancelled = $true
        $script:Progress.success = $false
        $script:Progress.status = 'Cancelado por el usuario.'
        Write-LogLine 'Proceso cancelado por el usuario.' 'WARN'
    } elseif ($failed -or $totalErrors -gt 0) {
        $script:Progress.success = $false
        $detail = ''
        if ($tweakFailures -gt 0) { $detail = " ($errorCount programa(s), $tweakFailures ajuste(s))" }
        $script:Progress.status = "Completado con $totalErrors error(es)$detail."
        Write-LogLine "Proceso completado con $totalErrors error(es)$detail." 'ERROR'
    } elseif ($skippedDev -gt 0 -and $okCount -eq 0 -and -not $DryRun) {
        # Un id del listado dev con el motor Directo no instala nada: no puede
        # terminar en exito silencioso.
        $script:Progress.success = $false
        $script:Progress.status = "No se instalo nada: $skippedDev programa(s) del listado de desarrolladores necesitan el motor Winget."
        Write-LogLine $script:Progress.status 'ERROR'
    } else {
        $script:Progress.success = $true
        $script:Progress.percent = 100
        $script:Progress.status = "Completado: $okCount programa(s)."
        Write-LogLine "Proceso completado. Programas correctos: $okCount; advertencias: $warnCount." 'OK'
    }

    $script:Progress.done = $true
    Write-ProgressState

    if ($cancelled) { return 3 }
    if ($script:Progress.success) { return 0 }
    return 2
}

function Get-ResourceSnapshot {
    # Medicion simple para comparar antes/despues de aplicar un perfil.
    $memoryMb = 0
    $processes = 0
    try {
        $processes = @(Get-Process).Count
        $sum = (Get-Process | Measure-Object -Property WorkingSet64 -Sum).Sum
        if ($sum) { $memoryMb = [int]($sum / 1MB) }
    } catch { }
    return [pscustomobject]@{
        MemoryMB  = $memoryMb
        Processes = $processes
    }
}

function Invoke-ProfileMain {
    # Aplica un perfil de un clic: un modo de personalizacion + una lista de
    # tweaks ya existentes (definidos en config.json -> profiles).
    param($Config)

    $requested = ([string]$DeviceProfile).Trim().ToLowerInvariant()
    $profileEntry = @($Config.profiles | Where-Object { ([string]$_.id) -eq $requested }) | Select-Object -First 1

    Initialize-HeadlessContext

    if (-not $profileEntry) {
        $known = (@($Config.profiles | ForEach-Object { $_.id }) -join ', ')
        if (-not $known) { $known = 'ninguno' }
        Write-LogLine ("Perfil desconocido: '{0}'. Disponibles: {1}." -f $requested, $known) 'ERROR'
        Initialize-Progress -Files @()
        return (Complete-HeadlessRun -Success $false -Status ("Perfil desconocido: {0}" -f $requested) -ExitCode 2)
    }

    Initialize-Progress -Files @()
    $selectedTweaks = @(Get-TweaksForRun -Config $Config -Ids @($profileEntry.tweaks))
    $ordered = @(@($selectedTweaks | Where-Object { $_.type -eq 'restorepoint' }) + @($selectedTweaks | Where-Object { $_.type -ne 'restorepoint' }))

    Write-LogLine ("Perfil '{0}' ({1}): {2} ajuste(s) y modo '{3}'." -f $profileEntry.id, $profileEntry.name, $ordered.Count, $profileEntry.personalization) 'INFO'

    if ($DryRun) {
        foreach ($tweak in $ordered) {
            Write-LogLine ("DryRun: aplicaria el ajuste '{0}'." -f $tweak.name) 'WARN'
        }
        if ($profileEntry.personalization) {
            Write-LogLine ("DryRun: aplicaria el modo de personalizacion '{0}'." -f $profileEntry.personalization) 'WARN'
        }
        return (Complete-HeadlessRun -Success $true -Status 'DryRun: perfil simulado.' -ExitCode 0)
    }

    $before = Get-ResourceSnapshot
    $failures = 0

    foreach ($tweak in $ordered) {
        if (Test-CancelRequested) {
            return (Complete-HeadlessRun -Success $false -Status 'Cancelado por el usuario.' -ExitCode 3 -Cancelled)
        }
        try {
            Invoke-Tweak -Tweak $tweak
        } catch {
            $failures++
            Write-LogLine ("ERROR al aplicar '{0}': {1}" -f $tweak.name, $_.Exception.Message) 'ERROR'
        }
    }

    if ($profileEntry.personalization) {
        try {
            $result = Invoke-PersonalizationApply -Config $Config -ModeId $profileEntry.personalization
            Write-LogLine ("Modo '{0}' aplicado: {1} valor(es) cambiado(s)." -f $profileEntry.personalization, $result.Changed) 'OK'
        } catch {
            $failures++
            Write-LogLine ("ERROR al aplicar el modo '{0}': {1}" -f $profileEntry.personalization, $_.Exception.Message) 'ERROR'
        }
    }

    $after = Get-ResourceSnapshot
    Write-LogLine ("Recursos antes: {0} MB en uso, {1} proceso(s)." -f $before.MemoryMB, $before.Processes) 'INFO'
    Write-LogLine ("Recursos despues: {0} MB en uso, {1} proceso(s)." -f $after.MemoryMB, $after.Processes) 'INFO'

    if ($failures -gt 0) {
        return (Complete-HeadlessRun -Success $false -Status ("Perfil aplicado con {0} error(es)." -f $failures) -ExitCode 2)
    }
    return (Complete-HeadlessRun -Success $true -Status ("Perfil '{0}' aplicado." -f $profileEntry.id) -ExitCode 0)
}

function Invoke-UndoProfileMain {
    # Revierte un perfil: primero la personalizacion (last) y despues los
    # tweaks en orden inverso, para volver al estado previo al perfil.
    param($Config)

    $profileId = ([string]$UndoProfile).Trim().ToLowerInvariant()
    $profile = @($Config.profiles | Where-Object { ([string]$_.id) -eq $profileId }) | Select-Object -First 1

    Initialize-HeadlessContext

    if (-not $profile) {
        $known = (@($Config.profiles | ForEach-Object { $_.id }) -join ', ')
        if (-not $known) { $known = 'ninguno' }
        Write-LogLine ("Perfil desconocido: '{0}'. Disponibles: {1}." -f $UndoProfile, $known) 'ERROR'
        Initialize-Progress -Files @()
        return (Complete-HeadlessRun -Success $false -Status ("Perfil desconocido: {0}" -f $UndoProfile) -ExitCode 2)
    }

    Initialize-Progress -Files @()

    if ($DryRun) {
        Write-LogLine ("DryRun: restauraria la personalizacion y desharia {0} ajuste(s) del perfil '{1}'." -f @($profile.tweaks).Count, $profile.id) 'WARN'
        return (Complete-HeadlessRun -Success $true -Status 'DryRun: reversion simulada.' -ExitCode 0)
    }

    $failures = 0
    if ($profile.personalization) {
        try {
            $restore = Invoke-PersonalizationRestore -Config $Config -Kind 'last'
            Write-LogLine ("Personalizacion restaurada: {0} valor(es)." -f $restore.Total) 'OK'
        } catch {
            $failures++
            Write-LogLine ("ERROR al restaurar la personalizacion: {0}" -f $_.Exception.Message) 'ERROR'
        }
    }

    $selected = @(Get-TweaksForRun -Config $Config -Ids @($profile.tweaks) | Where-Object { $_.type -ne 'restorepoint' })
    [array]::Reverse($selected)
    $undone = 0
    foreach ($tweak in $selected) {
        try {
            if (Invoke-UndoTweak -Tweak $tweak) { $undone++ }
        } catch {
            $failures++
            Write-LogLine ("ERROR al deshacer '{0}': {1}" -f $tweak.name, $_.Exception.Message) 'ERROR'
        }
    }

    $status = ("Perfil '{0}' revertido: {1} ajuste(s)." -f $profile.id, $undone)
    if ($failures -gt 0) {
        return (Complete-HeadlessRun -Success $false -Status ("{0} Con {1} error(es)." -f $status, $failures) -ExitCode 2)
    }
    return (Complete-HeadlessRun -Success $true -Status $status -ExitCode 0)
}

function Invoke-HeadlessMain {
    param($Config)

    Initialize-HeadlessContext

    $unknown = @(Get-UnknownRequestedIds -Config $Config -Ids $Install -TweakIds $Tweaks -NoneTweaks:$NoTweaks)
    if ($unknown.Count -gt 0) {
        Initialize-Progress -Files @()
        $unknownStatus = 'Id(s) desconocido(s): ' + ($unknown -join ', ') + '.'
        Write-LogLine $unknownStatus 'ERROR'
        return (Complete-HeadlessRun -Success $false -Status $unknownStatus -ExitCode 2)
    }

    if ($Personalization -and ($ApplyOnly -or $UndoTweaks -or $NoTweaks -or @($Tweaks).Count -gt 0)) {
        Write-LogLine 'No combines -Personalization con -Tweaks, -NoTweaks, -ApplyOnly o -UndoTweaks.' 'ERROR'
        Initialize-Progress -Files @()
        return (Complete-HeadlessRun -Success $false -Status 'Parametros incompatibles.' -ExitCode 2)
    }

    if ($ListPersonalization) { return (Invoke-ListPersonalizationMain -Config $Config) }
    if ($RestorePersonalization) { return (Invoke-RestorePersonalizationMain -Config $Config) }
    if ($Personalization) { return (Invoke-PersonalizationMain -Config $Config) }
    if ($ApplyOnly) { return (Invoke-ApplyTweaksMain -Config $Config) }
    if ($UndoTweaks) { return (Invoke-UndoTweaksMain -Config $Config) }
    if ($ListInstalled) { return (Invoke-ListInstalledMain -Config $Config) }
    if ($UninstallInstalled) { return (Invoke-UninstallInstalledMain -Config $Config) }
    if ($WindowsUpdate) { return (Invoke-WindowsUpdateMain -Config $Config) }
    if ($UpgradeAll) { return (Invoke-WingetUpgradeAllMain -Config $Config) }
    if ($Upgrade) { return (Invoke-UpgradeMain -Config $Config) }
    if ($Uninstall) { return (Invoke-UninstallMain -Config $Config) }
    return (Invoke-InstallMain -Config $Config)
}
