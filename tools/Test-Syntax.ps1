# ============================================================================
# ElvisLab - Verificacion de sintaxis de los scripts
# ============================================================================
# Uso:
#   .\tools\Test-Syntax.ps1              # todo el proyecto
#   .\tools\Test-Syntax.ps1 -Path .\ElvisLab.ps1
#
# Comprueba, para cada .ps1:
#   1. Errores del analizador de PowerShell (llaves, parentesis, cadenas...).
#   2. Parametros duplicados en el bloque param().
#   3. Llaves { } desbalanceadas.
#   4. Parametros que sombrean variables automaticas ($Profile, $Host, $Args...).
#
# Sale con codigo 1 si encuentra algun problema.
# ============================================================================

param(
    [string]$Path = ''
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $root) { $root = (Get-Location).Path }

$automatic = @(
    'args', 'ConsoleFileName', 'Error', 'Event', 'EventArgs', 'EventSubscriber',
    'ExecutionContext', 'false', 'foreach', 'HOME', 'Host', 'input', 'IsCoreCLR',
    'IsLinux', 'IsMacOS', 'IsWindows', 'LASTEXITCODE', 'Matches', 'MyInvocation',
    'NestedPromptLevel', 'null', 'PID', 'PROFILE', 'PSBoundParameters', 'PSCmdlet',
    'PSCommandPath', 'PSCulture', 'PSDebugContext', 'PSEdition', 'PSHOME', 'PSItem',
    'PSScriptRoot', 'PSSenderInfo', 'PSUICulture', 'PSVersionTable', 'PWD',
    'ShellId', 'StackTrace', 'switch', 'this', 'true'
)

if ($Path) {
    $target = if ([System.IO.Path]::IsPathRooted($Path)) { $Path } else { Join-Path $root $Path }
    $files = @(Get-Item -LiteralPath $target -ErrorAction Stop)
} else {
    $files = @(Get-ChildItem -Path $root -Filter '*.ps1' -Recurse -File |
        Where-Object { $_.FullName -notmatch '\\\.github\\' })
}

$problems = 0
foreach ($file in $files) {
    $relative = $file.FullName.Replace($root + '\', '')
    $tokens = $null
    $errors = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$tokens, [ref]$errors)

    $issues = @()
    foreach ($error in @($errors)) {
        $issues += ("linea {0}: {1}" -f $error.Extent.StartLineNumber, $error.Message)
    }

    if ($ast -and $ast.ParamBlock) {
        $names = @($ast.ParamBlock.Parameters | ForEach-Object { $_.Name.VariablePath.UserPath })
        foreach ($group in @($names | Group-Object -CaseSensitive:$false | Where-Object { $_.Count -gt 1 })) {
            $issues += ("parametro duplicado: `$$($group.Name)")
        }
        foreach ($name in $names) {
            if ($automatic -contains $name) {
                $issues += ("el parametro `$$name sombrea una variable automatica de PowerShell")
            }
        }
    }

    $raw = [System.IO.File]::ReadAllText($file.FullName)
    $open = ([regex]::Matches($raw, '\{')).Count
    $close = ([regex]::Matches($raw, '\}')).Count
    if ($open -ne $close) {
        $issues += ("llaves desbalanceadas: {0} abiertas y {1} cerradas" -f $open, $close)
    }

    if ($issues.Count -gt 0) {
        $problems++
        Write-Host ("REVISAR {0}" -f $relative) -ForegroundColor Red
        foreach ($issue in $issues) { Write-Host ("   - {0}" -f $issue) -ForegroundColor Yellow }
    }
}

if ($problems -eq 0) {
    Write-Host ("OK: {0} archivo(s) .ps1 sin problemas de sintaxis." -f $files.Count) -ForegroundColor Green
    exit 0
}
Write-Host ("Archivos con problemas: {0} de {1}." -f $problems, $files.Count) -ForegroundColor Red
exit 1
