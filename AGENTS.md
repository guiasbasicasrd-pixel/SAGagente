# ElvisLab

PowerShell/WinForms Windows utility (inspired by WinUtil) for installing programs, applying system tweaks, updating, uninstalling, shortcuts, and system tools.

## Commands

Run from the project root (PowerShell as Administrator):

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force
.\ElvisLab.ps1 -SelfTest
.\ElvisLab.ps1
.\ElvisLab.ps1 -Headless -Install vscode -NoTweaks
.\ElvisLab.ps1 -Headless -Install vscode -NoTweaks -DryRun
.\ElvisLab.ps1 -Build
```

- `-SelfTest` validates config, URLs, and system state without installing.
- `-Headless` runs without GUI; add `-Install`, `-Tweaks`, `-Backend winget`, etc.
- `-Build` bundles `modules\` with ps2exe into `ElvisLab.exe` (requires ps2exe). With `build.sign = true` in `config.json` (default) the `.exe` is signed automatically with a self-signed `CN=ElvisLab` certificate, which is installed into `CurrentUser\Root` and `CurrentUser\TrustedPublisher`.

## Structure

- `ElvisLab.ps1`: entrypoint, params, module loader.
- `modules\`: numbered scripts loaded in order (`manifest.json`).
- `config.json`: programs, shortcuts, tweaks catalog, build/signing options.
- `modules\90-SelfTest.ps1`, `modules\20-Install.ps1`: install/verify logic.
- `modules\80-Gui.ps1`: WinForms UI.
- `modules\95-Build.ps1`: ps2exe packaging and automatic code signing.

## Key constraints

- `config.json` is untrusted data: never evaluate strings from it as PowerShell. Only `%VAR%` and `~` are expanded (`Expand-ConfigPath`).
- Direct mode only downloads HTTPS URLs and requires SHA256 and/or Authenticode publisher verification unless `allowUnverified: true`.
- Winget may be unavailable; code must handle `Test-WingetAvailable` false gracefully.
- `config.json` installed-path detection uses `Resolve-InstalledPath` (file must exist).
- MSIX/App Installer (winget) cannot be installed via direct motor; use Microsoft Store link in GUI.
- Run as Administrator; script auto-elevates.
- Build signing is controlled by `config.json` -> `build`: `sign` (bool, default true), `certificateThumbprint`, `pfxPath`, `pfxPassword`, `timestampServer`. A self-signed certificate is only trusted on the machine where it is installed.
