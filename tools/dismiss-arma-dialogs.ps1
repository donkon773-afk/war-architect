# Presses OK on the Windows message boxes of one Arma process and prints what each box said.
#
# The big mod build makes a headless client open native "Arma 3" warning boxes while it starts
# (config errors of third-party mods). A box blocks the process before its main menu exists, so no -connect
# and no -init script runs until someone presses OK. Nobody sees the boxes of a headless client.
#
# Watches only the given process id, only dialog windows (class #32770), and stops after -Seconds
# or when the process exits.
param(
    [Parameter(Mandatory = $true)][int]$ProcessId,
    [int]$Seconds = 900
)

Add-Type @"
using System;
using System.Text;
using System.Collections.Generic;
using System.Runtime.InteropServices;
public class ArmaDialogs {
    public delegate bool EnumProc(IntPtr hwnd, IntPtr lparam);
    [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc proc, IntPtr lparam);
    [DllImport("user32.dll")] static extern bool EnumChildWindows(IntPtr parent, EnumProc proc, IntPtr lparam);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr hwnd, out uint pid);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr hwnd, StringBuilder text, int max);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr hwnd, StringBuilder text, int max);
    [DllImport("user32.dll")] static extern bool PostMessage(IntPtr hwnd, uint msg, IntPtr wparam, IntPtr lparam);

    static string Text(IntPtr hwnd) { var s = new StringBuilder(2048); GetWindowText(hwnd, s, 2048); return s.ToString(); }
    static string Class(IntPtr hwnd) { var s = new StringBuilder(256); GetClassName(hwnd, s, 256); return s.ToString(); }

    // Dialog windows of the process, each with the text of its labels.
    public static List<KeyValuePair<IntPtr, string>> Find(uint processId) {
        var found = new List<KeyValuePair<IntPtr, string>>();
        EnumWindows((hwnd, l) => {
            uint pid; GetWindowThreadProcessId(hwnd, out pid);
            if (pid == processId && Class(hwnd) == "#32770") {
                var parts = new List<string>();
                EnumChildWindows(hwnd, (child, l2) => { if (Class(child) == "Static") { var t = Text(child); if (t.Length > 0) parts.Add(t); } return true; }, IntPtr.Zero);
                found.Add(new KeyValuePair<IntPtr, string>(hwnd, Text(hwnd) + ": " + String.Join(" ", parts)));
            }
            return true;
        }, IntPtr.Zero);
        return found;
    }

    // WM_COMMAND with IDOK: the same as a click on the OK button.
    public static void PressOk(IntPtr hwnd) { PostMessage(hwnd, 0x0111, (IntPtr)1, IntPtr.Zero); }
}
"@

$deadline = (Get-Date).AddSeconds($Seconds)
$count = 0
while ((Get-Date) -lt $deadline) {
    if (-not (Get-Process -Id $ProcessId -ErrorAction SilentlyContinue)) { break }
    foreach ($dialog in [ArmaDialogs]::Find([uint32]$ProcessId)) {
        $count++
        $text = ($dialog.Value -replace '\s+', ' ')
        if ($text.Length -gt 300) { $text = $text.Substring(0, 300) }
        Write-Output ("dialog {0}: {1}" -f $count, $text)
        [ArmaDialogs]::PressOk($dialog.Key)
    }
    Start-Sleep -Milliseconds 700
}
Write-Output ("dialogs closed: {0}" -f $count)
