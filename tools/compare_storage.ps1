# Compare walking on two drives with the same instrumented release EXE.
# The renderer and file system caches are deliberately never purged.
param(
    [ValidatePattern('^\d+x\d+$')][string]$Size = "1920x1080",
    [ValidateRange(0,2)][int]$Quality = 2,
    [ValidateRange(0,8)][int]$Gpu = 0
)
$ErrorActionPreference = "Stop"
. "$PSScriptRoot\pack\common.ps1"
. "$PSScriptRoot\pack\window.ps1"
$src = "$Work\out_test\GREYPINE_test.exe"
if (!(Test-Path -LiteralPath $src)) { throw "Export a test pack using test_pack.ps1 -Part scenarios first" }
if ((Get-Item -LiteralPath $src).VersionInfo.FileVersion -ne "$(Get-GameVersion).0") { throw "Wrong test build" }
if ([IO.Path]::GetPathRoot($Root) -eq [IO.Path]::GetPathRoot($src)) { throw "TEMP and project must be on separate drives" }
$tag = "walk_" + (Get-Date -Format 'MMdd_HHmmss') + "_" + [guid]::NewGuid().ToString("N").Substring(0,6)
$report = Join-Path $Root "test_shots\$tag"
$app = Join-Path $env:TEMP $tag
New-Item -ItemType Directory -Path $report | Out-Null
$other = Join-Path $report "GREYPINE_test.exe"
Copy-Item -LiteralPath $src -Destination $other
$hash = (Get-FileHash -LiteralPath $src).Hash
if ((Get-FileHash -LiteralPath $other).Hash -ne $hash) { throw "Copy mismatch" }
Write-Host "Report $report"
$i = 0
try {
    foreach ($exe in $src,$other,$other,$src) {
        if ([VDesk]::Count() -lt 2 -or [VDesk]::Current() -eq 1) { throw "Desktop 2 must be in the background" }
        $i++
        $dir = Join-Path $report "$($i)_$($exe[0])"
        New-Item -ItemType Directory -Path $dir | Out-Null
        $log = Join-Path $dir "walk.log"
        $argsGame = "--start=none --autotest=frame_walk --quality=$Quality `"--shots=$($dir.Replace('\','/'))`""
        $argsEngine = "--disable-vsync --max-fps 60 --resolution $Size --gpu-index $Gpu"
        $r = Invoke-PackedGame -Exe $exe -AppData $app -Log $log -EngineArgs $argsEngine -UserArgs $argsGame -Timeout 140 -LowPriority
        $bad = @(Get-LogTrouble $log)
        $lines = Get-Content -LiteralPath $log -Encoding UTF8
        $walk = $lines -match '\[autotest\] walk frames='
        $ok = $walk -and ($lines -match 'F3 opened=true closed=true') -and !$bad -and $r.window -and $r.exit -eq 0 -and !$r.focus -and !$r.notes
        [ordered]@{ exe=$exe; sha256=$hash; engine=$argsEngine; args=$argsGame; result=$r; walk=$walk; ok=$ok; errors=$bad } |
            ConvertTo-Json -Depth 5 | Set-Content -LiteralPath "$dir\summary.json" -Encoding UTF8
        Write-Host "$($exe[0]): $walk"
        if (!$ok) { throw "Walk test failed. See $log" }
    }
} finally {
    # This executable was created by Copy-Item above in the new report folder.
    if (Test-Path -LiteralPath $other) { Remove-Item -LiteralPath $other }
}
