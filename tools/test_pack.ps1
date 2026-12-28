# Plays the packed game in real windows, on virtual desktop 2, silent and without taking the focus (see tools/pack/window.ps1).
#   .\tools\test_pack.ps1                          both parts below (about five minutes)
#   .\tools\test_pack.ps1 -Part scenarios -Scenarios title,hub
#   .\tools\test_pack.ps1 -Part first -Zip build\GREYPINE_0.1.0_win64.zip
# scenarios: exports a second pack with the same content plus scripts/tests, under another project name (own save folder), and runs
#            test scenarios in it.
# first:     unpacks the real zip, starts it with an empty APPDATA like somebody who has never played, makes a new game with real
#            key presses, saves, quits, starts it again and continues; then a raid, and a film of one to see that there is sound.
#            Only an override.cfg is added to the copy (no focus).
# Pictures and logs: %TEMP%\greypine_pack\shots and \logs. Run tools\build_win.ps1 first.
param(
    [string]$Part = "all",
    [string[]]$Scenarios = @("title", "smoke", "hub", "raid_basic", "loop", "inventory", "story_a", "quality"),
    [string]$Zip = "",
    [int]$Timeout = 170,
    [int]$ScenarioDesktop = 1   # zero-based. Does not change the desktop used for the manual-input smoke test.
)
$ErrorActionPreference = "Stop"
. (Join-Path $PSScriptRoot "pack\common.ps1")
. (Join-Path $PSScriptRoot "pack\window.ps1")
$Scenarios = @($Scenarios | ForEach-Object { $_ -split "," })        # -File hands "a,b" over as one word
$script:failed = 0

function Report([bool]$Ok, [string]$What) {
    if (-not $Ok) { $script:failed++ }
    Write-Host $(if ($Ok) { "  通过  $What" } else { "  失败  $What" }) -ForegroundColor $(if ($Ok) { "Gray" } else { "Red" })
}

function Describe($r) {
    $t = "退出码 {0}，{1} 秒" -f $r.exit, $r.seconds
    if ($r.focus) { $t += "，抢过焦点：" + ($r.focus -join "；") }
    if ($r.notes) { $t += "，" + ($r.notes -join "；") }
    return $t
}

# The loudest sample (0..1) of the sound in a film of Godot's Movie Maker (AVI, PCM with 16 or 32 bits in the "01wb" chunks).
function Get-AviPeak([string]$Avi) {
    $br = New-Object IO.BinaryReader ([IO.File]::OpenRead($Avi)); $s = $br.BaseStream; $peak = 0.0; $bits = 0
    try {
        $s.Position = 12                                               # RIFF, size, "AVI "
        while ($s.Position + 8 -le $s.Length) {
            $id = [Text.Encoding]::ASCII.GetString($br.ReadBytes(4)); $size = [long]$br.ReadUInt32(); $next = $s.Position + $size + ($size % 2)
            if ($id -eq "LIST") { if ([Text.Encoding]::ASCII.GetString($br.ReadBytes(4)) -in "hdrl", "strl", "movi") { $next = $s.Position } }      # go into these
            elseif ($id -eq "strf" -and $size -le 18) { $s.Position += 14; $bits = [int]$br.ReadUInt16() }      # the format of the sound; that of the picture is longer
            elseif ($id -eq "01wb") {
                if ($bits -notin 16, 32) { throw "sound with $bits bits" }
                $raw = $br.ReadBytes([int]$size); $full = [math]::Pow(2, $bits - 1)
                for ($i = 0; $i + $bits / 8 -le $raw.Length; $i += 5 * $bits / 8) {      # every fifth sample, so both channels
                    $v = if ($bits -eq 16) { [BitConverter]::ToInt16($raw, $i) } else { [BitConverter]::ToInt32($raw, $i) }
                    $p = [math]::Abs([double]$v) / $full; if ($p -gt $peak) { $peak = $p }
                }
            }
            $s.Position = $next
        }
    } finally { $br.Dispose() }
    return $peak
}

function Test-Run($r, $bad) { return ($r.exit -eq 0 -and -not $bad -and -not $r.focus -and -not ($r.notes -match "steps were done|step \d+ failed")) }

