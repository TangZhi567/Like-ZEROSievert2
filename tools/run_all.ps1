# Runs all regression scenarios and prints a summary line for each.
$names = @("raid_basic", "inventory", "hub", "loop", "combat", "hounds", "title", "pois", "weather", "economy", "mods", "hub_base", "events", "rad", "intro", "wear", "flare", "deserters", "grenade", "endscreen", "melee", "nightfall", "torches", "crows", "sniper", "railyard", "impacts", "walls", "quality",
    "guns", "mutants", "bosses", "town_ops", "townmap", "places", "story_a", "story_b", "side_work", "hub_oldsave", "quest_parts", "level_move")
$names += @("hub_melee_gear", "hub_attack", "melee_tools", "npc_affinity", "outskirts_route", "camp_relief", "window_close", "aim_edge", "cam_zoom", "melee_modes", "melee_charge", "ads_stance", "impact_rules", "aim_surface", "dummy_break", "auto_reload")
$failed = 0
foreach ($n in $names) {
    $r = & "$PSScriptRoot\run_test.ps1" -Scenario $n -Timeout 170 -Name greypine_regression
    $code = $LASTEXITCODE
    $bad = @($r | Select-String "KILLED") + @(Get-Content "$env:TEMP\greypine_$n.log" -ErrorAction SilentlyContinue | Select-String "SCRIPT ERROR|SHADER ERROR|Parse Error|TIMEOUT|\] FAIL")
    $last = (Get-Content "$PSScriptRoot\..\test_shots\${n}_log.txt" -ErrorAction SilentlyContinue | Select-Object -Last 1)
    $focus = if ($r | Select-String "FOCUS TAKEN") { " [FOCUS TAKEN]" } else { "" }
    if ($code -ne 0 -or $bad -or $r -notcontains 'exit: 0') { $failed++; "FAIL $n$focus exit=$code"; $bad | Select-Object -First 6 } else { "ok   $n$focus :: $last" }
}
"$failed failed out of $($names.Count)"
if ($failed) { exit 1 }
