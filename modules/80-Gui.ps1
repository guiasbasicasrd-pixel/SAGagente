# ============================================================================
# ElvisLab - Interfaz grafica principal
# ============================================================================

function Show-Gui {
    param($Config, [switch]$OpenDevCatalog)

    Initialize-UiTypes
    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -AssemblyName System.Drawing
    [System.Windows.Forms.Application]::EnableVisualStyles()
    Enable-DarkAppMode

    $colors = @{
        window      = [System.Drawing.Color]::FromArgb(30, 31, 34)
        topBar      = [System.Drawing.Color]::FromArgb(24, 25, 28)
        sideBar     = [System.Drawing.Color]::FromArgb(36, 37, 40)
        panel       = [System.Drawing.Color]::FromArgb(43, 45, 49)
        border      = [System.Drawing.Color]::FromArgb(47, 49, 54)
        text        = [System.Drawing.Color]::FromArgb(227, 229, 232)
        muted       = [System.Drawing.Color]::FromArgb(154, 160, 166)
        accent      = [System.Drawing.Color]::FromArgb(47, 111, 208)
        accentHover = [System.Drawing.Color]::FromArgb(59, 127, 224)
        green       = [System.Drawing.Color]::FromArgb(86, 196, 124)
        red         = [System.Drawing.Color]::FromArgb(255, 140, 140)
    }

    $script:IsInstalling = $false
    $script:InstalledOnly = $false
    $script:Backend = 'direct'
    $script:InstallProcess = $null
    $script:ProgramStatus = @{}
    $script:TweakChecks = @{}
    $script:TweakModels = @{}
    $script:UninstallPrograms = @()
    $script:UninstallLoaded = $false
    $script:PersonalizePendingMode = ''
    $script:DevLoaded = $false

    function New-FlatButton {
        param(
            [string]$Text,
            [int]$X,
            [int]$Y,
            [int]$Width = 190,
            [int]$Height = 34,
            [switch]$Primary
        )

        $button = New-Object System.Windows.Forms.Button
        $button.Text = $Text
        $button.Location = New-Object System.Drawing.Point($X, $Y)
        $button.Size = New-Object System.Drawing.Size($Width, $Height)
        $button.FlatStyle = 'Flat'
        $button.FlatAppearance.BorderSize = 0
        $button.Cursor = 'Hand'

        if ($Primary) {
            $button.BackColor = $colors.accent
            $button.ForeColor = [System.Drawing.Color]::White
            $button.Font = New-Object System.Drawing.Font('Segoe UI', 11.5, [System.Drawing.FontStyle]::Bold)
            $button.FlatAppearance.MouseOverBackColor = $colors.accentHover
            $button.FlatAppearance.MouseDownBackColor = [System.Drawing.Color]::FromArgb(37, 90, 168)
        } else {
            $button.BackColor = $colors.panel
            $button.ForeColor = $colors.text
            $button.FlatAppearance.MouseOverBackColor = [System.Drawing.Color]::FromArgb(53, 55, 60)
            $button.FlatAppearance.MouseDownBackColor = [System.Drawing.Color]::FromArgb(58, 60, 66)
        }

        return $button
    }

    $form = New-Object System.Windows.Forms.Form
    $form.Text = '{0} {1}' -f $Config.appName, $Config.version
    $form.AutoScaleMode = 'Font'
    $form.AutoScaleDimensions = New-Object System.Drawing.SizeF(96, 96)
    $form.StartPosition = 'CenterScreen'
    $form.FormBorderStyle = 'Sizable'
    $form.MaximizeBox = $true
    $form.Font = New-Object System.Drawing.Font('Segoe UI', 11)
    $form.BackColor = $colors.window
    Enable-DarkWindowTitle -Form $form

    $workArea = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
    $clientWidth = [int][Math]::Min(1180, [Math]::Max(1000, $workArea.Width - 40))
    $clientHeight = [int][Math]::Min(740, [Math]::Max(640, $workArea.Height - 60))
    $form.ClientSize = New-Object System.Drawing.Size($clientWidth, $clientHeight)
    $form.MinimumSize = New-Object System.Drawing.Size(1016, 679)

    $iconPath = Join-Path $script:ScriptDir 'Resources\ElvisLab.ico'
    if (Test-Path -LiteralPath $iconPath) {
        try { $form.Icon = New-Object System.Drawing.Icon($iconPath) } catch { }
    }

    $rootLayout = New-Object System.Windows.Forms.TableLayoutPanel
    $rootLayout.Dock = 'Fill'
    $rootLayout.ColumnCount = 2
    $rootLayout.RowCount = 3
    $rootLayout.Margin = New-Object System.Windows.Forms.Padding(0)
    $rootLayout.Padding = New-Object System.Windows.Forms.Padding(0)
    $rootLayout.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute, 204))) | Out-Null
    $rootLayout.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Percent, 100))) | Out-Null
    $rootLayout.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Absolute, 50))) | Out-Null
    $rootLayout.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Percent, 100))) | Out-Null
    $rootLayout.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Absolute, 44))) | Out-Null
    $form.Controls.Add($rootLayout)

    $mainHost = New-Object System.Windows.Forms.Panel
    $mainHost.Dock = 'Fill'
    $mainHost.BackColor = $colors.window
    $rootLayout.Controls.Add($mainHost, 1, 1)

    # --- Barra superior ------------------------------------------------------
    $topBar = New-Object System.Windows.Forms.Panel
    $topBar.Size = New-Object System.Drawing.Size(1000, 50)
    $topBar.BackColor = $colors.topBar

    $topBorder = New-Object System.Windows.Forms.Panel
    $topBorder.Dock = 'Bottom'
    $topBorder.Height = 1
    $topBorder.BackColor = $colors.border
    $topBar.Controls.Add($topBorder)

    $lblBrand = New-Object System.Windows.Forms.Label
    $lblBrand.Text = $Config.appName
    $lblBrand.Font = New-Object System.Drawing.Font('Segoe UI', 15, [System.Drawing.FontStyle]::Bold)
    $lblBrand.ForeColor = $colors.text
    $lblBrand.Location = New-Object System.Drawing.Point(16, 10)
    $lblBrand.Size = New-Object System.Drawing.Size(130, 28)
    $topBar.Controls.Add($lblBrand)

    $brandLine = New-Object System.Windows.Forms.Panel
    $brandLine.Location = New-Object System.Drawing.Point(18, 37)
    $brandLine.Size = New-Object System.Drawing.Size(112, 3)
    $brandLine.BackColor = $colors.accent
    $topBar.Controls.Add($brandLine)

    $btnBackendDirect = New-Object System.Windows.Forms.Button
    $btnBackendDirect.Text = 'Directo'
    $btnBackendDirect.Size = New-Object System.Drawing.Size(84, 32)
    $btnBackendDirect.FlatStyle = 'Flat'
    $btnBackendDirect.FlatAppearance.BorderSize = 0
    $btnBackendDirect.Font = New-Object System.Drawing.Font('Segoe UI', 10)
    $btnBackendDirect.Cursor = 'Hand'

    $btnBackendWinget = New-Object System.Windows.Forms.Button
    $btnBackendWinget.Text = 'Winget'
    $btnBackendWinget.Size = New-Object System.Drawing.Size(80, 32)
    $btnBackendWinget.FlatStyle = 'Flat'
    $btnBackendWinget.FlatAppearance.BorderSize = 0
    $btnBackendWinget.Font = New-Object System.Drawing.Font('Segoe UI', 10)
    $btnBackendWinget.Cursor = 'Hand'

    $backendTip = New-Object System.Windows.Forms.ToolTip
    $backendTip.SetToolTip($btnBackendDirect, 'Instaladores oficiales verificados con SHA256 y/o firma digital.')
    $backendTip.SetToolTip($btnBackendWinget, 'Windows Package Manager: instala y actualiza desde el catalogo de winget.')

    $topBar.Dock = 'Fill'
    $rootLayout.Controls.Add($topBar, 0, 0)
    $rootLayout.SetColumnSpan($topBar, 2)

    # --- Panel lateral -------------------------------------------------------
    $sideBar = New-Object System.Windows.Forms.Panel
    $sideBar.Size = New-Object System.Drawing.Size(204, 546)
    $sideBar.BackColor = $colors.sideBar

    $sideBorder = New-Object System.Windows.Forms.Panel
    $sideBorder.Dock = 'Right'
    $sideBorder.Width = 1
    $sideBorder.BackColor = $colors.border
    $sideBar.Controls.Add($sideBorder)

    # --- Barra de estado -----------------------------------------------------
    $statusBar = New-Object System.Windows.Forms.Panel
    $statusBar.Size = New-Object System.Drawing.Size(1000, 44)
    $statusBar.BackColor = $colors.topBar

    $statusBorder = New-Object System.Windows.Forms.Panel
    $statusBorder.Dock = 'Top'
    $statusBorder.Height = 1
    $statusBorder.BackColor = $colors.border
    $statusBar.Controls.Add($statusBorder)

    $lblStatus = New-Object System.Windows.Forms.Label
    $lblStatus.Location = New-Object System.Drawing.Point(16, 13)
    $lblStatus.Size = New-Object System.Drawing.Size(424, 20)
    $lblStatus.ForeColor = $colors.text
    $lblStatus.AutoEllipsis = $true
    $lblStatus.Text = 'Listo.'
    $statusBar.Controls.Add($lblStatus)

    $progressTrack = New-Object System.Windows.Forms.Panel
    $progressTrack.Location = New-Object System.Drawing.Point(452, 18)
    $progressTrack.Size = New-Object System.Drawing.Size(300, 8)
    $progressTrack.BackColor = $colors.panel
    $statusBar.Controls.Add($progressTrack)

    $progressFill = New-Object System.Windows.Forms.Panel
    $progressFill.Location = New-Object System.Drawing.Point(0, 0)
    $progressFill.Size = New-Object System.Drawing.Size(0, 8)
    $progressFill.BackColor = $colors.green
    $progressTrack.Controls.Add($progressFill)

    $lblPercent = New-Object System.Windows.Forms.Label
    $lblPercent.Location = New-Object System.Drawing.Point(760, 12)
    $lblPercent.Size = New-Object System.Drawing.Size(52, 20)
    $lblPercent.ForeColor = $colors.muted
    $lblPercent.Text = '0%'
    $statusBar.Controls.Add($lblPercent)

    $lblVersion = New-Object System.Windows.Forms.Label
    $lblVersion.Text = 'v' + $Config.version
    $lblVersion.Location = New-Object System.Drawing.Point(916, 13)
    $lblVersion.Size = New-Object System.Drawing.Size(68, 20)
    $lblVersion.TextAlign = 'MiddleRight'
    $lblVersion.ForeColor = $colors.muted
    $lblVersion.Anchor = 'Top,Right'
    $statusBar.Controls.Add($lblVersion)

    $statusBar.Dock = 'Fill'
    $rootLayout.Controls.Add($statusBar, 0, 2)
    $rootLayout.SetColumnSpan($statusBar, 2)

    # --- Contenido por pestanas ----------------------------------------------
    $tabPanels = @{}
    foreach ($tabId in @('install', 'tweaks', 'personalize', 'updates', 'uninstall', 'log', 'config')) {
        $panel = New-Object System.Windows.Forms.Panel
        $panel.Dock = 'Fill'
        $panel.BackColor = $colors.window
        $panel.Visible = $false
        $mainHost.Controls.Add($panel)
        $tabPanels[$tabId] = $panel
    }

    $tabInstall = $tabPanels['install']
    $tabTweaks = $tabPanels['tweaks']
    $tabPersonalize = $tabPanels['personalize']
    $tabUpdates = $tabPanels['updates']
    $tabUninstall = $tabPanels['uninstall']
    $tabLog = $tabPanels['log']
    $tabConfig = $tabPanels['config']
    $tabTweaks.AutoScroll = $true
    $tabConfig.AutoScroll = $true
    $tabPersonalize.AutoScroll = $true

    # Pestana Instalar
    $cardsView = New-Object ElvisCardsView
    $cardsView.Dock = 'Fill'
    $tabInstall.Controls.Add($cardsView)

    # Buscador de programas: vive en la pestana Instalar para dejar sitio a
    # las siete pestanas de la barra superior.
    $pnlInstallSearch = New-Object System.Windows.Forms.Panel
    $pnlInstallSearch.Dock = 'Top'
    $pnlInstallSearch.Height = 52
    $pnlInstallSearch.BackColor = $colors.window
    $tabInstall.Controls.Add($pnlInstallSearch)

    $lblSearch = New-Object System.Windows.Forms.Label
    $lblSearch.Text = 'Buscar:'
    $lblSearch.ForeColor = $colors.muted
    $lblSearch.Location = New-Object System.Drawing.Point(24, 16)
    $lblSearch.Size = New-Object System.Drawing.Size(60, 20)
    $pnlInstallSearch.Controls.Add($lblSearch)

    $txtSearch = New-Object System.Windows.Forms.TextBox
    $txtSearch.Location = New-Object System.Drawing.Point(88, 13)
    $txtSearch.Size = New-Object System.Drawing.Size(320, 24)
    $txtSearch.BackColor = $colors.panel
    $txtSearch.ForeColor = $colors.muted
    $txtSearch.BorderStyle = 'FixedSingle'
    $txtSearch.Text = 'Buscar programas...'
    $pnlInstallSearch.Controls.Add($txtSearch)

    # Acceso al listado de desarrolladores (ventana aparte).
    $btnDevCatalog = New-FlatButton -Text 'Dev 100' -X 424 -Y 11 -Width 120 -Height 30
    $btnDevCatalog.Anchor = 'Top,Left'
    $devTip = New-Object System.Windows.Forms.ToolTip
    $devTip.SetToolTip($btnDevCatalog, 'Abre el listado de programas mas usados por desarrolladores (se instalan con winget, sin tocar tu catalogo).')
    $pnlInstallSearch.Controls.Add($btnDevCatalog)

    # Pestana Desinstalar -----------------------------------------------------
    $gridUninstall = New-Object System.Windows.Forms.DataGridView
    $gridUninstall.Dock = 'Fill'
    $gridUninstall.BackgroundColor = $colors.window
    $gridUninstall.BorderStyle = 'None'
    $gridUninstall.GridColor = $colors.border
    $gridUninstall.RowHeadersVisible = $false
    $gridUninstall.AllowUserToAddRows = $false
    $gridUninstall.AllowUserToDeleteRows = $false
    $gridUninstall.AllowUserToResizeRows = $false
    $gridUninstall.MultiSelect = $true
    $gridUninstall.SelectionMode = 'FullRowSelect'
    $gridUninstall.AutoSizeColumnsMode = 'None'
    $gridUninstall.EnableHeadersVisualStyles = $false
    $gridUninstall.ColumnHeadersHeightSizeMode = 'DisableResizing'
    $gridUninstall.ColumnHeadersHeight = 32
    $gridUninstall.RowTemplate.Height = 26
    $gridUninstall.DefaultCellStyle.BackColor = $colors.window
    $gridUninstall.DefaultCellStyle.ForeColor = $colors.text
    $gridUninstall.DefaultCellStyle.SelectionBackColor = $colors.panel
    $gridUninstall.DefaultCellStyle.SelectionForeColor = $colors.text
    $gridUninstall.ColumnHeadersDefaultCellStyle.BackColor = $colors.topBar
    $gridUninstall.ColumnHeadersDefaultCellStyle.ForeColor = $colors.muted
    $gridUninstall.ColumnHeadersDefaultCellStyle.SelectionBackColor = $colors.topBar
    $gridUninstall.Add_CurrentCellDirtyStateChanged({
        if ($gridUninstall.IsCurrentCellDirty) {
            $gridUninstall.CommitEdit([System.Windows.Forms.DataGridViewDataErrorContexts]::Commit) | Out-Null
        }
    })
    $tabUninstall.Controls.Add($gridUninstall)

    $colUninstallCheck = New-Object System.Windows.Forms.DataGridViewCheckBoxColumn
    $colUninstallCheck.HeaderText = ''
    $colUninstallCheck.Width = 34
    $colUninstallCheck.ReadOnly = $false
    $colUninstallCheck.SortMode = 'NotSortable'
    $null = $gridUninstall.Columns.Add($colUninstallCheck)

    $colUninstallName = New-Object System.Windows.Forms.DataGridViewTextBoxColumn
    $colUninstallName.HeaderText = 'Programa'
    $colUninstallName.AutoSizeMode = 'Fill'
    $colUninstallName.FillWeight = 32
    $colUninstallName.ReadOnly = $true
    $null = $gridUninstall.Columns.Add($colUninstallName)

    $colUninstallVersion = New-Object System.Windows.Forms.DataGridViewTextBoxColumn
    $colUninstallVersion.HeaderText = 'Version'
    $colUninstallVersion.Width = 96
    $colUninstallVersion.ReadOnly = $true
    $null = $gridUninstall.Columns.Add($colUninstallVersion)

    $colUninstallSource = New-Object System.Windows.Forms.DataGridViewTextBoxColumn
    $colUninstallSource.HeaderText = 'Origen'
    $colUninstallSource.Width = 78
    $colUninstallSource.ReadOnly = $true
    $null = $gridUninstall.Columns.Add($colUninstallSource)

    $colUninstallManaged = New-Object System.Windows.Forms.DataGridViewTextBoxColumn
    $colUninstallManaged.HeaderText = 'ElvisLab'
    $colUninstallManaged.Width = 72
    $colUninstallManaged.ReadOnly = $true
    $null = $gridUninstall.Columns.Add($colUninstallManaged)

    $colUninstallMethod = New-Object System.Windows.Forms.DataGridViewTextBoxColumn
    $colUninstallMethod.HeaderText = 'Metodo'
    $colUninstallMethod.Width = 120
    $colUninstallMethod.ReadOnly = $true
    $null = $gridUninstall.Columns.Add($colUninstallMethod)

    $colUninstallSize = New-Object System.Windows.Forms.DataGridViewTextBoxColumn
    $colUninstallSize.HeaderText = 'Tamano'
    $colUninstallSize.Width = 74
    $colUninstallSize.ReadOnly = $true
    $null = $gridUninstall.Columns.Add($colUninstallSize)

    $colUninstallLocation = New-Object System.Windows.Forms.DataGridViewTextBoxColumn
    $colUninstallLocation.HeaderText = 'Ubicacion'
    $colUninstallLocation.AutoSizeMode = 'Fill'
    $colUninstallLocation.FillWeight = 40
    $colUninstallLocation.ReadOnly = $true
    $null = $gridUninstall.Columns.Add($colUninstallLocation)

    $pnlUninstallTop = New-Object System.Windows.Forms.Panel
    $pnlUninstallTop.Dock = 'Top'
    $pnlUninstallTop.Height = 112
    $pnlUninstallTop.BackColor = $colors.window
    $tabUninstall.Controls.Add($pnlUninstallTop)

    $lblUninstallTitle = New-Object System.Windows.Forms.Label
    $lblUninstallTitle.Text = 'Desinstalar programas'
    $lblUninstallTitle.Font = New-Object System.Drawing.Font('Segoe UI', 15, [System.Drawing.FontStyle]::Bold)
    $lblUninstallTitle.ForeColor = $colors.text
    $lblUninstallTitle.Location = New-Object System.Drawing.Point(24, 14)
    $lblUninstallTitle.Size = New-Object System.Drawing.Size(520, 30)
    $pnlUninstallTop.Controls.Add($lblUninstallTitle)

    $lblUninstallHint = New-Object System.Windows.Forms.Label
    $lblUninstallHint.Text = 'Inventario del sistema. Puedes quitar versiones concretas (por ejemplo, varias versiones de Python a la vez).'
    $lblUninstallHint.ForeColor = $colors.muted
    $lblUninstallHint.Location = New-Object System.Drawing.Point(24, 44)
    $lblUninstallHint.Size = New-Object System.Drawing.Size(760, 20)
    $pnlUninstallTop.Controls.Add($lblUninstallHint)

    $btnUninstallRefresh = New-FlatButton -Text 'Refrescar' -X 24 -Y 70 -Width 110 -Height 32
    $pnlUninstallTop.Controls.Add($btnUninstallRefresh)

    $chkOnlyManaged = New-Object System.Windows.Forms.CheckBox
    $chkOnlyManaged.Text = 'Solo programas de ElvisLab'
    $chkOnlyManaged.Location = New-Object System.Drawing.Point(150, 76)
    $chkOnlyManaged.Size = New-Object System.Drawing.Size(260, 24)
    $chkOnlyManaged.ForeColor = $colors.text
    $chkOnlyManaged.FlatStyle = 'Flat'
    if ($Config.uninstall -and [string]$Config.uninstall.scopeDefault -eq 'catalog') {
        $chkOnlyManaged.Checked = $true
    }
    $pnlUninstallTop.Controls.Add($chkOnlyManaged)

    $lblUninstallCount = New-Object System.Windows.Forms.Label
    $lblUninstallCount.Text = ''
    $lblUninstallCount.ForeColor = $colors.muted
    $lblUninstallCount.Location = New-Object System.Drawing.Point(620, 78)
    $lblUninstallCount.Size = New-Object System.Drawing.Size(320, 20)
    $lblUninstallCount.TextAlign = 'MiddleRight'
    $lblUninstallCount.Anchor = 'Top,Right'
    $pnlUninstallTop.Controls.Add($lblUninstallCount)

    $pnlUninstallBottom = New-Object System.Windows.Forms.Panel
    $pnlUninstallBottom.Dock = 'Bottom'
    $pnlUninstallBottom.Height = 64
    $pnlUninstallBottom.BackColor = $colors.window
    $tabUninstall.Controls.Add($pnlUninstallBottom)

    $btnUninstallList = New-FlatButton -Text 'Desinstalar seleccionados' -X 16 -Y 12 -Width 264 -Height 40 -Primary
    $pnlUninstallBottom.Controls.Add($btnUninstallList)

    $btnUninstallFromCards = New-FlatButton -Text 'Usar seleccion de Instalar' -X 292 -Y 12 -Width 240 -Height 40
    $pnlUninstallBottom.Controls.Add($btnUninstallFromCards)

    $btnUninstallOpenLocation = New-FlatButton -Text 'Abrir ubicacion' -X 544 -Y 12 -Width 160 -Height 40
    $pnlUninstallBottom.Controls.Add($btnUninstallOpenLocation)

    # Pestana Actualizar
    $lblUpdatesTitle = New-Object System.Windows.Forms.Label
    $lblUpdatesTitle.Text = 'Actualizaciones'
    $lblUpdatesTitle.Font = New-Object System.Drawing.Font('Segoe UI', 15, [System.Drawing.FontStyle]::Bold)
    $lblUpdatesTitle.ForeColor = $colors.text
    $lblUpdatesTitle.Location = New-Object System.Drawing.Point(24, 20)
    $lblUpdatesTitle.Size = New-Object System.Drawing.Size(500, 30)
    $tabUpdates.Controls.Add($lblUpdatesTitle)

    $lblUpdatesHint = New-Object System.Windows.Forms.Label
    $lblUpdatesHint.Text = 'Actualiza los programas gestionados, todas las apps con winget o Windows Update.'
    $lblUpdatesHint.ForeColor = $colors.muted
    $lblUpdatesHint.Location = New-Object System.Drawing.Point(24, 50)
    $lblUpdatesHint.Size = New-Object System.Drawing.Size(740, 20)
    $tabUpdates.Controls.Add($lblUpdatesHint)

    $lblUpdatesApps = New-Object System.Windows.Forms.Label
    $lblUpdatesApps.Text = 'APLICACIONES GESTIONADAS'
    $lblUpdatesApps.Font = New-Object System.Drawing.Font('Segoe UI', 10, [System.Drawing.FontStyle]::Bold)
    $lblUpdatesApps.ForeColor = [System.Drawing.Color]::FromArgb(127, 131, 138)
    $lblUpdatesApps.Location = New-Object System.Drawing.Point(24, 86)
    $lblUpdatesApps.Size = New-Object System.Drawing.Size(400, 18)
    $tabUpdates.Controls.Add($lblUpdatesApps)

    $updatesLines = @()
    foreach ($file in @($Config.files)) {
        $state = if (Resolve-InstalledPath -File $file) { 'instalado' } else { 'no instalado' }
        $updatesLines += ('- {0}: {1}' -f $file.name, $state)
    }

    $lblUpdatesList = New-Object System.Windows.Forms.Label
    $lblUpdatesList.Text = ($updatesLines -join "`r`n")
    $lblUpdatesList.ForeColor = $colors.text
    $lblUpdatesList.Location = New-Object System.Drawing.Point(36, 112)
    $lblUpdatesList.Size = New-Object System.Drawing.Size(720, 112)
    $tabUpdates.Controls.Add($lblUpdatesList)

    $btnUpdatesAll = New-FlatButton -Text 'Actualizar todos los instalados' -X 24 -Y 238 -Width 240 -Height 40 -Primary
    $tabUpdates.Controls.Add($btnUpdatesAll)

    $btnRefreshState = New-FlatButton -Text 'Refrescar estado' -X 276 -Y 238 -Width 160 -Height 40
    $tabUpdates.Controls.Add($btnRefreshState)

    $btnWingetAll = New-FlatButton -Text 'Actualizar todo (winget)' -X 448 -Y 238 -Width 290 -Height 40
    $tabUpdates.Controls.Add($btnWingetAll)

    $script:WingetVersion = ''
    if (Test-WingetAvailable) {
        try { $script:WingetVersion = ((& winget --version 2>&1 | Out-String).Trim()) } catch { }
    }

    $lblWingetState = New-Object System.Windows.Forms.Label
    if (Test-WingetAvailable) {
        $lblWingetState.Text = "winget disponible ($script:WingetVersion). Las actualizaciones usan el catalogo oficial de winget."
        $lblWingetState.ForeColor = $colors.green
    } else {
        $lblWingetState.Text = 'winget no esta disponible. Instala App Installer desde Microsoft Store para actualizar y desinstalar.'
        $lblWingetState.ForeColor = [System.Drawing.Color]::FromArgb(230, 160, 40)
    }
    $lblWingetState.Location = New-Object System.Drawing.Point(24, 292)
    $lblWingetState.Size = New-Object System.Drawing.Size(740, 40)
    $tabUpdates.Controls.Add($lblWingetState)

    $lblWindowsUpdate = New-Object System.Windows.Forms.Label
    $lblWindowsUpdate.Text = 'WINDOWS UPDATE'
    $lblWindowsUpdate.Font = New-Object System.Drawing.Font('Segoe UI', 10, [System.Drawing.FontStyle]::Bold)
    $lblWindowsUpdate.ForeColor = [System.Drawing.Color]::FromArgb(127, 131, 138)
    $lblWindowsUpdate.Location = New-Object System.Drawing.Point(24, 356)
    $lblWindowsUpdate.Size = New-Object System.Drawing.Size(400, 18)
    $tabUpdates.Controls.Add($lblWindowsUpdate)

    $btnOpenWindowsUpdate = New-FlatButton -Text 'Abrir Windows Update' -X 24 -Y 382 -Width 210 -Height 40
    $tabUpdates.Controls.Add($btnOpenWindowsUpdate)

    $btnOpenUpdateHistory = New-FlatButton -Text 'Ver historial' -X 246 -Y 382 -Width 150 -Height 40
    $tabUpdates.Controls.Add($btnOpenUpdateHistory)

    $btnWindowsUpdate = New-FlatButton -Text 'Instalar actualizaciones pendientes' -X 408 -Y 382 -Width 330 -Height 40
    $tabUpdates.Controls.Add($btnWindowsUpdate)

    $lblUpdatesNote = New-Object System.Windows.Forms.Label
    $lblUpdatesNote.Text = 'WinUtil tambien modifica las politicas de Windows Update. Aqui no se desactivan actualizaciones por seguridad.'
    $lblUpdatesNote.ForeColor = $colors.muted
    $lblUpdatesNote.Location = New-Object System.Drawing.Point(24, 440)
    $lblUpdatesNote.Size = New-Object System.Drawing.Size(740, 40)
    $tabUpdates.Controls.Add($lblUpdatesNote)


    # Pestana Personalizar ----------------------------------------------------
    $lblPersonalizeTitle = New-Object System.Windows.Forms.Label
    $lblPersonalizeTitle.Text = 'Personalizacion de Windows'
    $lblPersonalizeTitle.Font = New-Object System.Drawing.Font('Segoe UI', 15, [System.Drawing.FontStyle]::Bold)
    $lblPersonalizeTitle.ForeColor = $colors.text
    $lblPersonalizeTitle.Location = New-Object System.Drawing.Point(24, 18)
    $lblPersonalizeTitle.Size = New-Object System.Drawing.Size(560, 30)
    $tabPersonalize.Controls.Add($lblPersonalizeTitle)

    $lblPersonalizeHint = New-Object System.Windows.Forms.Label
    $lblPersonalizeHint.Text = 'Elige un modo. Antes de cambiar nada se guarda una copia de los valores actuales.'
    $lblPersonalizeHint.ForeColor = $colors.muted
    $lblPersonalizeHint.Location = New-Object System.Drawing.Point(24, 48)
    $lblPersonalizeHint.Size = New-Object System.Drawing.Size(740, 20)
    $tabPersonalize.Controls.Add($lblPersonalizeHint)

    $script:PersonalizeCards = @{}
    $cardIndex = 0
    foreach ($mode in @(Get-PersonalizationModes -Config $Config)) {
        $cardX = 18 + ($cardIndex * 244)

        $card = New-Object System.Windows.Forms.Panel
        $card.Location = New-Object System.Drawing.Point($cardX, 82)
        $card.Size = New-Object System.Drawing.Size(236, 288)
        $card.BackColor = $colors.panel
        $card.Tag = $mode.id
        $tabPersonalize.Controls.Add($card)

        $cardTitle = New-Object System.Windows.Forms.Label
        $cardTitle.Text = [string]$mode.name
        $cardTitle.Font = New-Object System.Drawing.Font('Segoe UI', 12.5, [System.Drawing.FontStyle]::Bold)
        $cardTitle.ForeColor = $colors.text
        $cardTitle.Location = New-Object System.Drawing.Point(14, 10)
        $cardTitle.Size = New-Object System.Drawing.Size(208, 26)
        $card.Controls.Add($cardTitle)

        $cardSubtitle = New-Object System.Windows.Forms.Label
        $cardSubtitle.Text = [string]$mode.subtitle
        $cardSubtitle.ForeColor = [System.Drawing.Color]::FromArgb(90, 169, 230)
        $cardSubtitle.Location = New-Object System.Drawing.Point(14, 38)
        $cardSubtitle.Size = New-Object System.Drawing.Size(208, 18)
        $card.Controls.Add($cardSubtitle)

        $cardDescription = New-Object System.Windows.Forms.Label
        $cardDescription.Text = [string]$mode.description
        $cardDescription.ForeColor = $colors.muted
        $cardDescription.Location = New-Object System.Drawing.Point(14, 58)
        $cardDescription.Size = New-Object System.Drawing.Size(208, 40)
        $card.Controls.Add($cardDescription)

        $cardHighlights = New-Object System.Windows.Forms.Label
        $lines = @()
        foreach ($highlight in @($mode.highlights)) { $lines += ('- ' + [string]$highlight) }
        $cardHighlights.Text = ($lines -join "`r`n")
        $cardHighlights.ForeColor = $colors.text
        $cardHighlights.Location = New-Object System.Drawing.Point(14, 100)
        $cardHighlights.Size = New-Object System.Drawing.Size(208, 120)
        $card.Controls.Add($cardHighlights)

        $cardButton = New-FlatButton -Text 'Aplicar' -X 14 -Y 226 -Width 208 -Height 34
        $cardButton.Tag = $mode.id
        $cardButton.Add_Click({
            param($sender, $eventArgs)
            Start-PersonalizeMode -ModeId ([string]$sender.Tag)
        })
        $card.Controls.Add($cardButton)

        $cardBadge = New-Object System.Windows.Forms.Label
        $cardBadge.Text = 'MODO APLICADO'
        $cardBadge.ForeColor = [System.Drawing.Color]::FromArgb(90, 169, 230)
        $cardBadge.Font = New-Object System.Drawing.Font('Segoe UI', 8.5, [System.Drawing.FontStyle]::Bold)
        $cardBadge.Location = New-Object System.Drawing.Point(14, 264)
        $cardBadge.Size = New-Object System.Drawing.Size(208, 16)
        $cardBadge.Visible = $false
        $card.Controls.Add($cardBadge)

        $script:PersonalizeCards[[string]$mode.id] = [pscustomobject]@{
            Card   = $card
            Button = $cardButton
            Badge  = $cardBadge
            Mode   = $mode
        }

        $cardIndex++
    }

    $lblPersonalizeStateTitle = New-Object System.Windows.Forms.Label
    $lblPersonalizeStateTitle.Text = 'ESTADO ACTUAL'
    $lblPersonalizeStateTitle.Font = New-Object System.Drawing.Font('Segoe UI', 10, [System.Drawing.FontStyle]::Bold)
    $lblPersonalizeStateTitle.ForeColor = [System.Drawing.Color]::FromArgb(127, 131, 138)
    $lblPersonalizeStateTitle.Location = New-Object System.Drawing.Point(18, 382)
    $lblPersonalizeStateTitle.Size = New-Object System.Drawing.Size(400, 18)
    $tabPersonalize.Controls.Add($lblPersonalizeStateTitle)

    $lblPersonalizeState = New-Object System.Windows.Forms.Label
    $lblPersonalizeState.Text = ''
    $lblPersonalizeState.ForeColor = $colors.text
    $lblPersonalizeState.Location = New-Object System.Drawing.Point(18, 404)
    $lblPersonalizeState.Size = New-Object System.Drawing.Size(740, 160)
    $tabPersonalize.Controls.Add($lblPersonalizeState)

    $btnPersonalizeRestoreLast = New-FlatButton -Text 'Restaurar anterior' -X 18 -Y 570 -Width 200 -Height 36
    $tabPersonalize.Controls.Add($btnPersonalizeRestoreLast)

    $btnPersonalizeRestoreBaseline = New-FlatButton -Text 'Restaurar estado original' -X 230 -Y 570 -Width 230 -Height 36
    $tabPersonalize.Controls.Add($btnPersonalizeRestoreBaseline)

    $btnPersonalizeOpenSettings = New-FlatButton -Text 'Abrir Configuracion de Windows' -X 472 -Y 570 -Width 262 -Height 36
    $tabPersonalize.Controls.Add($btnPersonalizeOpenSettings)

    $btnPersonalizeRefresh = New-FlatButton -Text 'Refrescar' -X 746 -Y 570 -Width 104 -Height 36
    $tabPersonalize.Controls.Add($btnPersonalizeRefresh)

    $lblPersonalizeFooter = New-Object System.Windows.Forms.Label
    $lblPersonalizeFooter.Text = 'Animaciones, arrastre de ventanas y raton pueden requerir cerrar sesion. Equilibrado y Visual no cambian tu tema ni tu fondo.'
    $lblPersonalizeFooter.ForeColor = $colors.muted
    $lblPersonalizeFooter.Location = New-Object System.Drawing.Point(18, 614)
    $lblPersonalizeFooter.Size = New-Object System.Drawing.Size(830, 20)
    $tabPersonalize.Controls.Add($lblPersonalizeFooter)

    # Pestana Ajustes
    $lblTweaksTitle = New-Object System.Windows.Forms.Label
    $lblTweaksTitle.Text = 'Ajustes del sistema'
    $lblTweaksTitle.Font = New-Object System.Drawing.Font('Segoe UI', 15, [System.Drawing.FontStyle]::Bold)
    $lblTweaksTitle.ForeColor = $colors.text
    $lblTweaksTitle.Location = New-Object System.Drawing.Point(24, 20)
    $lblTweaksTitle.Size = New-Object System.Drawing.Size(500, 30)
    $tabTweaks.Controls.Add($lblTweaksTitle)

    $lblTweaksHint = New-Object System.Windows.Forms.Label
    $lblTweaksHint.Text = 'Los ajustes se aplican antes de instalar. Usa un preset o marca los que quieras.'
    $lblTweaksHint.ForeColor = $colors.muted
    $lblTweaksHint.Location = New-Object System.Drawing.Point(24, 50)
    $lblTweaksHint.Size = New-Object System.Drawing.Size(720, 20)
    $tabTweaks.Controls.Add($lblTweaksHint)

    $btnPresetRecommended = New-FlatButton -Text 'Recomendado' -X 18 -Y 78 -Width 136 -Height 32 -Primary
    $btnPresetMinimal = New-FlatButton -Text 'Minimo' -X 162 -Y 78 -Width 120 -Height 32
    $btnPresetAdvanced = New-FlatButton -Text 'Avanzados' -X 290 -Y 78 -Width 136 -Height 32
    $btnPresetAll = New-FlatButton -Text 'Todo' -X 434 -Y 78 -Width 100 -Height 32
    $btnPresetClear = New-FlatButton -Text 'Limpiar' -X 542 -Y 78 -Width 120 -Height 32
    $tabTweaks.Controls.Add($btnPresetRecommended)
    $tabTweaks.Controls.Add($btnPresetMinimal)
    $tabTweaks.Controls.Add($btnPresetAdvanced)
    $tabTweaks.Controls.Add($btnPresetAll)
    $tabTweaks.Controls.Add($btnPresetClear)

    # Perfil de bajos recursos (config.json -> profiles). Aplica el modo de
    # personalizacion y los ajustes agrupados en un solo trabajo.
    $lblProfileHint = New-Object System.Windows.Forms.Label
    $lblProfileHint.Text = 'PERFIL DE EQUIPO'
    $lblProfileHint.Font = New-Object System.Drawing.Font('Segoe UI', 9.5, [System.Drawing.FontStyle]::Bold)
    $lblProfileHint.ForeColor = [System.Drawing.Color]::FromArgb(127, 131, 138)
    $lblProfileHint.Location = New-Object System.Drawing.Point(20, 120)
    $lblProfileHint.Size = New-Object System.Drawing.Size(300, 18)
    $tabTweaks.Controls.Add($lblProfileHint)

    $profileButtons = @()
    $profileX = 18
    foreach ($profile in @($Config.profiles)) {
        $profileButton = New-FlatButton -Text ([string]$profile.name) -X $profileX -Y 142 -Width 220 -Height 34
        $profileButton.Tag = [string]$profile.id
        $tabTweaks.Controls.Add($profileButton)
        $profileButtons += $profileButton
        $profileX += 230
    }
    $btnUndoProfile = New-FlatButton -Text 'Revertir perfil' -X $profileX -Y 142 -Width 170 -Height 34
    $btnUndoProfile.Tag = if (@($Config.profiles).Count -gt 0) { [string]$Config.profiles[0].id } else { '' }
    $btnUndoProfile.Enabled = (@($Config.profiles).Count -gt 0)
    $tabTweaks.Controls.Add($btnUndoProfile)

    $flowTweaks = New-Object System.Windows.Forms.FlowLayoutPanel
    $flowTweaks.Location = New-Object System.Drawing.Point(18, 186)
    $flowTweaks.Size = New-Object System.Drawing.Size(760, 244)
    $flowTweaks.FlowDirection = 'TopDown'
    $flowTweaks.WrapContents = $false
    $flowTweaks.AutoScroll = $true
    $flowTweaks.BackColor = $colors.window
    $tabTweaks.Controls.Add($flowTweaks)

    $tweakCategories = @($Config.tweaks | ForEach-Object { $_.category } | Select-Object -Unique)
    foreach ($category in $tweakCategories) {
        $header = New-Object System.Windows.Forms.Label
        $header.Text = [string]$category
        $header.Font = New-Object System.Drawing.Font('Segoe UI', 10.5, [System.Drawing.FontStyle]::Bold)
        $header.ForeColor = [System.Drawing.Color]::FromArgb(90, 169, 230)
        $header.Size = New-Object System.Drawing.Size(736, 24)
        $header.Margin = New-Object System.Windows.Forms.Padding(0, 10, 0, 4)
        $flowTweaks.Controls.Add($header)

        foreach ($tweak in @($Config.tweaks | Where-Object { $_.category -eq $category })) {
            $row = New-Object System.Windows.Forms.Panel
            $row.Size = New-Object System.Drawing.Size(736, 54)
            $row.BackColor = $colors.panel
            $row.Margin = New-Object System.Windows.Forms.Padding(0, 0, 0, 6)

            $check = New-Object ElvisToggle
            $check.Text = $tweak.name
            $check.Tag = $tweak.id
            $check.Checked = [bool]$tweak.enabled
            $check.Location = New-Object System.Drawing.Point(12, 7)
            $check.Size = New-Object System.Drawing.Size(708, 24)
            $check.Font = New-Object System.Drawing.Font('Segoe UI', 11)
            $check.ForeColor = $colors.text
            $check.BackColor = $colors.panel
            $check.Add_CheckedChanged({ Update-TweakSelectionCount })
            $row.Controls.Add($check)

            if ($tweak.description) {
                $description = New-Object System.Windows.Forms.Label
                $description.Text = $tweak.description
                $description.ForeColor = $colors.muted
                $description.Font = New-Object System.Drawing.Font('Segoe UI', 9.5)
                $description.Location = New-Object System.Drawing.Point(48, 30)
                $description.Size = New-Object System.Drawing.Size(676, 18)
                $row.Controls.Add($description)
            }

            $row.Add_Resize({
                param($sender, $eventArgs)
                $rowWidth = $sender.Width
                foreach ($child in $sender.Controls) {
                    if ($child -is [ElvisToggle]) {
                        $child.Width = [Math]::Max(200, $rowWidth - 28)
                    } elseif ($child -is [System.Windows.Forms.Label]) {
                        $child.Width = [Math]::Max(150, $rowWidth - 60)
                    }
                }
            })

            $flowTweaks.Controls.Add($row)
            $script:TweakChecks[$tweak.id] = $check
            $script:TweakModels[$tweak.id] = $tweak
        }
    }

    if ($flowTweaks.Controls.Count -eq 0) {
        $lblNoTweaks = New-Object System.Windows.Forms.Label
        $lblNoTweaks.Text = 'No hay ajustes configurados.'
        $lblNoTweaks.ForeColor = $colors.muted
        $lblNoTweaks.AutoSize = $true
        $lblNoTweaks.Location = New-Object System.Drawing.Point(24, 130)
        $tabTweaks.Controls.Add($lblNoTweaks)
    }

    $flowTweaks.AutoScrollPosition = New-Object System.Drawing.Point(0, 0)

    $flowTweaks.Add_Resize({
        param($sender, $eventArgs)
        $flowWidth = [Math]::Max(300, $sender.ClientSize.Width - 24)
        foreach ($control in $sender.Controls) {
            if ($control -is [System.Windows.Forms.Panel] -or $control -is [System.Windows.Forms.Label]) {
                $control.Width = $flowWidth
            }
        }
    })

    $btnApplyTweaks = New-FlatButton -Text 'Ejecutar ajustes marcados' -X 18 -Y 448 -Width 240 -Height 40 -Primary
    $tabTweaks.Controls.Add($btnApplyTweaks)

    $btnUndoTweaks = New-FlatButton -Text 'Deshacer seleccionados' -X 270 -Y 448 -Width 220 -Height 40
    $tabTweaks.Controls.Add($btnUndoTweaks)

    $lblTweakCount = New-Object System.Windows.Forms.Label
    $lblTweakCount.Location = New-Object System.Drawing.Point(18, 492)
    $lblTweakCount.Size = New-Object System.Drawing.Size(400, 20)
    $lblTweakCount.ForeColor = $colors.text
    $lblTweakCount.Font = New-Object System.Drawing.Font('Segoe UI', 11)
    $lblTweakCount.Text = 'Ajustes seleccionados: 0'
    $tabTweaks.Controls.Add($lblTweakCount)

    $lblTweaksFooter = New-Object System.Windows.Forms.Label
    $lblTweaksFooter.Text = 'Ejecutar ajustes no instala programas. El punto de restauracion se ejecuta primero.'
    $lblTweaksFooter.ForeColor = $colors.muted
    $lblTweaksFooter.Location = New-Object System.Drawing.Point(18, 514)
    $lblTweaksFooter.Size = New-Object System.Drawing.Size(740, 20)
    $tabTweaks.Controls.Add($lblTweaksFooter)

    $tabTweaks.Add_Resize({
        $tabHeight = $tabTweaks.ClientSize.Height
        $tabWidth = $tabTweaks.ClientSize.Width
        $buttonsTop = [Math]::Max(448, $tabHeight - 98)
        $countTop = $buttonsTop + 44
        $footerTop = $countTop + 22
        $flowHeight = [Math]::Max(120, $buttonsTop - 12 - 186)
        $contentWidth = [Math]::Max(400, $tabWidth - 36)

        # La fila del perfil ocupa 186 px; el listado empieza debajo.
        $flowTweaks.Location = New-Object System.Drawing.Point(18, 186)
        $flowTweaks.Size = New-Object System.Drawing.Size($contentWidth, $flowHeight)
        $btnApplyTweaks.Location = New-Object System.Drawing.Point(18, $buttonsTop)
        $btnUndoTweaks.Location = New-Object System.Drawing.Point(270, $buttonsTop)
        $lblTweakCount.Location = New-Object System.Drawing.Point(18, $countTop)
        $lblTweaksFooter.Location = New-Object System.Drawing.Point(18, $footerTop)
        $lblTweaksFooter.Width = $contentWidth
    })

    # Pestana Registro
    $lblLogTitle = New-Object System.Windows.Forms.Label
    $lblLogTitle.Text = 'Registro de actividades'
    $lblLogTitle.Font = New-Object System.Drawing.Font('Segoe UI', 15, [System.Drawing.FontStyle]::Bold)
    $lblLogTitle.ForeColor = $colors.text
    $lblLogTitle.Location = New-Object System.Drawing.Point(24, 20)
    $lblLogTitle.Size = New-Object System.Drawing.Size(400, 30)
    $tabLog.Controls.Add($lblLogTitle)

    $txtLog = New-Object System.Windows.Forms.RichTextBox
    $txtLog.Dock = 'Fill'
    $txtLog.ReadOnly = $true
    $txtLog.BackColor = [System.Drawing.Color]::FromArgb(24, 25, 28)
    $txtLog.ForeColor = $colors.text
    $txtLog.BorderStyle = 'FixedSingle'
    $txtLog.Font = New-Object System.Drawing.Font('Consolas', 11)
    $txtLog.ScrollBars = 'Vertical'
    $txtLog.WordWrap = $true
    $txtLog.DetectUrls = $false
    $txtLog.HideSelection = $false
    $tabLog.Padding = New-Object System.Windows.Forms.Padding(24, 54, 24, 24)
    $tabLog.Controls.Add($txtLog)

    # RU-06: acciones sobre el registro (copiar detalle y borrar).
    $btnLogCopy = New-FlatButton -Text 'Copiar registro' -X 640 -Y 16 -Width 150 -Height 30
    $btnLogDelete = New-FlatButton -Text 'Borrar registros' -X 800 -Y 16 -Width 150 -Height 30
    $tabLog.Controls.Add($btnLogCopy)
    $tabLog.Controls.Add($btnLogDelete)

    # RU-05: se recolocan al redimensionar y al mostrarse la pestana (el panel
    # aun no tiene su tamano final cuando se crean).
    $positionLogButtons = {
        $width = $tabLog.ClientSize.Width
        if ($width -le 0) { return }
        $deleteX = [Math]::Max(16, $width - $btnLogDelete.Width - 16)
        $btnLogDelete.Location = New-Object System.Drawing.Point($deleteX, 16)
        $copyX = [Math]::Max(16, $deleteX - $btnLogCopy.Width - 10)
        $btnLogCopy.Location = New-Object System.Drawing.Point($copyX, 16)
    }
    $tabLog.Add_Resize($positionLogButtons)
    $tabLog.Add_VisibleChanged($positionLogButtons)

    # Pestana Config
    $lblConfigTitle = New-Object System.Windows.Forms.Label
    $lblConfigTitle.Text = 'Configuracion'
    $lblConfigTitle.Font = New-Object System.Drawing.Font('Segoe UI', 15, [System.Drawing.FontStyle]::Bold)
    $lblConfigTitle.ForeColor = $colors.text
    $lblConfigTitle.Location = New-Object System.Drawing.Point(24, 20)
    $lblConfigTitle.Size = New-Object System.Drawing.Size(500, 30)
    $tabConfig.Controls.Add($lblConfigTitle)

    $installedCount = 0
    foreach ($file in @($Config.files)) {
        if (Resolve-InstalledPath -File $file) { $installedCount++ }
    }

    $lblConfigInfo = New-Object System.Windows.Forms.Label
    $lblConfigInfo.Location = New-Object System.Drawing.Point(24, 58)
    $lblConfigInfo.Size = New-Object System.Drawing.Size(748, 180)
    $lblConfigInfo.ForeColor = $colors.text
    $lblConfigInfo.Font = New-Object System.Drawing.Font('Segoe UI', 11)
    $lblConfigInfo.Text = @"
