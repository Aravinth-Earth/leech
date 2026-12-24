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

# Test a project path outside the protected AppData Temp. Include spaces, Unicode and a loop.
Write-Host "Default Windows temp under AppData: $(([IO.Path]::GetTempPath() -split '[\\/]') -contains 'AppData')"
$sample = Join-Path $ir "LibraryClients test é $([guid]::NewGuid())"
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
$checkout = (New-Item -Type Directory -Path "$sample/feature").FullName
[IO.File]::WriteAllText("$checkout/.git", 'gitdir: C:\example\.git\worktrees\feature')
Invoke-LeechTest '--time' "$ir/worktree.txt"
if ((Get-Content "$ir/worktree.txt" -Raw) -notmatch '1 linked worktrees') { throw 'Worktree not recognized' }
# Use the software Direct3D adapter on runners without a physical GPU.
$env:BLOOD_UI_FORCE_WARP = '1'
[IO.File]::WriteAllBytes("$sample/video.bin", [byte[]]::new(3000000))
Invoke-LeechTest '--render 2 2.03 10 120' "$ir/frame.bgra"
if ((Get-Item "$ir/frame.bgra").Length -lt 1440*900*4) { throw 'Missing offscreen frame' }

$app = Start-Process $exe -ArgumentList "`"$sample`"" -PassThru
try {
    if (!$app.WaitForInputIdle(30000)) { throw 'The window did not initialize' }
    $app.Refresh()
    if (!$app.MainWindowHandle -or !$app.Responding) { throw 'Missing or unresponsive window' }
    Write-Host "Window ready: $($app.MainWindowTitle)"
    if (!$app.CloseMainWindow() -or !$app.WaitForExit(15000) -or $app.ExitCode -ne 0) {
        throw 'The window did not close normally'
    }
} finally {
    if (!$app.HasExited) { $app.Kill() }
}
# An NTFS filename can contain a UTF-16 code unit that cannot be displayed as UTF-8.
[IO.File]::WriteAllBytes([IO.Path]::Combine($sample, "omitted-$([char]0xD800)"), [byte[]]::new(1))
Invoke-LeechTest '--time' "$ir/partial.txt"
if ((Get-Content "$ir/partial.txt" -Raw) -notmatch '\b1 private,') { throw 'A skipped filename must mark its folder incomplete' }

# A similarly named project below AppData must stay protected.
$sample = Join-Path $ir "guard-$([guid]::NewGuid())/AppData/LibraryClients"
$null = New-Item -Type Directory -Path "$sample/node_modules" -Force
[IO.File]::WriteAllText("$sample/package.json", '{}')
[IO.File]::WriteAllText("$sample/node_modules/file.js", 'x')
Invoke-LeechTest '--time' "$ir/protected.txt"
if ((Get-Content "$ir/protected.txt" -Raw) -notmatch '^2 files, [^\r\n]*0 B bloat in 0 items') { throw 'Expected a protected project root' }
