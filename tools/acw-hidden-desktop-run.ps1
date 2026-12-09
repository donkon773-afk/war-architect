# ACW client QA: keep the game window shown on its PRIVATE desktop so rendering/initialization can progress.
# Never switches the input desktop; no user window or global input is controlled.
# Starts one program on a Windows desktop of its own that is never switched to, and waits for it.
# arma3server_x64.exe creates its console window visible whatever SW_HIDE says, so windowsHide alone puts a
# window on the user's screen. On this desktop nothing can be seen and no focus can be taken.
# Writes "PID=<process id>" as the first line. Inputs come from the environment: A38QA_EXE, A38QA_ARGS, A38QA_CWD.
$ErrorActionPreference = 'Stop'
Add-Type -TypeDefinition @'
using System;
using System.ComponentModel;
using System.Runtime.InteropServices;
using System.Text;

public static class ACWHiddenDesktop {
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    struct STARTUPINFO {
        public int cb; public string lpReserved; public string lpDesktop; public string lpTitle;
        public int dwX, dwY, dwXSize, dwYSize, dwXCountChars, dwYCountChars, dwFillAttribute, dwFlags;
        public short wShowWindow, cbReserved2;
        public IntPtr lpReserved2, hStdInput, hStdOutput, hStdError;
    }
    [StructLayout(LayoutKind.Sequential)]
    struct PROCESS_INFORMATION { public IntPtr hProcess, hThread; public int dwProcessId, dwThreadId; }

    [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern IntPtr CreateDesktop(string name, IntPtr device, IntPtr mode, int flags, uint access, IntPtr security);
    [DllImport("user32.dll", SetLastError = true)]
    static extern bool CloseDesktop(IntPtr desktop);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern bool CreateProcess(string application, StringBuilder command, IntPtr processSecurity, IntPtr threadSecurity,
        bool inherit, uint flags, IntPtr environment, string directory, ref STARTUPINFO startup, out PROCESS_INFORMATION info);
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern uint WaitForSingleObject(IntPtr handle, uint milliseconds);
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool CloseHandle(IntPtr handle);

    const uint GENERIC_ALL = 0x10000000;
    const uint BELOW_NORMAL_PRIORITY_CLASS = 0x00004000;
    const uint INFINITE = 0xFFFFFFFF;
    const int STARTF_USESHOWWINDOW = 1;

    public static void Run(string desktopName, string exe, string arguments, string directory) {
        IntPtr desktop = CreateDesktop(desktopName, IntPtr.Zero, IntPtr.Zero, 0, GENERIC_ALL, IntPtr.Zero);
        if (desktop == IntPtr.Zero) throw new Win32Exception();
        STARTUPINFO startup = new STARTUPINFO();
        startup.cb = Marshal.SizeOf(typeof(STARTUPINFO));
        startup.lpDesktop = "WinSta0\\" + desktopName;
        startup.dwFlags = STARTF_USESHOWWINDOW;
        startup.wShowWindow = 1; // SW_SHOWNORMAL, visible only on the separate non-input desktop.
        PROCESS_INFORMATION info;
        StringBuilder command = new StringBuilder("\"" + exe + "\" " + arguments);
        if (!CreateProcess(exe, command, IntPtr.Zero, IntPtr.Zero, false, BELOW_NORMAL_PRIORITY_CLASS, IntPtr.Zero, directory, ref startup, out info)) {
            int error = Marshal.GetLastWin32Error();
            CloseDesktop(desktop);
            throw new Win32Exception(error);
        }
        CloseHandle(info.hThread);
        Console.Out.WriteLine("PID=" + info.dwProcessId);
        Console.Out.Flush();
        WaitForSingleObject(info.hProcess, INFINITE);
        CloseHandle(info.hProcess);
        CloseDesktop(desktop);
    }
}
'@
[ACWHiddenDesktop]::Run('ACWQA_' + [guid]::NewGuid().ToString('N').Substring(0, 12), $env:A38QA_EXE, $env:A38QA_ARGS, $env:A38QA_CWD)
