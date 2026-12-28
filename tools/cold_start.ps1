param(
    [int]$Times = 15,
    [string[]]$Scenarios = @("title", "impacts"),
    [int]$Timeout = 120,
    [string]$Extra = "--resolution 1920x1080",
    [string]$Set = ""      # one more line for the copy's project.godot, "section/key=value" (trying out engine settings)
)
# Starts the game many times the way somebody does who has never started it: with an empty shader cache, so every shader
# is compiled. Runs from a copy of its own with another project name, so the user's saves and caches are not touched.
# Windows go to virtual desktop 2 and never take the focus (see run_test.ps1, which does the launching).
$root = Split-Path -Parent $PSScriptRoot
$user = Join-Path $env:APPDATA "Godot\app_userdata\greypine_cold"
function Clear-Cache {        # a file may still be held for a moment by the virus scanner
    for ($n = 0; (Test-Path $user) -and $n -lt 20; $n++) {
        try { Remove-Item $user -Recurse -Force -Confirm:$false -ErrorAction Stop } catch { Start-Sleep -Milliseconds 500 }
    }
    if (Test-Path $user) { "   the old shader cache could not be removed, this start is not a cold one" }
}
$Scenarios = @($Scenarios | ForEach-Object { $_ -split "," })       # -File hands "a,b" over as one word
$bad = 0
for ($i = 1; $i -le $Times; $i++) {
    Clear-Cache
    $sc = $Scenarios[($i - 1) % $Scenarios.Count]
    $t = [Diagnostics.Stopwatch]::StartNew()
    $r = & "$PSScriptRoot\run_test.ps1" -Scenario $sc -Timeout $Timeout -Extra $Extra -Name "greypine_cold" -Set $Set -Frozen:($i -gt 1)
    $code = ($r | Select-String "^exit: " | Select-Object -Last 1).Line
    $n = @(Get-ChildItem "$user\shader_cache" -Recurse -File -ErrorAction SilentlyContinue).Count
    "{0,2} {1,-10} {2}  {3:0.0} s  {4} shaders compiled{5}" -f $i, $sc, $code, $t.Elapsed.TotalSeconds, $n, $(if ($r | Select-String "FOCUS TAKEN") { "  [FOCUS TAKEN]" } else { "" })
    if ($code -ne "exit: 0") { $bad++; $r | Select-String "ERROR|KILLED" | Select-Object -First 5 }
}
Clear-Cache
"$Times cold starts, $bad failed"