Archivo de configuracion:
$ConfigPath

Registro de esta sesion:
$($script:LogFile)

Programas: $(@($Config.files).Count) (instalados: $installedCount)
Ajustes: $(@($Config.tweaks).Count)
Accesos directos: $(@($Config.shortcuts).Count)
"@
    $tabConfig.Controls.Add($lblConfigInfo)

    $lblBackendInfo = New-Object System.Windows.Forms.Label
    $lblBackendInfo.Location = New-Object System.Drawing.Point(24, 248)
    $lblBackendInfo.Size = New-Object System.Drawing.Size(650, 24)
    $lblBackendInfo.ForeColor = $colors.muted
    $lblBackendInfo.Font = New-Object System.Drawing.Font('Segoe UI', 11)
    $lblBackendInfo.Text = 'Motor actual: Directo (instaladores verificados).'
    $tabConfig.Controls.Add($lblBackendInfo)

    # El selector de motor vive aqui para dejar sitio a la pestana Desinstalar.
    $btnBackendDirect.Location = New-Object System.Drawing.Point(688, 244)
    $btnBackendWinget.Location = New-Object System.Drawing.Point(780, 244)
    $tabConfig.Controls.Add($btnBackendDirect)
    $tabConfig.Controls.Add($btnBackendWinget)

    $lblConfigTools = New-Object System.Windows.Forms.Label
    $lblConfigTools.Text = 'HERRAMIENTAS'
    $lblConfigTools.Font = New-Object System.Drawing.Font('Segoe UI', 10, [System.Drawing.FontStyle]::Bold)
    $lblConfigTools.ForeColor = [System.Drawing.Color]::FromArgb(127, 131, 138)
    $lblConfigTools.Location = New-Object System.Drawing.Point(24, 282)
    $lblConfigTools.Size = New-Object System.Drawing.Size(400, 18)
    $tabConfig.Controls.Add($lblConfigTools)

    $btnOpenConfig = New-FlatButton -Text 'Abrir config.json' -X 24 -Y 306 -Width 230
    $btnOpenLogs = New-FlatButton -Text 'Abrir carpeta de registros' -X 264 -Y 306 -Width 230
    $btnConfigRefresh = New-FlatButton -Text 'Refrescar estado' -X 504 -Y 306 -Width 230
    $tabConfig.Controls.Add($btnOpenConfig)
    $tabConfig.Controls.Add($btnOpenLogs)
    $tabConfig.Controls.Add($btnConfigRefresh)

    $btnControlPanel = New-FlatButton -Text 'Panel de control' -X 24 -Y 346 -Width 230
    $btnNetworkPanel = New-FlatButton -Text 'Conexiones de red' -X 264 -Y 346 -Width 230
    $btnSoundPanel = New-FlatButton -Text 'Sonido' -X 504 -Y 346 -Width 230
    $tabConfig.Controls.Add($btnControlPanel)
    $tabConfig.Controls.Add($btnNetworkPanel)
    $tabConfig.Controls.Add($btnSoundPanel)

    $btnPrinterPanel = New-FlatButton -Text 'Impresoras' -X 24 -Y 386 -Width 230
    $btnProgramsPanel = New-FlatButton -Text 'Programas y caracteristicas' -X 264 -Y 386 -Width 230
    $btnRepairWinget = New-FlatButton -Text 'Reparar winget' -X 504 -Y 386 -Width 230
    $tabConfig.Controls.Add($btnPrinterPanel)
    $tabConfig.Controls.Add($btnProgramsPanel)
    $tabConfig.Controls.Add($btnRepairWinget)

    $btnResetNetwork = New-FlatButton -Text 'Reset de red' -X 24 -Y 426 -Width 230
    $btnScanCorruption = New-FlatButton -Text 'Escanear corrupcion' -X 264 -Y 426 -Width 230
    $btnCleanTempWindows = New-FlatButton -Text 'Limpiar temporales' -X 504 -Y 426 -Width 230
    $tabConfig.Controls.Add($btnResetNetwork)
    $tabConfig.Controls.Add($btnScanCorruption)
    $tabConfig.Controls.Add($btnCleanTempWindows)

    $btnInstallWingetStore = New-FlatButton -Text 'Instalar winget (Store)' -X 24 -Y 466 -Width 230
    $tabConfig.Controls.Add($btnInstallWingetStore)

    $lblConfigEnergy = New-Object System.Windows.Forms.Label
    $lblConfigEnergy.Text = 'ENERGIA'
    $lblConfigEnergy.Font = New-Object System.Drawing.Font('Segoe UI', 10, [System.Drawing.FontStyle]::Bold)
    $lblConfigEnergy.ForeColor = [System.Drawing.Color]::FromArgb(127, 131, 138)
    $lblConfigEnergy.Location = New-Object System.Drawing.Point(24, 474)
    $lblConfigEnergy.Size = New-Object System.Drawing.Size(400, 18)
    $tabConfig.Controls.Add($lblConfigEnergy)

    $btnUltimateOn = New-FlatButton -Text 'Ultimate Performance' -X 24 -Y 496 -Width 230
    $btnUltimateOff = New-FlatButton -Text 'Quitar plan' -X 264 -Y 496 -Width 150
    $tabConfig.Controls.Add($btnUltimateOn)
    $tabConfig.Controls.Add($btnUltimateOff)

    $lblConfigNetwork = New-Object System.Windows.Forms.Label
    $lblConfigNetwork.Text = 'RED / DNS'
    $lblConfigNetwork.Font = New-Object System.Drawing.Font('Segoe UI', 10, [System.Drawing.FontStyle]::Bold)
    $lblConfigNetwork.ForeColor = [System.Drawing.Color]::FromArgb(127, 131, 138)
    $lblConfigNetwork.Location = New-Object System.Drawing.Point(24, 542)
    $lblConfigNetwork.Size = New-Object System.Drawing.Size(400, 18)
    $tabConfig.Controls.Add($lblConfigNetwork)

    $lblDns = New-Object System.Windows.Forms.Label
    $lblDns.Text = 'DNS'
    $lblDns.ForeColor = $colors.text
    $lblDns.Location = New-Object System.Drawing.Point(24, 570)
    $lblDns.Size = New-Object System.Drawing.Size(40, 20)
    $tabConfig.Controls.Add($lblDns)

    $cmbDns = New-Object System.Windows.Forms.ComboBox
    $cmbDns.Location = New-Object System.Drawing.Point(70, 566)
    $cmbDns.Size = New-Object System.Drawing.Size(220, 26)
    $cmbDns.DropDownStyle = 'DropDownList'
    $cmbDns.FlatStyle = 'Flat'
    $cmbDns.BackColor = $colors.panel
    $cmbDns.ForeColor = $colors.text
    foreach ($item in @('Predeterminado (DHCP)', 'Google', 'Cloudflare', 'Cloudflare (malware)', 'Quad9', 'AdGuard')) {
        $cmbDns.Items.Add($item) | Out-Null
    }
    $cmbDns.SelectedIndex = 0
    $tabConfig.Controls.Add($cmbDns)

    $btnApplyDns = New-FlatButton -Text 'Aplicar DNS' -X 300 -Y 564 -Width 110 -Height 30
    $btnDnsDhcp = New-FlatButton -Text 'Restablecer DHCP' -X 418 -Y 564 -Width 140 -Height 30
    $tabConfig.Controls.Add($btnApplyDns)
    $tabConfig.Controls.Add($btnDnsDhcp)

    $lblConfigNote = New-Object System.Windows.Forms.Label
    $lblConfigNote.Text = 'DNS se aplica a los adaptadores fisicos activos. Ultimate Performance no se recomienda en laptops.'
    $lblConfigNote.ForeColor = $colors.muted
    $lblConfigNote.Location = New-Object System.Drawing.Point(24, 604)
    $lblConfigNote.Size = New-Object System.Drawing.Size(740, 20)
    $tabConfig.Controls.Add($lblConfigNote)

    $configTip = New-Object System.Windows.Forms.ToolTip
    $configTip.SetToolTip($btnScanCorruption, 'SFC + DISM abre una consola aparte y puede tardar varios minutos.')
    $configTip.SetToolTip($btnResetNetwork, 'Restablece la pila IP y Winsock. Requiere reiniciar.')
    $configTip.SetToolTip($btnCleanTempWindows, 'Elimina archivos temporales del usuario y del sistema.')
    $configTip.SetToolTip($btnUltimateOn, 'Activa el plan de energia Ultimate Performance. No recomendado para laptops.')
    $configTip.SetToolTip($cmbDns, 'Cambia el DNS de todos los adaptadores fisicos activos.')

    # --- Botones laterales ---------------------------------------------------
    $lblActions = New-Object System.Windows.Forms.Label
    $lblActions.Text = 'ACCIONES'
    $lblActions.Font = New-Object System.Drawing.Font('Segoe UI', 10, [System.Drawing.FontStyle]::Bold)
    $lblActions.ForeColor = [System.Drawing.Color]::FromArgb(127, 131, 138)
    $lblActions.Location = New-Object System.Drawing.Point(14, 16)
    $lblActions.Size = New-Object System.Drawing.Size(172, 18)
    $sideBar.Controls.Add($lblActions)

    function New-SidebarButton {
        param([string]$Text, [int]$Y, [switch]$Primary)

        $button = New-Object System.Windows.Forms.Button
        $button.Text = $Text
        $button.Location = New-Object System.Drawing.Point(14, $Y)
        $button.Size = New-Object System.Drawing.Size(176, 34)
        $button.FlatStyle = 'Flat'
        $button.FlatAppearance.BorderSize = 0
        $button.TextAlign = 'MiddleLeft'
        $button.Padding = New-Object System.Windows.Forms.Padding(8, 0, 0, 0)
        $button.Cursor = 'Hand'

        if ($Primary) {
            $button.BackColor = $colors.accent
            $button.ForeColor = [System.Drawing.Color]::White
            $button.Font = New-Object System.Drawing.Font('Segoe UI', 11.5, [System.Drawing.FontStyle]::Bold)
            $button.FlatAppearance.MouseOverBackColor = $colors.accentHover
            $button.FlatAppearance.MouseDownBackColor = [System.Drawing.Color]::FromArgb(37, 90, 168)
        } else {
            $button.BackColor = $colors.sideBar
            $button.ForeColor = [System.Drawing.Color]::FromArgb(220, 221, 222)
            $button.FlatAppearance.MouseOverBackColor = [System.Drawing.Color]::FromArgb(49, 51, 56)
            $button.FlatAppearance.MouseDownBackColor = [System.Drawing.Color]::FromArgb(58, 60, 66)
        }

        $sideBar.Controls.Add($button)
        return $button
    }

    $btnPrimary = New-SidebarButton -Text 'Instalar seleccionados' -Y 40 -Primary
    $btnUninstall = New-SidebarButton -Text 'Desinstalar' -Y 78
    $btnUpgradeAll = New-SidebarButton -Text 'Actualizar instalados' -Y 114
    $btnShortcuts = New-SidebarButton -Text 'Crear accesos directos' -Y 150
    $btnClean = New-SidebarButton -Text 'Limpiar descargas' -Y 186
    $btnLog = New-SidebarButton -Text 'Abrir registro' -Y 222

    $lblSelection = New-Object System.Windows.Forms.Label
    $lblSelection.Text = 'SELECCION'
    $lblSelection.Font = New-Object System.Drawing.Font('Segoe UI', 10, [System.Drawing.FontStyle]::Bold)
    $lblSelection.ForeColor = [System.Drawing.Color]::FromArgb(127, 131, 138)
    $lblSelection.Location = New-Object System.Drawing.Point(14, 262)
    $lblSelection.Size = New-Object System.Drawing.Size(172, 18)
    $sideBar.Controls.Add($lblSelection)

    $btnAll = New-SidebarButton -Text 'Seleccionar todo' -Y 284
    $btnNone = New-SidebarButton -Text 'Quitar seleccion' -Y 320
    $btnExpand = New-SidebarButton -Text 'Expandir categorias' -Y 356
    $btnCollapse = New-SidebarButton -Text 'Contraer categorias' -Y 392
    $btnInstalledOnly = New-SidebarButton -Text 'Solo instalados' -Y 428

    $lblSummary = New-Object System.Windows.Forms.Label
    $lblSummary.Location = New-Object System.Drawing.Point(16, 470)
    $lblSummary.Size = New-Object System.Drawing.Size(174, 64)
    $lblSummary.ForeColor = $colors.muted
    $lblSummary.Font = New-Object System.Drawing.Font('Segoe UI', 9.5)
    $lblSummary.Anchor = 'Bottom,Left'
    $sideBar.Controls.Add($lblSummary)

    $sideBar.Dock = 'Fill'
    $rootLayout.Controls.Add($sideBar, 0, 1)

    # --- Logica de la interfaz ----------------------------------------------
    function Set-UiProgress {
        param([int]$Value)
        if ($Value -lt 0) { $Value = 0 }
        if ($Value -gt 100) { $Value = 100 }
        $progressFill.Width = [int]($progressTrack.Width * $Value / 100)
        $lblPercent.Text = "$Value%"
    }

    function Add-UiLog {
        param([string]$Line)

        $color = [System.Drawing.Color]::FromArgb(200, 202, 205)
        if ($Line -match '\[OK\]') { $color = [System.Drawing.Color]::FromArgb(87, 200, 120) }
        elseif ($Line -match '\[WARN\]') { $color = [System.Drawing.Color]::FromArgb(230, 180, 80) }
        elseif ($Line -match '\[ERROR\]') { $color = [System.Drawing.Color]::FromArgb(255, 140, 140) }

        $txtLog.SelectionStart = $txtLog.TextLength
        $txtLog.SelectionLength = 0
        $txtLog.SelectionColor = $color
        $txtLog.AppendText($Line + "`r`n")
        $txtLog.SelectionStart = $txtLog.TextLength
        $txtLog.ScrollToCaret()
    }

    function Add-UiMessage {
        param([string]$Message, [string]$Level = 'INFO')

        Write-LogLine $Message $Level
        Add-UiLog ('[{0}] [{1}] {2}' -f (Get-Date -Format 'HH:mm:ss'), $Level, $Message)

        try {
            if (Test-Path -LiteralPath $script:LogFile) {
                $script:LogPos = (Get-Item -LiteralPath $script:LogFile).Length
            }
        } catch { }
    }

    function Read-NewLogLines {
        if (-not $script:LogFile -or -not (Test-Path -LiteralPath $script:LogFile)) { return @() }

        $lines = @()
        try {
            $stream = [System.IO.File]::Open($script:LogFile, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite)
            try {
                if ($stream.Length -lt $script:LogPos) { $script:LogPos = 0 }
                $stream.Position = $script:LogPos
                $remaining = [int]($stream.Length - $stream.Position)
                if ($remaining -gt 0) {
                    $buffer = New-Object byte[] $remaining
                    $read = $stream.Read($buffer, 0, $remaining)
                    $lastNewLine = -1
                    for ($i = $read - 1; $i -ge 0; $i--) {
                        if ($buffer[$i] -eq 10) { $lastNewLine = $i; break }
                    }
                    if ($lastNewLine -ge 0) {
                        $text = $script:Utf8NoBom.GetString($buffer, 0, $lastNewLine + 1)
                        $script:LogPos = $script:LogPos + $lastNewLine + 1
                        $lines = @($text -split "`r?`n" | Where-Object { $_ -ne '' })
                    }
                }
            } finally {
                $stream.Dispose()
            }
        } catch { }
        return $lines
    }

    function Read-ProgressFile {
        if (-not $script:ProgressFile -or -not (Test-Path -LiteralPath $script:ProgressFile)) { return $null }
        try {
            $json = [System.IO.File]::ReadAllText($script:ProgressFile, $script:Utf8NoBom)
            if ([string]::IsNullOrWhiteSpace($json)) { return $null }
            return ($json | ConvertFrom-Json)
        } catch {
            return $null
        }
    }

    function Update-InstallButton {
        if ($script:IsInstalling) { return }
        $count = $cardsView.SelectedCount
        if ($count -gt 0) {
            $btnPrimary.Text = "Instalar ($count)"
        } else {
            $btnPrimary.Text = 'Instalar'
        }
    }

    function Update-SidebarSummary {
        $installed = 0
        foreach ($file in @($Config.files)) {
            if (Resolve-InstalledPath -File $file) { $installed++ }
        }
        $lblSummary.Text = "{0} programas`n{1} instalados`n{2} ajustes" -f @($Config.files).Count, $installed, @($Config.tweaks).Count
    }

    function Update-UpdatesSummary {
        if (-not $lblUpdatesList) { return }

        $lines = @()
        foreach ($file in @($Config.files)) {
            $state = if (Resolve-InstalledPath -File $file) { 'instalado' } else { 'no instalado' }
            $lines += ('- {0}: {1}' -f $file.name, $state)
        }
        $lblUpdatesList.Text = ($lines -join "`r`n")

        if (Test-WingetAvailable) {
            $lblWingetState.Text = "winget disponible ($($script:WingetVersion)). Las actualizaciones usan el catalogo oficial de winget."
            $lblWingetState.ForeColor = $colors.green
        } else {
            $lblWingetState.Text = 'winget no esta disponible. Instala App Installer desde Microsoft Store para actualizar y desinstalar.'
            $lblWingetState.ForeColor = [System.Drawing.Color]::FromArgb(230, 160, 40)
        }
    }

    function Update-ProgramCards {
        $selection = @($cardsView.GetSelectedIds())
        $models = New-ProgramModels -Config $Config -SelectedIds $selection -StatusMap $script:ProgramStatus
        $cardsView.SetPrograms($models)
        Update-InstallButton
        Update-SidebarSummary
        Update-UpdatesSummary
    }

    function Get-UninstallMethodText {
        param($Program)

        $plan = Resolve-ProgramUninstallPlan -Program $Program
        switch ($plan.Method) {
            'winget' { return 'winget' }
            'msi' { return 'MSI' }
            'exe' {
                if ($plan.RequiresInteraction) { return 'Asistente' }
                return 'Desinstalador'
            }
            default { return 'No disponible' }
        }
    }

    function Update-UninstallGrid {
        param([switch]$Force, [switch]$PreserveSelection)

        if (-not $gridUninstall) { return }

        $checked = @{}
        if ($PreserveSelection) {
            foreach ($row in $gridUninstall.Rows) {
                if ($row.Tag -and $row.Cells[0].Value -eq $true) { $checked[[string]$row.Tag.Key] = $true }
            }
        }

        $gridUninstall.Rows.Clear()
        try {
            $form.Cursor = [System.Windows.Forms.Cursors]::WaitCursor
            $script:UninstallPrograms = @(Get-InstalledPrograms -Config $Config -Force:$Force)
        } catch {
            Add-UiMessage "No se pudo leer el inventario del sistema: $($_.Exception.Message)" 'ERROR'
            return
        } finally {
            $form.Cursor = [System.Windows.Forms.Cursors]::Default
        }
        $onlyManaged = [bool]$chkOnlyManaged.Checked

        $shown = 0
        foreach ($program in $script:UninstallPrograms) {
            if ($onlyManaged -and -not ($program.CatalogId -or $program.ManagedByApp)) { continue }

            $index = $gridUninstall.Rows.Add()
            $row = $gridUninstall.Rows[$index]
            $row.Cells[0].Value = [bool]$checked.ContainsKey([string]$program.Key)
            $row.Cells[1].Value = $program.DisplayName
            $row.Cells[2].Value = if ($program.RawVersion) { [string]$program.RawVersion } else { '-' }
            $row.Cells[3].Value = $program.Source
            if ($program.ManagedByApp) {
                $row.Cells[4].Value = 'Si'
            } elseif ($program.CatalogId) {
                $row.Cells[4].Value = 'Catalogo'
            } else {
                $row.Cells[4].Value = ''
            }
            $row.Cells[5].Value = Get-UninstallMethodText -Program $program
            $row.Cells[6].Value = if ($program.SizeMB -gt 0) { '{0:N0} MB' -f $program.SizeMB } else { '' }
            $row.Cells[7].Value = $program.InstallLocation
            $row.Tag = $program

            if ($program.IsProtected) {
                $row.DefaultCellStyle.ForeColor = $colors.muted
                $row.Cells[5].Value = 'Protegido'
            }

            $shown++
        }

        $script:UninstallLoaded = $true
        $lblUninstallCount.Text = "{0} de {1} programa(s)" -f $shown, $script:UninstallPrograms.Count
    }

    function Get-UninstallSelection {
        $selection = @()
        if (-not $gridUninstall) { return $selection }

        foreach ($row in $gridUninstall.Rows) {
            if ($row.Tag -and $row.Cells[0].Value -eq $true) { $selection += $row.Tag }
        }
        return $selection
    }

    function Start-UninstallSelected {
        if ($script:InstallProcess -and -not $script:InstallProcess.HasExited) { return }

        $selection = @(Get-UninstallSelection)
        if ($selection.Count -eq 0) {
            [System.Windows.Forms.MessageBox]::Show('Marca al menos un programa de la lista.', 'ElvisLab', [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Warning) | Out-Null
            return
        }

        $detail = @($selection | ForEach-Object {
        $editor = if ($_.Publisher) { ' - ' + $_.Publisher } else { '' }
        ' - {0} {1}{2} [{3}]' -f $_.DisplayName, $_.RawVersion, $editor, (Get-UninstallMethodText -Program $_)
    }) -join "`r`n"

        $answer = [System.Windows.Forms.MessageBox]::Show(("Se desinstalaran {0} elemento(s):`r`n`r`n{1}`r`n`r`nContinuar?" -f $selection.Count, $detail), 'ElvisLab', [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Warning, [System.Windows.Forms.MessageBoxDefaultButton]::Button2)
        if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }

        $listFile = Join-Path $env:TEMP ('ElvisLab\uninstall_{0}.json' -f ([guid]::NewGuid().ToString('N')))
        try {
            New-Item -ItemType Directory -Path (Split-Path -Parent $listFile) -Force | Out-Null
            $json = ConvertTo-Json -InputObject @($selection | ForEach-Object { [string]$_.Key }) -Depth 3
            [System.IO.File]::WriteAllText($listFile, $json, $script:Utf8NoBom)
        } catch {
            Add-UiMessage "No se pudo preparar la lista de desinstalacion: $($_.Exception.Message)" 'ERROR'
            return
        }

        $extra = @('-UninstallInstalled', '-InstalledIdsFile', ('"{0}"' -f $listFile))
        if (Start-ElvisJob -ExtraArguments $extra -InitialStatus 'Desinstalando programas...' -OpenLogTab) {
            Add-UiMessage ("Desinstalando {0} elemento(s) del inventario..." -f $selection.Count) 'INFO'
        }
    }

    function Update-UiProgress {
        $state = Read-ProgressFile
        if ($null -eq $state) { return }

        $value = 0
        if ($null -ne $state.percent) { $value = [int]$state.percent }
        Set-UiProgress -Value $value

        if ($state.status) { $lblStatus.Text = [string]$state.status }

        $statusMap = @{
            'pending'      = @{ Text = 'En espera'; Kind = 0 }
            'downloading'  = @{ Text = 'Descargando'; Kind = 0 }
            'verifying'    = @{ Text = 'Verificando'; Kind = 0 }
            'installing'   = @{ Text = 'Instalando'; Kind = 0 }
            'upgrading'    = @{ Text = 'Actualizando'; Kind = 0 }
            'uninstalling' = @{ Text = 'Desinstalando'; Kind = 0 }
            'ok'           = @{ Text = 'Instalado'; Kind = 1 }
            'downloaded'   = @{ Text = 'Descargado'; Kind = 1 }
            'updated'      = @{ Text = 'Actualizado'; Kind = 1 }
            'uptodate'     = @{ Text = 'Al dia'; Kind = 1 }
            'uninstalled'  = @{ Text = 'Desinstalado'; Kind = 0 }
            'skipped'      = @{ Text = 'Omitido'; Kind = 3 }
            'warn'         = @{ Text = 'Advertencia'; Kind = 3 }
            'error'        = @{ Text = 'Error'; Kind = 2 }
            'cancelled'    = @{ Text = 'Cancelado'; Kind = 3 }
        }

        foreach ($entry in @($state.items)) {
            $mapped = $statusMap[[string]$entry.status]
            if (-not $mapped) { $mapped = @{ Text = [string]$entry.status; Kind = 0 } }
            $script:ProgramStatus[[string]$entry.id] = @{ Text = $mapped.Text; Kind = $mapped.Kind }
            $cardsView.SetStatus([string]$entry.id, $mapped.Text, $mapped.Kind)
        }
    }

    function Set-RunningState {
        param([bool]$Running)

        $script:IsInstalling = $Running
        $wingetOk = Test-WingetAvailable
        $btnUninstall.Enabled = -not $Running
        $btnUninstallRefresh.Enabled = -not $Running
        $btnUninstallList.Enabled = -not $Running
        $btnUninstallFromCards.Enabled = -not $Running
        $btnUninstallOpenLocation.Enabled = -not $Running
        $chkOnlyManaged.Enabled = -not $Running
        $gridUninstall.Enabled = -not $Running
        $btnPersonalizeRestoreLast.Enabled = -not $Running
        $btnPersonalizeRestoreBaseline.Enabled = -not $Running
        $btnPersonalizeRefresh.Enabled = -not $Running
        $btnPersonalizeOpenSettings.Enabled = -not $Running
        foreach ($cardKey in @($script:PersonalizeCards.Keys)) {
            $script:PersonalizeCards[$cardKey].Button.Enabled = -not $Running
        }
        $btnUpgradeAll.Enabled = (-not $Running) -and $wingetOk
        $btnShortcuts.Enabled = -not $Running
        $btnClean.Enabled = -not $Running
        $btnAll.Enabled = -not $Running
        $btnNone.Enabled = -not $Running
        $btnExpand.Enabled = -not $Running
        $btnCollapse.Enabled = -not $Running
        $btnInstalledOnly.Enabled = -not $Running
        $btnApplyTweaks.Enabled = -not $Running
        $btnUndoTweaks.Enabled = -not $Running
        $btnPresetRecommended.Enabled = -not $Running
        $btnPresetMinimal.Enabled = -not $Running
        $btnPresetAdvanced.Enabled = -not $Running
        $btnPresetAll.Enabled = -not $Running
        $btnPresetClear.Enabled = -not $Running
        $btnUpdatesAll.Enabled = (-not $Running) -and $wingetOk
        $btnWingetAll.Enabled = (-not $Running) -and $wingetOk
        $btnWindowsUpdate.Enabled = -not $Running
        $btnRefreshState.Enabled = -not $Running
        $btnConfigRefresh.Enabled = -not $Running
        $btnRepairWinget.Enabled = (-not $Running) -and $wingetOk
        $btnResetNetwork.Enabled = -not $Running
        $btnScanCorruption.Enabled = -not $Running
        $btnCleanTempWindows.Enabled = -not $Running
        $btnUltimateOn.Enabled = -not $Running
        $btnUltimateOff.Enabled = -not $Running
        $btnApplyDns.Enabled = -not $Running
        $btnDnsDhcp.Enabled = -not $Running
        $cmbDns.Enabled = -not $Running
        $btnBackendWinget.Enabled = (-not $Running) -and $wingetOk
        $btnBackendDirect.Enabled = -not $Running
        $cardsView.Enabled = -not $Running
        $flowTweaks.Enabled = -not $Running

        if ($Running) {
            $btnPrimary.Text = 'Cancelar operacion'
            $btnPrimary.BackColor = $colors.red
            $btnPrimary.FlatAppearance.MouseOverBackColor = [System.Drawing.Color]::FromArgb(200, 70, 70)
            $btnPrimary.Enabled = $true
        } else {
            $btnPrimary.BackColor = $colors.accent
            $btnPrimary.FlatAppearance.MouseOverBackColor = $colors.accentHover
            $btnPrimary.Enabled = $true
            Update-InstallButton
        }
    }

    function Show-Tab {
        param([string]$Name)

        foreach ($key in $tabPanels.Keys) {
            $tabPanels[$key].Visible = ($key -eq $Name)
        }
        foreach ($key in $tabButtons.Keys) {
            $button = $tabButtons[$key]
            if ($key -eq $Name) {
                $button.BackColor = $colors.accent
                $button.ForeColor = [System.Drawing.Color]::White
            } else {
                $button.BackColor = $colors.topBar
                $button.ForeColor = $colors.muted
            }
        }

        $txtSearch.Enabled = ($Name -eq 'install')

        if ($Name -eq 'uninstall' -and -not $script:UninstallLoaded) {
            Update-UninstallGrid
        }

        if ($Name -eq 'personalize') {
            Update-PersonalizeState
        }

        if ($Name -eq 'tweaks') {
            $flowTweaks.AutoScrollPosition = New-Object System.Drawing.Point(0, 0)
        }
    }

    function Update-BackendUi {
        $direct = ($script:Backend -eq 'direct')

        if ($direct) {
            $btnBackendDirect.BackColor = $colors.accent
            $btnBackendDirect.ForeColor = [System.Drawing.Color]::White
            $btnBackendWinget.BackColor = $colors.topBar
            $btnBackendWinget.ForeColor = $colors.muted
            $lblBackendInfo.Text = 'Motor actual: Directo (instaladores oficiales verificados con SHA256 y/o firma).'
        } else {
            $btnBackendDirect.BackColor = $colors.topBar
            $btnBackendDirect.ForeColor = $colors.muted
            $btnBackendWinget.BackColor = $colors.accent
            $btnBackendWinget.ForeColor = [System.Drawing.Color]::White
            $lblBackendInfo.Text = 'Motor actual: Winget (instala y actualiza desde el catalogo de Windows Package Manager).'
        }
    }

    function Set-UiBackend {
        param([string]$Name)

        if ($Name -eq 'winget' -and -not (Test-WingetAvailable)) {
            [System.Windows.Forms.MessageBox]::Show('winget no esta disponible en este equipo. Instala App Installer desde Microsoft Store.', 'ElvisLab', [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Warning) | Out-Null
            return
        }

        $script:Backend = $Name
        Update-BackendUi
    }

    function Get-SelectedTweakIds {
        $ids = @()
        foreach ($key in $script:TweakChecks.Keys) {
            if ($script:TweakChecks[$key].Checked) { $ids += $key }
        }
        return $ids
    }

    function Set-TweakPreset {
        param([string]$Name)

        foreach ($key in $script:TweakChecks.Keys) {
            $model = $script:TweakModels[$key]
            $checked = switch ($Name) {
                'recommended' { $model.category -eq 'Esenciales' }
                'minimal' { $key -in @('restorepoint', 'telemetry') }
                'advanced' { $model.category -eq 'Avanzados' }
                'all' { $true }
                'clear' { $false }
                default { $false }
            }
            $script:TweakChecks[$key].Checked = [bool]$checked
        }

        Update-TweakSelectionCount
    }

    function Update-TweakSelectionCount {
        $count = @($script:TweakChecks.Values | Where-Object { $_.Checked }).Count
        $lblTweakCount.Text = "Ajustes seleccionados: $count"
    }

    function Update-PersonalizeState {
        if (-not $lblPersonalizeState) { return }

        $state = @(Get-PersonalizationState -Config $Config)
        $lines = @()
        foreach ($item in $state) {
            $lines += ('{0,-20} {1}' -f ($item.Label + ':'), $item.Value)
        }
        $lblPersonalizeState.Text = ($lines -join "`r`n")

        $backup = Read-PersonalizationBackup -Config $Config
        $applied = ([string]$backup.appliedMode).ToLowerInvariant()

        foreach ($key in @($script:PersonalizeCards.Keys)) {
            $entry = $script:PersonalizeCards[$key]
            $isApplied = ($key.ToLowerInvariant() -eq $applied)
            $entry.Badge.Visible = $isApplied
            if ($isApplied) {
                $entry.Card.BackColor = [System.Drawing.Color]::FromArgb(50, 58, 78)
            } else {
                $entry.Card.BackColor = $colors.panel
            }
        }

        $btnPersonalizeRestoreLast.Enabled = ($null -ne $backup.last) -and (-not $script:IsInstalling)
        $btnPersonalizeRestoreBaseline.Enabled = ($null -ne $backup.baseline) -and (-not $script:IsInstalling)
    }

    function Start-PersonalizeMode {
        param([string]$ModeId)

        if ($script:InstallProcess -and -not $script:InstallProcess.HasExited) { return }

        $mode = Get-PersonalizationMode -Config $Config -Id $ModeId
        if ($null -eq $mode) { return }

        $detail = @($mode.highlights | ForEach-Object { ' - ' + [string]$_ }) -join "`r`n"
        $message = ("Vas a aplicar el modo '{0}' ({1}):`r`n`r`n{2}`r`n`r`nSe guardara una copia de los valores actuales y se creara un punto de restauracion.`r`nAlgunos cambios pueden requerir cerrar sesion. Continuar?" -f $mode.name, $mode.subtitle, $detail)

        $answer = [System.Windows.Forms.MessageBox]::Show($message, 'ElvisLab', [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Question, [System.Windows.Forms.MessageBoxDefaultButton]::Button2)
        if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }

        $extra = @('-Personalization', $ModeId)
        if (Start-ElvisJob -ExtraArguments $extra -InitialStatus ("Aplicando modo {0}..." -f $mode.name) -OpenLogTab) {
            $script:PersonalizePendingMode = [string]$mode.id
            Add-UiMessage ("Aplicando el modo '{0}'..." -f $mode.name) 'INFO'
        }
    }

    function Request-PersonalizeExplorerRestart {
        $restartMode = 'ask'
        if ($Config.personalization) { $restartMode = [string]$Config.personalization.restartExplorer }

        if ($restartMode -eq 'never') {
            Add-UiMessage 'Cierra sesion para ver todos los cambios.' 'INFO'
            return
        }

        if ($restartMode -eq 'always') {
            if (Restart-ExplorerShell) { Add-UiMessage 'Explorer reiniciado.' 'OK' }
            return
        }

        $answer = [System.Windows.Forms.MessageBox]::Show("Los cambios se ven al reiniciar Explorer o al cerrar sesion.`r`n`r`nReiniciar Explorer ahora?", 'ElvisLab', [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Question, [System.Windows.Forms.MessageBoxDefaultButton]::Button2)
        if ($answer -eq [System.Windows.Forms.DialogResult]::Yes) {
            if (Restart-ExplorerShell) { Add-UiMessage 'Explorer reiniciado.' 'OK' }
        } else {
            Add-UiMessage 'Reinicia Explorer o cierra sesion para ver todos los cambios.' 'INFO'
        }
    }

    function Restore-PersonalizeMode {
        param([string]$Kind)

        if ($script:InstallProcess -and -not $script:InstallProcess.HasExited) { return }

        $label = 'el estado anterior al ultimo modo'
        if ($Kind -eq 'baseline') { $label = 'el estado original (primera captura)' }

        $answer = [System.Windows.Forms.MessageBox]::Show(("Se restaurara {0}. Continuar?" -f $label), 'ElvisLab', [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Question, [System.Windows.Forms.MessageBoxDefaultButton]::Button2)
        if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }

        try {
            $result = Invoke-PersonalizationRestore -Config $Config -Kind $Kind
            if ($result.Failed -gt 0) {
                Add-UiMessage ("Restaurado con {0} problema(s): {1} restaurado(s), {2} eliminado(s), {3} sin cambios." -f $result.Failed, $result.Restored, $result.Removed, $result.Unchanged) 'WARN'
            } else {
                Add-UiMessage ("Restaurado: {0} valor(es), {1} eliminado(s), {2} sin cambios." -f $result.Restored, $result.Removed, $result.Unchanged) 'OK'
            }
        } catch {
            Add-UiMessage "No se pudo restaurar: $($_.Exception.Message)" 'ERROR'
            return
        }

        Update-PersonalizeState
        Update-TweakSelectionCount
        Request-PersonalizeExplorerRestart
    }

    function Start-ElvisJob {
        param(
            [string[]]$ExtraArguments,
            [string]$InitialStatus,
            [switch]$OpenLogTab
        )

        if ($script:InstallProcess -and -not $script:InstallProcess.HasExited) { return $false }

        $runId = [guid]::NewGuid().ToString('N')
        $runDir = Join-Path $env:TEMP "ElvisLab\run_$runId"
        New-Item -ItemType Directory -Path $runDir -Force | Out-Null

        $script:ProgressFile = Join-Path $runDir 'progress.json'
        $script:CancelFile = Join-Path $runDir 'cancel.flag'

        try {
            $launch = Get-HostLaunchCommand
            $arguments = New-Object System.Collections.Generic.List[string]
            foreach ($part in $launch.Prefix) { $arguments.Add([string]$part) }
            $arguments.Add('-Headless')
            $arguments.Add('-ConfigPath'); $arguments.Add(('"{0}"' -f $ConfigPath))
            $arguments.Add('-ProgressFile'); $arguments.Add(('"{0}"' -f $script:ProgressFile))
            $arguments.Add('-CancelFile'); $arguments.Add(('"{0}"' -f $script:CancelFile))
            if ($script:LogFile) {
                $arguments.Add('-LogFile'); $arguments.Add(('"{0}"' -f $script:LogFile))
            }
            foreach ($arg in $ExtraArguments) { $arguments.Add([string]$arg) }

            $startParams = @{
                FilePath     = $launch.FileName
                ArgumentList = ($arguments -join ' ')
                PassThru     = $true
                WindowStyle  = 'Hidden'
            }
            # RS-04: si la interfaz no es administradora, solo se eleva el hijo
            # que ejecuta la operacion (UAC por trabajo, no por sesion).
            if (-not (Test-IsAdmin)) { $startParams['Verb'] = 'RunAs' }

            $script:InstallProcess = Start-Process @startParams
        } catch {
            Add-UiMessage "No se pudo iniciar el proceso: $($_.Exception.Message)" 'ERROR'
            return $false
        }

        Set-RunningState -Running $true
        Set-UiProgress -Value 0
        $lblStatus.Text = $InitialStatus
        if ($OpenLogTab) { Show-Tab -Name 'log' }
        $timer.Start()
        return $true
    }


    # --- Pestanas ------------------------------------------------------------
    $tabButtons = @{}
    $tabDefinitions = @(
        @{ id = 'install'; text = 'Instalar' },
        @{ id = 'tweaks'; text = 'Ajustes' },
        @{ id = 'personalize'; text = 'Personalizar' },
        @{ id = 'updates'; text = 'Actualizar' },
        @{ id = 'uninstall'; text = 'Desinstalar' },
        @{ id = 'log'; text = 'Registro' },
        @{ id = 'config'; text = 'Config' }
    )

    $tabX = 152
    foreach ($tab in $tabDefinitions) {
        $button = New-Object System.Windows.Forms.Button
        $button.Text = $tab.text
        $button.Location = New-Object System.Drawing.Point($tabX, 10)
        $button.Size = New-Object System.Drawing.Size(96, 30)
        $button.FlatStyle = 'Flat'
        $button.FlatAppearance.BorderSize = 0
        $button.BackColor = $colors.topBar
        $button.ForeColor = $colors.muted
        $button.Cursor = 'Hand'
        $button.Tag = $tab.id
        $button.Add_Click({
            param($sender, $eventArgs)
            Show-Tab -Name ([string]$sender.Tag)
        })
        $topBar.Controls.Add($button)
        $tabButtons[$tab.id] = $button
        $tabX += 98
    }

    # --- Datos iniciales -----------------------------------------------------
    # Las tarjetas y el estado de personalizacion se cargan en el evento Shown
    # para que la ventana aparezca antes (el arranque de PowerShell y la
    # compilacion de los controles ya cuestan lo suyo).
    Update-SidebarSummary
    Update-TweakSelectionCount

    $script:SearchPlaceholder = 'Buscar programas...'
    $txtSearch.Add_GotFocus({
        if ($txtSearch.Text -eq $script:SearchPlaceholder) {
            $txtSearch.Text = ''
            $txtSearch.ForeColor = [System.Drawing.Color]::FromArgb(227, 229, 232)
        }
    })
    $txtSearch.Add_LostFocus({
        if ([string]::IsNullOrWhiteSpace($txtSearch.Text)) {
            $txtSearch.Text = $script:SearchPlaceholder
            $txtSearch.ForeColor = [System.Drawing.Color]::FromArgb(154, 160, 166)
        }
    })
    $txtSearch.Add_TextChanged({
        if ($txtSearch.Text -eq $script:SearchPlaceholder) {
            $cardsView.SetFilter('')
        } else {
            $cardsView.SetFilter($txtSearch.Text)
        }
    })

    $cardsView.Add_SelectionChanged({
        Update-InstallButton
    })

    # --- Timer ---------------------------------------------------------------
    $timer = New-Object System.Windows.Forms.Timer
    $timer.Interval = 250
    $timer.Add_Tick({
        foreach ($line in (Read-NewLogLines)) { Add-UiLog $line }
        Update-UiProgress

        if (-not $script:InstallProcess) { return }
        if (-not $script:InstallProcess.HasExited) { return }

        [System.Threading.Thread]::Sleep(150)
        foreach ($line in (Read-NewLogLines)) { Add-UiLog $line }
        Update-UiProgress

        $process = $script:InstallProcess
        $exitCode = $process.ExitCode
        $script:InstallProcess = $null
        $timer.Stop()
        $process.Dispose()

        $final = Read-ProgressFile
        $finalStatus = ''
        if ($final -and $final.status) { $finalStatus = [string]$final.status }

        if ($exitCode -eq 0) {
            if (-not $finalStatus) { $finalStatus = 'Operacion completada.' }
            $lblStatus.Text = $finalStatus
            if (-not $final) { Add-UiMessage $finalStatus 'OK' }
        } elseif ($exitCode -eq 3) {
            if (-not $finalStatus) { $finalStatus = 'Operacion cancelada.' }
            $lblStatus.Text = $finalStatus
            if (-not $final) { Add-UiMessage $finalStatus 'WARN' }
        } else {
            if (-not $finalStatus) { $finalStatus = "La operacion termino con codigo $exitCode. Revisa el registro." }
            $lblStatus.Text = $finalStatus
            if (-not $final) { Add-UiMessage $finalStatus 'ERROR' }
        }

        Set-RunningState -Running $false
        Update-ProgramCards

        # El inventario pudo cambiar: se refresca al volver a la pestana.
        $script:UninstallLoaded = $false
        if ($tabPanels['uninstall'].Visible) {
            Update-UninstallGrid -Force -PreserveSelection
        }

        # Personalizacion aplicada por el proceso hijo: refrescar y preguntar.
        if ($script:PersonalizePendingMode) {
            $script:PersonalizePendingMode = ''
            Update-PersonalizeState
            Update-TweakSelectionCount
            if ($exitCode -eq 0) { Request-PersonalizeExplorerRestart }
        }
    })

    # --- Acciones ------------------------------------------------------------
    $btnPrimary.Add_Click({
        if ($script:InstallProcess -and -not $script:InstallProcess.HasExited) {
            try {
                [System.IO.File]::WriteAllText($script:CancelFile, 'cancel', $script:Utf8NoBom)
            } catch { }
            $btnPrimary.Enabled = $false
            $lblStatus.Text = 'Cancelando... (se detiene al terminar el paso actual)'
            Add-UiMessage 'Cancelacion solicitada. Se detendra al terminar el paso actual.' 'WARN'
            return
        }

        $selectedIds = @($cardsView.GetSelectedIds())
        if ($selectedIds.Count -eq 0) {
            [System.Windows.Forms.MessageBox]::Show('Selecciona al menos un programa.', 'ElvisLab', [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Warning) | Out-Null
            return
        }

        $tweakIds = @(Get-SelectedTweakIds)
        $extra = @('-Backend', $script:Backend, '-Install', ('"{0}"' -f ($selectedIds -join ',')))
        if ($tweakIds.Count -gt 0) {
            $extra += @('-Tweaks', ('"{0}"' -f ($tweakIds -join ',')))
        } else {
            $extra += '-NoTweaks'
        }

        if (Start-ElvisJob -ExtraArguments $extra -InitialStatus 'Iniciando instalacion...' -OpenLogTab) {
            Add-UiMessage ("Instalando {0} programa(s) y {1} ajuste(s) con motor {2}." -f $selectedIds.Count, $tweakIds.Count, $script:Backend) 'INFO'
        }
    })

    function Start-UpgradeAll {
        if (-not (Test-WingetAvailable)) {
            [System.Windows.Forms.MessageBox]::Show('winget no esta disponible. Instala App Installer desde Microsoft Store.', 'ElvisLab', [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Warning) | Out-Null
            return
        }
        if ($script:InstallProcess -and -not $script:InstallProcess.HasExited) { return }

        $answer = [System.Windows.Forms.MessageBox]::Show('Se actualizaran con winget los programas gestionados que esten instalados. Continuar?', 'ElvisLab', [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Question, [System.Windows.Forms.MessageBoxDefaultButton]::Button2)
        if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }

        if (Start-ElvisJob -ExtraArguments @('-Upgrade') -InitialStatus 'Buscando actualizaciones...' -OpenLogTab) {
            Add-UiMessage 'Actualizando programas gestionados con winget...' 'INFO'
        }
    }

    function Start-WingetUpgradeAll {
        if (-not (Test-WingetAvailable)) {
            [System.Windows.Forms.MessageBox]::Show('winget no esta disponible. Instala App Installer desde Microsoft Store.', 'ElvisLab', [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Warning) | Out-Null
            return
        }
        if ($script:InstallProcess -and -not $script:InstallProcess.HasExited) { return }

        $answer = [System.Windows.Forms.MessageBox]::Show('Se actualizaran con winget TODOS los programas del sistema que tengan actualizacion disponible. Puede tardar varios minutos. Continuar?', 'ElvisLab', [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Question, [System.Windows.Forms.MessageBoxDefaultButton]::Button2)
        if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }

        if (Start-ElvisJob -ExtraArguments @('-UpgradeAll') -InitialStatus 'Buscando actualizaciones con winget...' -OpenLogTab) {
            Add-UiMessage 'Actualizando todas las aplicaciones con winget...' 'INFO'
        }
    }

    function Start-WindowsUpdateInstall {
        if ($script:InstallProcess -and -not $script:InstallProcess.HasExited) { return }

        $answer = [System.Windows.Forms.MessageBox]::Show('Se buscaran, descargaran e instalaran las actualizaciones pendientes de Windows Update. Puede tardar mucho tiempo y requerir reinicio. Continuar?', 'ElvisLab', [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Warning, [System.Windows.Forms.MessageBoxDefaultButton]::Button2)
        if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }

        if (Start-ElvisJob -ExtraArguments @('-WindowsUpdate') -InitialStatus 'Buscando actualizaciones de Windows...' -OpenLogTab) {
            Add-UiMessage 'Instalando actualizaciones de Windows...' 'INFO'
        }
    }

    $btnUninstall.Add_Click({
        if ($script:InstallProcess -and -not $script:InstallProcess.HasExited) { return }
        Show-Tab -Name 'uninstall'
    })

    $btnUninstallRefresh.Add_Click({ Update-UninstallGrid -Force -PreserveSelection })

    $chkOnlyManaged.Add_CheckedChanged({ Update-UninstallGrid -PreserveSelection })

    $btnUninstallList.Add_Click({ Start-UninstallSelected })

    $btnUninstallFromCards.Add_Click({
        $selectedIds = @($cardsView.GetSelectedIds())
        if ($selectedIds.Count -eq 0) {
            [System.Windows.Forms.MessageBox]::Show('No hay programas marcados en la pestana Instalar.', 'ElvisLab', [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Information) | Out-Null
            return
        }

        $wanted = @{}
        foreach ($id in $selectedIds) { $wanted[([string]$id).ToLowerInvariant()] = $true }

        $count = 0
        $first = $null
        foreach ($row in $gridUninstall.Rows) {
            if (-not $row.Tag) { continue }
            $catalogId = [string]$row.Tag.CatalogId
            if ($catalogId -and $wanted.ContainsKey($catalogId.ToLowerInvariant())) {
                $row.Cells[0].Value = $true
                if (-not $first) { $first = $row }
                $count++
            }
        }

        if ($first) {
            $gridUninstall.CurrentCell = $first.Cells[1]
            $first.Selected = $true
            $first.Visible = $true
        }

        if ($count -eq 0) {
            [System.Windows.Forms.MessageBox]::Show('Los programas marcados no aparecen en el inventario con el filtro actual. Prueba a desmarcar "Solo programas de ElvisLab".', 'ElvisLab', [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Information) | Out-Null
        } else {
            Add-UiMessage ("Marcados {0} elemento(s) en la lista de desinstalacion." -f $count) 'INFO'
        }
    })

    $btnUninstallOpenLocation.Add_Click({
        $selection = @(Get-UninstallSelection)
        $target = $null
        if ($selection.Count -gt 0) { $target = [string]$selection[0].InstallLocation }
        if (-not $target) {
            $row = $gridUninstall.CurrentRow
            if ($row -and $row.Tag) { $target = [string]$row.Tag.InstallLocation }
        }

        if ([string]::IsNullOrWhiteSpace($target) -or -not (Test-Path -LiteralPath $target)) {
            [System.Windows.Forms.MessageBox]::Show('La ubicacion de instalacion no esta disponible.', 'ElvisLab', [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Information) | Out-Null
            return
        }

        try {
            Start-Process -FilePath 'explorer.exe' -ArgumentList ('"{0}"' -f $target) | Out-Null
        } catch {
            Add-UiMessage "No se pudo abrir '$target': $($_.Exception.Message)" 'WARN'
        }
    })

    $btnPersonalizeRestoreLast.Add_Click({ Restore-PersonalizeMode -Kind 'last' })

    $btnPersonalizeRestoreBaseline.Add_Click({ Restore-PersonalizeMode -Kind 'baseline' })

    $btnPersonalizeRefresh.Add_Click({ Update-PersonalizeState })

    $btnPersonalizeOpenSettings.Add_Click({
        try {
            Start-Process -FilePath 'ms-settings:personalization'
        } catch {
            Add-UiMessage "No se pudo abrir la Configuracion de Windows: $($_.Exception.Message)" 'ERROR'
        }
    })

    $btnUpgradeAll.Add_Click({ Start-UpgradeAll })

    $btnPresetRecommended.Add_Click({ Set-TweakPreset -Name 'recommended' })
    $btnPresetMinimal.Add_Click({ Set-TweakPreset -Name 'minimal' })
    $btnPresetAdvanced.Add_Click({ Set-TweakPreset -Name 'advanced' })
    $btnPresetAll.Add_Click({ Set-TweakPreset -Name 'all' })
    $btnPresetClear.Add_Click({ Set-TweakPreset -Name 'clear' })

    foreach ($profileButton in @($profileButtons)) {
        $profileButton.Add_Click({
            $profileId = [string]$this.Tag
            $profile = @($Config.profiles | Where-Object { ([string]$_.id) -eq $profileId }) | Select-Object -First 1
            if (-not $profile) { return }

            $message = "Se aplicara el perfil '{0}':`r`n`r`n- Modo de personalizacion: {1}`r`n- {2} ajuste(s) del catalogo`r`n`r`nSe crea una copia de seguridad y se puede revertir con 'Revertir perfil'. Continuar?" -f $profile.name, $profile.personalization, @($profile.tweaks).Count
            $answer = [System.Windows.Forms.MessageBox]::Show($message, 'ElvisLab', [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Question, [System.Windows.Forms.MessageBoxDefaultButton]::Button2)
            if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }

            if (Start-ElvisJob -ExtraArguments @('-Profile', $profileId) -InitialStatus ("Aplicando perfil {0}..." -f $profile.name) -OpenLogTab) {
                Add-UiMessage ("Aplicando perfil '{0}' ({1} ajustes)." -f $profile.name, @($profile.tweaks).Count) 'INFO'
            }
        })
    }

    $btnUndoProfile.Add_Click({
        $profileId = [string]$btnUndoProfile.Tag
        $profile = @($Config.profiles | Where-Object { ([string]$_.id) -eq $profileId }) | Select-Object -First 1
        if (-not $profile) { return }

        $answer = [System.Windows.Forms.MessageBox]::Show(("Se restaurara la personalizacion anterior y se desharan los {0} ajustes del perfil '{1}'. Continuar?" -f @($profile.tweaks).Count, $profile.name), 'ElvisLab', [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Warning, [System.Windows.Forms.MessageBoxDefaultButton]::Button2)
        if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }

        if (Start-ElvisJob -ExtraArguments @('-UndoProfile', $profileId) -InitialStatus ("Revirtiendo perfil {0}..." -f $profile.name) -OpenLogTab) {
            Add-UiMessage ("Revirtiendo el perfil '{0}'." -f $profile.name) 'INFO'
        }
    })
    $btnApplyTweaks.Add_Click({
        if ($script:InstallProcess -and -not $script:InstallProcess.HasExited) { return }

        $tweakIds = @(Get-SelectedTweakIds)
        if ($tweakIds.Count -eq 0) {
            [System.Windows.Forms.MessageBox]::Show('Marca al menos un ajuste.', 'ElvisLab', [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Warning) | Out-Null
            return
        }

        $extra = @('-ApplyOnly', '-Tweaks', ('"{0}"' -f ($tweakIds -join ',')))
        if (Start-ElvisJob -ExtraArguments $extra -InitialStatus 'Aplicando ajustes...') {
            Add-UiMessage ("Aplicando {0} ajuste(s)..." -f $tweakIds.Count) 'INFO'
        }
    })

    $btnUndoTweaks.Add_Click({
        if ($script:InstallProcess -and -not $script:InstallProcess.HasExited) { return }

        $tweakIds = @(Get-SelectedTweakIds)
        if ($tweakIds.Count -eq 0) {
            [System.Windows.Forms.MessageBox]::Show('Marca al menos un ajuste.', 'ElvisLab', [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Warning) | Out-Null
            return
        }

        $answer = [System.Windows.Forms.MessageBox]::Show('Se desharan los ajustes seleccionados que lo permitan. Continuar?', 'ElvisLab', [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Question, [System.Windows.Forms.MessageBoxDefaultButton]::Button2)
        if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }

        $extra = @('-UndoTweaks', '-Tweaks', ('"{0}"' -f ($tweakIds -join ',')))
        if (Start-ElvisJob -ExtraArguments $extra -InitialStatus 'Restaurando ajustes...') {
            Add-UiMessage ("Restaurando {0} ajuste(s)..." -f $tweakIds.Count) 'INFO'
        }
    })

    $btnInstalledOnly.Add_Click({
        $script:InstalledOnly = -not $script:InstalledOnly
        $cardsView.SetInstalledOnly($script:InstalledOnly)
        if ($script:InstalledOnly) {
            $btnInstalledOnly.BackColor = $colors.accent
            $btnInstalledOnly.ForeColor = [System.Drawing.Color]::White
        } else {
            $btnInstalledOnly.BackColor = $colors.sideBar
            $btnInstalledOnly.ForeColor = [System.Drawing.Color]::FromArgb(220, 221, 222)
        }
    })

    $btnUpdatesAll.Add_Click({ Start-UpgradeAll })
    $btnWingetAll.Add_Click({ Start-WingetUpgradeAll })
    $btnWindowsUpdate.Add_Click({ Start-WindowsUpdateInstall })

    $btnRefreshState.Add_Click({
        Update-ProgramCards
        Add-UiMessage 'Estado de instalacion actualizado.' 'INFO'
    })

    $btnOpenWindowsUpdate.Add_Click({
        try {
            Start-Process -FilePath 'ms-settings:windowsupdate'
        } catch {
            Add-UiMessage "No se pudo abrir Windows Update: $($_.Exception.Message)" 'ERROR'
        }
    })

    $btnOpenUpdateHistory.Add_Click({
        try {
            Start-Process -FilePath 'ms-settings:windowsupdate-history'
        } catch {
            Add-UiMessage "No se pudo abrir el historial de actualizaciones: $($_.Exception.Message)" 'ERROR'
        }
    })

    $btnShortcuts.Add_Click({
        Add-UiMessage 'Creando accesos directos...' 'INFO'
        $created = 0
        $skipped = 0
        foreach ($shortcut in @($Config.shortcuts)) {
            try {
                if (New-ShortcutItem -Shortcut $shortcut -Config $Config) { $created++ } else { $skipped++ }
            } catch {
                Add-UiMessage "ERROR al crear '$($shortcut.name)': $($_.Exception.Message)" 'ERROR'
            }
        }
        if ($created -gt 0) {
            Add-UiMessage "OK: $created acceso(s) directo(s) creado(s)." 'OK'
        } else {
            Add-UiMessage 'No se creo ningun acceso directo. Instala primero los programas.' 'WARN'
        }
        if ($skipped -gt 0) {
            Add-UiMessage "$skipped acceso(s) omitido(s) porque el programa no esta instalado." 'WARN'
        }
        Update-SidebarSummary
    })

    $btnClean.Add_Click({
        if ($script:InstallProcess -and -not $script:InstallProcess.HasExited) {
            [System.Windows.Forms.MessageBox]::Show('Hay una instalacion en curso. Espera a que termine.', 'ElvisLab', [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Warning) | Out-Null
            return
        }
        $tempRoot = Join-Path $env:TEMP 'ElvisLab'
        try {
            Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue
            New-Item -ItemType Directory -Path $tempRoot -Force | Out-Null
            Add-UiMessage 'Descargas temporales de ElvisLab limpiadas. Los accesos directos no dependen de ellas.' 'OK'
        } catch {
            Add-UiMessage "No se pudo limpiar la carpeta temporal: $($_.Exception.Message)" 'ERROR'
        }
    })

    $btnLog.Add_Click({
        if ($script:LogFile -and (Test-Path -LiteralPath $script:LogFile)) {
            try {
                Start-Process -FilePath 'notepad.exe' -ArgumentList ('"{0}"' -f $script:LogFile)
            } catch {
                Add-UiMessage "No se pudo abrir el registro: $($_.Exception.Message)" 'ERROR'
            }
        } else {
            Add-UiMessage 'Todavia no hay un archivo de registro.' 'WARN'
        }
    })

    $btnLogCopy.Add_Click({
        try {
            [System.Windows.Forms.Clipboard]::SetText($txtLog.Text)
            Add-UiMessage 'Registro copiado al portapapeles.' 'INFO'
        } catch {
            Add-UiMessage "No se pudo copiar el registro: $($_.Exception.Message)" 'ERROR'
        }
    })

    $btnLogDelete.Add_Click({
        $answer = [System.Windows.Forms.MessageBox]::Show('Se borraran los registros anteriores (el actual se conserva). Continuar?', 'ElvisLab', [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Warning, [System.Windows.Forms.MessageBoxDefaultButton]::Button2)
        if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }

        $deleted = 0
        if ($script:LogFile) {
            $logDir = Split-Path -Parent $script:LogFile
            foreach ($file in @(Get-ChildItem -LiteralPath $logDir -Filter 'ElvisLab_*.log' -File -ErrorAction SilentlyContinue)) {
                if ($file.FullName -eq $script:LogFile) { continue }
                try { Remove-Item -LiteralPath $file.FullName -Force -ErrorAction Stop; $deleted++ } catch { }
            }
        }
        Add-UiMessage ("Registros borrados: {0}. Se conserva el actual." -f $deleted) 'INFO'
    })

    $btnAll.Add_Click({ $cardsView.SelectAll() })
    $btnNone.Add_Click({ $cardsView.ClearSelection() })
    $btnDevCatalog.Add_Click({ Show-DevCatalogWindow })
    $btnExpand.Add_Click({ $cardsView.ExpandAll() })
    $btnCollapse.Add_Click({ $cardsView.CollapseAll() })

    $btnOpenConfig.Add_Click({
        try {
            Start-Process -FilePath 'notepad.exe' -ArgumentList ('"{0}"' -f $ConfigPath)
        } catch {
            Add-UiMessage "No se pudo abrir config.json: $($_.Exception.Message)" 'ERROR'
        }
    })

    $btnOpenLogs.Add_Click({
        try {
            $folder = Split-Path -Parent $script:LogFile
            Start-Process -FilePath 'explorer.exe' -ArgumentList ('"{0}"' -f $folder)
        } catch {
            Add-UiMessage "No se pudo abrir la carpeta de registros: $($_.Exception.Message)" 'ERROR'
        }
    })

    $btnConfigRefresh.Add_Click({
        Update-ProgramCards
        Add-UiMessage 'Estado de instalacion actualizado.' 'INFO'
    })

    $btnControlPanel.Add_Click({
        try { Start-Process -FilePath 'control.exe' } catch { Add-UiMessage "No se pudo abrir el Panel de control: $($_.Exception.Message)" 'ERROR' }
    })

    $btnNetworkPanel.Add_Click({
        try { Start-Process -FilePath 'ncpa.cpl' } catch { Add-UiMessage "No se pudieron abrir las conexiones de red: $($_.Exception.Message)" 'ERROR' }
    })

    $btnSoundPanel.Add_Click({
        try { Start-Process -FilePath 'mmsys.cpl' } catch { Add-UiMessage "No se pudieron abrir los ajustes de sonido: $($_.Exception.Message)" 'ERROR' }
    })

    $btnPrinterPanel.Add_Click({
        try { Start-Process -FilePath 'control.exe' -ArgumentList 'printers' } catch { Add-UiMessage "No se pudieron abrir las impresoras: $($_.Exception.Message)" 'ERROR' }
    })

    $btnProgramsPanel.Add_Click({
        try { Start-Process -FilePath 'appwiz.cpl' } catch { Add-UiMessage "No se pudo abrir Programas y caracteristicas: $($_.Exception.Message)" 'ERROR' }
    })

    $btnRepairWinget.Add_Click({
        if (-not (Test-WingetAvailable)) {
            [System.Windows.Forms.MessageBox]::Show('winget no esta disponible en este equipo.', 'ElvisLab', [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Warning) | Out-Null
            return
        }
        try {
            $result = Invoke-WingetCommand -Arguments @('source', 'update') -Quiet
            if ($result.ExitCode -eq 0) {
                Add-UiMessage 'Fuentes de winget actualizadas correctamente.' 'OK'
            } else {
                Add-UiMessage "winget source update termino con codigo $($result.ExitCode)." 'WARN'
            }
        } catch {
            Add-UiMessage "No se pudo reparar winget: $($_.Exception.Message)" 'ERROR'
        }
    })

    $btnInstallWingetStore.Add_Click({
        try {
            Start-Process -FilePath 'https://apps.microsoft.com/detail/9NBLGGH4NNS1?hl=es-mx&gl=DO&ocid=pdpshare'
            Add-UiMessage 'Se abrio la pagina de Microsoft Store para instalar App Installer.' 'INFO'
        } catch {
            Add-UiMessage "No se pudo abrir la pagina de la Store: $($_.Exception.Message)" 'ERROR'
        }
    })

    $btnResetNetwork.Add_Click({
        $answer = [System.Windows.Forms.MessageBox]::Show('Se restableceran la pila IP y Winsock. Necesitaras reiniciar. Continuar?', 'ElvisLab', [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Warning, [System.Windows.Forms.MessageBoxDefaultButton]::Button2)
        if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }

        try {
            $code = Invoke-ElevatedSystemAction -Action 'network-reset'
            Add-UiMessage ("Reset de red: codigo {0}. Reinicia el equipo." -f $code) $(if ($code -eq 0) { 'OK' } else { 'WARN' })
        } catch {
            Add-UiMessage "No se pudo restablecer la red: $($_.Exception.Message)" 'ERROR'
        }
    })

    $btnScanCorruption.Add_Click({
        $answer = [System.Windows.Forms.MessageBox]::Show('SFC + DISM puede tardar mucho tiempo. Continuar?', 'ElvisLab', [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Warning, [System.Windows.Forms.MessageBoxDefaultButton]::Button2)
        if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }

        try {
            # La consola visible la abre el proceso elevado; aqui se espera.
            $code = Invoke-ElevatedSystemAction -Action 'scan-corruption' -Visible -TimeoutSec 7200
            Add-UiMessage ("SFC + DISM terminaron (codigo {0}). Revisa el registro." -f $code) $(if ($code -eq 0) { 'OK' } else { 'WARN' })
        } catch {
            Add-UiMessage "No se pudo ejecutar el escaneo: $($_.Exception.Message)" 'ERROR'
        }
    })

    $btnCleanTempWindows.Add_Click({
        $answer = [System.Windows.Forms.MessageBox]::Show('Se eliminaran archivos temporales del usuario y del sistema. Algunos archivos en uso se omitiran. Continuar?', 'ElvisLab', [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Warning, [System.Windows.Forms.MessageBoxDefaultButton]::Button2)
        if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }

        try {
            $code = Invoke-ElevatedSystemAction -Action 'temp-clean'
            Add-UiMessage ("Temporales limpiados (codigo {0}). Revisa el registro para el detalle." -f $code) $(if ($code -eq 0) { 'OK' } else { 'WARN' })
        } catch {
            Add-UiMessage "No se pudieron limpiar los temporales: $($_.Exception.Message)" 'ERROR'
        }
    })

    $btnUltimateOn.Add_Click({
        $answer = [System.Windows.Forms.MessageBox]::Show('Ultimate Performance esta pensado para equipos de escritorio; no se recomienda en laptops. Deseas activarlo?', 'ElvisLab', [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Warning, [System.Windows.Forms.MessageBoxDefaultButton]::Button2)
        if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }

        try {
            $code = Invoke-ElevatedSystemAction -Action 'power-ultimate-on'
            Add-UiMessage ("Plan Ultimate Performance activado (codigo {0})." -f $code) $(if ($code -eq 0) { 'OK' } else { 'WARN' })
        } catch {
            Add-UiMessage "No se pudo activar Ultimate Performance: $($_.Exception.Message)" 'ERROR'
        }
    })

    $btnUltimateOff.Add_Click({
        $answer = [System.Windows.Forms.MessageBox]::Show('Se activara el plan Equilibrado y se eliminaran los planes Ultimate Performance. Continuar?', 'ElvisLab', [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Question, [System.Windows.Forms.MessageBoxDefaultButton]::Button2)
        if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }

        try {
            $code = Invoke-ElevatedSystemAction -Action 'power-ultimate-off'
            Add-UiMessage ("Planes Ultimate Performance eliminados (codigo {0})." -f $code) $(if ($code -eq 0) { 'OK' } else { 'WARN' })
        } catch {
            Add-UiMessage "No se pudo quitar Ultimate Performance: $($_.Exception.Message)" 'ERROR'
        }
    })

    $dnsMap = @{
        'Predeterminado (DHCP)' = 'dhcp'
        'Google' = 'google'
        'Cloudflare' = 'cloudflare'
        'Cloudflare (malware)' = 'cloudflare-malware'
        'Quad9' = 'quad9'
        'AdGuard' = 'adguard'
    }

    $btnApplyDns.Add_Click({
        $selected = [string]$cmbDns.SelectedItem
        $provider = $dnsMap[$selected]
        if (-not $provider) { $provider = 'dhcp' }

        $answer = [System.Windows.Forms.MessageBox]::Show(("Se cambiara el DNS a '{0}' en todos los adaptadores fisicos activos. Continuar?" -f $selected), 'ElvisLab', [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Question, [System.Windows.Forms.MessageBoxDefaultButton]::Button2)
        if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }

        try {
            $code = Invoke-ElevatedSystemAction -Action 'dns-set' -Argument $provider
            Add-UiMessage ("DNS '{0}' aplicado (codigo {1})." -f $selected, $code) $(if ($code -eq 0) { 'OK' } else { 'WARN' })
        } catch {
            Add-UiMessage "No se pudo aplicar el DNS: $($_.Exception.Message)" 'ERROR'
        }
    })

    $btnDnsDhcp.Add_Click({
        $answer = [System.Windows.Forms.MessageBox]::Show('Se restablecera el DNS a DHCP en todos los adaptadores fisicos activos. Continuar?', 'ElvisLab', [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Question, [System.Windows.Forms.MessageBoxDefaultButton]::Button2)
        if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }

        try {
            $code = Invoke-ElevatedSystemAction -Action 'dns-set' -Argument 'dhcp'
            Add-UiMessage ("DNS restablecido a DHCP (codigo {0})." -f $code) $(if ($code -eq 0) { 'OK' } else { 'WARN' })
        } catch {
            Add-UiMessage "No se pudo restablecer el DNS: $($_.Exception.Message)" 'ERROR'
        }
    })

    $btnBackendDirect.Add_Click({ Set-UiBackend -Name 'direct' })
    $btnBackendWinget.Add_Click({ Set-UiBackend -Name 'winget' })

    if (-not (Test-WingetAvailable)) {
        $btnBackendWinget.Enabled = $false
        $btnUpgradeAll.Enabled = $false
        $btnUpdatesAll.Enabled = $false
        $btnWingetAll.Enabled = $false
        $btnRepairWinget.Enabled = $false
    }

    Update-BackendUi
    Update-UpdatesSummary

    $form.Add_FormClosing({
        param($sender, $eventArgs)

        if ($script:InstallProcess -and -not $script:InstallProcess.HasExited) {
            $answer = [System.Windows.Forms.MessageBox]::Show('Hay una operacion en curso. Si sales, el proceso continuara en segundo plano. Deseas salir?', 'ElvisLab', [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Warning, [System.Windows.Forms.MessageBoxDefaultButton]::Button2)
            if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) {
                $eventArgs.Cancel = $true
                return
            }
            try { [System.IO.File]::WriteAllText($script:CancelFile, 'cancel', $script:Utf8NoBom) } catch { }
        }
    })

    Show-Tab -Name 'install'
    $lblStatus.Text = 'Listo. Selecciona los programas y pulsa Instalar.'
    Add-UiMessage ('Listo. Configuracion: {0}' -f $ConfigPath) 'INFO'

    # --- Ventana de programas para desarrolladores ---------------------------
    # Listado aparte (top100-dev.json). No toca config.json ni la pestana
    # Instalar: sirve para instalar con winget lo que no esta en el catalogo
    # propio del usuario. Los controles se crean aqui, en el ambito vivo de
    # Show-Gui, porque un evento creado dentro de una funcion pierde sus
    # variables en cuanto la funcion termina. Las tarjetas se cargan la
    # primera vez que se abre la ventana.
    $devEntries = @($Config.devCatalog)
    # Se convierten una vez a objetos de instalacion: aportan el icono local y
    # la insignia de iniciales que usa el modelo de tarjetas.
    $devFiles = @($devEntries | ForEach-Object { ConvertTo-WingetFile -Entry $_ })
    $script:DevStatusMap = @{}
    $script:DevInstalledIds = @{}
    $script:DevOwnIds = @{}
    $script:DevLoaded = $false

    $devForm = New-Object System.Windows.Forms.Form
    $devForm.Text = 'Programas para desarrolladores'
    $devForm.StartPosition = 'CenterParent'
    $devForm.FormBorderStyle = 'Sizable'
    $devForm.MinimizeBox = $false
    $devForm.Font = New-Object System.Drawing.Font('Segoe UI', 11)
    $devForm.BackColor = $colors.window
    $devForm.ClientSize = New-Object System.Drawing.Size(920, 660)
    $devForm.MinimumSize = New-Object System.Drawing.Size(760, 500)
    try { if ($form.Icon) { $devForm.Icon = $form.Icon } } catch { }
    Enable-DarkWindowTitle -Form $devForm

    $devLayout = New-Object System.Windows.Forms.TableLayoutPanel
    $devLayout.Dock = 'Fill'
    $devLayout.ColumnCount = 1
    $devLayout.RowCount = 3
    $devLayout.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Absolute, 146))) | Out-Null
    $devLayout.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Percent, 100))) | Out-Null
    $devLayout.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Absolute, 62))) | Out-Null
    $devForm.Controls.Add($devLayout)

    $devHeader = New-Object System.Windows.Forms.Panel
    $devHeader.Dock = 'Fill'
    $devHeader.BackColor = $colors.window
    $devLayout.Controls.Add($devHeader, 0, 0)

    $lblDevTitle = New-Object System.Windows.Forms.Label
    $lblDevTitle.Text = ('Los {0} programas mas usados por desarrolladores' -f $devEntries.Count)
    $lblDevTitle.Font = New-Object System.Drawing.Font('Segoe UI', 13, [System.Drawing.FontStyle]::Bold)
    $lblDevTitle.ForeColor = $colors.text
    $lblDevTitle.Location = New-Object System.Drawing.Point(24, 12)
    $lblDevTitle.Size = New-Object System.Drawing.Size(700, 26)
    $devHeader.Controls.Add($lblDevTitle)

    $lblDevHint = New-Object System.Windows.Forms.Label
    $lblDevHint.Text = 'Se instalan con winget. Este listado es aparte: tu catalogo de config.json no cambia.'
    $lblDevHint.ForeColor = $colors.muted
    $lblDevHint.Font = New-Object System.Drawing.Font('Segoe UI', 9.5)
    $lblDevHint.Location = New-Object System.Drawing.Point(26, 40)
    $lblDevHint.Size = New-Object System.Drawing.Size(760, 20)
    $devHeader.Controls.Add($lblDevHint)

    $lblDevSearch = New-Object System.Windows.Forms.Label
    $lblDevSearch.Text = 'Buscar:'
    $lblDevSearch.ForeColor = $colors.muted
    $lblDevSearch.Location = New-Object System.Drawing.Point(26, 76)
    $lblDevSearch.Size = New-Object System.Drawing.Size(60, 20)
    $devHeader.Controls.Add($lblDevSearch)

    $txtDevSearch = New-Object System.Windows.Forms.TextBox
    $txtDevSearch.Location = New-Object System.Drawing.Point(90, 72)
    $txtDevSearch.Size = New-Object System.Drawing.Size(230, 24)
    $txtDevSearch.BackColor = $colors.panel
    $txtDevSearch.ForeColor = $colors.text
    $txtDevSearch.BorderStyle = 'FixedSingle'
    $devHeader.Controls.Add($txtDevSearch)

    $lblDevCategory = New-Object System.Windows.Forms.Label
    $lblDevCategory.Text = 'Categoria:'
    $lblDevCategory.ForeColor = $colors.muted
    $lblDevCategory.Location = New-Object System.Drawing.Point(336, 76)
    $lblDevCategory.Size = New-Object System.Drawing.Size(80, 20)
    $devHeader.Controls.Add($lblDevCategory)

    $cmbDevCategory = New-Object System.Windows.Forms.ComboBox
    $cmbDevCategory.Location = New-Object System.Drawing.Point(420, 71)
    $cmbDevCategory.Size = New-Object System.Drawing.Size(180, 24)
    $cmbDevCategory.DropDownStyle = 'DropDownList'
    $cmbDevCategory.FlatStyle = 'Flat'
    $cmbDevCategory.BackColor = $colors.panel
    $cmbDevCategory.ForeColor = $colors.text
    $cmbDevCategory.Items.Add('Todas') | Out-Null
    foreach ($category in @($devEntries | ForEach-Object { $_.category } | Sort-Object -Unique)) {
        $cmbDevCategory.Items.Add([string]$category) | Out-Null
    }
    $cmbDevCategory.SelectedIndex = 0
    $devHeader.Controls.Add($cmbDevCategory)

    $chkDevPending = New-Object System.Windows.Forms.CheckBox
    $chkDevPending.Text = 'Solo no instalados'
    $chkDevPending.ForeColor = $colors.text
    $chkDevPending.Location = New-Object System.Drawing.Point(26, 106)
    $chkDevPending.Size = New-Object System.Drawing.Size(200, 24)
    $devHeader.Controls.Add($chkDevPending)

    $btnDevRefresh = New-FlatButton -Text 'Actualizar estado' -X 764 -Y 69 -Width 144 -Height 30
    # RU-05: se ancla al borde derecho para que no se recorte al reducir.
    $btnDevRefresh.Anchor = 'Top,Right'
    $devHeader.Controls.Add($btnDevRefresh)

    $devView = New-Object ElvisCardsView
    $devView.Dock = 'Fill'
    $devLayout.Controls.Add($devView, 0, 1)

    $devFooter = New-Object System.Windows.Forms.Panel
    $devFooter.Dock = 'Fill'
    $devFooter.BackColor = $colors.window
    $devLayout.Controls.Add($devFooter, 0, 2)

    $lblDevCount = New-Object System.Windows.Forms.Label
    $lblDevCount.Text = '0 seleccionado(s)'
    $lblDevCount.ForeColor = $colors.muted
    $lblDevCount.Location = New-Object System.Drawing.Point(26, 18)
    $lblDevCount.Size = New-Object System.Drawing.Size(220, 24)
    $devFooter.Controls.Add($lblDevCount)

    $btnDevNone = New-FlatButton -Text 'Quitar seleccion' -X 470 -Y 12 -Width 180 -Height 38
    $btnDevNone.Anchor = 'Bottom,Right'
    $devFooter.Controls.Add($btnDevNone)

    $btnDevInstall = New-FlatButton -Text 'Instalar seleccionados' -X 664 -Y 12 -Width 240 -Height 38 -Primary
    $btnDevInstall.Enabled = $false
    $btnDevInstall.Anchor = 'Bottom,Right'
    $devFooter.Controls.Add($btnDevInstall)

    function Update-DevCount {
        $count = $devView.SelectedCount
        $lblDevCount.Text = ('{0} seleccionado(s)' -f $count)
        $running = ($script:InstallProcess -and -not $script:InstallProcess.HasExited)
        $btnDevInstall.Enabled = ($count -gt 0 -and -not $running)
    }

    function Update-DevModels {
        param([string[]]$Selection = @())
        $models = New-ProgramModels -Config $Config -Entries $devFiles -InstalledIds $script:DevInstalledIds -StatusMap $script:DevStatusMap -SelectedIds $Selection
        $devView.SetPrograms($models)
        Update-DevCount
    }

    function Update-DevStatus {
        # Estado "instalado" con una sola consulta a winget y marca de los que
        # ya estan en el catalogo propio (config.json).
        $script:DevInstalledIds = @{}
        try { $script:DevInstalledIds = Get-WingetInstalledIds -Ids @($devEntries | ForEach-Object { $_.wingetId }) } catch { }
        $script:DevOwnIds = @{}
        foreach ($file in @($Config.files)) {
            if ($file.wingetId) { $script:DevOwnIds[([string]$file.wingetId).ToLowerInvariant()] = $true }
        }
        $script:DevStatusMap = @{}
        foreach ($entry in $devEntries) {
            $wingetKey = ([string]$entry.wingetId).ToLowerInvariant()
            $installed = $script:DevInstalledIds.ContainsKey($wingetKey)
            $own = $script:DevOwnIds.ContainsKey($wingetKey)
            if ($installed -and $own) { $text = 'Instalado - en tu catalogo' }
            elseif ($installed) { $text = 'Instalado' }
            elseif ($own) { $text = 'En tu catalogo' }
            else { $text = 'No instalado' }
            $script:DevStatusMap[[string]$entry.id] = @{ Text = $text; Kind = $(if ($installed) { 1 } else { 0 }) }
        }
    }

    function Show-DevCatalogWindow {
        if (-not $devForm.IsDisposed -and $devForm.Visible) {
            $devForm.Activate()
            return
        }
        if ($devEntries.Count -eq 0) {
            $reason = if ($Config.devCatalogError) { [string]$Config.devCatalogError } else { 'La configuracion no tiene un listado de desarrolladores.' }
            [System.Windows.Forms.MessageBox]::Show($reason, 'ElvisLab', 'OK', 'Warning') | Out-Null
            return
        }
        if (-not $script:DevLoaded) {
            Update-DevStatus
            Update-DevModels
            Enable-DarkScrollbar -Control $devView
            $script:DevLoaded = $true
        }
        $devForm.Show($form)
    }

    $devView.Add_SelectionChanged({ Update-DevCount })
    $txtDevSearch.Add_TextChanged({ $devView.SetFilter($txtDevSearch.Text) })
    $cmbDevCategory.Add_SelectedIndexChanged({
        $selected = [string]$cmbDevCategory.SelectedItem
        if ($selected -eq 'Todas') { $selected = '' }
        $devView.SetCategory($selected)
    })
    $chkDevPending.Add_CheckedChanged({ $devView.SetInstalledOnly($chkDevPending.Checked) })
    $btnDevNone.Add_Click({ $devView.ClearSelection() })

    $btnDevRefresh.Add_Click({
        $selection = @($devView.GetSelectedIds())
        $lblDevCount.Text = 'Consultando winget...'
        Update-DevStatus
        Update-DevModels -Selection $selection
    })

    $btnDevInstall.Add_Click({
        $ids = @($devView.GetSelectedIds())
        if ($ids.Count -eq 0) { return }
        if ($script:InstallProcess -and -not $script:InstallProcess.HasExited) {
            [System.Windows.Forms.MessageBox]::Show('Ya hay una instalacion en curso.', 'ElvisLab', 'OK', 'Information') | Out-Null
            return
        }
        $extra = @('-Backend', 'winget', '-Install', ('"{0}"' -f ($ids -join ',')), '-NoTweaks')
        if (Start-ElvisJob -ExtraArguments $extra -InitialStatus ('Instalando {0} programa(s) de desarrollo...' -f $ids.Count) -OpenLogTab) {
            Add-UiMessage ('Instalando {0} programa(s) del listado de desarrolladores con winget.' -f $ids.Count) 'INFO'
            $devForm.Hide()
        }
    })

    $form.Add_Shown({
        try {
            $cardsView.SetPrograms((New-ProgramModels -Config $Config -SelectedIds @() -StatusMap $script:ProgramStatus))
            Update-InstallButton
            Update-PersonalizeState
        } catch {
            Add-UiMessage "No se pudieron cargar las tarjetas: $($_.Exception.Message)" 'ERROR'
        }

        $form.Activate()
        $flowTweaks.AutoScrollPosition = New-Object System.Drawing.Point(0, 0)
        Enable-DarkScrollbar -Control $form
        Enable-DarkScrollbar -Control $tabTweaks
        Enable-DarkScrollbar -Control $tabConfig
        Enable-DarkScrollbar -Control $flowTweaks
        Enable-DarkScrollbar -Control $cardsView

        if ($OpenDevCatalog) {
            try { Show-DevCatalogWindow } catch { Add-UiMessage "No se pudo abrir el listado de desarrolladores: $($_.Exception.Message)" 'ERROR' }
        }
    })
    [void]$form.ShowDialog()
}
