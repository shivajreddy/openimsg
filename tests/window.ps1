param([string]$Screenshot, [switch]$Setup, [string]$MockUrl, [switch]$BlueBubbles, [switch]$Unconfirmed, [switch]$Direct, [int]$Width = 1024)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
if (!('OpenImsgWindow' -as [type])) {
    Add-Type @'
using System;
using System.Runtime.InteropServices;
public class OpenImsgWindow {
    [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr hwnd, IntPtr dc, uint flags);
    [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr hwnd, [Out] int[] rect);
    [DllImport("user32.dll")] public static extern IntPtr GetDlgItem(IntPtr hwnd, int id);
    [DllImport("user32.dll", CharSet=CharSet.Unicode, EntryPoint="SendMessageW")] public static extern IntPtr SetText(IntPtr hwnd, int msg, IntPtr wp, string text);
    [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr hwnd, IntPtr other, int x, int y, int width, int height, uint flags);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern IntPtr SendMessage(IntPtr hwnd, int msg, IntPtr wp, IntPtr lp);
    [DllImport("user32.dll")] public static extern bool PostMessageW(IntPtr hwnd, int msg, IntPtr wp, IntPtr lp);
    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr hwnd);
    [DllImport("user32.dll")] public static extern bool IsWindowEnabled(IntPtr hwnd);
    [DllImport("user32.dll", CharSet=CharSet.Unicode, EntryPoint="SendMessageW")] public static extern IntPtr GetText(IntPtr hwnd, int msg, IntPtr wp, System.Text.StringBuilder text);
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr hwnd, [Out] int[] rect);
    [DllImport("user32.dll")] public static extern int GetWindowLongW(IntPtr hwnd, int index);
    [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr hwnd);
    [DllImport("user32.dll")] public static extern IntPtr SetThreadDpiAwarenessContext(IntPtr context);
    [StructLayout(LayoutKind.Sequential)] struct Gui { public int Size, Flags; public IntPtr Active, Focus, Capture, Menu, Move, Caret; public int L, T, R, B; }
    [DllImport("user32.dll")] static extern bool GetGUIThreadInfo(uint thread, ref Gui info);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr hwnd, IntPtr process);
    public static IntPtr Focus(IntPtr hwnd) {
        var info = new Gui(); info.Size = Marshal.SizeOf(info);
        GetGUIThreadInfo(GetWindowThreadProcessId(hwnd, IntPtr.Zero), ref info);
        return info.Focus;
    }
}
'@
}
function Wait-Until([scriptblock]$condition, [string]$description) {
    $timeout = [Diagnostics.Stopwatch]::StartNew()
    while (!(& $condition)) {
        if ($app.HasExited) { throw "Client exited with $($app.ExitCode) during $description" }
        if ($timeout.ElapsedMilliseconds -gt 12000) { throw "Timed out during $description" }
        Start-Sleep -Milliseconds 10
        $app.Refresh()
    }
}
function Control([int]$id) { [OpenImsgWindow]::GetDlgItem($window, $id) }
function Click([int]$id) { $null = [OpenImsgWindow]::SendMessage((Control $id), 0xf5, 0, 0) }
function Set-Field([int]$id, [string]$text) {
    if (![OpenImsgWindow]::SetText((Control $id), 12, 0, $text)) { throw "Could not set field $id" }
}
function Text-Length([int]$id) { [OpenImsgWindow]::SendMessage((Control $id), 14, 0, 0).ToInt32() }
function Press([int]$button) { foreach ($msg in 0xa1, 0xa2) { $null = [OpenImsgWindow]::SendMessage($window, $msg, $button, 0) } }
# Negative x counts from the right edge.
function Hit-Test([int]$x, [int]$y) {
    $dpi = [OpenImsgWindow]::SetThreadDpiAwarenessContext(-5)
    $r = [int[]]::new(4)
    $null = [OpenImsgWindow]::GetWindowRect($window, $r)
    $null = [OpenImsgWindow]::SetThreadDpiAwarenessContext($dpi)
    $edge = if ($x -lt 0) { $r[2] } else { $r[0] }
    [OpenImsgWindow]::SendMessage($window, 0x84, 0, (($r[1] + $y) -shl 16) -bor (($edge + $x) -band 0xffff)).ToInt32()
}
# The client draws its own title bar. Check what Windows relies on to drag, resize, minimize and restore it.
function Test-Frame {
    if ([OpenImsgWindow]::GetWindowLongW($window, -16) -band 0x10000) { throw 'Unexpected maximize button' }
    foreach ($spot in @('caption', 200, 20, 2), @('top edge', 200, 2, 12), @('left edge', 2, 300, 10), @('content', 200, 100, 1),
        @('minimize', -77, 20, 8), @('close', -31, 20, 20)) {
        # Ask again if a window manager moved the window in the meantime.
        Wait-Until { (Hit-Test $spot[1] $spot[2]) -eq $spot[3] } "the $($spot[0]) hit test"
    }
    Wait-Until { [OpenImsgWindow]::Focus($window) -ne 0 } 'initial focus'
    $field = [OpenImsgWindow]::Focus($window)
    Press 8
    Wait-Until { [OpenImsgWindow]::IsIconic($window) } 'minimize'
    Start-Sleep -Milliseconds 500 # A tiling window manager is still moving the focus to another window.
    $null = [OpenImsgWindow]::SendMessage($window, 0x112, 0xf120, 0)
    Wait-Until { ![OpenImsgWindow]::IsIconic($window) -and [OpenImsgWindow]::Focus($window) -eq $field } 'restore with the same field focused'
}
if ($MockUrl -and $MockUrl -notmatch '^http://127\.0\.0\.1:[0-9]+$') { throw "Only a local fixture is allowed" }
if ($Direct -and $MockUrl) { throw 'Direct preview only uses the packaged test store' }
$argsForApp = if (!$Setup -and !$MockUrl -and !$Direct) { '--demo' } else { '--setup' }
$watch = [Diagnostics.Stopwatch]::StartNew()
$exe = Get-Item "$PSScriptRoot\..\dist\openimsg.exe"
if ($exe.VersionInfo.ProductName -cne 'openimsg') { throw 'Missing openimsg product metadata' }
$app = Start-Process $exe.FullName -ArgumentList $argsForApp -PassThru
try {
    Wait-Until { $app.MainWindowHandle -ne 0 } 'launch'
    $window = $app.MainWindowHandle
    $null = $app.WaitForInputIdle(3000)
    $ready = $watch.ElapsedMilliseconds
    if ($app.MainWindowTitle -cne 'openimsg') { throw 'Unexpected window title' }
    foreach ($size in 0,1) {
        if ([OpenImsgWindow]::SendMessage($window, 0x7f, $size, 0) -eq [IntPtr]::Zero) { throw 'Missing window icon' }
    }
    $null = [OpenImsgWindow]::SetWindowPos($window, 0, 0, 0, $Width, 714, 0x16)
    if (!$MockUrl) { Test-Frame }
    if ($Direct) {
        Set-Field 4 'discard-this-fixture-secret'
        Click 14
        Wait-Until { ![OpenImsgWindow]::IsWindowVisible((Control 4)) -and (Text-Length 4) -eq 0 } 'direct mode'
        if (!$Setup) {
            $sync = [Diagnostics.Stopwatch]::StartNew()
            Click 6
        }
    }
    if ($MockUrl) {
        if (!$BlueBubbles) { Click 2 }
        Wait-Until { $BlueBubbles -or (Text-Length 3) -gt 0 } 'server switch'
        Set-Field 3 $MockUrl
        Set-Field 4 'local-fixture-credential-0123456789'
        $sync = [Diagnostics.Stopwatch]::StartNew()
        Click 5
    }
    if (!$Setup) {
        $expected = if ($MockUrl) { 80 } elseif ($Direct) { 2 } else { 6 }
        Wait-Until { [OpenImsgWindow]::IsWindowVisible((Control 9)) -and [OpenImsgWindow]::SendMessage((Control 8), 0x18b, 0, 0).ToInt32() -eq $expected } 'inbox'
    }
    if ($Screenshot) {
        $r = [int[]]::new(4)
        $null = [OpenImsgWindow]::GetClientRect($window, $r)
        $bmp = [Drawing.Bitmap]::new($r[2], $r[3])
        $g = [Drawing.Graphics]::FromImage($bmp)
        $dc = $g.GetHdc()
        try {
            if (![OpenImsgWindow]::PrintWindow($window, $dc, 3)) { throw 'Capture failed' }
        } finally { $g.ReleaseHdc($dc) }
        $bmp.Save($Screenshot, [Drawing.Imaging.ImageFormat]::Png)
        $g.Dispose()
        $bmp.Dispose()
    }
    if (!$Setup) {
        $null = [OpenImsgWindow]::PostMessageW($window, 256, 117, 0)
        Wait-Until { [OpenImsgWindow]::IsWindowVisible((Control 13)) -and (Text-Length 13) -gt 0 } 'read history'
        if ($MockUrl -or $Direct) { $sync.Stop() }
        if ($Direct) {
            if ([OpenImsgWindow]::IsWindowEnabled((Control 10)) -or [OpenImsgWindow]::IsWindowEnabled((Control 9))) { throw 'Preview allows sending' }
            $content = [Text.StringBuilder]::new(1024)
            $null = [OpenImsgWindow]::GetText((Control 13), 13, $content.Capacity, $content)
            if ($content.ToString() -notmatch '(?s)You.*coffee.*trailhead! 👋') { throw 'Unexpected imsg transcript' }
            $driver = Get-Process -Name openimsg-direct | Where-Object { $_.Parent.Id -eq $app.Id }
            if (!$driver) { throw 'Expected a local imsg helper' }
            $driverWorkingSet = [Math]::Round($driver.WorkingSet64/1MB,2)
            $driverPrivate = [Math]::Round($driver.PrivateMemorySize64/1MB,2)
        }
        if (!$Unconfirmed) {
            $null = [OpenImsgWindow]::PostMessageW($window, 256, 117, 0)
            Wait-Until { ![OpenImsgWindow]::IsWindowVisible((Control 13)) } 'return to bubbles'
        }
        if ([OpenImsgWindow]::IsWindowVisible((Control 7))) {
            Set-Field 7 'Dinner'
            Wait-Until { [OpenImsgWindow]::SendMessage((Control 8), 0x18b, 0, 0).ToInt32() -eq 1 } 'filter'
            Set-Field 7 ''
            Wait-Until { [OpenImsgWindow]::SendMessage((Control 8), 0x18b, 0, 0).ToInt32() -eq $expected } 'clear filter'
        }
    }
    if (!$Setup -and !$Direct) {
        $draft = "Test `"openimsg`" & café 👋"
        Set-Field 9 $draft
        if ((Text-Length 9) -ne $draft.Length) { throw 'Draft did not reach the edit control' }
        $send = [Diagnostics.Stopwatch]::StartNew()
        Click 10
        if ($Unconfirmed) {
            Wait-Until { (Text-Length 13) -in 1..100 } 'history refresh after unconfirmed send'
            if ((Text-Length 9) -ne $draft.Length) { throw 'Lost draft after unconfirmed send' }
        } else {
            Wait-Until { (Text-Length 9) -eq 0 } 'send'
        }
        $send.Stop()
    }
    $app.Refresh()
    $metrics = [ordered]@{
        InputIdleMs = $ready
        LoadHistoryMs = $sync.ElapsedMilliseconds
        SendMs = $send.ElapsedMilliseconds
        WorkingSetMiB = [Math]::Round($app.WorkingSet64/1MB,2)
        PrivateMiB = [Math]::Round($app.PrivateMemorySize64/1MB,2)
    }
    if ($Direct -and !$Setup) {
        $metrics.DriverWorkingSetMiB = $driverWorkingSet
        $metrics.DriverPrivateMiB = $driverPrivate
        if (![OpenImsgWindow]::IsWindowVisible((Control 12))) { Click 11 }
        Wait-Until { [OpenImsgWindow]::IsWindowVisible((Control 12)) } 'show chat list'
        Click 12
        Wait-Until { [OpenImsgWindow]::IsWindowVisible((Control 14)) -and $driver.HasExited } 'close imsg helper'
        Click 1
        Wait-Until { [OpenImsgWindow]::IsWindowVisible((Control 4)) } 'return to BlueBubbles'
    }
    [pscustomobject]$metrics
    Press 20
    if (!$app.WaitForExit(4000)) { throw 'The close button did not close the client' }
} finally {
    if (!$app.HasExited) { $app.Kill() }
}
if ($app.ExitCode -ne 0) { throw "Client exited with $($app.ExitCode)" }
