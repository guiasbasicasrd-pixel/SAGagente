# ============================================================================
# ElvisLab - Descargas, verificacion, instaladores y winget
# ============================================================================

function Test-CancelRequested {
    if ([string]::IsNullOrWhiteSpace($script:CancelFile)) { return $false }
    return (Test-Path -LiteralPath $script:CancelFile)
}

function Invoke-HttpDownload {
    param(
        [string]$Url,
        [string]$Destination,
        [int]$TimeoutSec = 600,
        [scriptblock]$OnPercent
    )

    Add-Type -AssemblyName System.Net.Http -ErrorAction SilentlyContinue | Out-Null

    $client = New-Object System.Net.Http.HttpClient
    $client.Timeout = [TimeSpan]::FromSeconds($TimeoutSec)
    try {
        $client.DefaultRequestHeaders.UserAgent.ParseAdd('ElvisLab/1.1') | Out-Null
    } catch { }

    $response = $null
    try {
        $response = $client.GetAsync($Url, [System.Net.Http.HttpCompletionOption]::ResponseHeadersRead).GetAwaiter().GetResult()
        if (-not $response.IsSuccessStatusCode) {
            throw ("HTTP {0} {1}" -f [int]$response.StatusCode, $response.ReasonPhrase)
        }

        $total = $response.Content.Headers.ContentLength
        $stream = $response.Content.ReadAsStreamAsync().GetAwaiter().GetResult()

        # Limita cada lectura para que una conexion estancada no bloquee la descarga.
        if ($stream.CanTimeout) {
            try {
                $stream.ReadTimeout = [int][Math]::Min(2147483647.0, ([double]$TimeoutSec * 1000))
            } catch { }
        }

        $output = [System.IO.File]::Create($Destination)

        try {
            $buffer = New-Object byte[] 131072
            [long]$received = 0
            $started = [DateTime]::UtcNow
            while (($read = $stream.Read($buffer, 0, $buffer.Length)) -gt 0) {
                if (([DateTime]::UtcNow - $started).TotalSeconds -gt $TimeoutSec) {
                    throw ("La descarga supero el tiempo limite de {0} segundos." -f $TimeoutSec)
                }
                if (Test-CancelRequested) {
                    throw (New-Object System.OperationCanceledException('Cancelado por el usuario'))
                }
                $output.Write($buffer, 0, $read)
                $received += $read
                if ($total -gt 0 -and $OnPercent) {
                    & $OnPercent ($received / [double]$total)
                }
            }
        } catch [System.Management.Automation.MethodInvocationException] {
            $io = $_.Exception.InnerException
            $web = if ($io) { $io.InnerException } else { $null }
            if ($web -is [System.Net.WebException] -and $web.Status -eq [System.Net.WebExceptionStatus]::Timeout) {
                throw ("La descarga supero el tiempo limite de {0} segundos." -f $TimeoutSec)
            }
            throw
        } finally {
            $output.Dispose()
            $stream.Dispose()
        }
    } catch {
        Remove-Item -LiteralPath $Destination -Force -ErrorAction SilentlyContinue
        throw
    } finally {
        if ($response) { $response.Dispose() }
        $client.Dispose()
    }
}

function Get-CertificatePublisherNames {
    param([string]$Subject)

    if (-not $Subject) { return @() }

    $names = @()
    foreach ($match in [regex]::Matches($Subject, '(?:^|,\s*)(?:CN|O)=("(?:\\.|[^"])*"|[^,]*)')) {
        $value = $match.Groups[1].Value.Trim()
        if ($value.Length -ge 2 -and $value.StartsWith('"') -and $value.EndsWith('"')) {
            $value = $value.Substring(1, $value.Length - 2)
            $value = $value.Replace('\"', '"').Replace('\,', ',')
        }
        if ($value) { $names += $value }
    }
    return $names
}

