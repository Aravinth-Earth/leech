#Requires -Version 5.1
<#
.SYNOPSIS
    Per-user installer for Leech on Windows.

.DESCRIPTION
    Copies Leech.exe and its notices into %LOCALAPPDATA%\Programs\Leech by default,
    creates a Start Menu shortcut (so Windows Search finds Leech) and optionally a
    Desktop shortcut. Adds the install directory to the user PATH unless -NoPathUpdate
    is passed, matching the CLI+GUI install pattern used by the Linux tarball.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File packaging\install-windows.ps1
.EXAMPLE
    pwsh -File packaging\install-windows.ps1 -DesktopShortcut
.EXAMPLE
    pwsh -File packaging\install-windows.ps1 -Source dist\leech-0.1.10-windows-x64.zip
#>
[CmdletBinding()]
param(
    [string]$Source = '',
    [string]$InstallRoot = (Join-Path $env:LOCALAPPDATA 'Programs\Leech'),
    [string]$StartMenuDir = (Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs'),
    [string]$DesktopDir = ([Environment]::GetFolderPath('Desktop')),
    [switch]$DesktopShortcut,
    [switch]$NoPathUpdate
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$repoRoot = Split-Path $PSScriptRoot -Parent
if ([string]::IsNullOrWhiteSpace($Source)) {
    if (Test-Path -LiteralPath (Join-Path $PSScriptRoot 'Leech.exe')) {
        $Source = $PSScriptRoot
    } else {
        $Source = Join-Path $repoRoot 'dist'
    }
}

function New-Shortcut {
    param(
        [Parameter(Mandatory = $true)][string]$LinkPath,
        [Parameter(Mandatory = $true)][string]$TargetPath,
        [Parameter(Mandatory = $true)][string]$WorkingDirectory
    )
    $parent = Split-Path -Parent $LinkPath
    if (-not (Test-Path -LiteralPath $parent)) {
        New-Item -ItemType Directory -Force -Path $parent | Out-Null
    }
    $shell = New-Object -ComObject WScript.Shell
    try {
        $shortcut = $shell.CreateShortcut($LinkPath)
        $shortcut.TargetPath = $TargetPath
        $shortcut.WorkingDirectory = $WorkingDirectory
        $shortcut.Description = 'Leech disk explorer'
        $shortcut.IconLocation = "$TargetPath,0"
        $shortcut.Save()
    } finally {
        [void][Runtime.InteropServices.Marshal]::ReleaseComObject($shell)
    }
}

function Add-UserPathEntry {
    param([Parameter(Mandatory = $true)][string]$Entry)
    $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Environment', $true)
    if ($null -eq $key) { throw 'Cannot open HKCU\Environment to update PATH.' }
    try {
        $old = [string]$key.GetValue('Path', '', [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
        $parts = @($old -split ';' | Where-Object { $_ -ne '' })
        if ($parts -contains $Entry) { return $false }
        $new = if ($old.Trim() -eq '') { $Entry } else { $old.TrimEnd(';') + ';' + $Entry }
        $names = @($key.GetValueNames())
        $kind = if ($names -contains 'Path') {
            $key.GetValueKind('Path')
        } else {
            [Microsoft.Win32.RegistryValueKind]::ExpandString
        }
        $key.SetValue('Path', $new, $kind)
        return $true
    } finally {
        $key.Dispose()
    }
}

$tempExtract = $null
try {
    if (-not (Test-Path -LiteralPath $Source)) {
        throw "Source not found: $Source"
    }
    $item = Get-Item -LiteralPath $Source
    if ($item.PSIsContainer) {
        $sourceDir = $item.FullName
    } elseif ($item.Extension -ieq '.zip') {
        $tempExtract = Join-Path ([IO.Path]::GetTempPath()) ('leech-install-' + [guid]::NewGuid().ToString('N'))
        Expand-Archive -LiteralPath $item.FullName -DestinationPath $tempExtract -Force
        $sourceDir = $tempExtract
    } else {
        $sourceDir = $item.DirectoryName
    }

    $exe = Get-ChildItem -LiteralPath $sourceDir -Recurse -Filter 'Leech.exe' -File -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $exe) { throw "Leech.exe was not found under $sourceDir" }
    $exeDir = $exe.DirectoryName

    $running = Get-Process -Name 'Leech' -ErrorAction SilentlyContinue
    if ($running) { throw 'Close Leech before installing or upgrading.' }

    New-Item -ItemType Directory -Force -Path $InstallRoot | Out-Null
    Get-ChildItem -LiteralPath $exeDir -File | ForEach-Object {
        $dest = Join-Path $InstallRoot $_.Name
        Copy-Item -LiteralPath $_.FullName -Destination $dest -Force
    }
    $installedExe = Join-Path $InstallRoot 'Leech.exe'
    Unblock-File -LiteralPath $installedExe -ErrorAction SilentlyContinue

    $startLink = Join-Path $StartMenuDir 'Leech.lnk'
    New-Shortcut -LinkPath $startLink -TargetPath $installedExe -WorkingDirectory $InstallRoot
    Write-Host "Installed: $installedExe"
    Write-Host "Start Menu shortcut: $startLink"
    if ($DesktopShortcut) {
        $desktopLink = Join-Path $DesktopDir 'Leech.lnk'
        New-Shortcut -LinkPath $desktopLink -TargetPath $installedExe -WorkingDirectory $InstallRoot
        Write-Host "Desktop shortcut: $desktopLink"
    }
    if (-not $NoPathUpdate) {
        if (Add-UserPathEntry -Entry $InstallRoot) {
            Write-Host "Added $InstallRoot to user PATH. Open a new terminal to use 'Leech'."
        } else {
            Write-Host "User PATH already contains $InstallRoot."
        }
    }
    Write-Host 'Windows Search can now find Leech via the Start Menu shortcut.'
} finally {
    if ($tempExtract -and (Test-Path -LiteralPath $tempExtract)) {
        Remove-Item -LiteralPath $tempExtract -Recurse -Force -ErrorAction SilentlyContinue
    }
}
