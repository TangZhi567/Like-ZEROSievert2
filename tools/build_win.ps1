# Builds the Windows release of the game with one call:   .\tools\build_win.ps1        (more in docs/打包说明.md)
#   copy of the project -> import -> export -> checks -> build\GREYPINE_win64\ and build\GREYPINE_<version>_win64.zip
# Takes about a minute and opens no window. The version comes from config/version in project.godot, everything else from
# export_presets.cfg. Any error stops it before build\ is touched. tools\test_pack.ps1 plays the finished pack in real windows.
param(
    [switch]$NoPublish      # build and check in %TEMP%\greypine_pack only, leave build\ as it is
)
$ErrorActionPreference = "Stop"
. (Join-Path $PSScriptRoot "pack\common.ps1")
$clock = [Diagnostics.Stopwatch]::StartNew()
$folder = "GREYPINE_win64"

function Step([string]$Text) { Write-Host ("[{0,3:0} 秒] {1}" -f $clock.Elapsed.TotalSeconds, $Text) }
function MB([long]$Bytes) { return "{0:0.0} MB" -f ($Bytes / 1MB) }

# One folder in the zip, names with "/", nothing but the files of the stage.
function New-GameZip([string]$Stage, [string]$Zip) {
    Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
    $fs = [IO.File]::Open($Zip, [IO.FileMode]::Create)
    $za = New-Object IO.Compression.ZipArchive $fs, ([IO.Compression.ZipArchiveMode]::Create)
    try {
        foreach ($f in Get-ChildItem -LiteralPath $Stage -File | Sort-Object Name) {
            $null = [IO.Compression.ZipFileExtensions]::CreateEntryFromFile($za, $f.FullName, "$folder/$($f.Name)", [IO.Compression.CompressionLevel]::Optimal)
        }
    } finally { $za.Dispose(); $fs.Dispose() }
}

# Unpacks the zip in memory and compares it with the stage. Returns what is wrong.
function Test-GameZip([string]$Zip, [string]$Stage) {
    $wrong = @()
    $want = @{}
    foreach ($f in Get-ChildItem -LiteralPath $Stage -File) { $want["$folder/$($f.Name)"] = (Get-FileHash -LiteralPath $f.FullName -Algorithm SHA256).Hash }
    $za = [IO.Compression.ZipFile]::OpenRead($Zip)
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        foreach ($e in $za.Entries) {
            if (-not $want.ContainsKey($e.FullName)) { $wrong += "压缩包里多了：$($e.FullName)"; continue }
            $s = $e.Open(); $h = [BitConverter]::ToString($sha.ComputeHash($s)).Replace("-", ""); $s.Dispose()
            if ($h -ne $want[$e.FullName]) { $wrong += "压缩包里的文件不对：$($e.FullName)" }
            $want.Remove($e.FullName)
        }
    } finally { $za.Dispose(); $sha.Dispose() }
    foreach ($k in $want.Keys) { $wrong += "压缩包里缺少：$k" }
    return $wrong
}

