param(
    [string]$Scenario = "smoke",
    [switch]$Import,
    [int]$Timeout = 150,
    [int]$Desktop = 1,  # 0-based virtual desktop index for the test window (1 = the user's "desktop 2"); -1 = leave it
    [string]$Extra = "",    # more engine arguments (tools/record_demo.py: --write-movie ... --fixed-fps 60)
    [string]$UserArgs = "", # more game arguments after "--" (e.g. --start=title)
    [string]$Name = "",     # run under another project name: own user:// folder and own copy (tools/cold_start.ps1)
    [string]$Set = "",      # "section/key=value;..." for the copy's project.godot (trying out engine settings)
    [switch]$Frozen,        # do not refresh the copy (a series of runs of one state while work on the project goes on)
    [switch]$AsGame,          # for fps measurements: Windows prefers the window in front, which a test window never is
    [switch]$Sound,           # let the test be heard; without it a test is silent (the user works next to it)
    [long]$Affinity = 0,    # processor mask, for fps measurements: Windows 10 puts a window that is not in front on the slow
                            # cores of a hybrid processor; 0xFFFF = the fast cores of the i7-12700K, like a game in front
    [string]$FilmRun = ""
)
# Runs an autotest scenario (windowed, needs GPU) and prints errors. Kills Godot after $Timeout seconds.
# The window starts off-screen and is moved to another virtual desktop so it never shows up on the user's desktop.
# It must not take the keyboard focus either, which takes two things:
# - Godot runs from a one-way copy of the project ($run) whose project.godot also says window/size/no_focus=true.
#   Such a window is shown without being activated and never asks for the foreground.
# - Godot is started through WMI: its parent is then the WMI host, which has no right to the foreground, unlike
#   anything started from the app the user is typing in (we are its descendants).
# Output goes to --log-file (no console). "FOCUS TAKEN" is printed if the test window ever became the active one.
$godot = $env:GREYPINE_GODOT
if (-not $godot) {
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
    $godot = if ($found) { $found } else { "D:\soft\Godot\Godot_v4.8-stable_win64\Godot_v4.8-stable_win64.exe" }
}   # 优先用 GREYPINE_GODOT；没设时自动找本机常见的 Godot 4.8 安装位置
$godotCon = $godot -replace '\.exe$', '_console.exe'
if ($godot -match '_console\.exe$') { $godotCon = $godot; $godot = $godot -replace '_console\.exe$', '.exe' }
if (-not (Test-Path $godotCon)) { $godotCon = $godot }
$root = Split-Path -Parent $PSScriptRoot
if ($Import) {
    # headless: no window at all
    & $godotCon --headless --path $root --import 2>&1 | Select-String -Pattern "ERROR|SCRIPT|error|Parse" | Select-Object -First 60
}
. "$PSScriptRoot\vdesk.ps1"
if (-not ("VDWin3" -as [type])) {
    Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class VDWin3 {
    [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint flags);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    public static uint PidOf(IntPtr h) { uint pid; GetWindowThreadProcessId(h, out pid); return pid; }
    [StructLayout(LayoutKind.Sequential)] struct LastInput { public uint size; public uint time; }
    [DllImport("user32.dll")] static extern bool GetLastInputInfo(ref LastInput p);
    public static double IdleSeconds() {       // since the user last touched keyboard or mouse
        var li = new LastInput(); li.size = (uint)Marshal.SizeOf(li);
        return GetLastInputInfo(ref li) ? unchecked((uint)Environment.TickCount - li.time) / 1000.0 : -1;
    }
}
"@
}
if (-not $env:TEMP -or -not (Test-Path $env:TEMP)) { throw "TEMP is not set" }   # robocopy /MIR below deletes extras in $run
$run = Join-Path $env:TEMP $(if ($FilmRun) { "greypine_film_d2" } elseif ($Name) { $Name } else { "greypine_run" })
foreach ($d in $(if ($Frozen) { @() } else { ".godot", "assets", "scenes", "scripts", "shaders", "models", "levels" })) {
    if (-not (Test-Path "$root\$d")) { continue }
    robocopy "$root\$d" "$run\$d" /MIR /R:1 /W:1 /NFL /NDL /NJH /NJS /NP | Out-Null
}
$cfg = [IO.File]::ReadAllText("$root\project.godot") -replace '(?m)^window/size/window_height_override=\d+', "`$0`nwindow/size/no_focus=true"
if ($Name) { $cfg = $cfg -replace '(?m)^config/name=.*$', "config/name=`"$Name`"" }
foreach ($one in $Set.Split(";")) {
    if ($one -notmatch '^([^/]+)/(.+?)=(.*)$') { continue }
    $sec = "[$($Matches[1])]"; $line = "$($Matches[2])=$($Matches[3])"; $old = '(?m)^' + [regex]::Escape($Matches[2]) + '=.*$'
    $cfg = if ($cfg -match $old) { $cfg -replace $old, $line }
        elseif ($cfg.Contains($sec)) { $cfg.Replace($sec, "$sec`n$line") } else { "$cfg`n$sec`n$line`n" }
}
if ($FilmRun -and $cfg -notmatch '(?m)^window/size/no_focus=true\s*$') {
    throw 'Movie recording requires no_focus in the test project'
}
[IO.File]::WriteAllText("$run\project.godot", $cfg)
$shots = (Join-Path $root "test_shots").Replace("\", "/")
# Safety net: the window the user is working in. If the test window still became the active one (Windows lets any
# process do that once the user has been idle for ForegroundLockTimeout, 200 s), the foreground is handed back.
$userFg = [VDWin3]::GetForegroundWindow()
if ($FilmRun) {
    if ($FilmRun -notmatch '^run[0-9]{3,}$' -or $Desktop -ne 1 -or [VDesk]::Count() -lt 2) { throw 'Desktop 2 is required for recording' }
    $log = Join-Path $shots "$FilmRun.log"
    $movie = Join-Path $root "demo/录制素材/$FilmRun.avi"
    if ((Test-Path -LiteralPath $log) -or (Test-Path -LiteralPath $movie)) { throw "Existing recording" }
    $Extra = "--fixed-fps 30 --write-movie `"$movie`""
} else {
    $log = Join-Path $env:TEMP "greypine_$Scenario.log"
    Remove-Item $log, "$log.err" -ErrorAction SilentlyContinue
}
$pos = if ($Desktop -ge 0) { "-6000,-6000" } else { "40,40" }
$mute = if ($Sound) { "" } else { "--audio-driver Dummy" }
$cmd = "`"$godot`" --path `"$run`" --position $pos --disable-vsync $mute --log-file `"$log`" $Extra -- --autotest=$Scenario `"--shots=$shots`" $UserArgs"
$r = Invoke-CimMethod -ClassName Win32_Process -MethodName Create -Arguments @{ CommandLine = $cmd; CurrentDirectory = $run }
$p = if ($r.ReturnValue -eq 0) { Get-Process -Id $r.ProcessId -ErrorAction SilentlyContinue } else { $null }
if (-not $p) {
    "SCRIPT ERROR: could not start Godot through WMI (Win32_Process.Create = $($r.ReturnValue))"
    "exit: -1"
    exit 1
}
$null = $p.Handle    # keep a handle open so the exit code can still be read after it ends
if ($Affinity -gt 0) { $p.ProcessorAffinity = [IntPtr]$Affinity }
if ($AsGame) { $p.PriorityClass = "AboveNormal" }
$h = [IntPtr]::Zero
$took = @()
$isFg = $false
$moved = $Desktop -lt 0
$sw = [Diagnostics.Stopwatch]::StartNew()
while (-not $p.HasExited -and $sw.Elapsed.TotalSeconds -lt $Timeout) {
    Start-Sleep -Milliseconds $(if ($moved) { 250 } else { 50 })
    $fg = [VDWin3]::GetForegroundWindow()
    if ($fg -ne [IntPtr]::Zero -and [VDWin3]::PidOf($fg) -eq $p.Id) {
        if (-not $isFg) {
            # Who did it? With the test's desktop on screen and a hand on the mouse a moment ago it was the user, who
            # wants to look at the test: leave it alone (handing back would throw them onto the other desktop).
            $idle = [VDWin3]::IdleSeconds()
            $on = try { [VDesk]::Current() } catch { -1 }
            $byUser = $moved -and $on -eq $Desktop -and $idle -ge 0 -and $idle -lt 1.5
            $what = "{0:0.0} s, {1:HH:mm:ss}, desktop {2} on screen, last input {3:0.0} s before" -f $sw.Elapsed.TotalSeconds, (Get-Date), ($on + 1), $idle
        }
        if ($byUser) {
            if (-not $isFg) { "note: the user opened the test window ($what)" }
        } else {
            $back = !$FilmRun -and ($userFg -ne [IntPtr]::Zero) -and [VDWin3]::SetForegroundWindow($userFg)
            if (-not $isFg) { $took += "$what, " + $(if ($back) { "handed back" } else { "could not hand back" }) }
        }
        $isFg = $true
    } else {
        $isFg = $false
        if ($fg -ne [IntPtr]::Zero) { $userFg = $fg }
    }
    if ($h -eq [IntPtr]::Zero) {
        $p.Refresh()
        $h = $p.MainWindowHandle
    }
    if ($h -eq [IntPtr]::Zero) { continue }
    if (-not $moved) {
        try { $res = [VDesk]::MoveToDesktop($h, $Desktop) } catch { $res = "error: $_" }
        if ($res -eq "ok") {
            if ($FilmRun) { "Movie $FilmRun moved to desktop 2, active desktop $([VDesk]::Current()+1)" }
            # SWP_NOSIZE|SWP_NOZORDER|SWP_NOACTIVATE
            [VDWin3]::SetWindowPos($h, [IntPtr]::Zero, 40, 40, 0, 0, 0x0001 -bor 0x0004 -bor 0x0010) | Out-Null
        } else {
            "vdesk: $res (window stays off-screen)"
        }
        $moved = $true
    }
}
if (-not $p.HasExited) {
    Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue
    "KILLED after $Timeout s (hang)"
}
$p.WaitForExit()
if ($took.Count -gt 0) { "FOCUS TAKEN: the test window became the active window at " + ($took -join "; ") }
Get-Content $log -Encoding UTF8 -ErrorAction SilentlyContinue | Select-String -Pattern "ERROR|SCRIPT ERROR|Parse Error|at: |autotest|WARNING: res" |
    Where-Object { $_ -notmatch "WASAPI|wasapi|audio" } | Select-Object -First 80
"exit: $($p.ExitCode)"

if ($p.ExitCode -ne 0) { exit $p.ExitCode }
if (!(Test-Path -LiteralPath $log) -or $took.Count -gt 0) { exit 1 }
if (Select-String -LiteralPath $log -Pattern 'SCRIPT ERROR|SHADER ERROR|Parse Error|TIMEOUT|\] FAIL|CrashHandler' -Quiet) { exit 1 }
exit 0
