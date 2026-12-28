param([string]$Levels = "forest,town,camp,institute", [int]$Timeout = 900, [switch]$Force)
# 把地图和模型存成文件：models\（每个模型一个 .res）和 levels\（每张地图一个 .scn，用 Godot 编辑器能打开、能摆放）。
# 会重写这些地图场景。在编辑器里手工改过的地图不会被覆盖（和上次生成的不一样就停下）；确实要重写时加 -Force，
# 写之前总会先把旧的备份到 build\levels_backup\<时间>\。
# 跑在虚拟桌面 2，没有声音，不抢焦点（run_test.ps1）。
$root = Split-Path -Parent $PSScriptRoot
$run = Join-Path $env:TEMP "greypine_run"
$list = $Levels.Split(",")
foreach ($l in $list) {
    $mark = "$root\levels\$l\baked.txt"
    if ((Test-Path "$root\levels\$l.scn") -and (Test-Path $mark) -and -not $Force -and
        (Get-FileHash "$root\levels\$l.scn").Hash -ne (Get-Content $mark -TotalCount 1)) {
        Write-Host "levels\$l.scn 在编辑器里改过，没有动它。要丢掉这些改动重新生成，加 -Force。"
        exit 2
    }
}
$old = @($list | Where-Object { Test-Path "$root\levels\$_.scn" })
if ($old) {
    $bak = "$root\build\levels_backup\$(Get-Date -Format yyyyMMdd_HHmmss)"
    New-Item -ItemType Directory -Force $bak | Out-Null
    foreach ($l in $old) { Copy-Item "$root\levels\$l.scn" $bak; Copy-Item "$root\levels\$l" "$bak\$l" -Recurse }
    Write-Host "旧的地图备份在 $bak"
}
$t0 = Get-Date
& "$PSScriptRoot\run_test.ps1" -Scenario bake -Timeout $Timeout -UserArgs "--start=none --levels=$Levels"
$log = Get-Content "$env:TEMP\greypine_bake.log" -Encoding utf8
if (-not ($log -match "\[autotest\] PASS")) { Write-Host "烘焙没有成功，项目里的文件没有动"; exit 1 }
robocopy "$run\models" "$root\models" /E /R:1 /W:1 /NFL /NDL /NJH /NJS /NP | Out-Null
foreach ($l in $list) {
    if (-not (Test-Path "$run\levels\$l.scn")) { continue }
    robocopy "$run\levels\$l" "$root\levels\$l" /MIR /R:1 /W:1 /NFL /NDL /NJH /NJS /NP | Out-Null
    Copy-Item "$run\levels\$l.scn" "$root\levels\$l.scn" -Force
    (Get-FileHash "$root\levels\$l.scn").Hash | Set-Content "$root\levels\$l\baked.txt" -Encoding ascii
    # 第一次在编辑器里打开时从斜上方看到整张地图，而不是停在原点
    $md5 = [BitConverter]::ToString([Security.Cryptography.MD5]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes("res://levels/$l.scn"))).Replace("-", "").ToLower()
    $view = "$root\.godot\editor\$l.scn-editstate-$md5.cfg"
    $at = @{ forest = @(135, 95, 170); town = @(132, 95, 170); institute = @(90, 70, 125); camp = @(24, 17, 40) }[$l]
    if ($at -and -not (Test-Path $view) -and (Test-Path "$root\.godot\editor")) {
        "[editor_states]`n`n3D={`n`"show_grid`": false,`n`"show_origin`": false,`n`"viewports`": [{`n`"distance`": $($at[2]).0,`n`"position`": Vector3($($at[0]), 0, $($at[1])),`n`"x_rotation`": 0.85,`n`"y_rotation`": -0.7854`n}]`n}`n" |
            Set-Content $view -Encoding utf8NoBOM -NoNewline
    }
}
$n = (Get-ChildItem "$root\models" -Recurse -File | Measure-Object Length -Sum)
$m = (Get-ChildItem "$root\levels" -Recurse -File | Measure-Object Length -Sum)
Write-Host ("写好了：models {0} 个文件 {1:0.0} MB，levels {2} 个文件 {3:0.0} MB" -f $n.Count, ($n.Sum / 1MB), $m.Count, ($m.Sum / 1MB))
exit 0
