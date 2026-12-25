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
$sample = Join-Path $ir "LibraryClients test é $([guid]::NewGuid())"
$modules = (New-Item -Type Directory -Path "$sample/node_modules" -Force).FullName
[IO.File]::WriteAllText("$sample/package.json", '{}')
[IO.File]::WriteAllBytes("$modules/bundle.js", [byte[]]::new(2000000))
$null = New-Item -Type Directory -Force -Path "$sample/valid/target", "$sample/ordinary/target", "$sample/ordinary/Cargo.toml"
[IO.File]::WriteAllText("$sample/valid/Cargo.toml", '[package]')
[IO.File]::WriteAllText("$sample/valid/target/unit.o", 'valid')
[IO.File]::WriteAllText("$sample/ordinary/target/unit.o", 'no')
New-Item -Type Junction -Path "$sample/loop" -Target $sample | Out-Null
function Invoke-LeechTest([string]$Arguments, [string]$OutputPath) {
    $process = Start-Process $exe -ArgumentList "`"$sample`" $Arguments" -PassThru -RedirectStandardOutput $OutputPath
    if (!$process.WaitForExit(60000)) { $process.Kill(); throw "Timeout for $Arguments" }
    if ($process.ExitCode -ne 0) { throw "Leech failed for $Arguments with exit code $($process.ExitCode)" }
}
Invoke-LeechTest '--time' "$ir/scan.txt"
$result = Get-Content "$ir/scan.txt" -Raw
Write-Host $result
if ($result -notmatch '^5 files,' -or $result -notmatch '2 items' -or $result -notmatch 'node_modules' -or $result -notmatch '(?m)^\s*5 B\t1\tRust builds\s*$') {
    throw 'Unexpected scan total or cleanup category'
}
if ($result -notmatch '(?m)^Sizes are logical file lengths, not estimates of space freed\.\r?$') { throw 'Missing Windows logical size explanation' }
$checkout = (New-Item -Type Directory -Path "$sample/feature").FullName
[IO.File]::WriteAllText("$checkout/.git", 'gitdir: C:\example\.git\worktrees\feature')
# A skipped child hides only the enclosing cache, not its fully scanned sibling.
$null = New-Item -ItemType Directory -Path "$modules/package"
$null = New-Item -ItemType Junction -Path "$modules/package/opaque" -Target "$sample/valid"
Invoke-LeechTest '--time' "$ir/worktree.txt"
$partial = Get-Content "$ir/worktree.txt" -Raw
if ($partial -match '(?m)^.*\tnode_modules\s*$' -or $partial -notmatch '(?m)^\s*5 B\t1\tRust builds\s*$' -or $partial -notmatch '^6 files, [^\r\n]*\b0 private,') {
    throw 'A skipped subtree must exclude its enclosing cache without hiding the unaffected Rust build or adding a permission failure'
}
if ($partial -notmatch '1 linked worktrees') { throw 'Worktree not recognized' }
# Cargo aliases belong to the containing directory, not to the volume or the scan root.
& {
    $sample = Join-Path $ir ("leech-cargo-case-" + [guid]::NewGuid())
    foreach ($row in @(@('canonical','Cargo.toml','target',1), @('manifest','CARGO.TOML','target',2),
                       @('output','Cargo.toml','TARGET',4), @('both','CaRgO.ToMl','TaRgEt',8),
                       @('directory','CARGO.TOML','target',16), @('not-manifest','Cargo.toml','TARGET',32))) {
        $project = Join-Path $sample $row[0]
        $target = (New-Item -ItemType Directory -Path "$project/$($row[2])" -Force).FullName
        if ($row[3] -ge 16) { $null = New-Item -ItemType Directory -Path "$project/$($row[1])" }
        else { [IO.File]::WriteAllText("$project/$($row[1])", '[package]') }
        [IO.File]::WriteAllBytes("$target/object", [byte[]]::new($row[3]))
    }
    if (![IO.File]::Exists("$sample/manifest/Cargo.toml") -or ![IO.Directory]::Exists("$sample/output/target")) { throw 'This smoke needs an ordinary case-insensitive directory' }
    Invoke-LeechTest '--time' "$ir/cargo-case.txt"
    if ((Get-Content "$ir/cargo-case.txt" -Raw) -notmatch '(?m)^\s*15 B\t4\tRust builds\s*$') { throw 'Cargo name case or manifest type changed the scan totals' }
}

# A shared target only changes the label of an existing tagged cache.
& {
    $sample = Join-Path $ir ("leech-cargo-config-" + [guid]::NewGuid())
    foreach ($path in 'project/.cargo','project/target','other-project/.cargo','shared-cache','other-cache') {
        $null = New-Item -ItemType Directory -Force -Path "$sample/$path"
    }
    $tag = 'Signature: 8a477f597d28d172789f06886806bc55'
    [IO.File]::WriteAllText("$sample/project/Cargo.toml", '[workspace]')
    [IO.File]::WriteAllText("$sample/other-project/Cargo.toml", '[package]')
    [IO.File]::WriteAllText("$sample/project/target/a", 'a')
    [IO.File]::WriteAllText("$sample/shared-cache/CACHEDIR.TAG", $tag)
    [IO.File]::WriteAllBytes("$sample/shared-cache/a", [byte[]]::new(10))
    [IO.File]::WriteAllText("$sample/other-cache/CACHEDIR.TAG", $tag)
    [IO.File]::WriteAllBytes("$sample/other-cache/b", [byte[]]::new(30))
    [IO.File]::WriteAllText("$sample/project/.cargo/config.toml", 'build.target-dir = "../shared-cache"')
    [IO.File]::WriteAllText("$sample/other-project/.cargo/config.toml", 'build.target-dir = "../shared-cache"')
    Invoke-LeechTest '--time' "$ir/configured.txt"
    $configured = Get-Content "$ir/configured.txt" -Raw
    if ($configured -notmatch '(?m)^\s*54 B\t2\tRust builds\s*$' -or $configured -notmatch '(?m)^\s*73 B\t1\tApp caches\s*$') {
        throw 'Configured target not identified'
    }
    [IO.File]::WriteAllText("$sample/project/.cargo/config", '[build')
    Invoke-LeechTest '--time' "$ir/shared.txt"
    $shared = Get-Content "$ir/shared.txt" -Raw
    if ($shared -notmatch '(?m)^\s*54 B\t2\tRust builds\s*$' -or $shared -notmatch '(?m)^\s*73 B\t1\tApp caches\s*$') {
        throw 'Shared target must remain identified by another valid project'
    }
    [IO.File]::WriteAllText("$sample/other-project/.cargo/config", '[build')
    Invoke-LeechTest '--time' "$ir/legacy.txt"
    $legacy = Get-Content "$ir/legacy.txt" -Raw
    if ($legacy -notmatch '(?m)^\s*1 B\t1\tRust builds\s*$' -or $legacy -notmatch '(?m)^\s*126 B\t2\tApp caches\s*$') {
        throw 'Ambiguous or invalid declaration must keep both original categories'
    }
    foreach ($path in 'bad-dir/CACHEDIR.TAG','bad-empty','bad-sig','AppData') {
        $null = New-Item -ItemType Directory -Force -Path "$sample/$path"
    }
    [IO.File]::WriteAllBytes("$sample/bad-dir/x", [byte[]]::new(10))
    [IO.File]::WriteAllText("$sample/bad-empty/CACHEDIR.TAG", '')
    [IO.File]::WriteAllBytes("$sample/bad-empty/x", [byte[]]::new(20))
    [IO.File]::WriteAllText("$sample/bad-sig/CACHEDIR.TAG", 'Signature: 00000000000000000000000000000000')
    [IO.File]::WriteAllText("$sample/AppData/CACHEDIR.TAG", $tag)
    foreach ($target in 'bad-dir','bad-empty','bad-sig','AppData') {
        [IO.File]::WriteAllText("$sample/project/.cargo/config", "build.target-dir = '../$target'")
        Invoke-LeechTest '--time' "$ir/protected-cargo.txt"
        $guarded = Get-Content "$ir/protected-cargo.txt" -Raw
        if ($guarded -notmatch '(?m)^\s*1 B\t1\tRust builds\s*$' -or $guarded -notmatch '(?m)^\s*242 B\t6\tApp caches\s*$') {
            throw "Invalid or protected cache $target reclassified as a Rust build"
        }
    }
}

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

# Match the reported Rust project from the parent and from the project itself.
$parent = Join-Path $ir "roots-$([guid]::NewGuid())"
$project = Join-Path $parent 'LibraryClients'
$null = New-Item -ItemType Directory -Path "$project/target", "$project/.git" -Force
[IO.File]::WriteAllText("$project/Cargo.toml", '')
[IO.File]::WriteAllBytes("$project/target/build", [byte[]]::new(65536))
foreach ($sample in @($parent, $project)) {
    Invoke-LeechTest '--time' "$ir/rust.txt"
    if ((Get-Content "$ir/rust.txt" -Raw) -notmatch 'Rust builds') { throw "Missing Rust build under $sample" }
}

# A bare Git repository must not qualify as a project root.
$sample = Join-Path $ir "LibraryClients-bare-$([guid]::NewGuid())"
$null = New-Item -ItemType Directory -Path "$sample/refs", "$sample/objects", "$sample/target" -Force
[IO.File]::WriteAllText("$sample/HEAD", 'ref: refs/heads/main')
[IO.File]::WriteAllText("$sample/Cargo.toml", '')
[IO.File]::WriteAllText("$sample/target/file", 'x')
Invoke-LeechTest '--time' "$ir/bare.txt"
if ((Get-Content "$ir/bare.txt" -Raw) -notmatch '^3 files, [^\r\n]*0 B bloat in 0 items') { throw 'Expected a protected bare repository' }

# A protected ancestor must still block a direct scan, even with different casing.
foreach ($path in @('AppData/LibraryClients', 'aPpDaTa/libraryClients', 'lIBRary/client', 'Example.APP/client')) {
    $sample = Join-Path $ir "guard-$([guid]::NewGuid())/$path"
    $null = New-Item -ItemType Directory -Path "$sample/node_modules" -Force
    [IO.File]::WriteAllText("$sample/package.json", '{}')
    [IO.File]::WriteAllText("$sample/node_modules/file.js", 'x')
    Invoke-LeechTest '--time' "$ir/protected.txt"
    if ((Get-Content "$ir/protected.txt" -Raw) -notmatch '^2 files, [^\r\n]*0 B bloat in 0 items') { throw "Expected a protected root under $sample" }
}

# A file is not a scan root. Reject it without printing an empty scan report.
$fileRoot = Join-Path $modules 'bundle.js'
$bad = Start-Process $exe -ArgumentList "`"$fileRoot`" --time" -WindowStyle Hidden -PassThru -RedirectStandardOutput "$ir/file-root.out" -RedirectStandardError "$ir/file-root.err"
if (!$bad.WaitForExit(30000)) { $bad.Kill(); throw 'Timed out rejecting a file root' }
if ($bad.ExitCode -ne 1 -or (Get-Item "$ir/file-root.out").Length -ne 0 -or
    [IO.File]::ReadAllText("$ir/file-root.err").Trim() -cne "leech: $($fileRoot.Replace('\','/')) is not a folder") { throw 'Expected a file-root argument error' }