try {
    $ver = Get-GameVersion
    $zipName = "GREYPINE_${ver}_win64.zip"
    Step "灰松林 GREYPINE $ver"
    $gd = Initialize-GodotHome

    Step "复制项目（不含测试、截图、录像、文档和工具）"
    $src = Join-Path $Work "src"
    Copy-Project $src

    Step "导入并导出（Godot $($gd.version)，不开窗口）"
    $out = Clear-WorkFolder "out"
    $exe = "$out\GREYPINE.exe"
    $pck = Export-Copy $src $exe $gd.appdata "release"

    Step "核对包里的文件"
    $t = Test-PackFiles $pck $src
    if ($t.wrong) { throw "包的内容不对：`n" + (($t.wrong | Select-Object -First 20) -join "`n") }
    $vi = (Get-Item -LiteralPath $exe).VersionInfo
    if ($vi.FileVersion -ne "$ver.0" -or $vi.ProductName -notmatch "GREYPINE") { throw "exe 的版本信息不对：$($vi.ProductName) $($vi.FileVersion)" }
    Write-Host "          $($t.count) 个文件，校验全部正确，该有的 $($t.needed) 项都在；exe 版本 $($vi.FileVersion)"

    Step "试运行（不开窗口）：标题画面、营地、行动"
    foreach ($run in @("title", ""), @("hub", "-- --start=hub"), @("raid", "-- --start=raid")) {
        $log = "$Work\logs\run_$($run[0]).log"
        $home_ = Clear-WorkFolder "appdata\run_$($run[0])"          # never the player's own folder: the real pack has his project name
        $r = Invoke-Hidden $exe "--headless --log-file `"$log`" --quit-after 900 $($run[1])" $home_ 240
        $bad = @(Get-LogTrouble $log)
        if ($r.code -ne 0 -or $bad) { throw "试运行 $($run[0]) 出错（退出码 $($r.code)），日志：$log`n" + (($bad | Select-Object -First 12) -join "`n") }
    }

    Step "写说明和许可声明"
    $stage = Clear-WorkFolder "stage\$folder"
    Copy-Item -LiteralPath $exe $stage
    $txt = [IO.File]::ReadAllText("$PSScriptRoot\pack\README.txt").Replace("{VERSION}", $ver).Replace("`r`n", "`n").Replace("`n", "`r`n")
    [IO.File]::WriteAllText("$stage\README.txt", $txt, (New-Object Text.UTF8Encoding $true))      # with BOM, for Notepad
    $tool = Clear-WorkFolder "empty_project"
    [IO.File]::WriteAllText("$tool\project.godot", "config_version=5`n`n[application]`n`nconfig/name=`"greypine_tool`"`n")
    $r = Invoke-Hidden $Godot "--headless --path `"$tool`" -s `"$PSScriptRoot\pack\licenses.gd`" -- `"--out=$stage\LICENSES.txt`" `"--name=灰松林 GREYPINE`"" $gd.appdata 60
    if ($r.code -ne 0 -or -not (Test-Path "$stage\LICENSES.txt") -or (Get-Item "$stage\LICENSES.txt").Length -lt 50000) { throw "许可声明没有写出来：$($r.out) $($r.err)" }

    Step "压缩并核对"
    $zip = Join-Path $Work $zipName
    New-GameZip $stage $zip
    $bad = @(Test-GameZip $zip $stage)
    if ($bad) { throw ($bad -join "`n") }

    if ($NoPublish) {
        $to = $stage; $zipTo = $zip
    } else {
        Step "放进 build\"
        $build = Join-Path $Root "build"; $to = Join-Path $build $folder; $zipTo = Join-Path $build $zipName
        New-Item -ItemType Directory -Force $build | Out-Null
        if (-not (Test-Path "$build\.gdignore")) { [IO.File]::WriteAllText("$build\.gdignore", "") }     # Godot leaves the folder alone
        New-Item -ItemType Directory -Force $to | Out-Null
        try {
            if (Test-Path -LiteralPath "$to\GREYPINE.pck") {
                $backup = Join-Path $build ("legacy_" + [guid]::NewGuid().ToString("N"))
                New-Item -ItemType Directory -Path $backup | Out-Null
                Move-Item -LiteralPath "$to\GREYPINE.pck" -Destination $backup
            }
            Get-ChildItem -LiteralPath $stage -File | Copy-Item -Destination $to -Force
            Copy-Item -LiteralPath $zip $zipTo -Force
        } catch { throw "写不进 $build ：游戏是不是还开着？关掉它再打包一次。`n$_" }
    }
    Step "完成"
    Get-ChildItem -LiteralPath $to -File | ForEach-Object { Write-Host ("          {0,-14} {1,10}" -f $_.Name, (MB $_.Length)) }
    Write-Host "  文件夹：$to"
    Write-Host "  压缩包：$zipTo （$(MB (Get-Item -LiteralPath $zipTo).Length)）"
    Write-Host "  SHA256：$((Get-FileHash -LiteralPath $zipTo -Algorithm SHA256).Hash)"
    $code = 0
} catch {
    Write-Host "打包失败：$_" -ForegroundColor Red
    $code = 1
}
if ([Environment]::CommandLine -match "Get-ExecutionPolicy") { $null = Read-Host "按回车关闭" }      # right click > Run with PowerShell
exit $code
