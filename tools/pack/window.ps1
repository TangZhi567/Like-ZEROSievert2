# Runs an exported game in a real window without getting in the user's way. Dot-source it, then call Invoke-PackedGame.
# Same rules as tools/run_test.ps1:
# - started through WMI (its parent has no right to the foreground), so the window cannot pull the keyboard focus over;
#   the pack must also have window/size/no_focus=true (test pack: in its project settings, the real one: override.cfg
#   next to a COPY of the exe);
# - the window starts off-screen and is moved to virtual desktop 2 (tools/vdesk.ps1);
# - silent (--audio-driver Dummy).
# On top of that APPDATA of the process points to a folder of its own: the real pack has the player's project name, so without
# it a test would read and overwrite his save.
. (Join-Path (Split-Path -Parent $PSScriptRoot) "vdesk.ps1")

if (-not ("PackWin" -as [type])) {
    Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class PackWin {
    [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint flags);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr h, IntPtr dc, uint flags);
    [DllImport("user32.dll")] public static extern bool PostMessageW(IntPtr h, uint msg, IntPtr w, IntPtr l);
    [DllImport("user32.dll")] public static extern IntPtr SendMessageW(IntPtr h, uint msg, IntPtr w, IntPtr l);
    [DllImport("user32.dll")] static extern uint MapVirtualKeyW(uint code, uint type);
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
    [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr h, out RECT r);
    public static uint PidOf(IntPtr h) { uint pid; GetWindowThreadProcessId(h, out pid); return pid; }
    [StructLayout(LayoutKind.Sequential)] struct LastInput { public uint size; public uint time; }
    [DllImport("user32.dll")] static extern bool GetLastInputInfo(ref LastInput p);
    public static double IdleSeconds() {
        LastInput li = new LastInput(); li.size = (uint)Marshal.SizeOf(li);
        return GetLastInputInfo(ref li) ? unchecked((uint)Environment.TickCount - li.time) / 1000.0 : -1;
    }
    // Keys and clicks for a window that does not have (and must not get) the focus.
    public static void Key(IntPtr h, int vk, bool down) {
        long scan = MapVirtualKeyW((uint)vk, 0);
        long l = 1 | (scan << 16);
        if (!down) l |= 0xC0000000L;
        PostMessageW(h, down ? 0x100u : 0x101u, (IntPtr)vk, (IntPtr)l);
    }
    public static void Mouse(IntPtr h, uint msg, int x, int y, int buttons) {
        PostMessageW(h, msg, (IntPtr)buttons, (IntPtr)((y << 16) | (x & 0xFFFF)));
    }
}
"@
}