function Test-TrustedPublisherSignature {
    # Comprueba que el archivo tenga firma Authenticode valida del editor
    # configurado. Lanza una excepcion con el motivo si no coincide.
    param($File, [string]$Path)

    if (-not $File.publisher) { return $false }

    $signature = Get-AuthenticodeSignature -LiteralPath $Path
    if ($signature.Status -ne 'Valid') {
        throw "La firma digital no es valida ($($signature.Status))."
    }

    $certificate = $signature.SignerCertificate
    if (-not $certificate) {
        throw 'La firma digital no incluye un certificado de firma.'
    }

    # Compara solo el nombre comun (CN) y la organizacion (O) del sujeto,
    # no cualquier campo (por ejemplo, la localidad).
    $subject = $certificate.Subject
    $names = Get-CertificatePublisherNames -Subject $subject

    foreach ($name in $names) {
        if ($name.Equals($File.publisher, [System.StringComparison]::OrdinalIgnoreCase)) {
            return $true
        }
    }

    throw "La firma pertenece a '$subject' y no al editor esperado '$($File.publisher)'."
}

function Test-FileIntegrity {
    param($File, [string]$Path)

    $hasCheck = $false
    $actual = ''
    $hashMismatch = $false

    if ($File.sha256) {
        $hasCheck = $true
        $actual = (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash
        if ($actual -ne $File.sha256) {
            $hashMismatch = $true
            if (-not $File.publisher) {
                throw "El SHA256 no coincide. Esperado: $($File.sha256). Obtenido: $actual"
            }
            # Los editores a veces vuelven a subir el instalador de la misma
            # version. Si hay editor configurado, la firma digital decide.
            Write-LogLine "El SHA256 no coincide. Se comprobara la firma digital del editor..." 'WARN'
        } else {
            Write-LogLine "SHA256 verificado: $($File.name)" 'OK'
        }
    }

    if ($File.publisher) {
        $hasCheck = $true
        try {
            [void](Test-TrustedPublisherSignature -File $File -Path $Path)
        } catch {
            if ($hashMismatch) {
                throw ("El SHA256 no coincide (esperado {0}, obtenido {1}) y la firma digital no es valida: {2}" -f $File.sha256, $actual, $_.Exception.Message)
            }
            throw
        }

        if ($hashMismatch) {
            Write-LogLine ("El editor reemplazo el instalador: hash actual {0}. Firma verificada: {1}." -f $actual, $File.publisher) 'WARN'
        } else {
            Write-LogLine "Firma digital verificada: $($File.publisher)" 'OK'
        }
    }

    if (-not $hasCheck) {
        if (-not $File.allowUnverified) {
            throw "No hay SHA256 ni editor configurado para verificar '$($File.name)'. Agrega uno o allowUnverified=true."
        }
        Write-LogLine "ADVERTENCIA: '$($File.name)' se instalara sin verificacion de integridad." 'WARN'
    }
}

function Invoke-Installer {
    param($File, [string]$Path)

    Write-LogLine ("Ejecutando instalador de {0}..." -f $File.name) 'INFO'

    $startParams = @{ PassThru = $true }
    $extension = [System.IO.Path]::GetExtension($Path).ToLowerInvariant()

    # RS-05: el motor Directo solo ejecuta .exe y .msi. Cualquier otra
    # extension (scripts, .bat, .ps1, .vbs...) se rechaza antes de lanzarla.
    if ($extension -notin @('.exe', '.msi')) {
        throw ("Extension no permitida para el motor Directo: '{0}'. Solo se admiten .exe y .msi." -f $extension)
    }

    if ($extension -eq '.msi') {
        # Los .msi se lanzan con msiexec para que los argumentos silenciosos
        # lleguen siempre (ShellExecute puede acabar mostrando la interfaz).
        $msiArguments = ('/i "{0}"' -f $Path)
        if ($File.installArgs) { $msiArguments += ' ' + $File.installArgs }
        $startParams['FilePath'] = (Join-Path $env:SystemRoot 'System32\msiexec.exe')
        $startParams['ArgumentList'] = $msiArguments
    } else {
        $startParams['FilePath'] = $Path
        if ($File.installArgs) { $startParams['ArgumentList'] = $File.installArgs }
    }

    $process = Start-Process @startParams
    if ($process) { $null = $process.Handle }
    $watch = [System.Diagnostics.Stopwatch]::StartNew()
    $timeout = [Math]::Max(30, [int]$File.installTimeoutSec)

    while (-not $process.HasExited) {
        if ($watch.Elapsed.TotalSeconds -gt $timeout) {
            # Detiene el instalador (y sus hijos) antes de informar del error.
            try { & taskkill.exe /PID $process.Id /T /F 2>$null | Out-Null } catch { }
            if (-not $process.HasExited) {
                try { $process.Kill() } catch { }
            }
            try { [void]$process.WaitForExit(5000) } catch { }
            throw ("El instalador supero el tiempo limite de {0} segundos y se detuvo." -f $timeout)
        }
        Start-Sleep -Milliseconds 500
    }

    $process.Refresh()
    $code = $process.ExitCode
    Write-LogLine ("Instalador de {0} termino con codigo {1}." -f $File.name, $code) 'INFO'

    if (@($File.successExitCodes) -notcontains $code) {
        throw "El instalador termino con codigo $code."
    }
}

function Test-WingetAvailable {
    try {
        return [bool](Get-Command winget -ErrorAction SilentlyContinue)
    } catch {
        return $false
    }
}

function Remove-AnsiSequences {
    param([string]$Text)

    if (-not $Text) { return '' }

    # OSC (titulo, hipervinculos), CSI (colores, cursores) y escapes de dos caracteres.
    $clean = [regex]::Replace($Text, '\x1B\][^\x07\x1B]*(?:\x07|\x1B\\)', '')
    $clean = [regex]::Replace($clean, '\x1B\[[0-?]*[ -/]*[@-~]', '')
    $clean = [regex]::Replace($clean, '\x1B[@-_]', '')
    # Controles restantes: NUL, backspace, tabulador vertical, etc.
    $clean = [regex]::Replace($clean, '[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]', '')
    # Normaliza CR y CRLF para que el registro tenga lineas reales.
    return [regex]::Replace($clean, '\r\n?', "`n")
}

function Get-WingetErrorCodeHex {
    # winget devuelve el HRESULT como entero negativo: se muestra en hexadecimal.
    param([int]$ExitCode)

    $value = [int64]$ExitCode
    if ($value -lt 0) { $value += 4294967296 }
    return ('0x{0:X8}' -f $value)
}

function Get-WingetErrorHint {
    # Mensaje en espanol a partir del codigo, no del texto: winget traduce sus
    # mensajes segun el idioma de Windows, pero el codigo es estable.
    # Codigos tomados de AppInstallerErrors.h (microsoft/winget-cli).
    param([int]$ExitCode)

    $map = @{
        '0x8A150001' = 'Error interno de winget.'
        '0x8A150002' = 'Argumentos no validos para winget.'
        '0x8A150005' = 'Operacion cancelada.'
        '0x8A150008' = 'No se pudo descargar el paquete.'
        '0x8A15000B' = 'El origen de winget no es valido; prueba "winget source reset --force".'
        '0x8A150010' = 'El paquete no tiene instalador aplicable a este equipo (arquitectura o version).'
        '0x8A150011' = 'La descarga no coincide con el hash del manifiesto de winget.'
        '0x8A150012' = 'El origen de winget indicado no existe.'
        '0x8A150014' = 'No se encontro ningun paquete que coincida.'
        '0x8A150015' = 'winget no tiene origenes configurados.'
        '0x8A150016' = 'La busqueda coincide con varios paquetes; usa el Id exacto.'
        '0x8A150017' = 'No se encontro el manifiesto del paquete.'
        '0x8A150019' = 'La operacion requiere ejecutar winget como Administrador.'
        '0x8A15002B' = 'La actualizacion no es aplicable.'
        '0x8A15002E' = 'El tamano descargado no coincide con el esperado.'
        '0x8A15002F' = 'El paquete no tiene informacion para desinstalarse.'
        '0x8A150030' = 'Fallo el comando de desinstalacion del paquete.'
        '0x8A15003A' = 'Una directiva del sistema bloquea la operacion.'
        '0x8A150041' = 'No se aceptaron los acuerdos del paquete.'
        '0x8A150046' = 'No se aceptaron los acuerdos del origen.'
        '0x8A150049' = 'El instalador MSI fallo.'
        '0x8A15004B' = 'No se pudieron abrir todos los origenes de winget.'
        '0x8A15004D' = 'Falta el paquete solicitado.'
        '0x8A15004F' = 'La version disponible no es mas reciente que la instalada.'
        '0x8A150050' = 'La version instalada es desconocida; no se puede actualizar.'
        '0x8A150061' = 'El paquete ya esta instalado.'
        '0x8A150065' = 'Fallo la instalacion de varios paquetes.'
        '0x8A150066' = 'Fallo la desinstalacion de varios paquetes.'
        '0x8A150086' = 'El instalador descargado esta vacio.'
        '0x8A15008E' = 'Hay una version mas reciente, pero la tecnologia de instalacion es distinta; desinstala el paquete e instala la version mas reciente.'
        '0x8A150101' = 'El paquete esta en uso; cierralo y reintenta.'
        '0x8A150103' = 'Un archivo del paquete esta en uso; cierra la aplicacion y reintenta.'
        '0x8A150104' = 'Falta una dependencia del paquete.'
        '0x8A150105' = 'No hay espacio en disco suficiente.'
        '0x8A150107' = 'Sin conexion de red.'
        '0x8A150109' = 'Hay que reiniciar para terminar la instalacion.'
        '0x8A15010A' = 'Hay que reiniciar antes de instalar.'
        '0x8A15010C' = 'El usuario cancelo la instalacion.'
        '0x8A15010D' = 'La aplicacion ya esta instalada.'
        '0x8A15010E' = 'La version que se intenta instalar es anterior a la instalada.'
        '0x8A15010F' = 'Una directiva del sistema bloquea la instalacion.'
        '0x8A150113' = 'La aplicacion no es compatible con este sistema.'
    }

    $hex = Get-WingetErrorCodeHex -ExitCode $ExitCode
    if ($map.ContainsKey($hex)) { return $map[$hex] }
    return ''
}

function Get-WingetDiagnosticLine {
    param([string]$Output)

    if (-not $Output) { return '' }

    $lines = @($Output -split "`r?`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne '' })
    if ($lines.Count -eq 0) { return '' }

    # 1) El codigo HRESULT es el unico dato que winget no traduce.
    foreach ($line in $lines) {
        if ($line -match '(?i)\b0x(?:8A15|8007|8004|800F)[0-9A-F]{4}\b') { return $line }
    }

    # 2) Sin codigo: se busca la linea que no sea parte de la tabla de
    #    resultados (columnas separadas por 2+ espacios, guiones o el pie
    #    "N actualizaciones disponibles") ni una barra de progreso.
    $candidates = @()
    foreach ($line in $lines) {
        if ($line -match '^\s*-{3,}') { continue }
        if ($line -match '^\s*\S.*?\s{2,}\S') { continue }
        if ($line -match '^\s*\d+\s+\S+') { continue }
        $candidates += $line
    }
    if ($candidates.Count -eq 0) { return $lines[$lines.Count - 1] }

    # winget imprime el mensaje de error al final de la salida.
    return $candidates[$candidates.Count - 1]
}

function Get-WingetFailureMessage {
    param($Result)

    $exit = [int]$Result.ExitCode
    $hex = Get-WingetErrorCodeHex -ExitCode $exit
    $parts = @()

    $hint = Get-WingetErrorHint -ExitCode $exit
    if ($hint) { $parts += $hint }
    if ($Result.Diagnostic) { $parts += [string]$Result.Diagnostic }

    $message = "winget termino con codigo $exit ($hex)"
    if ($parts.Count -gt 0) { $message += ': ' + ($parts -join ' ') }
    $message = $message.TrimEnd()
    if (-not $message.EndsWith('.')) { $message += '.' }
    return $message
}

function Get-WingetExecutablePath {
    $command = Get-Command winget -ErrorAction SilentlyContinue
    if ($command -and $command.Source) { return [string]$command.Source }
    return 'winget'
}

function Invoke-WingetCommand {
    param(
        [string[]]$Arguments,
        [switch]$Quiet,
        [int]$TimeoutSec = 1800
    )

    if (-not (Test-WingetAvailable)) {
        throw 'winget no esta disponible en este equipo.'
    }

    Write-LogLine ("winget " + ($Arguments -join ' ')) 'INFO'

    # winget se ejecuta en un proceso aparte para poder limitar el tiempo de
    # espera: un desinstalador que abra una ventana o se quede esperando no
    # debe bloquear ElvisLab para siempre.
    $stdoutFile = [System.IO.Path]::GetTempFileName()
    $stderrFile = [System.IO.Path]::GetTempFileName()
    $process = $null
    $rawOutput = @()
    $exitCode = 1

    try {
        $previousErrorAction = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try {
            $process = Start-Process -FilePath (Get-WingetExecutablePath) `
                -ArgumentList $Arguments `
                -NoNewWindow -PassThru `
                -RedirectStandardOutput $stdoutFile `
                -RedirectStandardError $stderrFile
            # Sin tocar Handle, Process.ExitCode queda vacio tras WaitForExit.
            if ($process) { $null = $process.Handle }
        } finally {
            $ErrorActionPreference = $previousErrorAction
        }

        $timeout = [Math]::Max(30, $TimeoutSec)
        if (-not $process.WaitForExit($timeout * 1000)) {
            try { & taskkill.exe /PID $process.Id /T /F 2>$null | Out-Null } catch { }
            try { if (-not $process.HasExited) { $process.Kill() } } catch { }
            throw ("winget supero el tiempo limite de {0} segundos y se detuvo." -f $timeout)
        }

        $process.Refresh()
        $exitCode = $process.ExitCode

        foreach ($file in @($stdoutFile, $stderrFile)) {
            $text = Get-Content -LiteralPath $file -Raw -Encoding UTF8 -ErrorAction SilentlyContinue
            if ($text) { $rawOutput += $text }
        }
    } finally {
        Remove-Item -LiteralPath $stdoutFile, $stderrFile -Force -ErrorAction SilentlyContinue
    }

    $output = Remove-AnsiSequences (($rawOutput | Out-String).Trim())
    $diagnostic = Get-WingetDiagnosticLine -Output $output

    if (-not $Quiet -and $output) {
        $lines = @($output -split "`n" | Where-Object { $_.Trim() -ne '' })
        if ($lines.Count -gt 40) {
            # Conserva el inicio (donde winget suele explicar el error) y el final.
            $lines = @($lines[0..4]) + @('...') + @($lines[($lines.Count - 35)..($lines.Count - 1)])
        }
        foreach ($line in $lines) {
            Write-LogLine ('  ' + $line.TrimEnd()) 'INFO'
        }
    }

    return [pscustomobject]@{
        ExitCode   = $exitCode
        Output     = $output
        Diagnostic = $diagnostic
    }
}

function Get-WingetInstalledIds {
    # Averigua que paquetes ya estan instalados con UNA sola llamada a winget.
    # Los Id de winget no se traducen, asi que buscar el id como palabra en la
    # salida funciona en cualquier idioma.
    param([string[]]$Ids = @())

    $result = @{}
    if (-not (Test-WingetAvailable)) { return $result }

    $wanted = @($Ids | ForEach-Object { ([string]$_).Trim() } | Where-Object { $_ } | Select-Object -Unique)
    if ($wanted.Count -eq 0) { return $result }

    $list = Invoke-WingetCommand -Arguments @('list', '--accept-source-agreements', '--disable-interactivity') -Quiet
    if ($list.ExitCode -ne 0 -or -not $list.Output) { return $result }

    $lines = @($list.Output -split "`n")
    foreach ($id in $wanted) {
        $pattern = '(?i)(?:^|\s)' + [regex]::Escape($id) + '(?:\s|$)'
        foreach ($line in $lines) {
            if ($line -match $pattern) {
                $result[$id.ToLowerInvariant()] = $true
                break
            }
        }
    }
    return $result
}

function Invoke-WingetInstallOrUpgrade {
    param($File)

    if (-not $File.wingetId) {
        throw "No hay wingetId configurado para '$($File.name)'."
    }

    $installed = Resolve-InstalledPath -File $File
    $verb = if ($installed) { 'upgrade' } else { 'install' }

    $wingetArgs = @(
        $verb,
        '--id', $File.wingetId,
        '--exact',
        '--silent',
        '--accept-source-agreements',
        '--accept-package-agreements',
        '--disable-interactivity',
        '--source', 'winget'
    )

    $result = Invoke-WingetCommand -Arguments $wingetArgs

    if ($verb -eq 'upgrade' -and $result.ExitCode -eq -1978335212) {
        Write-LogLine "winget no reconoce '$($File.name)' como paquete instalado; se intenta instalar." 'WARN'
        $verb = 'install'
        $wingetArgs[0] = 'install'
        $result = Invoke-WingetCommand -Arguments $wingetArgs
    }

    if ($result.ExitCode -eq 0) {
        Write-LogLine "winget: $($File.name) completado." 'OK'
        return 'ok'
    }

    # Ya esta en la ultima version / ya esta instalado.
    if ($verb -eq 'upgrade' -and $result.ExitCode -eq -1978335189) {
        Write-LogLine "winget: $($File.name) ya esta en la ultima version." 'OK'
        return 'uptodate'
    }

    # PACKAGE_ALREADY_INSTALLED (0x8A150061) / INSTALL_ALREADY_INSTALLED (0x8A15010D).
    if (@(-1978335135, -1978334963) -contains $result.ExitCode) {
        Write-LogLine "winget: $($File.name) ya estaba instalado." 'OK'
        return 'uptodate'
    }

    # Un fallo real no se considera exito aunque la ruta configurada ya exista.
    throw (Get-WingetFailureMessage -Result $result)
}

function Invoke-WingetUpgradeFile {
    param($File)

    if (-not $File.wingetId) {
        throw "No hay wingetId configurado para '$($File.name)'."
    }

    $wingetArgs = @(
        'upgrade',
        '--id', $File.wingetId,
        '--exact',
        '--silent',
        '--accept-source-agreements',
        '--accept-package-agreements',
        '--disable-interactivity',
        '--source', 'winget'
    )

    $result = Invoke-WingetCommand -Arguments $wingetArgs

    if ($result.ExitCode -eq 0) { return 'updated' }
    if ($result.ExitCode -eq -1978335189) { return 'uptodate' }
    if ($result.ExitCode -eq -1978335212) { return 'skipped' }
    if ($result.ExitCode -eq -1978335090) { return 'unsupported' }

    throw (Get-WingetFailureMessage -Result $result)
}

function Invoke-WingetUninstallFile {
    param($File)
 
    if (-not $File.wingetId) {
        throw "No hay wingetId configurado para '$($File.name)'."
    }

    if (-not (Test-WingetAvailable)) {
        Write-LogLine "winget no esta disponible; no se puede desinstalar '$($File.name)'." 'WARN'
        return $false
    }

    $wingetArgs = @(
        'uninstall',
        '--id', $File.wingetId,
        '--exact',
        '--silent',
        '--accept-source-agreements',
        '--disable-interactivity',
        '--source', 'winget'
    )

    $result = Invoke-WingetCommand -Arguments $wingetArgs -TimeoutSec 600

    if ($result.ExitCode -eq 0) {
        if ($File.id) { Remove-InstallJournalEntry -Id $File.id }
        Clear-InventoryCache
        return $true
    }
    if ($result.ExitCode -eq -1978335212) {
        Write-LogLine "winget no encontro '$($File.name)' instalado." 'WARN'
        return $false
    }

    throw (Get-WingetFailureMessage -Result $result)
}

function Get-WingetUpgradeCount {
    param([string]$Output)

    if (-not $Output) { return 0 }

    # 1) Pie de tabla en cualquier idioma: "5 upgrades available.",
    #    "5 actualizaciones disponibles.", "5 Verfugbare Updates."...
    $match = [regex]::Match($Output, '(?im)^\s*(\d+)\s+.*(?:available|disponibles|verf\S*gbar|disponibili|dispon\S*veis|beschikbaar)\s*\.?\s*$')
    if ($match.Success) { return [int]$match.Groups[1].Value }

    # 2) Respaldo independiente del idioma: contar las filas de la tabla. Las
    #    columnas de winget van separadas por 2+ espacios; el pie no.
    $lines = $Output -split "`r?`n"
    $separator = -1
    for ($index = 0; $index -lt $lines.Count; $index++) {
        # winget usa una linea de guiones contiguos (a veces separados por un
        # espacio en tablas estrechas): ambas formas son validas.
        if ($lines[$index] -match '^\s*-{3,}(?:[\s]*-{3,})*\s*$') { $separator = $index; break }
    }
    if ($separator -lt 0) { return 0 }

    $count = 0
    for ($index = $separator + 1; $index -lt $lines.Count; $index++) {
        $line = $lines[$index]
        if ([string]::IsNullOrWhiteSpace($line)) { break }
        if ($line -notmatch '\S\s{2,}\S') { break }
        $count++
    }
    return $count
}

function Invoke-ElvisWingetUpgradeAll {
    param(
        [switch]$DryRun,
        [scriptblock]$OnProgress
    )

    if (-not (Test-WingetAvailable)) {
        throw 'winget no esta disponible en este equipo.'
    }

    if ($OnProgress) { & $OnProgress 5 'Buscando actualizaciones con winget...' | Out-Null }

    # Consulta de solo lectura: no instala nada.
    $listResult = Invoke-WingetCommand -Arguments @(
        'upgrade',
        '--include-unknown',
        '--accept-source-agreements',
        '--disable-interactivity'
    ) -TimeoutSec 600

    $pending = Get-WingetUpgradeCount -Output $listResult.Output

    $summary = [pscustomobject]@{
        Pending  = $pending
        ExitCode = $listResult.ExitCode
        DryRun   = [bool]$DryRun
    }

    if ($DryRun) { return $summary }

    if ($pending -eq 0) {
        return $summary
    }

    if ($OnProgress) { & $OnProgress 25 'Actualizando aplicaciones con winget...' | Out-Null }

    $result = Invoke-WingetCommand -Arguments @(
        'upgrade',
        '--all',
        '--include-unknown',
        '--silent',
        '--accept-package-agreements',
        '--accept-source-agreements',
        '--disable-interactivity'
    ) -TimeoutSec 3600
    $summary.ExitCode = $result.ExitCode

    if ($result.ExitCode -eq 0) {
        Write-LogLine 'winget: actualizacion masiva completada.' 'OK'
        return $summary
    }

    # UPDATE_NOT_APPLICABLE / NO_APPLICATIONS_FOUND: no queda nada por actualizar.
    if (@(-1978335189, -1978335212) -contains $result.ExitCode) {
        Write-LogLine 'winget: no quedan actualizaciones aplicables.' 'OK'
        $summary.Pending = 0
        return $summary
    }

    throw (Get-WingetFailureMessage -Result $result)
}
