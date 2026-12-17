# ============================================================================
# Pruebas unitarias de funciones puras (spec-calidad.md RC-03)
# ============================================================================
# Ejecutar:  Invoke-Pester -Path .\tests\Unit
# Requiere Pester 5 o superior. No necesita Administrador, red ni programas.
#
# Nota: la carga de modulos va en un unico BeforeAll de nivel de archivo
# porque Pester crea un ambito nuevo por bloque; asi las funciones quedan
# visibles para todos los Describe.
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
    foreach ($item in @($manifest)) {
        . (Join-Path $script:ModuleDir ([string]$item))
    }

    $script:TempDir = Join-Path ([System.IO.Path]::GetTempPath()) ('elvis-tests-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $script:TempDir -Force | Out-Null
    $script:TempConfig = Join-Path $script:TempDir 'config.json'
}

AfterAll {
    if ($script:TempDir -and (Test-Path -LiteralPath $script:TempDir)) {
        Remove-Item -LiteralPath $script:TempDir -Recurse -Force
    }
}

Describe 'Expand-ConfigPath' {
    It 'expande variables de entorno' {
        Expand-ConfigPath '%TEMP%\sub' | Should -Be (Join-Path $env:TEMP 'sub')
    }

    It 'expande la tilde' {
        Expand-ConfigPath '~\sub' | Should -Be (Join-Path $env:USERPROFILE 'sub')
    }

    It 'no evalua expresiones de PowerShell' {
        Expand-ConfigPath 'C:\x$(2+2)\y' | Should -Be 'C:\x$(2+2)\y'
    }

    It 'devuelve vacio para entrada vacia' {
        Expand-ConfigPath '' | Should -Be ''
    }
}

Describe 'ConvertTo-UndoSpec' {
    It 'usa remove por defecto' {
        (ConvertTo-UndoSpec -Node $null).action | Should -Be 'remove'
    }

    It 'acepta set con valor y tipo' {
        $spec = ConvertTo-UndoSpec -Node ([pscustomobject]@{ action = 'set'; value = 0; kind = 'DWord' })
        $spec.action | Should -Be 'set'
        $spec.kind | Should -Be 'DWord'
    }

    It 'rechaza una accion desconocida' {
        { ConvertTo-UndoSpec -Node ([pscustomobject]@{ action = 'borrar' }) } | Should -Throw
    }

    It 'rechaza un tipo de valor desconocido' {
        { ConvertTo-UndoSpec -Node ([pscustomobject]@{ action = 'set'; value = 1; kind = 'Nope' }) } | Should -Throw
    }
}

Describe 'Convert-RegistryValue' {
    It 'convierte DWord' {
        Convert-RegistryValue -Value 2 -Kind 'DWord' | Should -Be 2
    }

    It 'convierte QWord' {
        Convert-RegistryValue -Value 9000000000 -Kind 'QWord' | Should -Be 9000000000
    }

    It 'convierte String' {
        Convert-RegistryValue -Value 'texto' -Kind 'String' | Should -Be 'texto'
    }

    It 'convierte Binary con espacios' {
        $bytes = ConvertTo-RegistryBinary -Value '90 12 03 80'
        @($bytes).Count | Should -Be 4
        $bytes[0] | Should -Be 0x90
    }

    It 'convierte Binary con comas' {
        $bytes = ConvertTo-RegistryBinary -Value '90,12,03,80'
        $bytes[3] | Should -Be 0x80
    }

    It 'convierte Binary con prefijo 0x' {
        $bytes = ConvertTo-RegistryBinary -Value '0x90 0x12'
        @($bytes).Count | Should -Be 2
    }

    It 'rechaza Binary con numero impar de digitos' {
        { ConvertTo-RegistryBinary -Value '901' } | Should -Throw
    }

    It 'rechaza Binary que no es hexadecimal' {
        { ConvertTo-RegistryBinary -Value 'zz' } | Should -Throw
    }

    It 'devuelve MultiString como string[]' {
        $value = Convert-RegistryValue -Value @('a', 'b') -Kind 'MultiString'
        ($value -is [string[]]) | Should -BeTrue
        @($value).Count | Should -Be 2
    }
}

Describe 'Resolve-LocalPath' {
    It 'deja una ruta absoluta igual' {
        Resolve-LocalPath 'C:\Windows' | Should -Be 'C:\Windows'
    }

    It 'resuelve una ruta relativa contra el directorio del script' {
        Resolve-LocalPath 'config.json' | Should -Be (Join-Path $script:ScriptDir 'config.json')
    }

    It 'conserva el proveedor de registro' {
        Resolve-LocalPath 'HKCU:\Software\ElvisLab' | Should -Be 'HKCU:\Software\ElvisLab'
    }

    It 'conserva una ruta UNC' {
        Resolve-LocalPath '\\servidor\recurso\x.ico' | Should -Be '\\servidor\recurso\x.ico'
    }
}

