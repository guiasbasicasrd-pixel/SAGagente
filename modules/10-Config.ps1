# ============================================================================
# ElvisLab - Lectura y validacion de config.json
# ============================================================================

function Test-IsUncPath {
    # RS-10: las rutas UNC pueden filtrar credenciales NTLM al abrir un icono
    # o un acceso directo. Se rechazan salvo allowUncPaths.
    param([string]$Path)

    if ([string]::IsNullOrWhiteSpace($Path)) { return $false }
    return ($Path -match '^(\\\\|//)')
}

function Read-DevCatalogFile {
    # Listado de programas "mas usados por desarrolladores". Es un archivo
    # aparte (solo id/nombre/wingetId/categoria) y NO se mezcla con 'files':
    # asi el catalogo propio del usuario sigue siendo el de la pestana Instalar.
    # Un error aqui se devuelve, no se lanza: la app debe abrir igual.
    param(
        [string]$Path,
        [string]$BaseDir = ''
    )

    $result = [pscustomobject]@{
        entries = @()
        error   = ''
        path    = ''
    }

    if ([string]::IsNullOrWhiteSpace($Path)) { return $result }

    $resolved = ''
    try { $resolved = Expand-ConfigPath $Path } catch { $resolved = $Path }
    if (-not [System.IO.Path]::IsPathRooted($resolved)) {
        $base = if ($BaseDir) { $BaseDir } else { $script:ScriptDir }
        $resolved = Join-Path $base $resolved
    }
    $result.path = $resolved

    if (-not (Test-Path -LiteralPath $resolved -PathType Leaf)) {
        $result.error = "No se encontro el listado de desarrolladores: $resolved"
        return $result
    }

    try {
        $data = Get-Content -LiteralPath $resolved -Raw -Encoding UTF8 | ConvertFrom-Json
    } catch {
        $result.error = "El listado de desarrolladores no es un JSON valido: $($_.Exception.Message)"
        return $result
    }

    $entries = @()
    $seen = @{}
    $index = 0
    foreach ($item in @($data)) {
        $index++
        if ($null -eq $item) { continue }

        $id = ([string]$item.id).Trim()
        $name = ([string]$item.name).Trim()
        $wingetId = ([string]$item.wingetId).Trim()

        if (-not $id) {
            $result.error = "La entrada #$index del listado de desarrolladores no tiene 'id'."
            return $result
        }
        if (-not $name) {
            $result.error = "La entrada '$id' del listado de desarrolladores no tiene 'name'."
            return $result
        }
        # Los Id de winget admiten letras, digitos, punto, guion, guion bajo y
        # mas (por ejemplo 'Notepad++.Notepad++'), y llevan al menos un punto.
        if ($wingetId -notmatch '^[A-Za-z0-9][A-Za-z0-9._+-]*\.[A-Za-z0-9._+-]+$') {
            $result.error = "La entrada '$id' del listado de desarrolladores tiene un 'wingetId' no valido: '$wingetId'."
            return $result
        }

        $key = $id.ToLowerInvariant()
        if ($seen.ContainsKey($key)) {
            $result.error = "Id repetido en el listado de desarrolladores: $id"
            return $result
        }
        $seen[$key] = $true

        $entries += [pscustomobject]@{
            id       = $id
            name     = $name
            wingetId = $wingetId
            category = if ($item.category) { ([string]$item.category).Trim() } else { 'Desarrollo' }
        }
    }

    $result.entries = $entries
    return $result
}

