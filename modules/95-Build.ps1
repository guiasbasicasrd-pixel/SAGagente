# ============================================================================
# ElvisLab - Empaquetado con ps2exe
# ============================================================================

function Add-CertificateToStore {
    param(
        [System.Security.Cryptography.X509Certificates.X509Certificate2]$Certificate,
        [string]$StoreName,
        [string]$StoreLocation = 'CurrentUser'
    )

    try {
        $store = New-Object System.Security.Cryptography.X509Certificates.X509Store($StoreName, $StoreLocation)
        $store.Open('ReadWrite')
        try {
            $exists = @($store.Certificates | Where-Object { $_.Thumbprint -eq $Certificate.Thumbprint }).Count -gt 0
            if (-not $exists) { $store.Add($Certificate) }
        } finally {
            $store.Close()
        }
        return $true
    } catch {
        Write-LogLine ("No se pudo agregar el certificado a {0}\{1}: {2}" -f $StoreLocation, $StoreName, $_.Exception.Message) 'WARN'
        return $false
    }
}

function Get-BuildSigningCertificate {
    param($Build)

    # 1. PFX indicado en la configuracion.
    if ($Build.pfxPath) {
        $pfxPath = Resolve-LocalPath $Build.pfxPath
        if (-not (Test-Path -LiteralPath $pfxPath -PathType Leaf)) {
            throw "No se encontro el archivo PFX: $pfxPath"
        }
        # RS-07: la contrasena se lee del entorno, no de config.json.
        $pfxPassword = [string]$env:ELVISLAB_PFX_PASSWORD
        if (-not $pfxPassword -and $Build.pfxPassword) {
            Write-LogLine 'RS-07: la contrasena del PFX no debe estar en config.json; define ELVISLAB_PFX_PASSWORD.' 'WARN'
            $pfxPassword = [string]$Build.pfxPassword
        }
        if (-not $pfxPassword) {
            throw 'El PFX requiere contrasena: define la variable de entorno ELVISLAB_PFX_PASSWORD.'
        }
        # La contrasena llega de ELVISLAB_PFX_PASSWORD y el constructor de
        # X509Certificate2 exige un SecureString; no se almacena en disco.
        $secure = New-Object System.Security.SecureString
        foreach ($character in $pfxPassword.ToCharArray()) { $secure.AppendChar($character) }
        $secure.MakeReadOnly()
        return New-Object System.Security.Cryptography.X509Certificates.X509Certificate2($pfxPath, $secure, 'Exportable')
    }

    # 2. Certificado ya instalado, por huella.
    if ($Build.certificateThumbprint) {
        $thumb = ($Build.certificateThumbprint -replace '\s', '').ToUpperInvariant()
        $cert = Get-ChildItem Cert:\CurrentUser\My -CodeSigningCert -ErrorAction SilentlyContinue |
            Where-Object { $_.Thumbprint -eq $thumb } | Select-Object -First 1
        if (-not $cert) {
            throw "No se encontro un certificado de firma de codigo con huella $thumb en CurrentUser\My."
        }
        return $cert
    }

    # 3. Reutilizar o crear un certificado autofirmado propio.
    $existing = Get-ChildItem Cert:\CurrentUser\My -CodeSigningCert -ErrorAction SilentlyContinue |
        Where-Object { $_.Subject -like '*CN=ElvisLab*' } | Select-Object -First 1
    if ($existing) { return $existing }

    Write-LogLine 'No hay certificado de firma; creando uno autofirmado (CN=ElvisLab)...' 'INFO'
    return New-SelfSignedCertificate -Type CodeSigningCert -Subject 'CN=ElvisLab' `
        -CertStoreLocation 'Cert:\CurrentUser\My' -KeyUsage DigitalSignature `
        -NotAfter (Get-Date).AddYears(5)
}

