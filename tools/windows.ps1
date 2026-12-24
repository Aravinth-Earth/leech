# Run from the checkout with the Blood Windows IR in ir-win.
$ErrorActionPreference = 'Stop'
$ir = (Resolve-Path ir-win).Path
# Blood's bootstrap script only links the standard library. Add pkg/ui's Win32 libraries.
$script = Get-Content "$ir/bootstrap.ps1" -Raw
$libs = 'd3d12 dxgi dwrite dcomp dwmapi imm32 ole32 oleaut32 dxguid user32 gdi32'
$extra = ($libs.Split(' ') | ForEach-Object { "'-l$_'" }) -join ' '
$marker = 'blood0.res @sysLibs'
if (!$script.Contains($marker)) { throw 'Unknown Blood link command' }
$script.Replace($marker, "$marker $extra '-Wl,/subsystem:windows,/entry:mainCRTStartup'") |
    Set-Content "$ir/link.ps1" -Encoding utf8NoBOM
& "$ir/link.ps1"
$dist = (New-Item -ItemType Directory -Force dist).FullName
$exe = Join-Path $dist Leech.exe
Copy-Item "$ir/blood0.exe" $exe
Copy-Item LICENSE, README.md, "$ir/THIRD-PARTY-NOTICES.md", "$ir/UNICODE-LICENSE.txt" $dist
Copy-Item "$ir/LICENSE" "$dist/Blood-LICENSE.txt"

# The same GUI executable exposes a read-only scan mode. Include spaces, Unicode and a loop.
$sample = Join-Path ([IO.Path]::GetTempPath()) "Leech test é $([guid]::NewGuid())"
$modules = (New-Item -Type Directory -Path "$sample/node_modules" -Force).FullName
[IO.File]::WriteAllText("$sample/package.json", '{}')
[IO.File]::WriteAllBytes("$modules/bundle.js", [byte[]]::new(2000000))
New-Item -Type Junction -Path "$sample/loop" -Target $sample | Out-Null
function Invoke-LeechTest([string]$Arguments, [string]$OutputPath) {
    $process = Start-Process $exe -ArgumentList "`"$sample`" $Arguments" -PassThru -RedirectStandardOutput $OutputPath
    if (!$process.WaitForExit(60000)) { $process.Kill(); throw "Timeout for $Arguments" }
    if ($process.ExitCode -ne 0) { throw "Leech failed for $Arguments with exit code $($process.ExitCode)" }
}
Invoke-LeechTest '--time' "$ir/scan.txt"
$result = Get-Content "$ir/scan.txt" -Raw
Write-Host $result
if ($result -notmatch '^2 files,' -or $result -notmatch '1 items' -or $result -notmatch 'node_modules') {
    throw 'Unexpected scan total or cleanup category'
}
# Use the software Direct3D adapter on runners without a physical GPU.
$env:BLOOD_UI_FORCE_WARP = '1'
Invoke-LeechTest '--render 0.5 0.53 10 30' "$ir/frame.bgra"
if ((Get-Item "$ir/frame.bgra").Length -lt 1440*900*4) { throw 'Missing offscreen frame' }