function Read-ConfigFile {
    param([string]$Path)

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw "No se encontro el archivo de configuracion: $Path"
    }

    # RS-10: limite de tamano antes de parsear (evita denegacion de servicio).
    $maxBytes = 2MB
    try {
        $size = (Get-Item -LiteralPath $Path).Length
        if ($size -gt $maxBytes) {
            throw ("config.json supera el tamano maximo permitido (2 MB): {0} bytes." -f $size)
        }
    } catch {
        if ($_.Exception.Message -like '*tamano maximo*') { throw }
    }

    try {
        $raw = Get-Content -LiteralPath $Path -Raw -Encoding UTF8
    } catch {
        throw "No se pudo leer el archivo de configuracion: $($_.Exception.Message)"
    }

    try {
        $data = $raw | ConvertFrom-Json
    } catch {
        throw "config.json no es un JSON valido: $($_.Exception.Message)"
    }

    if ($null -eq $data) { throw 'config.json esta vacio.' }

    # RS-10: los campos desconocidos no bloquean (compatibilidad futura), pero
    # -SelfTest los avisa.
    $knownRootKeys = @('$schema', 'appName', 'version', 'logDirectory', 'allowUncPaths', 'devCatalog', 'build', 'uninstall', 'personalization', 'profiles', 'files', 'shortcuts', 'tweaks')
    $unknownFields = @()
    foreach ($property in $data.PSObject.Properties) {
        if ($knownRootKeys -notcontains $property.Name) { $unknownFields += [string]$property.Name }
    }

    $appName = if ($data.appName) { [string]$data.appName } else { 'ElvisLab' }
    $version = if ($data.version) { [string]$data.version } else { '0.0.0' }
    $logDirectory = if ($data.logDirectory) { [string]$data.logDirectory } else { '' }

    # RS-10: rutas UNC rechazadas salvo permiso explicito.
    $allowUnc = $false
    if ($null -ne $data.allowUncPaths) { $allowUnc = [bool]$data.allowUncPaths }
    if (-not $allowUnc) {
        foreach ($pair in @(
            @{ Field = 'logDirectory'; Value = $logDirectory },
            @{ Field = 'personalization.backupFile'; Value = [string]$data.personalization.backupFile }
        )) {
            if (Test-IsUncPath $pair.Value) {
                throw ("La ruta de '{0}' no puede ser UNC: {1}" -f $pair.Field, $pair.Value)
            }
        }
    }

    # Configuracion de compilacion (firma digital opcional del .exe).
    $buildNode = $data.build
    $build = [pscustomobject]@{
        sign                  = if ($buildNode -and $null -ne $buildNode.sign) { [bool]$buildNode.sign } else { $true }
        certificateThumbprint = if ($buildNode) { ([string]$buildNode.certificateThumbprint).Trim() } else { '' }
        pfxPath               = if ($buildNode) { [string]$buildNode.pfxPath } else { '' }
        pfxPassword           = if ($buildNode) { [string]$buildNode.pfxPassword } else { '' }
        timestampServer       = if ($buildNode) { [string]$buildNode.timestampServer } else { '' }
        # RS-07: por defecto no se toca ningun almacen de confianza.
        trustSelfSigned       = if ($buildNode -and $null -ne $buildNode.trustSelfSigned) { [bool]$buildNode.trustSelfSigned } else { $false }
    }

    # Opciones globales de desinstalacion.
    $uninstallNode = $data.uninstall
    $protectPatterns = @()
    if ($uninstallNode) {
        foreach ($pattern in @($uninstallNode.protectPatterns)) {
            if (-not [string]::IsNullOrWhiteSpace([string]$pattern)) { $protectPatterns += [string]$pattern }
        }
    }
    $uninstallScope = if ($uninstallNode -and $uninstallNode.scopeDefault) { ([string]$uninstallNode.scopeDefault).ToLowerInvariant() } else { 'catalog' }
    if ($uninstallScope -notin @('catalog', 'all')) {
        throw "El 'scopeDefault' de 'uninstall' no es valido: $uninstallScope"
    }
    $restorePointMode = if ($uninstallNode -and $uninstallNode.createRestorePoint) { ([string]$uninstallNode.createRestorePoint).ToLowerInvariant() } else { 'auto' }
    if ($restorePointMode -notin @('auto', 'always', 'never')) {
        throw "El 'createRestorePoint' de 'uninstall' no es valido: $restorePointMode"
    }
    $uninstall = [pscustomobject]@{
        scopeDefault             = $uninstallScope
        protectPatterns          = $protectPatterns
        allowInteractiveFallback = if ($uninstallNode -and $null -ne $uninstallNode.allowInteractiveFallback) { [bool]$uninstallNode.allowInteractiveFallback } else { $false }
        createRestorePoint       = $restorePointMode
        # RS-06: por defecto no se desinstalan entradas de HKCU desde un
        # proceso elevado (una entrada de usuario podria escalar privilegios).
        allowHiveUser            = if ($uninstallNode -and $null -ne $uninstallNode.allowHiveUser) { [bool]$uninstallNode.allowHiveUser } else { $false }
    }
    # Se guarda para los guardarrailes de desinstalacion (25-Inventory.ps1).
    $script:UninstallOptions = $uninstall

    # Catalogo de desarrolladores (opcional, archivo aparte).
    $devNode = $data.devCatalog
    $devEnabled = if ($devNode -and $null -ne $devNode.enabled) { [bool]$devNode.enabled } else { $true }
    $devFile = if ($devNode -and $devNode.file) { [string]$devNode.file } else { 'top100-dev.json' }
    $devCatalog = @()
    $devCatalogError = ''
    $devCatalogPath = ''
    if ($devEnabled) {
        $configBaseDir = ''
        try { $configBaseDir = Split-Path -Parent ([System.IO.Path]::GetFullPath($Path)) } catch { }
        $dev = Read-DevCatalogFile -Path $devFile -BaseDir $configBaseDir
        $devCatalog = @($dev.entries)
        $devCatalogError = [string]$dev.error
        $devCatalogPath = [string]$dev.path
    }

    $files = @()
    $fileIds = @{}
    $fileIndex = 0

    foreach ($entry in @($data.files)) {
        $fileIndex++
        if ($null -eq $entry) { continue }

        $source = [string]$entry.source
        $destination = [string]$entry.destination
        if ([string]::IsNullOrWhiteSpace($source) -or [string]::IsNullOrWhiteSpace($destination)) {
            throw "La entrada de 'files' #$fileIndex no tiene 'source' o 'destination'."
        }
        if ($source -notmatch '^https://') {
            throw "El origen de '$destination' debe usar HTTPS."
        }
        if ([System.IO.Path]::GetFileName($destination) -ne $destination) {
            throw "El 'destination' de '$source' debe ser solo un nombre de archivo."
        }

        $id = if ($entry.id) { ([string]$entry.id).Trim() } else { [System.IO.Path]::GetFileNameWithoutExtension($destination) }
        if (-not $id) { throw "La entrada de 'files' #$fileIndex no tiene un id valido." }
        $key = $id.ToLowerInvariant()
        if ($fileIds.ContainsKey($key)) { throw "Id de programa duplicado: $id" }
        $fileIds[$key] = $true

        $sha256 = ([string]$entry.sha256).Trim().ToUpperInvariant()
        if ($sha256 -and $sha256 -notmatch '^[A-F0-9]{64}$') {
            throw "El sha256 de '$id' no tiene 64 caracteres hexadecimales."
        }

        $publisher = ([string]$entry.publisher).Trim()

        # RS-10: formato del id de winget y del color del badge.
        $wingetId = ([string]$entry.wingetId).Trim()
        if ($wingetId -and $wingetId -notmatch '^[A-Za-z0-9._+-]+$') {
            throw "El 'wingetId' de '$id' no es valido: $wingetId"
        }
        $badgeColor = ([string]$entry.badgeColor).Trim()
        if ($badgeColor -and $badgeColor -notmatch '^#[0-9A-Fa-f]{6}$') {
            throw "El 'badgeColor' de '$id' debe tener el formato #RRGGBB."
        }

        # RS-05: instalar sin verificacion solo tiene sentido en entradas que
        # no pasan por el motor Directo.
        $allowUnverified = [bool]$entry.allowUnverified
        $wingetOnly = [bool]$entry.wingetOnly
        if ($allowUnverified -and -not $wingetOnly) {
            throw "La entrada '$id' usa 'allowUnverified' sin 'wingetOnly': el motor Directo exige hash o firma."
        }

        # RS-10: sin rutas UNC en iconos ni rutas de instalacion.
        if (-not $allowUnc) {
            foreach ($candidate in @($entry.icon) + @($entry.installedPath) + @($entry.alternatePaths)) {
                if (Test-IsUncPath ([string]$candidate)) {
                    throw "La entrada '$id' usa una ruta UNC no permitida: $candidate"
                }
            }
        }

        $timeout = if ($entry.installTimeoutSec) { [int]$entry.installTimeoutSec } else { 900 }
        if ($timeout -lt 30) { $timeout = 30 }

        $downloadTimeout = if ($entry.downloadTimeoutSec) { [int]$entry.downloadTimeoutSec } else { 600 }
        if ($downloadTimeout -lt 30) { $downloadTimeout = 30 }

        $successCodes = @()
        foreach ($code in @($entry.successExitCodes)) {
            if ($null -ne $code -and "$code" -ne '') { $successCodes += [int]$code }
        }
        if ($successCodes.Count -eq 0) { $successCodes = @(0, 3010, 1641) }

        $alternatePaths = @()
        foreach ($alt in @($entry.alternatePaths)) {
            if (-not [string]::IsNullOrWhiteSpace([string]$alt)) { $alternatePaths += [string]$alt }
        }

        # Regla opcional para reconocer las versiones instaladas de este programa
        # en el inventario (permite varias versiones a la vez, como Python).
        $fileUninstall = $null
        if ($entry.uninstall) {
            $matchNames = @()
            foreach ($pattern in @($entry.uninstall.matchNames)) {
                if ([string]::IsNullOrWhiteSpace([string]$pattern)) { continue }
                $text = [string]$pattern
                try {
                    $null = [regex]::new($text)
                } catch {
                    throw "El patron '$text' de 'uninstall.matchNames' en '$id' no es una expresion regular valida."
                }
                $matchNames += $text
            }

            $matchPublisher = ([string]$entry.uninstall.matchPublisher).Trim()
            if ($matchPublisher) {
                try {
                    $null = [regex]::new($matchPublisher)
                } catch {
                    throw "El patron 'matchPublisher' de '$id' no es una expresion regular valida."
                }
            }

            if ($matchNames.Count -gt 0 -or $matchPublisher) {
                $fileUninstall = [pscustomobject]@{
                    matchNames     = $matchNames
                    matchPublisher = $matchPublisher
                }
            }
        }

        $files += [pscustomobject]@{
            id                = $id
            name              = if ($entry.name) { [string]$entry.name } else { $id }
            wingetId          = $wingetId
            category          = if ($entry.category) { [string]$entry.category } else { 'Programas' }
            badgeText         = if ($entry.badgeText) { [string]$entry.badgeText } else { '' }
            badgeColor        = $badgeColor
            icon              = [string]$entry.icon
            source            = $source
            destination       = $destination
            sha256            = $sha256
            publisher         = $publisher
            allowUnverified   = $allowUnverified
            wingetOnly        = $wingetOnly
            installArgs       = [string]$entry.installArgs
            installTimeoutSec = $timeout
            downloadTimeoutSec = $downloadTimeout
            successExitCodes  = $successCodes
            installedPath     = [string]$entry.installedPath
            alternatePaths    = $alternatePaths
            uninstall         = $fileUninstall
        }
    }

    $tweaks = @()
    $tweakIds = @{}
    $tweakIndex = 0

    foreach ($entry in @($data.tweaks)) {
        $tweakIndex++
        if ($null -eq $entry) { continue }

        $id = if ($entry.id) { ([string]$entry.id).Trim() } else { "tweak$tweakIndex" }
        $key = $id.ToLowerInvariant()
        if ($tweakIds.ContainsKey($key)) { throw "Id de tweak duplicado: $id" }
        $tweakIds[$key] = $true

        $type = if ($entry.type) { ([string]$entry.type).ToLowerInvariant() } else { 'registry' }
        if ($type -notin @('registry', 'restorepoint', 'service', 'hibernation')) {
            throw "El tweak '$id' tiene un tipo desconocido: $type"
        }

        $enabled = if ($null -eq $entry.enabled) { $true } else { [bool]$entry.enabled }
        $category = if ($entry.category) { [string]$entry.category } else { 'Ajustes' }

        $refresh = if ($entry.refresh) { ([string]$entry.refresh).ToLowerInvariant() } else { 'none' }
        if ($refresh -notin @('none', 'shell', 'explorer')) {
            throw "El tweak '$id' tiene un 'refresh' no valido: $refresh"
        }

        $values = @()
        if ($type -eq 'registry') {
            $rawValues = @($entry.values | Where-Object { $null -ne $_ })
            if ($rawValues.Count -gt 0) {
                foreach ($raw in $rawValues) {
                    $valuePath = if ($raw.path) { [string]$raw.path } else { [string]$entry.path }
                    $valueName = [string]$raw.valueName
                    if ([string]::IsNullOrWhiteSpace($valuePath)) { throw "El tweak '$id' tiene un valor sin 'path'." }
                    if ([string]::IsNullOrWhiteSpace($valueName)) { throw "El tweak '$id' tiene un valor sin 'valueName'." }

                    $valueKind = if ($raw.kind) { [string]$raw.kind } else { 'DWord' }
                    if ($valueKind -notin @('String', 'ExpandString', 'Binary', 'DWord', 'MultiString', 'QWord', 'None')) {
                        throw "El tweak '$id' tiene un tipo de valor de registro desconocido: $valueKind"
                    }

                    $undo = ConvertTo-UndoSpec -Node $raw.undo
                    $values += [pscustomobject]@{
                        path       = $valuePath
                        valueName  = $valueName
                        value      = $raw.value
                        kind       = $valueKind
                        optional   = [bool]$raw.optional
                        undoAction = $undo.action
                        undoValue  = $undo.value
                        undoKind   = $undo.kind
                    }
                }
            } else {
                if ([string]::IsNullOrWhiteSpace([string]$entry.path)) { throw "El tweak '$id' no tiene 'path'." }
                if ([string]::IsNullOrWhiteSpace([string]$entry.valueName)) { throw "El tweak '$id' no tiene 'valueName'." }

                $valueKind = if ($entry.kind) { [string]$entry.kind } else { 'DWord' }
                if ($valueKind -notin @('String', 'ExpandString', 'Binary', 'DWord', 'MultiString', 'QWord', 'None')) {
                    throw "El tweak '$id' tiene un tipo de valor de registro desconocido: $valueKind"
                }

                $undo = ConvertTo-UndoSpec -Node $entry.undo
                $values += [pscustomobject]@{
                    path       = [string]$entry.path
                    valueName  = [string]$entry.valueName
                    value      = $entry.value
                    kind       = $valueKind
                    optional   = [bool]$entry.optional
                    undoAction = $undo.action
                    undoValue  = $undo.value
                    undoKind   = $undo.kind
                }
            }
        }

        $serviceName = ''
        $startupType = ''
        $stopService = $false
        $undoStartupType = ''
        $undoStartService = $false
        $hibernationAction = 'disable'

        if ($type -eq 'service') {
            $serviceName = [string]$entry.serviceName
            if ([string]::IsNullOrWhiteSpace($serviceName)) { throw "El tweak '$id' no tiene 'serviceName'." }

            $startupType = if ($entry.startupType) { [string]$entry.startupType } else { 'Disabled' }
            if ($startupType -notin @('Automatic', 'Manual', 'Disabled')) {
                throw "El tweak '$id' tiene un 'startupType' no valido: $startupType"
            }

            $stopService = if ($null -eq $entry.stopService) { $true } else { [bool]$entry.stopService }

            $undoStartupType = if ($entry.undoStartupType) { [string]$entry.undoStartupType } else { 'Automatic' }
            if ($undoStartupType -notin @('Automatic', 'Manual', 'Disabled')) {
                throw "El tweak '$id' tiene un 'undoStartupType' no valido: $undoStartupType"
            }

            $undoStartService = if ($null -eq $entry.undoStartService) { $true } else { [bool]$entry.undoStartService }
        }

        if ($type -eq 'hibernation') {
            $hibernationAction = if ($entry.action) { ([string]$entry.action).ToLowerInvariant() } else { 'disable' }
            if ($hibernationAction -notin @('disable', 'enable')) {
                throw "El tweak '$id' tiene una accion de hibernacion no valida: $hibernationAction"
            }
        }

        $tweaks += [pscustomobject]@{
            id                = $id
            name              = if ($entry.name) { [string]$entry.name } else { $id }
            type              = $type
            category          = $category
            enabled           = $enabled
            description       = [string]$entry.description
            refresh           = $refresh
            values            = $values
            serviceName       = $serviceName
            startupType       = $startupType
            stopService       = $stopService
            undoStartupType   = $undoStartupType
            undoStartService  = $undoStartService
            hibernationAction = $hibernationAction
        }
    }

    # Modos de personalizacion de Windows (solo HKCU).
    $personalizationNode = $data.personalization
    $personalization = $null
    if ($personalizationNode) {
        $restartMode = if ($personalizationNode.restartExplorer) { ([string]$personalizationNode.restartExplorer).ToLowerInvariant() } else { 'ask' }
        if ($restartMode -notin @('ask', 'always', 'never')) {
            throw "El 'restartExplorer' de 'personalization' no es valido: $restartMode"
        }

        $modes = @()
        $modeIds = @{}
        $modeIndex = 0

        foreach ($modeEntry in @($personalizationNode.modes)) {
            $modeIndex++
            if ($null -eq $modeEntry) { continue }

            $modeId = if ($modeEntry.id) { ([string]$modeEntry.id).Trim() } else { "modo$modeIndex" }
            $modeKey = $modeId.ToLowerInvariant()
            if ($modeIds.ContainsKey($modeKey)) { throw "Id de modo de personalizacion duplicado: $modeId" }
            $modeIds[$modeKey] = $true

            $modeValues = @()
            foreach ($raw in @($modeEntry.values)) {
                if ($null -eq $raw) { continue }

                $valuePath = [string]$raw.path
                $valueName = [string]$raw.valueName
                if ([string]::IsNullOrWhiteSpace($valuePath)) { throw "El modo '$modeId' tiene un valor sin 'path'." }
                if ([string]::IsNullOrWhiteSpace($valueName)) { throw "El modo '$modeId' tiene un valor sin 'valueName'." }
                if ($valuePath -notmatch '(?i)^(HKCU|HKEY_CURRENT_USER)[:\\]') {
                    throw "El modo '$modeId' solo puede escribir en HKCU: $valuePath"
                }

                $valueKind = if ($raw.kind) { [string]$raw.kind } else { 'DWord' }
                if ($valueKind -notin @('String', 'ExpandString', 'Binary', 'DWord', 'MultiString', 'QWord', 'None')) {
                    throw "El modo '$modeId' tiene un tipo de valor de registro desconocido: $valueKind"
                }

                $modeValues += [pscustomobject]@{
                    path           = $valuePath
                    valueName      = $valueName
                    value          = $raw.value
                    kind           = $valueKind
                    optional       = [bool]$raw.optional
                    requiresLogoff = if ($null -eq $raw.requiresLogoff) { $null } else { [bool]$raw.requiresLogoff }
                }
            }

            if ($modeValues.Count -eq 0) { throw "El modo '$modeId' no tiene valores de registro." }

            $includeTweaks = @()
            foreach ($tweakId in @($modeEntry.includeTweaks)) {
                if ([string]::IsNullOrWhiteSpace([string]$tweakId)) { continue }
                $tweakKey = ([string]$tweakId).Trim().ToLowerInvariant()
                if (-not $tweakIds.ContainsKey($tweakKey)) {
                    throw "El modo '$modeId' reutiliza un tweak que no existe: $tweakId"
                }
                $includeTweaks += $tweakKey
            }

            $wallpaper = $null
            if ($modeEntry.wallpaper) {
                $wallpaperMode = if ($modeEntry.wallpaper.mode) { ([string]$modeEntry.wallpaper.mode).ToLowerInvariant() } else { 'keep' }
                if ($wallpaperMode -notin @('keep', 'solid')) {
                    throw "El modo '$modeId' tiene un 'wallpaper.mode' no valido: $wallpaperMode"
                }
                $color = ([string]$modeEntry.wallpaper.color).Trim()
                if ($wallpaperMode -eq 'solid' -and $color -notmatch '^\d{1,3} \d{1,3} \d{1,3}$') {
                    throw "El modo '$modeId' necesita 'wallpaper.color' con formato 'R G B'."
                }
                $wallpaper = [pscustomobject]@{ mode = $wallpaperMode; color = $color }
            }

            $highlights = @()
            foreach ($line in @($modeEntry.highlights)) {
                if (-not [string]::IsNullOrWhiteSpace([string]$line)) { $highlights += [string]$line }
            }

            $modes += [pscustomobject]@{
                id            = $modeId
                name          = if ($modeEntry.name) { [string]$modeEntry.name } else { $modeId }
                subtitle      = [string]$modeEntry.subtitle
                description   = [string]$modeEntry.description
                highlights    = $highlights
                includeTweaks = $includeTweaks
                wallpaper     = $wallpaper
                values        = $modeValues
            }
        }

        if ($modes.Count -eq 0) { throw "El bloque 'personalization' no tiene modos." }

        $personalization = [pscustomobject]@{
            backupFile         = if ($personalizationNode.backupFile) { [string]$personalizationNode.backupFile } else { '' }
            createRestorePoint = if ($null -ne $personalizationNode.createRestorePoint) { [bool]$personalizationNode.createRestorePoint } else { $true }
            restartExplorer    = $restartMode
            modes              = $modes
        }
    }

    # Perfiles de un clic (por ejemplo "lowend" para equipos de 4 GB). Son
    # datos: agrupan un modo de personalizacion y una lista de tweaks ya
    # existentes, sin logica nueva en los modulos.
    $profiles = @()
    $profileIds = @{}
    $profileIndex = 0
    foreach ($entry in @($data.profiles)) {
        $profileIndex++
        if ($null -eq $entry) { continue }

        $profileId = ([string]$entry.id).Trim().ToLowerInvariant()
        if (-not $profileId) { throw "El perfil #$profileIndex no tiene 'id'." }
        if ($profileIds.ContainsKey($profileId)) { throw "Id de perfil duplicado: $profileId" }
        $profileIds[$profileId] = $true

        $profileMode = ([string]$entry.personalization).Trim()
        if ($profileMode -and -not @($modes | Where-Object { ([string]$_.id).ToLowerInvariant() -eq $profileMode.ToLowerInvariant() })) {
            throw "El perfil '$profileId' usa un modo de personalizacion que no existe: $profileMode"
        }

        $profileTweaks = @()
        foreach ($tweakId in @($entry.tweaks)) {
            $wanted = ([string]$tweakId).Trim().ToLowerInvariant()
            if (-not $wanted) { continue }
            if (-not $tweakIds.ContainsKey($wanted)) {
                throw "El perfil '$profileId' incluye un tweak que no existe: $tweakId"
            }
            if ($profileTweaks -notcontains $wanted) { $profileTweaks += $wanted }
        }

        $profiles += [pscustomobject]@{
            id              = $profileId
            name            = if ($entry.name) { [string]$entry.name } else { $profileId }
            description     = if ($entry.description) { [string]$entry.description } else { '' }
            personalization = $profileMode.ToLowerInvariant()
            tweaks          = $profileTweaks
        }
    }

    $shortcuts = @()
    $shortcutIndex = 0

    foreach ($entry in @($data.shortcuts)) {
        $shortcutIndex++
        if ($null -eq $entry) { continue }

        $fileId = [string]$entry.fileId
        $target = [string]$entry.target
        if ([string]::IsNullOrWhiteSpace($fileId) -and [string]::IsNullOrWhiteSpace($target)) {
            throw "El acceso directo #$shortcutIndex no tiene 'fileId' ni 'target'."
        }
        if ($fileId) {
            $lookup = $fileId.ToLowerInvariant()
            if (-not $fileIds.ContainsKey($lookup)) {
                throw "El acceso directo '$fileId' apunta a un programa que no existe en 'files'."
            }
        }

        $name = if ($entry.name) { [string]$entry.name } else { if ($fileId) { $fileId } else { "Acceso $shortcutIndex" } }
        $fileName = if ($entry.fileName) { [string]$entry.fileName } else { "$name.lnk" }
        if (-not $fileName.ToLowerInvariant().EndsWith('.lnk')) { $fileName = "$fileName.lnk" }
        if ([System.IO.Path]::GetFileName($fileName) -ne $fileName) {
            throw "El 'fileName' del acceso '$name' debe ser solo un nombre de archivo."
        }

        $location = if ($entry.location) { [string]$entry.location } else { 'Desktop' }

        # Las ubicaciones personalizadas solo pueden apuntar dentro del perfil
        # del usuario: config.json es dato no confiable y la app corre como
        # Administrador (no debe poder escribir .lnk en Startup de todos los
        # usuarios, System32, etc.).
        if ($location -notin @('Desktop', 'StartMenu')) {
            $resolvedLocation = Resolve-LocalPath $location
            $profileRoot = [System.IO.Path]::GetFullPath($env:USERPROFILE).TrimEnd('\') + '\'
            $fullLocation = ''
            try { $fullLocation = [System.IO.Path]::GetFullPath($resolvedLocation) } catch { }
            if (-not $fullLocation -or -not $fullLocation.StartsWith($profileRoot, [System.StringComparison]::OrdinalIgnoreCase)) {
                throw "El acceso '$name' tiene una 'location' fuera del perfil del usuario: $location"
            }
        }

        $shortcuts += [pscustomobject]@{
            name        = $name
            fileName    = $fileName
            location    = $location
            fileId      = $fileId
            target      = $target
            arguments   = [string]$entry.arguments
            description = [string]$entry.description
            icon        = [string]$entry.icon
        }
    }

    return [pscustomobject]@{
        appName      = $appName
        version      = $version
        logDirectory = $logDirectory
        files        = $files
        tweaks       = $tweaks
        shortcuts    = $shortcuts
        build        = $build
        uninstall    = $uninstall
        personalization = $personalization
        profiles     = $profiles
        devCatalog   = $devCatalog
        devCatalogPath = $devCatalogPath
        devCatalogError = $devCatalogError
        unknownFields = $unknownFields
    }
}

function Resolve-InstalledPath {
    param($File)

    if ($null -eq $File) { return '' }

    $candidates = @()
    if ($File.installedPath) { $candidates += (Resolve-LocalPath $File.installedPath) }
    foreach ($alt in @($File.alternatePaths)) {
        if ($alt) { $candidates += (Resolve-LocalPath $alt) }
    }

    foreach ($candidate in $candidates) {
        if ($candidate -and (Test-Path -LiteralPath $candidate -PathType Leaf)) {
            return $candidate
        }
    }
    return ''
}
