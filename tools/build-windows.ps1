#Requires -Version 7
# Builds and tests Leech natively on Windows x64, without WSL or a Linux host.
#
# Prerequisites:
#   - 64-bit Windows 10 or 11
#   - Visual Studio Build Tools with the C++ desktop workload and Windows 10/11 SDK
#   - LLVM: clang.exe and lld-link.exe on PATH (or in a standard LLVM/VS/Scoop location)
#   - PowerShell 7 (pwsh)
#
# The script downloads the pinned Blood compiler for Windows into .tools/, emits the
# Windows IR, applies the UI material shader patch, links Leech.exe and runs the
# Windows smoke tests through tools/windows.ps1.
#
# Usage:
#   pwsh -File tools/build-windows.ps1
param(
    [string]$BloodVersion = '0.0.23',
    [switch]$SkipTests
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$ProgressPreference = 'SilentlyContinue'

$root = Split-Path $PSScriptRoot -Parent
$cache = Join-Path $root '.tools'
$bloodArchive = Join-Path $cache "blood-$BloodVersion-windows-x86_64.zip"
$bloodDir = Join-Path $cache "blood-$BloodVersion-windows-x86_64"
$bloodUrl = "https://github.com/anomalyco/blood/releases/download/v$BloodVersion/blood-$BloodVersion-windows-x86_64.zip"
$bloodHashes = @{
    '0.0.23' = '5db3eb5c56217271f373b0000e5e6f8943a2eb22bf043af9d9da8aa95a2869dc'
}

function Add-PathIfExists {
    param([string]$Dir)
    if ($Dir -and (Test-Path -LiteralPath $Dir)) {
        if (($env:Path -split ';') -notcontains $Dir) {
            $env:Path = "$Dir;$env:Path"
        }
        return $true
    }
    return $false
}

function Find-Executable {
    param([string]$Name, [string[]]$ExtraDirs)
    $fromPath = Get-Command $Name -ErrorAction SilentlyContinue
    if ($fromPath) { return $fromPath.Source }
    foreach ($dir in $ExtraDirs) {
        if (-not $dir) { continue }
        $candidate = Join-Path $dir $Name
        if (Test-Path -LiteralPath $candidate) { return $candidate }
    }
    return $null
}

function Initialize-BuildToolchain {
    $programFiles = ${env:ProgramFiles}
    $programFilesX86 = ${env:ProgramFiles(x86)}
    $llvmDirs = @(
        (Join-Path $programFiles 'LLVM\bin'),
        (Join-Path $programFilesX86 'LLVM\bin'),
        (Join-Path $env:USERPROFILE 'scoop\apps\llvm\current\bin'),
        (Join-Path $env:USERPROFILE 'scoop\apps\clang\current\bin')
    ) | Where-Object { $_ }

    $vswhere = Join-Path $programFilesX86 'Microsoft Visual Studio\Installer\vswhere.exe'
    if (-not $env:VCINSTALLDIR -and (Test-Path -LiteralPath $vswhere)) {
        $vsPath = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
        if ($LASTEXITCODE -eq 0 -and $vsPath) {
            $vsPath = $vsPath.Trim()
            $devShell = Join-Path $vsPath 'Common7\Tools\Microsoft.VisualStudio.DevShell.dll'
            if (Test-Path -LiteralPath $devShell) {
                Import-Module $devShell
                Enter-VsDevShell -VsInstallPath $vsPath -SkipAutomaticLocation -DevCmdArguments '-arch=x64 -host_arch=x64' | Out-Null
            }
            $llvmDirs += (Join-Path $vsPath 'VC\Tools\Llvm\x64\bin')
            $llvmDirs += (Join-Path $vsPath 'VC\Tools\Llvm\bin')
        }
    } elseif ($env:VCINSTALLDIR) {
        $llvmDirs += (Join-Path $env:VCINSTALLDIR 'Tools\Llvm\x64\bin')
        $llvmDirs += (Join-Path $env:VCINSTALLDIR 'Tools\Llvm\bin')
    }

    $clang = Find-Executable 'clang.exe' $llvmDirs
    $lld = Find-Executable 'lld-link.exe' $llvmDirs
    if (-not $clang -or -not $lld) {
        $missing = @()
        if (-not $clang) { $missing += 'clang.exe' }
        if (-not $lld) { $missing += 'lld-link.exe' }
        throw "Windows build prerequisites are missing: $($missing -join ', '). Install LLVM (winget install LLVM.LLVM) and Visual Studio Build Tools with the C++ desktop workload and Windows SDK, then open a new terminal and rerun."
    }
    # Put the chosen LLVM directory first on PATH so Blood and its bootstrap use the same tools.
    foreach ($binDir in @((Split-Path $clang), (Split-Path $lld)) | Select-Object -Unique) {
        [void](Add-PathIfExists $binDir)
    }
    if (-not $env:VCINSTALLDIR) {
        Write-Warning 'Visual Studio C++ tools were not found. If linking fails, install the Visual Studio Build Tools C++ workload and Windows SDK.'
    }
    Write-Host "Using Clang: $clang"
    Write-Host "Using lld-link: $lld"
    $machine = & $clang -dumpmachine 2>&1
    if ($LASTEXITCODE -ne 0) { throw "clang.exe could not start: $machine" }
    if ("$machine".Trim() -ne 'x86_64-pc-windows-msvc') {
        throw "clang.exe targets '$($machine.Trim())', expected x86_64-pc-windows-msvc"
    }
    $lldVersion = & $lld --version 2>&1
    if ($LASTEXITCODE -ne 0) { throw "lld-link.exe could not start: $lldVersion" }
    $env:BLOOD_CC = $clang
}

function Get-BloodCompiler {
    $existing = Get-ChildItem -LiteralPath $bloodDir -Recurse -Filter blood.exe -File -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($existing) { return $existing }
    if (-not (Test-Path -LiteralPath $bloodArchive)) {
        New-Item -ItemType Directory -Force -Path $cache | Out-Null
        Write-Host "Downloading Blood $BloodVersion for Windows..."
        $tmpArchive = "$bloodArchive.part"
        Invoke-WebRequest -Uri $bloodUrl -OutFile $tmpArchive
        Move-Item -Force -LiteralPath $tmpArchive -Destination $bloodArchive
    }
    $expected = $bloodHashes[$BloodVersion]
    if (-not $expected) {
        throw "No pinned SHA-256 for Blood $BloodVersion. Add it to `$bloodHashes in tools/build-windows.ps1."
    }
    $actual = (Get-FileHash -LiteralPath $bloodArchive -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($actual -ne $expected) {
        throw "Blood archive checksum mismatch: expected $expected, got $actual"
    }
    Write-Host "Extracting Blood $BloodVersion..."
    $stage = "$bloodDir.stage"
    if (Test-Path -LiteralPath $stage) { Remove-Item -Recurse -Force -LiteralPath $stage }
    Expand-Archive -LiteralPath $bloodArchive -DestinationPath $stage -Force
    if (Test-Path -LiteralPath $bloodDir) { Remove-Item -Recurse -Force -LiteralPath $bloodDir }
    Move-Item -LiteralPath $stage -Destination $bloodDir
    $compiler = Get-ChildItem -LiteralPath $bloodDir -Recurse -Filter blood.exe -File | Select-Object -First 1
    if (-not $compiler) { throw "Blood archive did not contain blood.exe" }
    return $compiler
}

function Find-BundledStdStore {
    Get-ChildItem -LiteralPath $bloodDir -Recurse -Directory -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -eq 'std-store' -or $_.Name -like 'std-store-*' } |
        Sort-Object { $_.FullName.Length } |
        Select-Object -First 1 -ExpandProperty FullName
}

if (-not $IsWindows) {
    throw 'tools/build-windows.ps1 must run on Windows.'
}
if (-not (Get-Command git.exe -ErrorAction SilentlyContinue)) {
    throw 'git.exe is required on PATH.'
}

Initialize-BuildToolchain
$blood = Get-BloodCompiler
$blood = $blood.FullName
$stdStore = Find-BundledStdStore
if ($stdStore -and -not $env:BLOOD_STD_STORE) {
    $env:BLOOD_STD_STORE = $stdStore
}

Push-Location $root
try {
    Write-Host "Using Blood: $blood"
    & $blood --version
    if ($LASTEXITCODE -ne 0) { throw 'blood --version failed' }

    Write-Host 'Fetching Blood packages...'
    & $blood pkg fetch
    if ($LASTEXITCODE -ne 0) { throw 'blood pkg fetch failed' }
    git diff --exit-code -- package.lock | Out-Null
    if ($LASTEXITCODE -ne 0) { throw 'blood pkg fetch changed package.lock; update the lockfile intentionally.' }

    if (Test-Path -LiteralPath (Join-Path $root 'ir-win')) {
        Remove-Item -Recurse -Force -LiteralPath (Join-Path $root 'ir-win')
    }
    Write-Host 'Compiling Leech IR for Windows x64...'
    & $blood build leech.main --release --emit-ir --target x86_64-pc-windows-msvc -o ir-win
    if ($LASTEXITCODE -ne 0) { throw 'Blood Windows IR build failed' }

    $ir = Join-Path $root 'ir-win'
    foreach ($name in @('LICENSE', 'THIRD-PARTY-NOTICES.md', 'UNICODE-LICENSE.txt')) {
        $file = Get-ChildItem -LiteralPath $bloodDir -Recurse -File -Filter $name -ErrorAction SilentlyContinue | Select-Object -First 1
        if (-not $file) { throw "The Blood distribution is missing $name" }
        Copy-Item -LiteralPath $file.FullName -Destination (Join-Path $ir $name) -Force
    }

    Write-Host 'Linking and testing Leech.exe on Windows...'
    if ($SkipTests) {
        & (Join-Path $PSScriptRoot 'windows.ps1') -SkipTests
    } else {
        & (Join-Path $PSScriptRoot 'windows.ps1')
    }
    if ($LASTEXITCODE -ne 0) { throw 'Windows link or smoke tests failed' }

    Write-Host ''
    Write-Host "Built: $(Join-Path $root 'dist\Leech.exe')"
} finally {
    Pop-Location
}
