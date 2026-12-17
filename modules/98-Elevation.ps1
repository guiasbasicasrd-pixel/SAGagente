# ============================================================================
# ElvisLab - Elevacion y relanzamiento
# ============================================================================

function Get-HostLaunchCommand {
    $exe = [System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
    $baseName = [System.IO.Path]::GetFileNameWithoutExtension($exe).ToLowerInvariant()
    $isPowerShell = $baseName -in @('powershell', 'pwsh')

    $prefix = New-Object System.Collections.Generic.List[string]
    if ($isPowerShell) {
        if (-not $script:EntryScriptPath) { throw 'No se conoce la ruta del script para relanzar el proceso.' }
        $prefix.Add('-NoProfile')
        $prefix.Add('-ExecutionPolicy'); $prefix.Add('Bypass')
        $prefix.Add('-WindowStyle'); $prefix.Add('Hidden')
        if ($baseName -eq 'pwsh') { $prefix.Add('-STA') }
        $prefix.Add('-File'); $prefix.Add(('"{0}"' -f $script:EntryScriptPath))
    }

    return [pscustomobject]@{
        FileName     = $exe
        IsPowerShell = $isPowerShell
        Prefix       = @($prefix)
    }
}

function Start-ElevatedProcess {
    $launch = Get-HostLaunchCommand
    $arguments = New-Object System.Collections.Generic.List[string]
    foreach ($part in $launch.Prefix) { $arguments.Add([string]$part) }
    $arguments.Add('-ConfigPath'); $arguments.Add(('"{0}"' -f $ConfigPath))
    if ($Headless) { $arguments.Add('-Headless') }
    if ($Install -and @($Install).Count -gt 0) {
        $arguments.Add('-Install')
        $arguments.Add(('"{0}"' -f (@($Install) -join ',')))
    }
    if ($NoTweaks) {
        $arguments.Add('-NoTweaks')
    } elseif ($Tweaks -and @($Tweaks).Count -gt 0) {
        $arguments.Add('-Tweaks')
        $arguments.Add(('"{0}"' -f (@($Tweaks) -join ',')))
    }
    if ($Shortcuts) { $arguments.Add('-Shortcuts') }
    if ($DryRun) { $arguments.Add('-DryRun') }
    if ($HideConsole) { $arguments.Add('-HideConsole') }
    if ($Backend -and $Backend -ne 'direct') { $arguments.Add('-Backend'); $arguments.Add($Backend) }
    if ($ApplyOnly) { $arguments.Add('-ApplyOnly') }
    if ($UndoTweaks) { $arguments.Add('-UndoTweaks') }
    if ($Upgrade) { $arguments.Add('-Upgrade') }
    if ($UpgradeAll) { $arguments.Add('-UpgradeAll') }
    if ($WindowsUpdate) { $arguments.Add('-WindowsUpdate') }
    if ($Uninstall) { $arguments.Add('-Uninstall') }
    if ($ListInstalled) { $arguments.Add('-ListInstalled') }
    if ($UninstallInstalled) { $arguments.Add('-UninstallInstalled') }
    if ($Match -and @($Match).Count -gt 0) {
        $arguments.Add('-Match')
        $arguments.Add(('"{0}"' -f (@($Match) -join ',')))
    }
    if ($InstalledIdsFile) { $arguments.Add('-InstalledIdsFile'); $arguments.Add(('"{0}"' -f $InstalledIdsFile)) }
    if ($Personalization) { $arguments.Add('-Personalization'); $arguments.Add(('"{0}"' -f $Personalization)) }
    if ($RestorePersonalization) { $arguments.Add('-RestorePersonalization') }
    if ($RestoreKind -and $RestoreKind -ne 'last') { $arguments.Add('-RestoreKind'); $arguments.Add($RestoreKind) }
    if ($ListPersonalization) { $arguments.Add('-ListPersonalization') }
    if ($RestartExplorer) { $arguments.Add('-RestartExplorer') }
    if ($ProgressFile) { $arguments.Add('-ProgressFile'); $arguments.Add(('"{0}"' -f $ProgressFile)) }
    if ($CancelFile) { $arguments.Add('-CancelFile'); $arguments.Add(('"{0}"' -f $CancelFile)) }
    if ($LogFile) { $arguments.Add('-LogFile'); $arguments.Add(('"{0}"' -f $LogFile)) }
    if ($SystemAction) { $arguments.Add('-SystemAction'); $arguments.Add($SystemAction) }
    if ($SystemActionArg) { $arguments.Add('-SystemActionArg'); $arguments.Add(('"{0}"' -f $SystemActionArg)) }
    if ($DeviceProfile) { $arguments.Add('-Profile'); $arguments.Add($DeviceProfile) }
    if ($UndoProfile) { $arguments.Add('-UndoProfile'); $arguments.Add($UndoProfile) }

    Start-Process -FilePath $launch.FileName -ArgumentList ($arguments -join ' ') -Verb RunAs | Out-Null
}

function Invoke-ElevatedSystemAction {
    # RS-04: el proceso principal no necesita privilegios. Cada accion de
    # sistema se ejecuta en un hijo elevado con una accion de la allowlist.
    param(
        [Parameter(Mandatory = $true)][string]$Action,
        [string]$Argument = '',
        [switch]$Visible,
        [int]$TimeoutSec = 1800
    )

    if (Test-IsAdmin) {
        # Ya somos administradores: se ejecuta en el proceso actual.
        return (Invoke-SystemActionMain -Config $Config -Action $Action -Argument $Argument)
    }

    $launch = Get-HostLaunchCommand
    $arguments = New-Object System.Collections.Generic.List[string]
    foreach ($part in $launch.Prefix) { $arguments.Add([string]$part) }
    $arguments.Add('-ConfigPath'); $arguments.Add(('"{0}"' -f $ConfigPath))
    $arguments.Add('-SystemAction'); $arguments.Add($Action)
    if ($Argument) { $arguments.Add('-SystemActionArg'); $arguments.Add(('"{0}"' -f $Argument)) }
    if ($LogFile) { $arguments.Add('-LogFile'); $arguments.Add(('"{0}"' -f $script:LogFile)) }

    $startParams = @{
        FilePath     = $launch.FileName
        ArgumentList = ($arguments -join ' ')
        Verb         = 'RunAs'
        PassThru     = $true
    }
    if (-not $Visible) { $startParams['WindowStyle'] = 'Hidden' }

    $process = Start-Process @startParams
    if (-not $process) { throw 'No se pudo iniciar el proceso elevado.' }
    if (-not $process.WaitForExit($TimeoutSec * 1000)) {
        try { & taskkill.exe /PID $process.Id /T /F 2>$null | Out-Null } catch { }
        throw ("La accion '{0}' supero el tiempo limite de {1} segundos." -f $Action, $TimeoutSec)
    }
    $process.Refresh()
    return $process.ExitCode
}
