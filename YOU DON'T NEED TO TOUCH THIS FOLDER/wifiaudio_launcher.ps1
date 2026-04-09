$scriptDir  = Split-Path -Parent $MyInvocation.MyCommand.Path
$configFile = Join-Path $scriptDir "wifiaudio_last_device.txt"
$exePath    = Join-Path $scriptDir "wifiaudio_tray_icon_v1.1.exe"

Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
using System.Text;
using System.Collections.Generic;

public class Win32 {

    // Window/process helpers
    [DllImport("user32.dll")]
    public static extern bool EnumWindows(EnumWinProc lpEnumFunc, IntPtr lParam);
    public delegate bool EnumWinProc(IntPtr hwnd, IntPtr lParam);

    [DllImport("user32.dll")]
    public static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint lpdwProcessId);

    [DllImport("user32.dll")]
    public static extern bool IsWindowVisible(IntPtr hWnd);

    // Child window enumeration
    public delegate bool EnumChildProc(IntPtr hwnd, IntPtr lParam);

    [DllImport("user32.dll")]
    private static extern bool EnumChildWindows(IntPtr hWndParent, EnumChildProc lpEnumFunc, IntPtr lParam);

    private static bool CollectChild(IntPtr hwnd, IntPtr lParam) {
        GCHandle gch = GCHandle.FromIntPtr(lParam);
        List<IntPtr> list = gch.Target as List<IntPtr>;
        if (list != null) list.Add(hwnd);
        return true;
    }

    public static List<IntPtr> GetChildWindows(IntPtr parent) {
        var list = new List<IntPtr>();
        var gch  = GCHandle.Alloc(list);
        try   { EnumChildWindows(parent, CollectChild, GCHandle.ToIntPtr(gch)); }
        finally { gch.Free(); }
        return list;
    }

    // Find a visible top-level window belonging to a given process
    private static uint _targetPid;
    private static IntPtr _foundHwnd;
    private static bool FindMainWindowProc(IntPtr hwnd, IntPtr lParam) {
        uint wpid = 0;
        GetWindowThreadProcessId(hwnd, out wpid);
        if (wpid == _targetPid && IsWindowVisible(hwnd)) {
            var sb = new StringBuilder(256);
            GetWindowText(hwnd, sb, 256);
            if (sb.Length > 0) { _foundHwnd = hwnd; return false; }
        }
        return true;
    }
    public static IntPtr FindMainWindow(uint pid) {
        _targetPid = pid;
        _foundHwnd = IntPtr.Zero;
        EnumWindows(FindMainWindowProc, IntPtr.Zero);
        return _foundHwnd;
    }

    // Text helpers
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern int GetWindowText(IntPtr hWnd, StringBuilder sb, int n);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern int GetClassName(IntPtr hWnd, StringBuilder sb, int n);

    public static string GetText(IntPtr hwnd) {
        var sb = new StringBuilder(512);
        GetWindowText(hwnd, sb, sb.Capacity);
        return sb.ToString();
    }
    public static string GetClass(IntPtr hwnd) {
        var sb = new StringBuilder(256);
        GetClassName(hwnd, sb, sb.Capacity);
        return sb.ToString();
    }

    // SendMessage overloads
    [DllImport("user32.dll", EntryPoint = "SendMessageW")]
    public static extern IntPtr SendMessage(IntPtr hWnd, uint Msg, IntPtr wParam, IntPtr lParam);

    [DllImport("user32.dll", EntryPoint = "SendMessageW", CharSet = CharSet.Unicode)]
    public static extern IntPtr SendMessageSB(IntPtr hWnd, uint Msg, IntPtr wParam, StringBuilder lParam);

    [DllImport("user32.dll", EntryPoint = "SendMessageW", CharSet = CharSet.Unicode)]
    public static extern IntPtr SendMessageStr(IntPtr hWnd, uint Msg, IntPtr wParam, string lParam);

    [DllImport("user32.dll")]
    public static extern int GetDlgCtrlID(IntPtr hWnd);

    // Message constants
    public const uint BM_CLICK           = 0x00F5;
    public const uint CB_GETCOUNT        = 0x0146;
    public const uint CB_GETLBTEXTLEN    = 0x0149;
    public const uint CB_GETLBTEXT       = 0x0148;
    public const uint CB_SETCURSEL       = 0x014E;
    public const uint CB_FINDSTRINGEXACT = 0x0158;
    public const uint WM_COMMAND         = 0x0111;
    public const int  CBN_SELCHANGE      = 1;

    public static string GetComboItem(IntPtr hwnd, int index) {
        IntPtr len = SendMessage(hwnd, CB_GETLBTEXTLEN, (IntPtr)index, IntPtr.Zero);
        if (len.ToInt32() <= 0) return "";
        var sb = new StringBuilder(len.ToInt32() + 2);
        SendMessageSB(hwnd, CB_GETLBTEXT, (IntPtr)index, sb);
        return sb.ToString();
    }
}
"@

