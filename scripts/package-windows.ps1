#Requires -Version 5.1
<#
.SYNOPSIS
    Packages the Windows x64 Leech build into dist\leech-<version>-windows-x64.zip.

.DESCRIPTION
    Runs tools\build-windows.ps1 when dist\Leech.exe is missing or -Build is passed,
    then stages Leech.exe, its licenses, README.md and packaging\install-windows.ps1
    and writes dist\leech-<version>-windows-x64.zip plus SHA256SUMS.txt.
#>
[CmdletBinding()]
param([switch]$Build)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$root = Split-Path $PSScriptRoot -Parent
$dist = Join-Path $root 'dist'
$exe = Join-Path $dist 'Leech.exe'
if ($Build -or -not (Test-Path -LiteralPath $exe)) {
    & (Join-Path $root 'tools\build-windows.ps1')
    if ($LASTEXITCODE -ne 0) { throw 'Windows build failed' }
}

$updates = Get-Content -LiteralPath (Join-Path $root 'updates.blood') -Raw
if ($updates -notmatch '(?m)^priv const VERSION: str = "([^"]+)"') {
    throw 'Could not read VERSION from updates.blood'
}
$version = $Matches[1]
$name = "leech-$version-windows-x64"
$stage = Join-Path $dist "_zip\$name"
if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage -Recurse -Force }
New-Item -ItemType Directory -Force -Path $stage | Out-Null

$files = @(
    (Join-Path $dist 'Leech.exe'),
    (Join-Path $root 'packaging\install-windows.ps1')
)
foreach ($extra in @(
    (Join-Path $dist 'Blood-LICENSE.txt'),
    (Join-Path $root 'LICENSE'),
    (Join-Path $dist 'THIRD-PARTY-NOTICES.md'),
    (Join-Path $dist 'UNICODE-LICENSE.txt'),
    (Join-Path $root 'README.md')
)) {
    if (Test-Path -LiteralPath $extra) { $files += $extra }
}

$seen = @{}
foreach ($file in $files) {
    $leaf = Split-Path -Leaf $file
    if ($seen.ContainsKey($leaf)) { continue }
    $seen[$leaf] = $true
    if (-not (Test-Path -LiteralPath $file)) { throw "Missing package input: $file" }
    Copy-Item -LiteralPath $file -Destination (Join-Path $stage $leaf) -Force
}

$zip = Join-Path $dist "$name.zip"
if (Test-Path -LiteralPath $zip) { Remove-Item -LiteralPath $zip -Force }
Compress-Archive -Path (Join-Path $stage '*') -DestinationPath $zip -Force
Remove-Item -LiteralPath $stage -Recurse -Force
if ((Test-Path -LiteralPath (Join-Path $dist '_zip')) -and -not (Get-ChildItem -LiteralPath (Join-Path $dist '_zip') -Force)) {
    Remove-Item -LiteralPath (Join-Path $dist '_zip') -Force
}

$hash = (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash.ToLowerInvariant()
$sumsFile = Join-Path $dist 'SHA256SUMS.txt'
$lines = @()
if (Test-Path -LiteralPath $sumsFile) {
    $lines = @(Get-Content -LiteralPath $sumsFile | Where-Object { $_ -notmatch "  $([regex]::Escape("$name.zip"))$" })
}
$lines += "$hash  $name.zip"
Set-Content -LiteralPath $sumsFile -Value $lines -Encoding ASCII
Write-Host "Packaged: $zip"
Write-Host "SHA256:   $hash"
