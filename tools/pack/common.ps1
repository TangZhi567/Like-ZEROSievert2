# Shared by tools/build_win.ps1 and tools/test_pack.ps1 (dot-source it). Runs in Windows PowerShell 5.1 and PowerShell 7.
# Everything happens in a copy of the project in %TEMP%\greypine_pack. The project itself is only read, so tests or the Godot
# editor can go on working in it. Godot runs without a window, and its APPDATA points into the work folder: neither the
# player's save nor the settings of the Godot editor are touched.
. (Join-Path $PSScriptRoot "pck.ps1")

$Root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
if (-not $env:TEMP -or -not (Test-Path $env:TEMP)) { throw "TEMP is not set" }
$Work = Join-Path $env:TEMP "greypine_pack"
$Godot = $env:GREYPINE_GODOT
if (-not $Godot) {
    $candidates = @()
    foreach ($d in @("C", "D", "E", "F", "G", "H")) {
        $candidates += "${d}:\soft\Godot\Godot_v4.8-stable_win64\Godot_v4.8-stable_win64.exe"
        $candidates += "${d}:\Godot\editor\Godot_v4.8-stable_win64.exe"
        $candidates += "${d}:\Godot\Godot_v4.8-stable_win64\Godot_v4.8-stable_win64.exe"
        $candidates += "${d}:\Godot\Godot_v4.8-stable_win64.exe"
    }
    $found = $candidates | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
    if (-not $found) {
        $cmd = Get-Command godot.exe, godot4.exe -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($cmd) { $found = $cmd.Source }
    }
    $Godot = if ($found) { $found } else { "D:\soft\Godot\Godot_v4.8-stable_win64\Godot_v4.8-stable_win64.exe" }
}
$Template = "windows_release_x86_64.exe"
$Preset = "Windows"
New-Item -ItemType Directory -Force "$Work\logs" | Out-Null