# ── 1. Start the EXE ─────────────────────────────────────────────────────────
$proc = Start-Process -FilePath $exePath -PassThru

# ── 2. Wait for the main window (find by PID, not title) ─────────────────────
$mainWnd = [IntPtr]::Zero
for ($i = 0; $i -lt 20; $i++) {
    Start-Sleep -Milliseconds 500
    $mainWnd = [Win32]::FindMainWindow([UInt32]$proc.Id)
    if ($mainWnd -ne [IntPtr]::Zero) { break }
}
if ($mainWnd -eq [IntPtr]::Zero) { exit }

# Give the window a moment to finish drawing its controls
Start-Sleep -Milliseconds 800

# ── 3. Find controls ──────────────────────────────────────────────────────────
$children = [Win32]::GetChildWindows($mainWnd)

$autoDiscoverHwnd = [IntPtr]::Zero
$allCombos        = @()

foreach ($hwnd in $children) {
    $class = [Win32]::GetClass($hwnd)
    $text  = [Win32]::GetText($hwnd)

    if ($class -eq "Button" -and $text -eq "Auto Discover") {
        $autoDiscoverHwnd = $hwnd
    }
    if ($class -eq "ComboBox") {
        $allCombos += $hwnd
    }
}

if ($autoDiscoverHwnd -eq [IntPtr]::Zero) { exit }

# ── 4. Record ComboBox item counts BEFORE clicking ────────────────────────────
$initialCounts = @{}
foreach ($combo in $allCombos) {
    $initialCounts[$combo] = [Win32]::SendMessage(
        $combo, [Win32]::CB_GETCOUNT, [IntPtr]::Zero, [IntPtr]::Zero).ToInt32()
}

# ── 5. Click "Auto Discover" ──────────────────────────────────────────────────
[Win32]::SendMessage($autoDiscoverHwnd, [Win32]::BM_CLICK, [IntPtr]::Zero, [IntPtr]::Zero) | Out-Null

# ── 6. Wait for the device ComboBox to be populated ───────────────────────────
$deviceComboHwnd = [IntPtr]::Zero
for ($i = 0; $i -lt 16; $i++) {
    Start-Sleep -Milliseconds 500
    foreach ($combo in $allCombos) {
        $count = [Win32]::SendMessage(
            $combo, [Win32]::CB_GETCOUNT, [IntPtr]::Zero, [IntPtr]::Zero).ToInt32()
        if ($count -gt 0 -and $initialCounts[$combo] -eq 0) {
            $deviceComboHwnd = $combo
            break
        }
    }
    if ($deviceComboHwnd -ne [IntPtr]::Zero) { break }
}

# No device found within timeout — leave the app open for the user to interact manually
if ($deviceComboHwnd -eq [IntPtr]::Zero) { exit }

# ── 7. Select saved device (or first item) ────────────────────────────────────
$savedDevice   = if (Test-Path $configFile) { (Get-Content $configFile -Raw).Trim() } else { "" }
$selectedIndex = 0

if ($savedDevice -ne "") {
    $found = [Win32]::SendMessageStr(
        $deviceComboHwnd, [Win32]::CB_FINDSTRINGEXACT, [IntPtr](-1), $savedDevice).ToInt32()
    if ($found -ge 0) { $selectedIndex = $found }
}

[Win32]::SendMessage($deviceComboHwnd, [Win32]::CB_SETCURSEL,
    [IntPtr]$selectedIndex, [IntPtr]::Zero) | Out-Null

# Notify the app that the selection changed (triggers the connect logic)
$ctrlId = [Win32]::GetDlgCtrlID($deviceComboHwnd)
$wParam = [IntPtr](([Win32]::CBN_SELCHANGE -shl 16) -bor $ctrlId)
[Win32]::SendMessage($mainWnd, [Win32]::WM_COMMAND, $wParam,
    $deviceComboHwnd) | Out-Null

# ── 8. Persist the selected device name ──────────────────────────────────────
$selectedName = [Win32]::GetComboItem($deviceComboHwnd, $selectedIndex)
if ($selectedName -ne "") {
    Set-Content -Path $configFile -Value $selectedName -NoNewline
}