Describe 'Split-UninstallCommandLine' {
    It 'separa ejecutable entre comillas y argumentos' {
        $parsed = Split-UninstallCommandLine -CommandLine '"C:\Program Files\App\uninst.exe" /S'
        $parsed.FilePath | Should -Be 'C:\Program Files\App\uninst.exe'
        $parsed.Arguments | Should -Be '/S'
    }

    It 'separa sin comillas' {
        $parsed = Split-UninstallCommandLine -CommandLine 'C:\App\uninst.exe /quiet'
        $parsed.FilePath | Should -Be 'C:\App\uninst.exe'
        $parsed.Arguments | Should -Be '/quiet'
    }

    It 'acepta solo el ejecutable' {
        $parsed = Split-UninstallCommandLine -CommandLine 'C:\App\uninst.exe'
        $parsed.FilePath | Should -Be 'C:\App\uninst.exe'
        $parsed.Arguments | Should -Be ''
    }
}

Describe 'Reglas de inventario' {
    It 'usa el nombre del catalogo con limite de palabra' {
        $file = [pscustomobject]@{ id = 'git'; name = 'Git' }
        $rule = Get-ProgramMatchRule -File $file
        Test-ProgramMatchRule -DisplayName 'Git version 2.50' -Publisher '' -Rule $rule | Should -BeTrue
        Test-ProgramMatchRule -DisplayName 'GitHub CLI' -Publisher '' -Rule $rule | Should -BeFalse
    }

    It 'acepta reglas explicitas con regex' {
        $file = [pscustomobject]@{ id = 'x'; name = 'X'; uninstall = [pscustomobject]@{ matchNames = @('^Python 3\.14'); matchPublisher = '' } }
        $rule = Get-ProgramMatchRule -File $file
        Test-ProgramMatchRule -DisplayName 'Python 3.14.10 (64-bit)' -Publisher 'Python' -Rule $rule | Should -BeTrue
    }
}

Describe 'Get-WingetUpgradeCount' {
    It 'devuelve 0 sin actualizaciones' {
        Get-WingetUpgradeCount -Output 'No installed package found.' | Should -Be 0
    }

    It 'cuenta las filas de la tabla' {
        $text = "Nombre  Id  Version  Disponible  Origen`n-------------------------------------`nA  A.A  1.0  2.0  winget`nB  B.B  1.0  2.0  winget"
        Get-WingetUpgradeCount -Output $text | Should -Be 2
    }

    It 'usa el pie de tabla en espanol' {
        $text = "Nombre  Id  Version  Disponible  Origen`n---`nA  A.A  1.0  2.0  winget`n1 actualizaciones disponibles."
        Get-WingetUpgradeCount -Output $text | Should -Be 1
    }
}

Describe 'ConvertFrom-PersonalizationBinary' {
    It 'convierte hex con espacios' {
        $bytes = ConvertFrom-PersonalizationBinary -Value '90 12 03 80'
        $bytes.Count | Should -Be 4
        $bytes[0] | Should -Be 0x90
    }

    It 'acepta byte[]' {
        $bytes = ConvertFrom-PersonalizationBinary -Value ([byte[]](1, 2, 3))
        $bytes[2] | Should -Be 3
    }

    It 'devuelve vacio para nulo' {
        $bytes = ConvertFrom-PersonalizationBinary -Value $null
        $bytes.Count | Should -Be 0
    }
}