function Test-Scenarios {
    Write-Host "测试用包：导出"
    $gd = Initialize-GodotHome
    $src = Join-Path $Work "src_test"
    Copy-Project $src -WithTests
    $cfg = [IO.File]::ReadAllText("$src\project.godot") -replace '(?m)^config/name=.*$', 'config/name="greypine_packtest"' `
        -replace '(?m)^window/size/window_height_override=\d+', "`$0`nwindow/size/no_focus=true"
    if ($cfg -notmatch 'greypine_packtest' -or $cfg -notmatch 'no_focus=true') { throw "project.godot 的写法变了，测试包没法改名或关掉抢焦点" }
    [IO.File]::WriteAllText("$src\project.godot", $cfg)
    [IO.File]::WriteAllText("$src\export_presets.cfg", [IO.File]::ReadAllText("$src\export_presets.cfg").Replace("scripts/tests/*, ", ""))
    $out = Clear-WorkFolder "out_test"
    $pck = Export-Copy $src "$out\GREYPINE_test.exe" $gd.appdata "test"
    $t = Test-PackFiles $pck $src -WithTests
    if ($t.wrong) { throw "测试包的内容不对：`n" + (($t.wrong | Select-Object -First 20) -join "`n") }
    Write-Host "  $($t.count) 个文件"
    foreach ($n in $Scenarios) {
        $shots = Clear-WorkFolder "shots\$n"; $ad = Clear-WorkFolder "appdata\test_$n"; $log = "$Work\logs\test_$n.log"
        $r = Invoke-PackedGame -Exe "$out\GREYPINE_test.exe" -AppData $ad -Log $log -Desktop $ScenarioDesktop -Timeout $Timeout -EngineArgs "--disable-vsync" `
            -UserArgs "--autotest=$n `"--shots=$($shots.Replace('\', '/'))`""
        $bad = @(Get-LogTrouble $log)
        $pics = @(Get-ChildItem -LiteralPath $shots -Filter *.png).Count
        $done = Test-Path "$shots\${n}_log.txt"                        # written by AutoTest.finish()
        Report ((Test-Run $r $bad) -and $done -and $pics -gt 0) "$n（$(Describe $r)，$pics 张截图）"
        $bad | Select-Object -First 6 | ForEach-Object { Write-Host "        $_" }
    }
}

function Test-FirstStart {
    $zip_ = if ($Zip) { (Resolve-Path $Zip).ProviderPath } else { "$Root\build\GREYPINE_$(Get-GameVersion)_win64.zip" }
    Write-Host "第一次安装：$zip_"
    $null = Clear-WorkFolder "first"                                     # Chinese names and spaces on purpose: downloads often lie in such folders
    $dir = Clear-WorkFolder "first\我的 下载"; $ad = Clear-WorkFolder "appdata\用户 小松"; $script:shotDir = Clear-WorkFolder "shots\first"
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [IO.Compression.ZipFile]::ExtractToDirectory($zip_, $dir)
    $game = "$dir\GREYPINE_win64"
    [IO.File]::WriteAllText("$game\override.cfg", "[display]`n`nwindow/size/no_focus=true`n")
    $user = "$ad\Godot\app_userdata\灰松林 GREYPINE"; $save = "$user\save.json"

    $script:saved = $false; $script:saveFile = $save
    $steps = @(
        @{ after = 16; do = { param($h) $null = Save-WindowPicture $h "$shotDir\1_title.png"; 0x1B, 0x45, 0x09, 0x49 | ForEach-Object { Send-Key $h $_ } } },          # Esc, E, Tab, I close other windows, but must not close the title menu
        @{ after = 1; do = { param($h) $null = Save-WindowPicture $h "$shotDir\1_title_keys.png"; $script:before = Test-Path -LiteralPath $saveFile; Send-Key $h 0x31 } }, # 1 = the first line: new game
        @{ after = 6; do = { param($h) $script:saved = Test-Path -LiteralPath $saveFile; $null = Save-WindowPicture $h "$shotDir\2_camp.png"; Send-Key $h 0x57 900 } },    # W: walk
        @{ after = 1; do = { param($h) $null = Save-WindowPicture $h "$shotDir\3_walked.png"; Send-Key $h 0x09 } },                                                   # Tab: inventory
        @{ after = 1.5; do = { param($h) $null = Save-WindowPicture $h "$shotDir\4_inventory.png"; Send-Key $h 0x09 } },
        @{ after = 1; do = { param($h) Send-Key $h 0x1B } },                                                                                                        # Esc: pause
        @{ after = 1; do = { param($h) $null = Save-WindowPicture $h "$shotDir\5_pause.png"; Send-Key $h 0x34 } })                                                    # 4 = save and quit
    $r = Invoke-PackedGame -Exe "$game\GREYPINE.exe" -AppData $ad -Log "$Work\logs\first_1.log" -Timeout 90 -Steps $steps
    $bad = @(Get-LogTrouble "$Work\logs\first_1.log")
    Report (Test-Run $r $bad) "第一次启动（$(Describe $r)）"
    $bad | Select-Object -First 6 | ForEach-Object { Write-Host "        $_" }
    Report (-not $script:before -and $script:saved) "标题菜单按 Esc、E、Tab、I 关不掉；「新的开始」之前没有存档，之后有了"
    $d1 = if (Test-Path -LiteralPath $save) { [IO.File]::ReadAllText($save) | ConvertFrom-Json } else { $null }
    Report ($d1 -and $d1.money -eq 18000 -and $d1.day -eq 1 -and $d1.gear.w0.id -eq "kr7" -and $d1.play_time -gt 2) "存档读得出来：第 $($d1.day) 天，资金 $($d1.money)，主武器 $($d1.gear.w0.id)，玩了 $([math]::Round([double]$d1.play_time, 1)) 秒"

    $steps = @(
        @{ after = 10; do = { param($h) $null = Save-WindowPicture $h "$shotDir\6_title_again.png"; Send-Key $h 0x31 } },                                             # 1 = continue
        @{ after = 5; do = { param($h) $null = Save-WindowPicture $h "$shotDir\7_continued.png"; Send-Key $h 0x1B } },
        @{ after = 1; do = { param($h) Send-Key $h 0x34 } })
    $r = Invoke-PackedGame -Exe "$game\GREYPINE.exe" -AppData $ad -Log "$Work\logs\first_2.log" -Timeout 90 -Steps $steps
    $bad = @(Get-LogTrouble "$Work\logs\first_2.log")
    Report (Test-Run $r $bad) "第二次启动，选「继续」（$(Describe $r)）"
    $bad | Select-Object -First 6 | ForEach-Object { Write-Host "        $_" }
    $d2 = if (Test-Path -LiteralPath $save) { [IO.File]::ReadAllText($save) | ConvertFrom-Json } else { $null }
    Report ($d2 -and $d2.money -eq $d1.money -and $d2.play_time -gt $d1.play_time) "存档接上了：玩了 $([math]::Round([double]$d2.play_time, 1)) 秒"

    $steps = @(
        @{ after = 12; do = { param($h) $null = Save-WindowPicture $h "$shotDir\8_raid.png"; [PackWin]::Mouse($h, 0x200, 900, 300, 0); Send-Key $h 0x57 1200 } },
        @{ after = 0.3; do = { param($h) [PackWin]::Mouse($h, 0x201, 900, 300, 1); Start-Sleep -Milliseconds 350; $null = Save-WindowPicture $h "$shotDir\9_shooting.png"; [PackWin]::Mouse($h, 0x202, 900, 300, 0) } },
        @{ after = 2; do = { param($h) $null = [PackWin]::PostMessageW($h, 0x10, [IntPtr]::Zero, [IntPtr]::Zero) } })                                              # close the window
    $r = Invoke-PackedGame -Exe "$game\GREYPINE.exe" -AppData (Clear-WorkFolder "appdata\first_raid") -Log "$Work\logs\first_3.log" -UserArgs "--start=raid" -Timeout 90 -Steps $steps
    $bad = @(Get-LogTrouble "$Work\logs\first_3.log")
    Report (Test-Run $r $bad) "行动（$(Describe $r)）"
    $bad | Select-Object -First 6 | ForEach-Object { Write-Host "        $_" }
    # Sound: Movie Maker writes it to a file while the speakers stay silent. It only shows that the pack makes sound, not how it sounds.
    $film = "$dir\sound.avi"
    $steps = @(@{ after = 3; do = { param($h) [PackWin]::Mouse($h, 0x200, 900, 300, 0); [PackWin]::Mouse($h, 0x201, 900, 300, 1); Start-Sleep -Milliseconds 900; [PackWin]::Mouse($h, 0x202, 900, 300, 0) } })
    $r = Invoke-PackedGame -Exe "$game\GREYPINE.exe" -AppData (Clear-WorkFolder "appdata\first_raid") -Log "$Work\logs\first_4.log" -EngineArgs "--write-movie `"$film`" --fixed-fps 30 --quit-after 300" -UserArgs "--start=raid" -Timeout 90 -Steps $steps
    $bad = @(Get-LogTrouble "$Work\logs\first_4.log")
    $peak = if (Test-Path -LiteralPath $film) { Get-AviPeak $film } else { -1 }
    Report ((Test-Run $r $bad) -and $peak -gt 0.02) ("有声音：录进文件的最大音量 {0:0.00}（满格是 1），没有放出来" -f $peak)
    $bad | Select-Object -First 6 | ForEach-Object { Write-Host "        $_" }
    Remove-Item -LiteralPath $film -ErrorAction SilentlyContinue
    Write-Host "  写出的文件：$((Get-ChildItem -LiteralPath $user | Select-Object -ExpandProperty Name) -join '，')"
}

if ($Part -in "all", "scenarios") { Test-Scenarios }
if ($Part -in "all", "first") { Test-FirstStart }
Write-Host $(if ($script:failed) { "$($script:failed) 项没通过" } else { "全部通过" })
Write-Host "截图：$Work\shots   日志：$Work\logs"
exit $(if ($script:failed) { 1 } else { 0 })
