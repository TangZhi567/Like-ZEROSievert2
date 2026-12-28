# Run the actual supplied ZIP, with no input simulation. Only the disposable
# game folder gets no_focus. Each cold launch has its own empty APPDATA.
param(
    [Parameter(Mandatory)][string]$Zip,
    [ValidateRange(0,8)][int]$Gpu = 0,
    [ValidateSet("vulkan","d3d12")][string]$Driver = "vulkan",
    [ValidateSet("title","hub","raid","outskirts")][string[]]$Scenes = @("title","hub","raid","outskirts"),
    [ValidatePattern('^\d+x\d+$')][string]$Size = "1280x720",
    [ValidateRange(80,2000)][int]$Frames = 180,
    [ValidateRange(15,240)][int]$Cap = 60,
    [switch]$OnProjectDrive,
    [switch]$Preview,
    [switch]$UseDefaults, # do not force a GPU, driver, size, cap or VSync
    [switch]$Warm
)
$ErrorActionPreference = "Stop"
. "$PSScriptRoot\pack\common.ps1"
. "$PSScriptRoot\pack\window.ps1"
if ([VDesk]::Count() -lt 2 -or [VDesk]::Current() -eq 1) { throw "Desktop 2 must be available in the background" }
if ($Preview) { $null = Get-Command ffmpeg -ErrorAction Stop }
$zipPath = (Resolve-Path -LiteralPath $Zip).ProviderPath
$slug = "wincheck_" + (Get-Date -Format 'MMdd_HHmmss') + "_" + [guid]::NewGuid().ToString("N").Substring(0,6)
$report = Join-Path $Root "test_shots\$slug"
$scratch = Join-Path $env:TEMP $slug
$folder = Join-Path $(if ($OnProjectDrive) { $report } else { $scratch }) "中文 试玩"
New-Item -ItemType Directory -Force $report,$scratch | Out-Null
Add-Type -AssemblyName System.IO.Compression.FileSystem
[IO.Compression.ZipFile]::ExtractToDirectory($zipPath, $folder)
$exe = Join-Path $folder "GREYPINE_win64\GREYPINE.exe"
$game = Split-Path -Parent $exe
$exeHash = (Get-FileHash -LiteralPath $exe).Hash
$zipHash = (Get-FileHash -LiteralPath $zipPath).Hash
[IO.File]::WriteAllText("$game\override.cfg", "[display]`nwindow/size/no_focus=true`n")
Write-Host "Report $report"
$failed = 0
$i = 0
foreach ($scene in $Scenes) {
    $i++
    $name = "$($i)_$scene"
    $log = "$report\$name.log"
    $app = Join-Path $scratch $(if ($Warm) { 'home' } else { "home$i" })
    $movie = "$scratch\$name.avi"
    $engine = "--rendering-driver $Driver --gpu-index $Gpu --resolution $Size --quit-after $Frames"
    if ($UseDefaults) { $engine = "--quit-after $Frames" }
    $argsGame = if ($scene -eq "title") { "" } else { "--start=$scene" }
    if ($Preview) {
        $engine += " --fixed-fps 30 --write-movie `"$movie`""
        $argsGame += " --film30"
    } else {
        if (!$UseDefaults) { $engine += " --disable-vsync --max-fps $Cap" }
        $argsGame += " --frame-stats"
    }
    $r = Invoke-PackedGame -Exe $exe -AppData $app -Log $log -EngineArgs $engine -UserArgs $argsGame -Timeout 170 -LowPriority
    $bad = @(Get-LogTrouble $log)
    $lines = @(Get-Content -LiteralPath $log -Encoding UTF8 -ErrorAction SilentlyContinue)
    $device = $lines | Where-Object { $_ -match 'Using Device' } | Select-Object -First 1
    $samples = @($lines | Where-Object { $_ -match '^\[frames\] n=' })
    if ($device -notmatch "Using Device #${Gpu}:" -or $device -notmatch $Driver) { $bad += "Check selected adapter and driver: $device" }
    if (!$Preview -and !$samples.Count) { $bad += "No frame measurements" }
    if ($Preview) {
        if (Test-Path -LiteralPath $movie) {
            $seek = "select=eq(n\,$($Frames-3))"
            & ffmpeg -v error -i $movie -vf $seek -frames:v 1 "$report\$name.png"
            if ($LASTEXITCODE -ne 0 -or !(Test-Path -LiteralPath "$report\$name.png")) { $bad += "Missing frame" }
            $audio = & ffmpeg -hide_banner -i $movie -vn -af volumedetect -f null - 2>&1
            $audio | ForEach-Object { "$_" } | Set-Content -LiteralPath "$report\$name.audio.txt" -Encoding UTF8
            if ($LASTEXITCODE -ne 0 -or ($audio -join ' ') -notmatch 'max_volume: ([-0-9.]+) dB' -or [double]$Matches[1] -le -80) { $bad += "Check audio" }
            Remove-Item -LiteralPath $movie
        } else { $bad += "Missing AVI" }
    }
    $ok = $r.window -and $r.exit -eq 0 -and !$bad -and !$r.focus -and !($r.notes -match 'vdesk:|killed')
    if (!$ok) { $failed++ }
    $record = [ordered]@{ok=$ok;scene=$scene;exe=$exe;zipSha256=$zipHash;exeSha256=$exeHash;device=$device;engine=$engine;userArgs=$argsGame;app=$app;run=$r;trouble=$bad;samples=$samples}
    $record | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath "$report\$name.json" -Encoding UTF8
    Write-Host "$name ok=$ok exit=$($r.exit) seconds=$($r.seconds) $device"
    $samples | Select-Object -Last 2
    $bad | Select-Object -First 5
}
# Only the files we extracted in this unique scratch folder, never a user's install.
if ($OnProjectDrive -and $game.StartsWith("$report\")) {
    foreach ($file in 'GREYPINE.exe','LICENSES.txt','README.txt','override.cfg') {
        Remove-Item -LiteralPath (Join-Path $game $file)
    }
}
if ($failed) { exit 1 }
exit 0