function Invoke-BuildSigning {
    param($Config, [string]$Path)

    $build = $Config.build
    if (-not $build -or -not $build.sign) { return $false }

    try {
        if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
            Write-LogLine "No se puede firmar: no existe $Path" 'WARN'
            return $false
        }

        $certificate = Get-BuildSigningCertificate -Build $build

        # RS-07: nunca se instala el certificado en 'Root' automaticamente.
        # Solo 'TrustedPublisher' y solo si build.trustSelfSigned = true; el
        # usuario decide confiar en el editor, no en toda la cadena.
        $selfSigned = $certificate.Subject -like '*CN=ElvisLab*'
        if ($selfSigned -and $build.trustSelfSigned) {
            [void](Add-CertificateToStore -Certificate $certificate -StoreName 'TrustedPublisher')
            [void](Add-CertificateToStore -Certificate $certificate -StoreName 'TrustedPublisher' -StoreLocation 'LocalMachine')
        } elseif ($selfSigned) {
            Write-LogLine 'Certificado autofirmado: no se agrega a ningun almacen (build.trustSelfSigned = false).' 'INFO'
        }

        $parameters = @{
            FilePath      = $Path
            Certificate   = $certificate
            HashAlgorithm = 'SHA256'
        }
        if ($build.timestampServer) { $parameters['TimestampServer'] = [string]$build.timestampServer }

        $result = Set-AuthenticodeSignature @parameters
        if ($result.Status -ne 'Valid') {
            # RS-07: con el certificado autofirmado fuera de 'Root' es normal que
            # la cadena no sea de confianza en este equipo. La firma sigue siendo
            # valida criptograficamente; solo no hay raiz de confianza local.
            if ($selfSigned -and $result.Status -eq 'UnknownError') {
                Write-LogLine ("Firma aplicada con certificado autofirmado (estado '{0}': no hay raiz de confianza local)." -f $result.Status) 'INFO'
                Write-LogLine 'Para confiar en este equipo, importa el certificado en TrustedPublisher o usa build.trustSelfSigned = true.' 'INFO'
                return $true
            }
            Write-LogLine "La firma se aplico pero Windows la marca como '$($result.Status)'. Revisa el certificado." 'WARN'
            return $false
        }

        Write-LogLine ("Firmado digitalmente con '{0}' (huella {1})." -f $certificate.Subject, $certificate.Thumbprint) 'OK'
        if ($selfSigned) {
            Write-LogLine 'El certificado es autofirmado: en otros equipos aparecera como editor desconocido hasta instalar el certificado.' 'WARN'
        }
        return $true
    } catch {
        Write-LogLine "ERROR al firmar el .exe: $($_.Exception.Message)" 'WARN'
        return $false
    }
}

