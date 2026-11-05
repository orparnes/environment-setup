#requires -Version 7.0
<#
.SYNOPSIS
Installs developer software and applies selected settings.
.EXAMPLE
pwsh -NoProfile -File .\DevBox.ps1
#>
[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false

$portableSources = @{}
$packages = @(
    '7zip.7zip',
    'Git.Git',
    'GitHub.cli',
    'GitHub.Copilot',
    'Microsoft.VisualStudioCode',
    'Microsoft.PowerShell',
    'Microsoft.WindowsTerminal',
    'Microsoft.PowerToys',
    'Microsoft.AzureCLI',
    'Microsoft.Azd',
    'Microsoft.Bicep',
    'Microsoft.Azure.StorageExplorer',
    'Docker.DockerDesktop',
    'Microsoft.WSL',
    'OpenJS.NodeJS',
    'Python.Python',
    'Microsoft.DotNet.SDK.10',
    'Microsoft.DotNet.SDK.8',
    'Microsoft.DotNet.SDK.9',
    'Microsoft.NuGet',
    'Fork.Fork',
    'TortoiseGit.TortoiseGit',
    'hickford.git-credential-oauth',
    'Microsoft.VisualStudio.Enterprise.Insiders',
    'ORASProject.ORAS',
    'Google.Chrome',
    'Microsoft.Office',
    'Microsoft.Teams',
    'OliverBetz.ExifTool'
)

$extensions = @(
    'anthropic.claude-code',
    'bierner.markdown-mermaid',
    'clemenspeters.format-json',
    'codestream.codestream',
    'github.remotehub',
    'meezilla.json',
    'ms-azuretools.vscode-azure-github-copilot',
    'ms-azuretools.vscode-azure-mcp-server',
    'ms-azuretools.vscode-azureresourcegroups',
    'ms-azuretools.vscode-bicep',
    'ms-azuretools.vscode-containers',
    'ms-dotnettools.csdevkit',
    'ms-dotnettools.csharp',
    'ms-dotnettools.vscode-dotnet-runtime',
    'ms-vscode-remote.remote-containers',
    'ms-vscode.azure-repos',
    'ms-vscode.remote-repositories',
    'ms-windows-ai-studio.windows-ai-studio',
    'parthr2031.colorful-comments',
    'richardzampieriprog.csharp-snippet-productivity',
    'rooveterinaryinc.roo-cline',
    'saoudrizwan.claude-dev',
    'teamsdevapp.vscode-ai-foundry'
)
$gitPreferences = [ordered]@{
    'core.longpaths' = 'true'
    'init.defaultbranch' = 'main'
}
$environmentVariables = [ordered]@{
    GOPATH = "$HOME\go"
}
$developerPaths = @(
    "$HOME\.claude-cli\CurrentVersion",
    "$env:APPDATA\agency\CurrentVersion",
    "$HOME\.local\bin",
    "$env:LOCALAPPDATA\Microsoft\WindowsApps",
    "$HOME\.dotnet\tools",
    "$env:LOCALAPPDATA\Microsoft\WinGet\Links",
    "$env:LOCALAPPDATA\Programs\Microsoft VS Code\bin",
    "$env:LOCALAPPDATA\Programs\Bicep CLI",
    "$env:APPDATA\npm",
    "$HOME\go\bin",
    "$env:LOCALAPPDATA\cf",
    "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\ORASProject.ORAS_Microsoft.Winget.Source_8wekyb3d8bbwe",
    "$env:LOCALAPPDATA\PowerToys\DSCModules\",
    "$env:LOCALAPPDATA\Programs\Azure Dev CLI\",
    "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\GitHub.Copilot_Microsoft.Winget.Source_8wekyb3d8bbwe",
    "$env:LOCALAPPDATA\Programs\ExifTool",
    'C:\programs\ev2',
    'C:\Programs\codeql',
    "$env:ProgramFiles\Microsoft SDKs\Azure\CLI2\wbin",
    "$env:ProgramFiles\nodejs\",
    "$env:ProgramFiles\Go\bin",
    "$env:ProgramFiles\dotnet\",
    "$env:ProgramFiles\TortoiseGit\bin",
    "$env:ProgramFiles\GitHub CLI\",
    "$env:ProgramFiles\PuTTY\",
    "$env:ProgramFiles\Git\cmd",
    "$env:ProgramFiles\PowerShell\7\",
    "$env:ProgramFiles\Docker\Docker\resources\bin"
)

function Merge-PowerToysPreferences([string] $Current) {
    $settings = ConvertFrom-Json -InputObject $Current -AsHashtable
    if ($settings -isnot [Collections.IDictionary]) {
        throw 'Existing PowerToys settings must be a JSON object; the file was not changed.'
    }
    if (-not $settings.Contains('enabled')) { $settings.enabled = [ordered]@{} }
    if ($settings.enabled -isnot [Collections.IDictionary]) {
        throw 'Existing PowerToys enabled settings are invalid; the file was not changed.'
    }
    $settings.startup = $true
    $settings.enabled.AdvancedPaste = $true
    return ConvertTo-Json -InputObject $settings -Depth 30
}

function Get-VSInstances {
    $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
    if (-not (Test-Path -LiteralPath $vswhere)) { return }
    $output = & $vswhere -all -prerelease -products '*' -format json
    if ($LASTEXITCODE -ne 0) { throw "vswhere failed with exit code $LASTEXITCODE." }
    @($output | ConvertFrom-Json) | Where-Object {
        Test-Path -LiteralPath (Join-Path $_.installationPath 'Common7\IDE\devenv.exe') -PathType Leaf
    } | Sort-Object { [version] $_.installationVersion } -Descending
}

function Refresh-SessionPath {
    $entries = [Collections.Generic.List[string]]::new()
    $seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($value in @(
        $env:Path,
        [Environment]::GetEnvironmentVariable('Path', 'Machine'),
        [Environment]::GetEnvironmentVariable('Path', 'User')
    )) {
        foreach ($entry in ($value -split ';')) {
            if ($entry -and $seen.Add($entry.TrimEnd('\'))) { $entries.Add($entry) }
        }
    }
    $env:Path = $entries -join ';'
}

function Get-CodeCommand {
    $command = Get-Command code -ErrorAction SilentlyContinue
    if ($command) { return $command.Source }
    foreach ($path in @(
        (Join-Path $env:LOCALAPPDATA 'Programs\Microsoft VS Code\bin\code.cmd'),
        (Join-Path $env:ProgramFiles 'Microsoft VS Code\bin\code.cmd')
    )) {
        if (Test-Path -LiteralPath $path) { return $path }
    }
}

function Get-CodeQLSource {
    $release = Invoke-RestMethod -Uri 'https://api.github.com/repos/github/codeql-action/releases/latest' `
        -Headers @{ 'User-Agent' = 'DevBox-Setup' } -TimeoutSec 60
    if ($release.tag_name -notmatch '^codeql-bundle-v(?<version>\d+\.\d+\.\d+)$') {
        throw 'The latest CodeQL release is not a recognized stable bundle. Check the official releases before installing.'
    }
    $version = $Matches.version
    $assets = @($release.assets | Where-Object name -eq 'codeql-bundle-win64.tar.gz')
    if ($assets.Count -ne 1) { throw 'The official release does not contain exactly one Windows CodeQL bundle.' }
    $asset = $assets[0]
    if ($asset.digest -notmatch '^sha256:(?<hash>[a-fA-F0-9]{64})$') {
        throw 'The Windows CodeQL bundle has no recognized SHA-256 digest in its official release metadata.'
    }
    return @{
        Name = 'CodeQL'; Version = $version; Archive = 'codeql.tar.gz'
        Uri = $asset.browser_download_url; Sha256 = $Matches.hash
        Headers = @{}; Commit = $null
    }
}

function Get-LatestWingetPackage([string] $Family, [string] $IdPattern) {
    $output = & winget search --id $Family --source winget --accept-source-agreements --disable-interactivity
    if ($LASTEXITCODE -ne 0) { throw "Could not discover the latest $Family package: $LASTEXITCODE" }
    $candidates = @(
        foreach ($line in $output) {
            if ($line -match "\s(?<id>$IdPattern)\s+(?<version>\d+\.\d+\.\d+(?:\.\d+)?)\s*$") {
                [pscustomobject]@{ Id = $Matches.id; Version = [version] $Matches.version }
            }
        }
    )
    $latest = $candidates | Sort-Object Version -Descending | Select-Object -First 1
    if (-not $latest) { throw "No stable $Family package could be resolved from winget search output." }
    Write-Host "Selected $($latest.Id) ($($latest.Version)) from winget."
    return $latest.Id
}

function Initialize-Setup {
    if (-not $IsWindows) { throw 'This setup script supports Windows only.' }
    $principal = [Security.Principal.WindowsPrincipal]::new(
        [Security.Principal.WindowsIdentity]::GetCurrent())
    if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        throw 'Setup requires an administrator PowerShell 7 window. Use Run as administrator with your intended user account, approve UAC, and rerun.'
    }
    Refresh-SessionPath
    Write-Warning 'Setup installs all selected software and applies selected settings, backing up existing configuration.'
    foreach ($id in $packages) {
        if ($id -notmatch '^[a-zA-Z0-9.+_-]+$') { throw "Invalid package identifier: $id" }
    }
    if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
        throw 'Install/update Microsoft App Installer (winget) first, then rerun.'
    }
    $nodePackage = Get-LatestWingetPackage 'OpenJS.NodeJS' 'OpenJS\.NodeJS(?:\.LTS|\.\d+)?'
    $pythonPackage = Get-LatestWingetPackage 'Python.Python' 'Python\.Python\.\d+\.\d+'
    $script:packages = @($packages | ForEach-Object {
        if ($_ -eq 'OpenJS.NodeJS') { $nodePackage }
        elseif ($_ -eq 'Python.Python') { $pythonPackage }
        else { $_ }
    })
    if (-not (Get-Command tar -ErrorAction SilentlyContinue)) { throw 'Windows tar is required for the CodeQL bundle.' }
    foreach ($path in @('C:\Programs', 'C:\Programs\codeql')) {
        if (Test-Path -LiteralPath $path -PathType Leaf) { throw "Portable installation destination is a file: $path" }
    }
    $portableSources['CodeQL'] = Get-CodeQLSource
}

function Add-ToolPath([string] $Directory) {
    $userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
    $allPaths = @($userPath -split ';') +
        @([Environment]::GetEnvironmentVariable('Path', 'Machine') -split ';')
    if (-not @($allPaths | Where-Object {
        [Environment]::ExpandEnvironmentVariables($_).Trim().Trim('"').TrimEnd('\') -ieq $Directory.TrimEnd('\')
    }).Count) {
        $newPath = (@($userPath -split ';' | Where-Object { $_ }) + $Directory) -join ';'
        [Environment]::SetEnvironmentVariable('Path', $newPath, 'User')
    }
    if ($Directory.TrimEnd('\') -notin @($env:Path -split ';' | ForEach-Object { $_.TrimEnd('\') })) {
        $env:Path += ";$Directory"
    }
}

function Install-PortableTools {
    $programs = 'C:\Programs'
    foreach ($name in @('CodeQL')) {
        $folder = 'codeql'
        $destination = Join-Path $programs $folder
        $source = $portableSources[$name]
        if (Test-Path -LiteralPath $destination -PathType Leaf) { throw "Installation destination is a file: $destination" }
        $executable = 'codeql.exe'
        $installedExecutable = Join-Path $destination $executable
        $installedVersion = $null
        if (Test-Path -LiteralPath $installedExecutable -PathType Leaf) {
            $installedVersion = (Get-Item -LiteralPath $installedExecutable).VersionInfo.ProductVersion
        }
        # A standalone CLI lacks the query packs required by the official CodeQL setup.
        $hasRequiredContent = Test-Path -LiteralPath (Join-Path $destination 'qlpacks') -PathType Container
        if ($installedVersion -eq $source.Version -and $hasRequiredContent) {
            Add-ToolPath $destination
            [pscustomobject]@{ Software = $name; Status = 'Already current'; Version = $source.Version; ExitCode = 0 }
            continue
        }
        New-Item -ItemType Directory -Path $programs -Force | Out-Null
        $stage = Join-Path $programs ('.devbox-' + [guid]::NewGuid().ToString())
        New-Item -ItemType Directory -Path $stage | Out-Null
        $archive = Join-Path $stage $source.Archive
        try {
            Write-Host "Downloading $name $($source.Version) from its official distribution..."
            Invoke-WebRequest -Uri $source.Uri -Headers $source.Headers -OutFile $archive -TimeoutSec 1800
            if ($source.Sha256 -and (Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash -ine $source.Sha256) {
                throw "$name archive SHA-256 does not match the official release metadata."
            }
            $extracted = Join-Path $stage 'extracted'
            New-Item -ItemType Directory -Path $extracted | Out-Null
            & tar -xzf $archive -C $extracted
            if ($LASTEXITCODE -ne 0) { throw "CodeQL extraction failed with exit code $LASTEXITCODE." }
            $payload = Join-Path $extracted 'codeql'
            $candidate = Join-Path $payload $executable
            if (-not (Test-Path -LiteralPath $candidate -PathType Leaf) -or
                -not (Test-Path -LiteralPath (Join-Path $payload 'qlpacks') -PathType Container)) {
                throw 'Extracted CodeQL bundle is missing the CLI or its bundled query packs.'
            }
            & $candidate version | Out-Host
            if ($LASTEXITCODE -ne 0) { throw 'The downloaded CodeQL CLI could not run on this machine.' }
            & $candidate resolve packs | Out-Host
            if ($LASTEXITCODE -ne 0) { throw 'The downloaded CodeQL CLI could not resolve its bundled query packs.' }
            $backup = $null
            if (Test-Path -LiteralPath $destination -PathType Container) {
                $backup = "$destination.backup-$([DateTime]::Now.ToString('yyyyMMdd-HHmmss-fffffff'))"
                Move-Item -LiteralPath $destination -Destination $backup
                Write-Host "Preserved previous $name directory at $backup"
            }
            try {
                Move-Item -LiteralPath $payload -Destination $destination
            } catch {
                if ($backup -and -not (Test-Path -LiteralPath $destination)) {
                    Move-Item -LiteralPath $backup -Destination $destination
                }
                throw
            }
            Add-ToolPath $destination
            [pscustomobject]@{ Software = $name; Status = 'Installed'; Version = $source.Version; ExitCode = 0 }
        } catch {
            Write-Warning "$name setup failed. Any extracted files are retained for inspection at $stage."
            throw
        } finally {
            if (Test-Path -LiteralPath $archive) { Remove-Item -LiteralPath $archive }
            if (Test-Path -LiteralPath $stage) {
                Get-ChildItem -LiteralPath $stage -Directory -Recurse |
                    Sort-Object { $_.FullName.Length } -Descending | ForEach-Object {
                        if (-not @(Get-ChildItem -LiteralPath $_.FullName -Force).Count) {
                            Remove-Item -LiteralPath $_.FullName
                        }
                    }
                if (-not @(Get-ChildItem -LiteralPath $stage -Force).Count) { Remove-Item -LiteralPath $stage }
            }
        }
    }
}

function Install-Software {
    $results = [Collections.Generic.List[object]]::new()
    try {
        Install-PortableTools | ForEach-Object { $results.Add($_) }
        foreach ($id in $packages) {
            & winget install --id $id --exact --source winget --silent --disable-interactivity --accept-source-agreements --accept-package-agreements
            $code = $LASTEXITCODE
            $status = if ($code -eq 0) { 'Installed' } elseif ($code -eq -1978335189) {
                'Already current'
            } else { 'Failed' }
            $results.Add([pscustomobject]@{ Software = $id; Status = $status; ExitCode = $code })
            if ($status -eq 'Failed') { Write-Warning "$id failed with exit code $code; continuing with remaining packages." }
        }
        foreach ($app in @(
            @{ Name = 'Kusto.Explorer'; Uri = 'https://aka.ms/ke' },
            @{ Name = 'Microsoft Threat Modeling Tool'; Uri = 'https://aka.ms/threatmodelingtool' }
        )) {
            Start-Process -FilePath $app.Uri
            $results.Add([pscustomobject]@{ Software = $app.Name; Status = 'Interactive installer launched; complete and verify in UI'; ExitCode = $null })
        }
    } finally {
        $results | Format-Table Software, Status, ExitCode -AutoSize | Out-Host
    }
    Write-Warning 'Complete interactive installers, application sign-ins and any requested reboot. WSL distributions and Visual Studio workloads are separate from the base application installations.'
    if (@($results | Where-Object Status -eq 'Failed').Count) {
        throw 'Some packages failed. Address the errors shown above and rerun setup.'
    }
}

function Set-Configuration {
    $backup = Join-Path $PSScriptRoot ('restore-backups\' + [DateTime]::Now.ToString('yyyyMMdd-HHmmss-fffffff'))
    $vsInstances = @(Get-VSInstances)
    function Save-ExistingFile([string] $Path) {
        if (Test-Path -LiteralPath $Path -PathType Leaf) {
            New-Item -ItemType Directory -Path $backup -Force | Out-Null
            $saved = Join-Path $backup ([guid]::NewGuid().ToString() + [IO.Path]::GetExtension($Path))
            Copy-Item -LiteralPath $Path -Destination $saved
            Write-Host "Backed up $Path to $saved"
        }
    }

    $powerToysSettings = Join-Path $env:LOCALAPPDATA 'Microsoft\PowerToys\settings.json'
    $current = if (Test-Path -LiteralPath $powerToysSettings -PathType Leaf) {
        [IO.File]::ReadAllText($powerToysSettings)
    } else { '{}' }
    $text = Merge-PowerToysPreferences $current
    Save-ExistingFile $powerToysSettings
    New-Item -ItemType Directory -Path (Split-Path -Parent $powerToysSettings) -Force | Out-Null
    [IO.File]::WriteAllText($powerToysSettings, $text, [Text.UTF8Encoding]::new($false))
    Write-Warning 'Restart PowerToys to apply startup and Advanced Paste preferences. Organization policy can override these choices.'

    if (-not $vsInstances.Count) {
        Write-Warning 'No Visual Studio IDE found; preferences not imported.'
    }
    foreach ($vs in $vsInstances) {
        $devenv = Join-Path $vs.installationPath 'Common7\IDE\devenv.exe'
        $major = ([version] $vs.installationVersion).Major
        $existing = Join-Path $env:LOCALAPPDATA "Microsoft\VisualStudio\$major.0_$($vs.instanceId)\Settings\CurrentSettings.vssettings"
        Save-ExistingFile $existing
        New-Item -ItemType Directory -Path $backup -Force | Out-Null
        $expanded = Join-Path $backup "visual-studio-$($vs.instanceId).vssettings"
        [xml] $preferences = @'
<UserSettings>
  <ApplicationIdentity version="18.0" />
  <ToolsOptions>
    <ToolsOptionsCategory name="Environment" RegisteredName="Environment">
      <ToolsOptionsSubCategory name="ProjectsAndSolution" RegisteredName="ProjectsAndSolution" PackageName="CVsShellPackage">
        <PropertyValue name="TrackFileSelectionInExplorer">true</PropertyValue>
      </ToolsOptionsSubCategory>
    </ToolsOptionsCategory>
    <ToolsOptionsCategory name="TextEditor" RegisteredName="TextEditor">
      <ToolsOptionsSubCategory name="CSharp-Specific" RegisteredName="CSharp-Specific" PackageName="CSharpPackage">
        <PropertyValue name="SortUsings_PlaceSystemFirst">1</PropertyValue>
      </ToolsOptionsSubCategory>
    </ToolsOptionsCategory>
  </ToolsOptions>
  <Category name="Text Editor_General" Category="{c178af61-531a-46f0-bd57-102d9e42c711}" Package="{e269b994-ef71-4ce0-8bcd-581c217372e8}" RegisteredName="Text Editor_General" PackageName="Microsoft.VisualStudio.Editor.Implementation.EditorPackage">
    <PropertyValue name="EnableAutoBraceSurround">true</PropertyValue>
  </Category>
</UserSettings>
'@
        $preferences.UserSettings.ApplicationIdentity.SetAttribute('version', "$major.0")
        $preferences.Save($expanded)
        $arguments = '/NoSplash /Command "Tools.ImportandExportSettings /import:\"{0}\""' -f $expanded
        Start-Process -FilePath $devenv -ArgumentList $arguments
        Write-Warning "Visual Studio preferences import launched: $devenv. Verify the three settings in the IDE; no reset was requested."
    }

    $git = Get-Command git -ErrorAction SilentlyContinue
    foreach ($key in $gitPreferences.Keys) {
        if (-not $git) { throw 'Install Git before restoring Git preferences.' }
        Save-ExistingFile (Join-Path $HOME '.gitconfig')
        & $git.Source config --global --replace-all $key $gitPreferences[$key]
        if ($LASTEXITCODE -ne 0) { throw "Could not restore Git preference: $key" }
        Write-Host "Applied Git preference: $key"
    }
    foreach ($name in $environmentVariables.Keys) {
        [Environment]::SetEnvironmentVariable($name, $environmentVariables[$name], 'User')
        Write-Host "Applied user environment variable: $name"
    }
    $originalPath = [Environment]::GetEnvironmentVariable('Path', 'User')
    $merged = [Collections.Generic.List[string]]::new()
    foreach ($entry in ($originalPath -split ';')) { if ($entry) { $merged.Add($entry) } }
    $machinePaths = @([Environment]::GetEnvironmentVariable('Path', 'Machine') -split ';')
    foreach ($entry in $developerPaths) {
        $path = [Environment]::ExpandEnvironmentVariables($entry).TrimEnd('\')
        if (-not (Test-Path -LiteralPath $path -PathType Container)) {
            Write-Warning "PATH directory missing; install/copy the tool and rerun setup: $path"
            continue
        }
        $existingPaths = @($merged.ToArray()) + $machinePaths
        if (-not @($existingPaths | Where-Object {
            [Environment]::ExpandEnvironmentVariables($_).TrimEnd('\') -ieq $path
        }).Count) { $merged.Add($path) }
    }
    [Environment]::SetEnvironmentVariable('Path', ($merged -join ';'), 'User')
    Write-Host 'Updated user PATH without removing existing entries.'

    $code = Get-CodeCommand
    if (-not $code) { throw 'VS Code is unavailable after software setup; extension installation cannot continue.' }
    foreach ($extension in $extensions) {
        if ($extension -notmatch '^[a-zA-Z0-9-]+\.[a-zA-Z0-9._-]+$') { throw "Invalid extension ID: $extension" }
        & $code --install-extension $extension
        if ($LASTEXITCODE -ne 0) { throw "VS Code extension install failed: $extension" }
    }
    Write-Host 'Settings applied.'
    Write-Warning 'Restart terminals and configured apps. Sign in separately; credentials and application state are not copied. Kusto/Fork/TortoiseGit profiles, Visual Studio workloads/extensions, and Agency/Copilot customizations require separate review and migration.'
}

Initialize-Setup
Install-Software
Refresh-SessionPath
Set-Configuration
