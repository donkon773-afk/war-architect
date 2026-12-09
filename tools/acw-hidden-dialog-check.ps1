param([Parameter(Mandatory=$true)][int]$QaProcessId,
      [Parameter(Mandatory=$true)][string]$ParameterFile,
      [switch]$AcknowledgeUnrelatedInclude)
$ErrorActionPreference='Stop'
$qaIdentity=Get-CimInstance Win32_Process -Filter ("ProcessId="+$QaProcessId)
if(!$qaIdentity -or $qaIdentity.Name -ne 'arma3_x64.exe' -or !$qaIdentity.CommandLine.Contains($ParameterFile) -or !(Test-Path -LiteralPath $ParameterFile)) { throw 'Owned QA process identity mismatch' }
Add-Type @'
using System;
using System.Text;
using System.Collections.Generic;
using System.Runtime.InteropServices;
public class ACWPrivateDialogs {
 public delegate bool WindowCallback(IntPtr h,IntPtr l);
 public delegate bool DesktopCallback(string n,IntPtr l);
 [DllImport("user32.dll")] static extern IntPtr GetProcessWindowStation();
 [DllImport("user32.dll",CharSet=CharSet.Unicode)] static extern bool EnumDesktops(IntPtr station,DesktopCallback cb,IntPtr p);
 [DllImport("user32.dll",CharSet=CharSet.Unicode)] static extern IntPtr OpenDesktop(string name,uint flags,bool inherit,uint access);
 [DllImport("user32.dll")] static extern bool CloseDesktop(IntPtr desktop);
 [DllImport("user32.dll")] static extern bool EnumDesktopWindows(IntPtr desktop,WindowCallback cb,IntPtr p);
 [DllImport("user32.dll")] static extern bool EnumChildWindows(IntPtr window,WindowCallback cb,IntPtr p);
 [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h,out uint pid);
 [DllImport("user32.dll",CharSet=CharSet.Unicode)] static extern int GetWindowText(IntPtr h,StringBuilder text,int length);
 [DllImport("user32.dll",CharSet=CharSet.Unicode)] static extern int GetClassName(IntPtr h,StringBuilder text,int length);
 [DllImport("user32.dll")] static extern bool PostMessage(IntPtr h,uint message,IntPtr w,IntPtr l);
 static string Text(IntPtr h){var b=new StringBuilder(4096);GetWindowText(h,b,b.Capacity);return b.ToString();}
 static string Class(IntPtr h){var b=new StringBuilder(256);GetClassName(h,b,b.Capacity);return b.ToString();}
 public static string[] Inspect(uint pid,bool acknowledge){
  var result=new List<string>();
  EnumDesktops(GetProcessWindowStation(),(name,p)=>{
   if(!name.StartsWith("ACWQA_"))return true;
   IntPtr d=OpenDesktop(name,0,false,0x0041);if(d==IntPtr.Zero)return true;
   try{EnumDesktopWindows(d,(h,l)=>{
    uint owner;GetWindowThreadProcessId(h,out owner);
    if(owner!=pid)return true;
    if(Class(h)!="#32770"){result.Add("OWNED_WINDOW "+Class(h)+" "+Text(h));return true;}
    var texts=new List<string>();texts.Add(Text(h));
    EnumChildWindows(h,(child,l2)=>{if(Class(child)=="Static")texts.Add(Text(child));return true;},IntPtr.Zero);
    string text=String.Join(" ",texts);result.Add(text);
    if(acknowledge&&text.Contains("master.hpp")&&text.Contains("A3A")){PostMessage(h,0x0111,(IntPtr)1,IntPtr.Zero);result.Add("ACKNOWLEDGED_KNOWN_UNRELATED_A3A_INCLUDE");}
    return true;
   },IntPtr.Zero);}finally{CloseDesktop(d);}return true;
  },IntPtr.Zero);return result.ToArray();
 }
}
'@
[ACWPrivateDialogs]::Inspect([uint32]$QaProcessId,[bool]$AcknowledgeUnrelatedInclude)