function Invoke-BuildExe {
    param($Config)

    $command = Get-Command ps2exe -ErrorAction SilentlyContinue
    if (-not $command) { $command = Get-Command Invoke-PS2EXE -ErrorAction SilentlyContinue }
    if (-not $command) {
        Write-LogLine 'ps2exe no esta instalado. Ejecuta: Install-Module ps2exe -Scope CurrentUser -Force' 'ERROR'
        return 1
    }

    $entryPath = $script:EntryScriptPath
    if (-not $entryPath -or -not (Test-Path -LiteralPath $entryPath)) {
        Write-LogLine 'No se puede compilar: no se conoce la ruta de ElvisLab.ps1.' 'ERROR'
        return 1
    }

    $moduleDir = Join-Path $script:ScriptDir 'modules'
    $manifestPath = Join-Path $moduleDir 'manifest.json'
    if (-not (Test-Path -LiteralPath $manifestPath)) {
        Write-LogLine "No se encontro el manifiesto de modulos: $manifestPath" 'ERROR'
        return 1
    }

    try {
        $moduleData = Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
        $moduleFiles = @($moduleData)
    } catch {
        Write-LogLine "No se pudo leer el manifiesto de modulos: $($_.Exception.Message)" 'ERROR'
        return 1
    }

    $builder = New-Object System.Text.StringBuilder
    foreach ($moduleFile in $moduleFiles) {
        $modulePath = Join-Path $moduleDir $moduleFile
        if (-not (Test-Path -LiteralPath $modulePath)) {
            Write-LogLine "No se encontro el modulo: $modulePath" 'ERROR'
            return 1
        }
        [void]$builder.AppendLine('# ----------------------------------------------------------------------------')
        [void]$builder.AppendLine("# Modulo: $moduleFile")
        [void]$builder.AppendLine('# ----------------------------------------------------------------------------')
        [void]$builder.AppendLine((Get-Content -LiteralPath $modulePath -Raw -Encoding UTF8))
    }

    $launcher = Get-Content -LiteralPath $entryPath -Raw -Encoding UTF8
    $startMarker = '# >>> ELVISLAB MODULES'
    $endMarker = '# <<< ELVISLAB MODULES'
    $start = $launcher.IndexOf($startMarker)
    $end = $launcher.IndexOf($endMarker)
    if ($start -lt 0 -or $end -lt 0 -or $end -le $start) {
        Write-LogLine 'No se encontraron los marcadores de modulos en ElvisLab.ps1.' 'ERROR'
        return 1
    }
    $end += $endMarker.Length

    $bundle = $launcher.Substring(0, $start) + $builder.ToString() + $launcher.Substring($end)

    $buildDir = Join-Path $env:TEMP 'ElvisLab\build'
    New-Item -ItemType Directory -Path $buildDir -Force | Out-Null
    $bundlePath = Join-Path $buildDir 'ElvisLab.bundle.ps1'
    [System.IO.File]::WriteAllText($bundlePath, $bundle, $script:Utf8NoBom)

    $outputPath = Join-Path $script:ScriptDir 'ElvisLab.exe'
    # La version del .exe sale de config.json (antes estaba fija en 1.6.0.0).
    $versionParts = @(([string]$Config.version) -split '\.')
    while ($versionParts.Count -lt 4) { $versionParts += '0' }
    $exeVersion = ($versionParts[0..3] -join '.')

    $parameters = @{
        inputFile  = $bundlePath
        outputFile = $outputPath
        noConsole  = $true
        requireAdmin = $true
        STA        = $true
        x64        = $true
        DPIAware   = $true
        winFormsDPIAware = $true
        title      = $Config.appName
        description = 'Instalador de programas y ajustes para Windows'
        product    = $Config.appName
        version    = $exeVersion
    }

    $iconPath = Join-Path $script:ScriptDir 'Resources\ElvisLab.ico'
    if (Test-Path -LiteralPath $iconPath) { $parameters['iconFile'] = $iconPath }

    $accepted = @{}
    foreach ($key in $parameters.Keys) {
        if ($command.Parameters.ContainsKey($key)) { $accepted[$key] = $parameters[$key] }
    }

    Write-LogLine ("Compilando {0} con ps2exe (bundle de {1} modulos)..." -f $outputPath, $moduleFiles.Count) 'INFO'
    try {
        & $command @accepted
        if (-not (Test-Path -LiteralPath $outputPath)) {
            Write-LogLine 'ps2exe termino pero no genero el .exe.' 'ERROR'
            return 1
        }
        $info = Get-Item -LiteralPath $outputPath
        Write-LogLine ("OK: {0} generado ({1:N0} bytes)." -f $outputPath, $info.Length) 'OK'

        # Firma digital automatica (configurable en config.json -> build).
        if ($Config.build -and $Config.build.sign) {
            if (-not (Invoke-BuildSigning -Config $Config -Path $outputPath)) {
                Write-LogLine 'El .exe se genero, pero sin firma digital valida.' 'WARN'
            }
        } else {
            Write-LogLine 'Firma digital desactivada en config.json (build.sign = false).' 'INFO'
        }

        # RS-09: se publica el hash del artefacto.
        try {
            $hash = (Get-FileHash -LiteralPath $outputPath -Algorithm SHA256).Hash
            Write-LogLine ("SHA256 de {0}: {1}" -f (Split-Path -Leaf $outputPath), $hash) 'INFO'
        } catch { }

        return 0
    } catch {
        Write-LogLine "ERROR al compilar: $($_.Exception.Message)" 'ERROR'
        return 1
    } finally {
        Remove-Item -LiteralPath $bundlePath -Force -ErrorAction SilentlyContinue
    }
}