# A window of another process, also when it lies on a desktop that is not on screen.
function Save-WindowPicture([IntPtr]$Window, [string]$Path) {
    Add-Type -AssemblyName System.Drawing
    $r = New-Object PackWin+RECT
    [PackWin]::GetClientRect($Window, [ref]$r) | Out-Null
    if ($r.Right -le 0) { return $false }
    $bmp = New-Object System.Drawing.Bitmap $r.Right, $r.Bottom, ([System.Drawing.Imaging.PixelFormat]::Format32bppRgb)      # no alpha: PrintWindow leaves 0 there for black
    $g =[System.Drawing.Graphics]::FromImage($bmp)
    $dc = $g.GetHdc()
    $ok = [PackWin]::PrintWindow($Window, $dc, 3)      # PW_CLIENTONLY | PW_RENDERFULLCONTENT
    $g.ReleaseHdc($dc); $g.Dispose()
    $bmp.Save($Path, [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
    return $ok
}

function Send-Key([IntPtr]$Window, [int]$Vk, [int]$HoldMs = 60) {
    [PackWin]::Key($Window, $Vk, $true); Start-Sleep -Milliseconds $HoldMs; [PackWin]::Key($Window, $Vk, $false)
}

function Send-Click([IntPtr]$Window, [int]$X, [int]$Y) {
    [PackWin]::Mouse($Window, 0x200, $X, $Y, 0); Start-Sleep -Milliseconds 120
    [PackWin]::Mouse($Window, 0x201, $X, $Y, 1); Start-Sleep -Milliseconds 60
    [PackWin]::Mouse($Window, 0x202, $X, $Y, 0)
}

# Starts $Exe, waits for its end (or $Timeout) and returns @{ exit; seconds; window; focus; notes }.
# $Steps: list of @{ after = seconds since the step before (the first one: since the window is there); do = { param($window) ... } }
function Invoke-PackedGame {
    param(
        [Parameter(Mandatory)][string]$Exe,
        [Parameter(Mandatory)][string]$AppData,      # APPDATA of the game, never the user's own
        [Parameter(Mandatory)][string]$Log,
        [string]$EngineArgs = "",
        [string]$UserArgs = "",
        [int]$Timeout = 150,
        [int]$Desktop = 1,                           # 0-based: 1 = "desktop 2"
        [switch]$LowPriority,                        # for long series: leaves the processor to the user
        [array]$Steps = @()
    )
    if ($Desktop -lt 0 -or $Desktop -ge [VDesk]::Count()) {
        throw "Test desktop $($Desktop + 1) unavailable. Game was not launched."
    }
    $AppData = [IO.Path]::GetFullPath($AppData)
    $own = [IO.Path]::GetFullPath([Environment]::GetFolderPath("ApplicationData")).TrimEnd("\")
    if ($AppData.TrimEnd("\") -eq $own -or $AppData.StartsWith("$own\")) { throw "APPDATA of a test must not be the user's own: $AppData" }
    New-Item -ItemType Directory -Force $AppData, (Split-Path -Parent $Log) | Out-Null
    Remove-Item $Log -ErrorAction SilentlyContinue
    $notes = @()
    $vars = [Environment]::GetEnvironmentVariables()
    $vars["APPDATA"] = $AppData
    $block = [string[]]@($vars.Keys | Sort-Object | ForEach-Object { "$_=$($vars[$_])" })
    $si = New-CimInstance -ClassName Win32_ProcessStartup -ClientOnly -Property @{ EnvironmentVariables = $block }
    $cmd = "`"$Exe`" --position -6000,-6000 --audio-driver Dummy --log-file `"$Log`" $EngineArgs"
    if ($UserArgs) { $cmd += " -- $UserArgs" }
    $userFg = [PackWin]::GetForegroundWindow()
    $r = Invoke-CimMethod -ClassName Win32_Process -MethodName Create -Arguments @{
        CommandLine = $cmd; CurrentDirectory = (Split-Path -Parent $Exe); ProcessStartupInformation = $si }
    $p = if ($r.ReturnValue -eq 0) { Get-Process -Id $r.ProcessId -ErrorAction SilentlyContinue } else { $null }
    if (-not $p) { return @{ exit = -1; seconds = 0; window = $false; focus = @(); notes = @("could not start (Win32_Process.Create = $($r.ReturnValue))") } }
    $null = $p.Handle        # so that the exit code can be read later
    if ($LowPriority) { try { $p.PriorityClass = "BelowNormal" } catch { } }
    $h = [IntPtr]::Zero; $moved = $false; $isFg = $false; $took = @(); $next = 0; $since = 0.0; $seen = 0.0
    $sw = [Diagnostics.Stopwatch]::StartNew()
    while (-not $p.HasExited -and $sw.Elapsed.TotalSeconds -lt $Timeout) {
        Start-Sleep -Milliseconds $(if ($moved) { 100 } else { 30 })
        $fg = [PackWin]::GetForegroundWindow()
        if ($fg -ne [IntPtr]::Zero -and [PackWin]::PidOf($fg) -eq $p.Id) {
            if (-not $isFg) {
                $on = try { [VDesk]::Current() } catch { -1 }
                $idle = [PackWin]::IdleSeconds()
                $byUser = $moved -and $on -eq $Desktop -and $idle -ge 0 -and $idle -lt 1.5
                if ($byUser) { $notes += "the user looked at the window at {0:0.0} s" -f $sw.Elapsed.TotalSeconds }
            }
            if (-not $byUser) {
                $back = ($userFg -ne [IntPtr]::Zero) -and [PackWin]::SetForegroundWindow($userFg)
                if (-not $isFg) { $took += "{0:0.0} s (handed back: {1})" -f $sw.Elapsed.TotalSeconds, $back }
            }
            $isFg = $true
        } else {
            $isFg = $false
            if ($fg -ne [IntPtr]::Zero) { $userFg = $fg }
        }
        if ($h -eq [IntPtr]::Zero) { $p.Refresh(); $h = $p.MainWindowHandle; if ($h -eq [IntPtr]::Zero) { continue } }
        if (-not $moved) {
            $seen = $sw.Elapsed.TotalSeconds; $since = $seen
            $res = try { [VDesk]::MoveToDesktop($h, $Desktop) } catch { "error: $_" }
            if ($res -eq "ok") {                     # SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE
                [PackWin]::SetWindowPos($h, [IntPtr]::Zero, 40, 40, 0, 0, 0x15) | Out-Null
            } else { $notes += "vdesk: $res (the window stays off-screen)" }
            $moved = $true
        }
        if ($next -lt $Steps.Count -and $sw.Elapsed.TotalSeconds - $since -ge [double]$Steps[$next].after) {
            try { & $Steps[$next].do $h | ForEach-Object { $notes += "$_" } } catch { $notes += "step $next failed: $_" }
            $next++; $since = $sw.Elapsed.TotalSeconds
        }
    }
    if (-not $p.HasExited) {
        Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue      # started by us a moment ago
        $notes += "killed after $Timeout s"
    }
    $p.WaitForExit()
    if ($next -lt $Steps.Count) { $notes += "only $next of $($Steps.Count) steps were done" }
    return @{ exit = $p.ExitCode; seconds = [math]::Round($sw.Elapsed.TotalSeconds, 1); window = $moved; windowAt = [math]::Round($seen, 1); focus = $took; notes = $notes }
}
