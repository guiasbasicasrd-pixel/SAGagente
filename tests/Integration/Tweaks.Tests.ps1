# ============================================================================
# Pruebas de integracion (spec-calidad.md RC-04)
# ============================================================================
# Solo tocan HKCU en una clave temporal y una carpeta temporal.
# No requieren Administrador ni modifican HKLM, servicios ni Explorer.
# ============================================================================

BeforeAll {
    $root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
    $script:ProjectRoot = $root
    $script:ScriptDir = $root
    $script:IsCompiledExe = $false
    $script:ShowConsoleOutput = $false
    $script:LogFile = $null
    $script:Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    $script:ModuleDir = Join-Path $root 'modules'

    $manifest = Get-Content -LiteralPath (Join-Path $script:ModuleDir 'manifest.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    foreach ($item in @($manifest)) { . (Join-Path $script:ModuleDir ([string]$item)) }

    $script:ProbeKey = 'HKCU:\Software\ElvisLabTests\' + [guid]::NewGuid().ToString('N')
    New-Item -Path $script:ProbeKey -Force | Out-Null

    $script:UndoStore = Get-TweakUndoStorePath
    $script:UndoBackup = if (Test-Path -LiteralPath $script:UndoStore) { Get-Content -LiteralPath $script:UndoStore -Raw } else { $null }
}

AfterAll {
    if (Test-Path -LiteralPath $script:ProbeKey) { Remove-Item -LiteralPath $script:ProbeKey -Recurse -Force }

    # Se restaura el almacen de deshacer para no dejar restos de la prueba.
    $store = Read-TweakUndoStore
    foreach ($key in @('test-apply', 'test-idempotent', 'test-undo')) { $store.Remove($key) }
    Save-TweakUndoStore -Store $store
    if ($null -eq $script:UndoBackup -and (Test-Path -LiteralPath $script:UndoStore)) {
        Remove-Item -LiteralPath $script:UndoStore -Force
    }
}

Describe 'Tweak de registro: aplicar y deshacer' {
    It 'escribe el valor y lo restaura al estado anterior' {
        Set-ItemProperty -LiteralPath $script:ProbeKey -Name 'Value' -Value 7 -Type DWord
        $tweak = [pscustomobject]@{
            id     = 'test-undo'
            name   = 'prueba'
            type   = 'registry'
            values = @([pscustomobject]@{ path = $script:ProbeKey; valueName = 'Value'; value = 1; kind = 'DWord' })
        }

        Invoke-RegistryTweak -Tweak $tweak
        (Get-ItemProperty -LiteralPath $script:ProbeKey -Name 'Value').Value | Should -Be 1

        Invoke-UndoRegistryTweak -Tweak $tweak
        (Get-ItemProperty -LiteralPath $script:ProbeKey -Name 'Value').Value | Should -Be 7
    }

    It 'borra el valor al deshacer si no existia antes' {
        $tweak = [pscustomobject]@{
            id     = 'test-apply'
            name   = 'prueba'
            type   = 'registry'
            values = @([pscustomobject]@{ path = $script:ProbeKey; valueName = 'Nuevo'; value = 'x'; kind = 'String' })
        }

        Invoke-RegistryTweak -Tweak $tweak
        (Get-ItemProperty -LiteralPath $script:ProbeKey -Name 'Nuevo').Nuevo | Should -Be 'x'

        Invoke-UndoRegistryTweak -Tweak $tweak
        $exists = $true
        try { $null = Get-ItemProperty -LiteralPath $script:ProbeKey -Name 'Nuevo' -ErrorAction Stop } catch { $exists = $false }
        $exists | Should -BeFalse
    }

    It 'es idempotente al aplicar dos veces' {
        $tweak = [pscustomobject]@{
            id     = 'test-idempotent'
            name   = 'prueba'
            type   = 'registry'
            values = @([pscustomobject]@{ path = $script:ProbeKey; valueName = 'Repetido'; value = 3; kind = 'DWord' })
        }

        Invoke-RegistryTweak -Tweak $tweak
        Invoke-RegistryTweak -Tweak $tweak
        (Get-ItemProperty -LiteralPath $script:ProbeKey -Name 'Repetido').Repetido | Should -Be 3
    }
}

Describe 'Acceso directo' {
    It 'crea el .lnk en una carpeta del perfil' {
        $folder = Join-Path $env:TEMP ('elvis-shortcut-' + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $folder -Force | Out-Null
        try {
            $notepad = Join-Path $env:SystemRoot 'System32\notepad.exe'
            $shortcut = [pscustomobject]@{
                name        = 'ElvisTest'
                fileName    = 'ElvisTest.lnk'
                location    = $folder
                target      = $notepad
                arguments   = ''
                description = 'prueba'
                icon        = ''
            }
            $config = [pscustomobject]@{ files = @() }

            (New-ShortcutItem -Shortcut $shortcut -Config $config) | Should -BeTrue
            (Test-Path -LiteralPath (Join-Path $folder 'ElvisTest.lnk')) | Should -BeTrue
        } finally {
            Remove-Item -LiteralPath $folder -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}

Describe 'Validacion de seguridad' {
    It 'rechaza un desinstalador interprete' {
        $reason = Test-UninstallerBlocked -FilePath 'C:\Windows\System32\cscript.exe'
        $reason.Length -gt 0 | Should -BeTrue
    }

    It 'rechaza una ruta UNC sin permiso' {
        Test-IsUncPath '\\servidor\recurso\app.exe' | Should -BeTrue
    }
}