Describe 'Read-ConfigFile' {
    It 'carga una configuracion minima' {
        $json = '{"version":"9.9.9","files":[{"id":"p1","name":"P1","source":"https://ejemplo.com/a.exe","destination":"a.exe"}],"tweaks":[]}'
        [System.IO.File]::WriteAllText($script:TempConfig, $json, (New-Object System.Text.UTF8Encoding($false)))
        $config = Read-ConfigFile -Path $script:TempConfig
        $config.version | Should -Be '9.9.9'
        @($config.files).Count | Should -Be 1
    }

    It 'rechaza ids de programa duplicados' {
        $json = '{"files":[{"id":"p1","source":"https://e.com/a.exe","destination":"a.exe"},{"id":"p1","source":"https://e.com/b.exe","destination":"b.exe"}],"tweaks":[]}'
        [System.IO.File]::WriteAllText($script:TempConfig, $json, (New-Object System.Text.UTF8Encoding($false)))
        { Read-ConfigFile -Path $script:TempConfig } | Should -Throw
    }

    It 'rechaza un sha256 mal formado' {
        $json = '{"files":[{"id":"p1","source":"https://e.com/a.exe","destination":"a.exe","sha256":"1234"}],"tweaks":[]}'
        [System.IO.File]::WriteAllText($script:TempConfig, $json, (New-Object System.Text.UTF8Encoding($false)))
        { Read-ConfigFile -Path $script:TempConfig } | Should -Throw
    }

    It 'rechaza un tweak de registro sin path' {
        $json = '{"files":[{"id":"p1","source":"https://e.com/a.exe","destination":"a.exe"}],"tweaks":[{"id":"t1","type":"registry","valueName":"X"}]}'
        [System.IO.File]::WriteAllText($script:TempConfig, $json, (New-Object System.Text.UTF8Encoding($false)))
        { Read-ConfigFile -Path $script:TempConfig } | Should -Throw
    }

    It 'rechaza allowUnverified sin wingetOnly' {
        $json = '{"files":[{"id":"p1","source":"https://e.com/a.exe","destination":"a.exe","allowUnverified":true}],"tweaks":[]}'
        [System.IO.File]::WriteAllText($script:TempConfig, $json, (New-Object System.Text.UTF8Encoding($false)))
        { Read-ConfigFile -Path $script:TempConfig } | Should -Throw
    }

    It 'rechaza rutas UNC salvo allowUncPaths' {
        $json = '{"logDirectory":"\\\\servidor\\share\\logs","files":[{"id":"p1","source":"https://e.com/a.exe","destination":"a.exe"}],"tweaks":[]}'
        [System.IO.File]::WriteAllText($script:TempConfig, $json, (New-Object System.Text.UTF8Encoding($false)))
        { Read-ConfigFile -Path $script:TempConfig } | Should -Throw
    }

    It 'acepta rutas UNC con allowUncPaths' {
        $json = '{"allowUncPaths":true,"logDirectory":"\\\\servidor\\share\\logs","files":[{"id":"p1","source":"https://e.com/a.exe","destination":"a.exe"}],"tweaks":[]}'
        [System.IO.File]::WriteAllText($script:TempConfig, $json, (New-Object System.Text.UTF8Encoding($false)))
        (Read-ConfigFile -Path $script:TempConfig).logDirectory | Should -Be '\\servidor\share\logs'
    }

    It 'carga un perfil que agrupa un modo y tweaks' {
        $json = '{"files":[{"id":"p1","source":"https://e.com/a.exe","destination":"a.exe"}],"tweaks":[{"id":"t1","type":"registry","path":"HKCU:\\Software\\X","valueName":"A","value":1,"kind":"DWord"}],"personalization":{"modes":[{"id":"m1","name":"M1","values":[{"path":"HKCU:\\Software\\X","valueName":"A","value":0,"kind":"DWord"}]}]},"profiles":[{"id":"low","name":"Low","personalization":"m1","tweaks":["t1"]}]}'
        [System.IO.File]::WriteAllText($script:TempConfig, $json, (New-Object System.Text.UTF8Encoding($false)))
        $config = Read-ConfigFile -Path $script:TempConfig
        @($config.profiles).Count | Should -Be 1
        $config.profiles[0].id | Should -Be 'low'
        @($config.profiles[0].tweaks) | Should -Be @('t1')
    }

    It 'rechaza un perfil con un modo inexistente' {
        $json = '{"files":[{"id":"p1","source":"https://e.com/a.exe","destination":"a.exe"}],"tweaks":[],"personalization":{"modes":[{"id":"m1","name":"M1","values":[{"path":"HKCU:\\Software\\X","valueName":"A","value":0,"kind":"DWord"}]}]},"profiles":[{"id":"low","personalization":"nope"}]}'
        [System.IO.File]::WriteAllText($script:TempConfig, $json, (New-Object System.Text.UTF8Encoding($false)))
        { Read-ConfigFile -Path $script:TempConfig } | Should -Throw
    }

    It 'rechaza un perfil con un tweak inexistente' {
        $json = '{"files":[{"id":"p1","source":"https://e.com/a.exe","destination":"a.exe"}],"tweaks":[],"personalization":{"modes":[{"id":"m1","name":"M1","values":[{"path":"HKCU:\\Software\\X","valueName":"A","value":0,"kind":"DWord"}]}]},"profiles":[{"id":"low","personalization":"m1","tweaks":["noexiste"]}]}'
        [System.IO.File]::WriteAllText($script:TempConfig, $json, (New-Object System.Text.UTF8Encoding($false)))
        { Read-ConfigFile -Path $script:TempConfig } | Should -Throw
    }
}

Describe 'Endurecimiento de seguridad' {
    It 'detecta rutas UNC' {
        Test-IsUncPath '\\servidor\share\x' | Should -BeTrue
        Test-IsUncPath 'C:\Windows' | Should -BeFalse
    }

    It 'bloquea interpretes como desinstalador' {
        (Test-UninstallerBlocked -FilePath 'C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe').Length -gt 0 | Should -BeTrue
        (Test-UninstallerBlocked -FilePath 'C:\Windows\System32\cmd.exe').Length -gt 0 | Should -BeTrue
    }

    It 'bloquea desinstaladores en rutas del usuario' {
        $exe = Join-Path $env:TEMP 'uninst.exe'
        (Test-UninstallerBlocked -FilePath $exe).Length -gt 0 | Should -BeTrue
    }

    It 'permite un desinstalador normal' {
        Test-UninstallerBlocked -FilePath 'C:\Program Files\App\uninstall.exe' | Should -Be ''
    }

    It 'convierte los codigos de winget a hexadecimal' {
        Get-WingetErrorCodeHex -ExitCode -1978335212 | Should -Be '0x8A150014'
        Get-WingetErrorHint -ExitCode -1978335212 | Should -Match 'No se encontro'
    }
}