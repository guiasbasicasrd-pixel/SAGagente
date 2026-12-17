# ============================================================================
# ElvisLab - Generador del paquete de iconos del listado de desarrolladores
# ============================================================================
# Uso:
#   .\tools\Update-DevIcons.ps1            # descarga los que falten
#   .\tools\Update-DevIcons.ps1 -Force     # vuelve a descargar todos
#   .\tools\Update-DevIcons.ps1 -Only git,docker
#
# Para cada paquete del listado (top100-dev.json):
#   1. Lee el manifiesto de winget para obtener la web oficial (PackageUrl).
#   2. Busca el icono declarado en esa web (apple-touch-icon, rel=icon).
#   3. Si no hay, prueba /favicon.ico y servicios de favicon por dominio.
#   4. Normaliza a PNG 64x64 con transparencia en Resources\DevIcons\<id>.png
#
# Los iconos se guardan en el repositorio para que la app no dependa de la red.
# ============================================================================

param(
    [switch]$Force,
    [string[]]$Only = @()
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
Add-Type -AssemblyName System.Drawing

$root = Split-Path -Parent $PSScriptRoot
if (-not $root) { $root = (Get-Location).Path }
$devFile = Join-Path $root 'top100-dev.json'
$outDir = Join-Path $root 'Resources\DevIcons'
New-Item -ItemType Directory -Path $outDir -Force | Out-Null

# Iconos mantenidos a mano: se editan fuera del script y no se descargan ni se
# sobrescriben, ni siquiera con -Force. naps2.png lo usa el catalogo propio de
# config.json (campo "icon"), no el listado de desarrolladores.
$keepIds = @('naps2')

# Respaldos manuales: { "id": "https://.../icono.png" }. Se usan antes que la
# busqueda automatica y sirven para los paquetes cuya web no publica icono.
$overrideFile = Join-Path $outDir 'icon-sources.json'
$overrides = @{}
if (Test-Path -LiteralPath $overrideFile) {
    try {
        $parsedOverrides = Get-Content -LiteralPath $overrideFile -Raw -Encoding UTF8 | ConvertFrom-Json
        foreach ($property in $parsedOverrides.PSObject.Properties) {
            if ($property.Value) { $overrides[$property.Name] = [string]$property.Value }
        }
    } catch {
        Write-Host ("Aviso: no se pudo leer {0}: {1}" -f $overrideFile, $_.Exception.Message) -ForegroundColor Yellow
    }
}

if (-not (Test-Path -LiteralPath $devFile)) { throw "No se encontro $devFile" }
# Ojo: en PowerShell 5.1, @( ... | ConvertFrom-Json) con un array JSON devuelve
# UN elemento (el array envuelto). Hay que asignar primero y luego envolver.
$parsed = Get-Content -LiteralPath $devFile -Raw -Encoding UTF8 | ConvertFrom-Json
$entries = @($parsed)
if ($Only.Count -gt 0) {
    $entries = @($entries | Where-Object { $Only -contains $_.id })
}
Write-Host ("Iconos a procesar: {0}" -f $entries.Count) -ForegroundColor Cyan

$utf8NoBom = New-Object System.Text.UTF8Encoding($false)

function Get-WingetVersions {
    param([string]$Id)
    try {
        $out = & winget show --id $Id --exact --versions --accept-source-agreements --disable-interactivity 2>&1 | Out-String
    } catch { return @() }
    return @($out -split "`r?`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ -match '^[0-9][0-9A-Za-z.+_-]*$' })
}

function Get-ManifestHomepage {
    # La web oficial esta en el manifiesto locale; se prueban varias versiones
    # porque el mirror de GitHub va por detras del origen de winget.
    param([string]$Id)

    $parts = $Id -split '\.'
    $publisher = $parts[0]
    $package = ($parts[1..($parts.Count - 1)] -join '.')
    $versions = @(Get-WingetVersions -Id $Id | Select-Object -First 6)
    foreach ($version in $versions) {
        $encoded = [uri]::EscapeDataString($version)
        foreach ($locale in @('en-US', 'es-ES')) {
            $url = "https://raw.githubusercontent.com/microsoft/winget-pkgs/master/manifests/$($publisher.Substring(0,1).ToLower())/$publisher/$package/$encoded/$Id.locale.$locale.yaml"
            try {
                $text = (Invoke-WebRequest -Uri $url -UseBasicParsing -TimeoutSec 25).Content
            } catch { continue }
            $match = [regex]::Match($text, '(?m)^PackageUrl:\s*(\S+)')
            if ($match.Success) { return $match.Groups[1].Value }
        }
    }
    return ''
}

function Get-DomainFromUrl {
    param([string]$Url)
    try {
        $hostName = ([uri]$Url).Host.ToLowerInvariant()
        return ($hostName -replace '^www\.', '')
    } catch { return '' }
}

function Get-PackageHomepage {
    # 1) Manifiesto (exacto). 2) Etiqueta "homepage" de winget show en varios
    # idiomas. 3) Dominio que mas se repite en la ficha del paquete.
    param([string]$Id)

    $homepage = ''
    try { $homepage = Get-ManifestHomepage -Id $Id } catch { }
    if ($homepage) { return $homepage }

    $text = ''
    try { $text = & winget show --id $Id --exact --accept-source-agreements --disable-interactivity 2>&1 | Out-String } catch { }
    if (-not $text) { return '' }

    # Etiquetas ASCII a proposito: Windows PowerShell 5.1 lee los .ps1 como
    # ANSI y cualquier acento literal se corrompe. El resto de idiomas cae en
    # el respaldo por dominio.
    $labels = 'Homepage|P\S*gina principal|P\S*gina inicial|Page d''accueil|Startseite|Pagina iniziale|Startpagina|Strona g\S*wna|Domovsk\S* str\S*nka|Ana sayfa|Trang ch\S*'
    $match = [regex]::Match($text, "(?im)^\s*(?:$labels)\s*:\s*(https?://\S+)")
    if ($match.Success) { return $match.Groups[1].Value }

    # Ultimo recurso: el dominio mas repetido entre los enlaces de la ficha
    # (editor, soporte, licencia e instalador suelen compartir el del fabricante).
    $counts = @{}
    foreach ($m in [regex]::Matches($text, 'https?://[^\s\)]+')) {
        $domain = Get-DomainFromUrl -Url $m.Value
        if (-not $domain) { continue }
        if ($domain -in @('github.com', 'aka.ms', 'docs.microsoft.com', 'learn.microsoft.com', 'go.microsoft.com')) { continue }
        if (-not $counts.ContainsKey($domain)) { $counts[$domain] = 0 }
        $counts[$domain]++
    }
    if ($counts.Count -eq 0) { return '' }
    $best = $counts.GetEnumerator() | Sort-Object -Property Value -Descending | Select-Object -First 1
    return ('https://' + $best.Key + '/')
}

function Get-SiteIconUrl {
    param([string]$Homepage)

    if (-not $Homepage) { return '' }
    $html = ''
    try { $html = (Invoke-WebRequest -Uri $Homepage -UseBasicParsing -TimeoutSec 25).Content } catch { return '' }

    $base = [uri]$Homepage
    $candidates = @()

    # apple-touch-icon: casi siempre el logo en 180x180 o mas.
    foreach ($m in [regex]::Matches($html, '(?is)<link[^>]+rel=["'']apple-touch-icon[^"'']*["''][^>]*>')) {
        $h = [regex]::Match($m.Value, 'href=["'']([^"'']+)["'']')
        if ($h.Success) { $candidates += $h.Groups[1].Value }
    }

    # rel=icon, ordenados por "sizes" declarado (mayor primero).
    $icons = @()
    foreach ($m in [regex]::Matches($html, '(?is)<link[^>]+rel=["''][^"'']*icon[^"'']*["''][^>]*>')) {
        $h = [regex]::Match($m.Value, 'href=["'']([^"'']+)["'']')
        if (-not $h.Success) { continue }
        $s = [regex]::Match($m.Value, 'sizes=["''](\d+)')
        $size = if ($s.Success) { [int]$s.Groups[1].Value } else { 0 }
        $icons += [pscustomobject]@{ Url = $h.Groups[1].Value; Size = $size }
    }
    $candidates += @($icons | Sort-Object -Property Size -Descending | ForEach-Object { $_.Url })

    foreach ($candidate in $candidates) {
        try { return ([uri]::new($base, $candidate)).AbsoluteUri } catch { }
    }
    return ''
}

function Get-ImageFromUrl {
    # Devuelve un Bitmap o $null. Descarta respuestas que no son imagen.
    param([string]$Url)

    if (-not $Url) { return $null }
    $temp = [System.IO.Path]::GetTempFileName()
    try {
        Invoke-WebRequest -Uri $Url -OutFile $temp -UseBasicParsing -TimeoutSec 25
        $bytes = [System.IO.File]::ReadAllBytes($temp)
        if ($bytes.Length -lt 100) { return $null }
        $stream = New-Object System.IO.MemoryStream(, $bytes)
        $image = [System.Drawing.Image]::FromStream($stream)
        if ($image.Width -lt 16 -or $image.Height -lt 16) { $image.Dispose(); return $null }
        $bitmap = New-Object System.Drawing.Bitmap($image)
        $image.Dispose()
        return $bitmap
    } catch {
        return $null
    } finally {
        Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue
    }
}

function Save-IconPng {
    param($Bitmap, [string]$Path)

    $size = 64
    $target = New-Object System.Drawing.Bitmap($size, $size, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $graphics = [System.Drawing.Graphics]::FromImage($target)
    try {
        $graphics.Clear([System.Drawing.Color]::Transparent)
        $graphics.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
        $graphics.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
        $graphics.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality

        # Ajuste conservando la proporcion, centrado.
        $scale = [Math]::Min($size / $Bitmap.Width, $size / $Bitmap.Height)
        $width = [int][Math]::Round($Bitmap.Width * $scale)
        $height = [int][Math]::Round($Bitmap.Height * $scale)
        $x = [int](($size - $width) / 2)
        $y = [int](($size - $height) / 2)
        $graphics.DrawImage($Bitmap, $x, $y, $width, $height)
    } finally {
        $graphics.Dispose()
    }
    try { $target.Save($Path, [System.Drawing.Imaging.ImageFormat]::Png) } finally { $target.Dispose() }
}

$ok = 0
$skipped = 0
$failed = @()

foreach ($entry in $entries) {
    $target = Join-Path $outDir ($entry.id + '.png')
    if ($keepIds -contains $entry.id) {
        Write-Host ("  MANUAL {0,-22} conservado" -f $entry.id) -ForegroundColor DarkGray
        $skipped++
        continue
    }
    if (-not $Force -and (Test-Path -LiteralPath $target)) { $skipped++; continue }

    $homepage = ''
    try { $homepage = Get-PackageHomepage -Id $entry.wingetId } catch { }
    $host_ = ''
    if ($homepage) { try { $host_ = ([uri]$homepage).Host } catch { } }

    $urls = @()
    if ($overrides.ContainsKey($entry.id)) { $urls += $overrides[$entry.id] }
    $declared = ''
    try { $declared = Get-SiteIconUrl -Homepage $homepage } catch { }
    if ($declared) { $urls += $declared }
    if ($homepage) {
        try { $urls += ([uri]::new([uri]$homepage, '/favicon.ico')).AbsoluteUri } catch { }
    }
    if ($host_) {
        $urls += "https://www.google.com/s2/favicons?domain=$host_&sz=256"
        $urls += "https://icons.duckduckgo.com/ip3/$host_.ico"
    }

    $bitmap = $null
    $usedUrl = ''
    $bestScore = 0
    foreach ($url in @($urls | Select-Object -Unique)) {
        $candidate = Get-ImageFromUrl -Url $url
        if (-not $candidate) { continue }
        # Se queda con el icono de mayor resolucion real, no con el primero.
        $score = [Math]::Min($candidate.Width, $candidate.Height)
        if ($score -gt $bestScore) {
            if ($bitmap) { $bitmap.Dispose() }
            $bitmap = $candidate
            $usedUrl = $url
            $bestScore = $score
        } else {
            $candidate.Dispose()
        }
        if ($bestScore -ge 180) { break }
    }

    if (-not $bitmap) {
        $failed += [pscustomobject]@{ Id = $entry.id; Winget = $entry.wingetId; Motivo = 'sin icono descargable'; Web = $homepage }
        Write-Host ("  FALLO  {0,-22} {1}" -f $entry.id, $entry.wingetId) -ForegroundColor DarkYellow
        continue
    }

    try {
        Save-IconPng -Bitmap $bitmap -Path $target
        $ok++
        Write-Host ("  OK     {0,-22} {1}x{2}  {3}" -f $entry.id, $bitmap.Width, $bitmap.Height, (Split-Path -Leaf $usedUrl)) -ForegroundColor Green
    } catch {
        $failed += [pscustomobject]@{ Id = $entry.id; Winget = $entry.wingetId; Motivo = $_.Exception.Message; Web = $homepage }
        Write-Host ("  FALLO  {0,-22} {1}" -f $entry.id, $_.Exception.Message) -ForegroundColor Red
    } finally {
        $bitmap.Dispose()
    }
}

Write-Host ''
Write-Host ("Iconos generados: {0}; ya existentes: {1}; fallos: {2}" -f $ok, $skipped, $failed.Count) -ForegroundColor Cyan
if ($failed.Count -gt 0) {
    Write-Host 'Sin icono (se mostraran las iniciales):' -ForegroundColor Yellow
    foreach ($f in $failed) { Write-Host ("  {0,-22} {1,-42} {2}" -f $f.Id, $f.Winget, $f.Motivo) }
    $report = Join-Path $outDir 'missing-icons.json'
    ($failed | ConvertTo-Json -Depth 4) | Set-Content -LiteralPath $report -Encoding UTF8
    Write-Host ("Informe: {0}" -f $report) -ForegroundColor Yellow
} else {
    Remove-Item -LiteralPath (Join-Path $outDir 'missing-icons.json') -Force -ErrorAction SilentlyContinue
}
