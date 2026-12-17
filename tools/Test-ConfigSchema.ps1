# ============================================================================
# Validacion de config.json contra config.schema.json (spec-calidad.md RC-01)
# ============================================================================
# Uso:  .\tools\Test-ConfigSchema.ps1 [-Path config.json]
#
# - Comprueba que el JSON es valido.
# - Si Test-Json con -SchemaFile esta disponible (PowerShell 7), valida el
#   esquema completo.
# - Siempre ejecuta Read-ConfigFile, que aplica el contrato de spec.md en
#   Windows PowerShell 5.1 (donde Test-Json no existe).
# ============================================================================

param(
    [string]$Path = 'config.json'
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $root) { $root = (Get-Location).Path }

$configPath = if ([System.IO.Path]::IsPathRooted($Path)) { $Path } else { Join-Path $root $Path }
$schemaPath = Join-Path $root 'config.schema.json'
$failed = $false

if (-not (Test-Path -LiteralPath $configPath)) {
    Write-Host ("ERROR: no se encontro {0}" -f $configPath) -ForegroundColor Red
    exit 1
}

try {
    $raw = Get-Content -LiteralPath $configPath -Raw -Encoding UTF8
    $null = $raw | ConvertFrom-Json
    Write-Host 'OK: el JSON es valido.' -ForegroundColor Green
} catch {
    Write-Host ("ERROR: JSON invalido: {0}" -f $_.Exception.Message) -ForegroundColor Red
    exit 1
}

$testJson = Get-Command Test-Json -ErrorAction SilentlyContinue
if ($testJson -and (Test-Path -LiteralPath $schemaPath)) {
    try {
        $schema = Get-Content -LiteralPath $schemaPath -Raw -Encoding UTF8
        if ($raw | Test-Json -Schema $schema -ErrorAction Stop) {
            Write-Host 'OK: cumple config.schema.json.' -ForegroundColor Green
        }
    } catch {
        Write-Host ("ERROR de esquema: {0}" -f $_.Exception.Message) -ForegroundColor Red
        $failed = $true
    }
} else {
    Write-Host 'Aviso: Test-Json no disponible; se valida con el contrato de Read-ConfigFile.' -ForegroundColor Yellow
}

# Contrato de la aplicacion (funciona en 5.1 y 7).
$script:ScriptDir = $root
$script:IsCompiledExe = $false
$script:ShowConsoleOutput = $false
$script:LogFile = $null
$script:Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$script:ModuleDir = Join-Path $root 'modules'

try {
    $manifest = Get-Content -LiteralPath (Join-Path $script:ModuleDir 'manifest.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    foreach ($item in @($manifest)) { . (Join-Path $script:ModuleDir ([string]$item)) }
    $config = Read-ConfigFile -Path $configPath
    Write-Host ("OK: contrato valido ({0} programa(s), {1} ajuste(s))." -f @($config.files).Count, @($config.tweaks).Count) -ForegroundColor Green
} catch {
    Write-Host ("ERROR de contrato: {0}" -f $_.Exception.Message) -ForegroundColor Red
    $failed = $true
}

if ($failed) { exit 1 }
exit 0