# Empties a folder of the work folder, nothing else.
function Clear-WorkFolder([string]$Name) {
    $p = [IO.Path]::GetFullPath((Join-Path $Work $Name))
    if (-not $p.StartsWith([IO.Path]::GetFullPath($Work) + "\")) { throw "not in the work folder: $p" }
    for ($n = 1; Test-Path -LiteralPath $p; $n++) {      # a virus scanner or a game that has just ended may hold a file for a moment
        # not Remove-Item: the shader cache has paths of more than 260 characters, which Windows PowerShell 5.1 cannot delete
        try { [IO.Directory]::Delete("\\?\$p", $true) } catch { if ($n -ge 20) { throw }; Start-Sleep -Milliseconds 500 }
    }
    New-Item -ItemType Directory -Force $p | Out-Null
    return $p
}

# Runs a program without any window and waits for it: @{ code; out; err }, code -1 = it did not end in time.
function Invoke-Hidden([string]$Exe, [string]$Arguments, [string]$AppData, [int]$Timeout = 300) {
    New-Item -ItemType Directory -Force $AppData | Out-Null
    $psi = New-Object Diagnostics.ProcessStartInfo $Exe
    $psi.Arguments = $Arguments; $psi.WorkingDirectory = Split-Path -Parent $Exe
    $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true
    $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
    $psi.StandardOutputEncoding = [Text.Encoding]::UTF8; $psi.StandardErrorEncoding = [Text.Encoding]::UTF8
    $psi.EnvironmentVariables["APPDATA"] = $AppData
    $p = [Diagnostics.Process]::Start($psi)
    $o = $p.StandardOutput.ReadToEndAsync(); $e = $p.StandardError.ReadToEndAsync()      # read them, or the pipes fill up
    $code = -1
    if ($p.WaitForExit($Timeout * 1000)) { $p.WaitForExit(); $code = $p.ExitCode } else { $p.Kill(); $p.WaitForExit() }
    return @{ code = $code; out = $o.Result; err = $e.Result }
}

# The lines of a log that a good run does not have. The two about leaks come when a game is closed while a sound is playing.
function Get-LogTrouble([string]$Log) {
    if (-not (Test-Path -LiteralPath $Log)) { return @("no log: $Log") }
    return @(Get-Content -LiteralPath $Log -Encoding UTF8 |
        Where-Object { $_ -cmatch "ERROR|WARNING|Parse Error|Failed loading|TIMEOUT|\] FAIL|CrashHandler|crashed" } |
        Where-Object { $_ -notmatch "ObjectDB instances leaked at exit|resources still in use at exit" })
}

# Godot's own folder for these runs. The export template is a hard link to the installed one (a copy on another drive).
function Initialize-GodotHome {
    if (-not (Test-Path -LiteralPath $Godot)) { throw "找不到 Godot：$Godot （可以用环境变量 GREYPINE_GODOT 指定）" }
    $dir = Join-Path $Work "godot_home"
    $v = (Invoke-Hidden $Godot "--version" $dir 60).out.Trim()
    if ($v -notmatch '^(\d+\.\d+(\.\d+)?\.[a-z0-9]+)\.') { throw "看不懂 Godot 的版本号：$v" }
    $ver = $Matches[1]
    $from = "$env:APPDATA\Godot\export_templates\$ver\$Template"; $to = "$dir\Godot\export_templates\$ver\$Template"
    if (-not (Test-Path -LiteralPath $from)) { throw "没有安装 $ver 的导出模板：$from" }
    New-Item -ItemType Directory -Force (Split-Path -Parent $to) | Out-Null
    if (-not (Test-Path -LiteralPath $to)) {
        try { New-Item -ItemType HardLink -Path $to -Target $from -ErrorAction Stop | Out-Null } catch { Copy-Item -LiteralPath $from $to }
    }
    return @{ appdata = $dir; version = $ver }
}

function Get-GameVersion {
    $t = [IO.File]::ReadAllText("$Root\project.godot")
    if ($t -notmatch '(?m)^config/version="(\d+\.\d+\.\d+)"') { throw "project.godot 里没有 config/version（三段数字，例如 0.1.0）" }
    return $Matches[1]
}

# Copies what the game needs (and the import cache, which saves minutes). Without the tests for the real pack.
function Copy-Project([string]$Dst, [switch]$WithTests) {
    $jobs = @()
    foreach ($d in "assets", "scenes", "shaders", "models", "levels", ".godot\imported") { if (Test-Path -LiteralPath "$Root\$d") { $jobs += , @("$Root\$d", "$Dst\$d") } }
    $skip = @("$Root\scripts\proto"); if (-not $WithTests) { $skip += "$Root\scripts\tests" }
    $jobs += , (@("$Root\scripts", "$Dst\scripts", "/XD") + $skip)
    foreach ($j in $jobs) {
        $a = @($j[0], $j[1], "/MIR") + @($j | Select-Object -Skip 2) + @("/R:3", "/W:1", "/NFL", "/NDL", "/NJH", "/NJS", "/NP")
        & robocopy @a | Out-Null
        if ($LASTEXITCODE -ge 8) { throw "复制失败：$($j[0])（robocopy $LASTEXITCODE）" }
    }
    Copy-Item -LiteralPath "$Root\project.godot", "$Root\export_presets.cfg", "$Root\icon.ico" $Dst -Force
}

# Imports and exports the copy; throws when Godot reports anything.
function Export-Copy([string]$Src, [string]$Exe, [string]$GodotHome, [string]$Label) {
    # (a fresh copy knows no class names yet while its first scan runs, and scripts that start with the editor complain about that;
    # the second import sees everything and has to be clean)
    foreach ($s in @("scan", "--import"), @("import", "--import"), @("export", "--export-release `"$Preset`" `"$Exe`"")) {
        $log = "$Work\logs\${Label}_$($s[0]).log"
        $r = Invoke-Hidden $Godot "--headless --path `"$Src`" $($s[1])" $GodotHome 900
        [IO.File]::WriteAllText($log, (($r.out + "`n" + $r.err) -replace '\x1b\[[0-9;]*m', ''))
        $bad = @(Get-LogTrouble $log)
        if ($r.code -ne 0 -or ($bad -and $s[0] -ne "scan")) { throw "Godot $($s[0]) 出错（退出码 $($r.code)），日志：$log`n" + (($bad | Select-Object -First 12) -join "`n") }
    }
    if (-not (Test-Path -LiteralPath $Exe) -or (Test-Path ([IO.Path]::ChangeExtension($Exe, ".pck")))) { throw "Expected an executable with an embedded pack: $Exe" }
    return $Exe
}

# Compares the pack with the copy it was made from. Returns what is wrong: broken or missing files, files that must not be there.
function Test-PackFiles([string]$Pck, [string]$Src, [switch]$WithTests) {
    $files = @(Get-PckFiles $Pck -Verify)
    $have = New-Object 'Collections.Generic.HashSet[string]'
    $wrong = @()
    foreach ($f in $files) {
        if (-not $f.ok) { $wrong += "损坏：$($f.path)" }
        if (-not $have.Add($f.path)) { $wrong += "重复：$($f.path)" }
        $no = '^(art_refs|test_shots|demo|docs|tools|build)/|^levels/[^/]+/preview/|^scripts/proto/|\.(bat|md|ps1|py|ttf|ttc|otf|mp4|avi)$|(^|/)save\.json$'
        if (-not $WithTests) { $no += '|^scripts/tests/' }
        if ($f.path -match '\.fontdata$' -and $f.path -notmatch '^\.godot/imported/NotoSansSC-(Regular|Bold)\.otf-[a-f0-9]+\.fontdata$') { $wrong += "Unexpected font: $($f.path)" }
        if ($f.path -match $no) { $wrong += "不该在包里：$($f.path)" }
    }
    $need = @("assets/fonts/NotoSansSC-Regular.otf.import", "assets/fonts/NotoSansSC-Bold.otf.import", "project.binary", "icon.ico", "scenes/main.tscn.remap", "assets/sprites/meta.json")
    foreach ($f in Get-ChildItem "$Src\scripts", "$Src\shaders", "$Src\assets" -Recurse -File) {
        $p = $f.FullName.Substring($Src.Length + 1).Replace("\", "/")
        switch -Regex ($f.Name) {
            '\.gd$' { $need += ($p + "c"), ($p + ".remap") }
            '\.(gdshader|gdshaderinc|json)$' { $need += $p }
            '\.import$' {
                $need += $p
                foreach ($m in [regex]::Matches([IO.File]::ReadAllText($f.FullName), '(?m)^path(\.\w+)?="res://([^"]+)"')) { $need += $m.Groups[2].Value }
            }
        }
    }
    # the maps and models: without them the game would quietly make its maps in code again
    foreach ($f in Get-ChildItem "$Src\models", "$Src\levels" -Recurse -File -Include *.res, *.scn) {
        $p = $f.FullName.Substring($Src.Length + 1).Replace("\", "/")
        if ($p -notmatch '/preview/') { $need += $p }
    }
    foreach ($l in "camp", "forest", "town", "institute") { $need += "levels/$l.scn" }
    foreach ($n in $need) { if (-not $have.Contains($n)) { $wrong += "包里缺少：$n" } }
    return @{ count = $files.Count; needed = $need.Count; wrong = $wrong }
}
