# Kliplab - in de taakbalk als Kliplab, niet als Windows PowerShell.
# Kliplab draait in powershell.exe. Zonder eigen app-ID zet Windows de vensters onder "Windows PowerShell" met het
# PowerShell-icoon, en vastzetten zet dan PowerShell vast. Daarom:
#   1. het proces krijgt het app-ID van Kliplab (voordat er een venster is),
#   2. elk hoofdvenster krijgt dat ID plus "opnieuw starten met Kliplab.exe", naam Kliplab en het Kliplab-icoon,
#   3. de snelkoppelingen (Startmenu, bureaublad, vastgezet op de taakbalk) krijgen hetzelfde app-ID (installer en
#      na-installatie.ps1). Dan horen vensters en snelkoppeling bij elkaar: een knop, met het Kliplab-icoon.
# Alles is "best effort": lukt iets niet (oude Windows, tests buiten Windows), dan werkt Kliplab gewoon zoals eerst.

$KliplabAppId = 'FreddyDenHaan.Kliplab'
$KliplabTaakbalkMap = $PSScriptRoot

function Kliplab-TaakbalkLaden {
    if ('KliplabTaakbalk.Shell' -as [type]) { return $true }
    try {
        Add-Type -ErrorAction Stop -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Runtime.InteropServices.ComTypes;

namespace KliplabTaakbalk {
    [StructLayout(LayoutKind.Sequential, Pack = 4)]
    public struct PropertyKey { public Guid fmtid; public uint pid; public PropertyKey(Guid g, uint p) { fmtid = g; pid = p; } }

    // PROPVARIANT: 16 bytes (32-bit) of 24 bytes (64-bit).
    [StructLayout(LayoutKind.Sequential)]
    public struct PropVariant { public ushort vt; public ushort r1, r2, r3; public IntPtr p; public IntPtr p2; }

    [ComImport, Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    public interface IPropertyStore {
        [PreserveSig] int GetCount(out uint c);
        [PreserveSig] int GetAt(uint i, out PropertyKey k);
        [PreserveSig] int GetValue(ref PropertyKey k, out PropVariant v);
        [PreserveSig] int SetValue(ref PropertyKey k, ref PropVariant v);
        [PreserveSig] int Commit();
    }

    public static class Shell {
        static readonly Guid Fmt = new Guid("9F4C2855-9F79-4B39-A8D0-E1D42DE1D5F3");   // System.AppUserModel.*
        public const uint RelaunchCommand = 2, RelaunchIcon = 3, RelaunchNaam = 4, Id = 5;
        static Guid IidStore = new Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99");

        [DllImport("shell32.dll", CharSet = CharSet.Unicode)] static extern int SetCurrentProcessExplicitAppUserModelID(string id);
        [DllImport("shell32.dll")] static extern int GetCurrentProcessExplicitAppUserModelID(out IntPtr id);
        [DllImport("shell32.dll")] static extern int SHGetPropertyStoreForWindow(IntPtr h, ref Guid iid, [MarshalAs(UnmanagedType.Interface)] out IPropertyStore s);
        [DllImport("ole32.dll")] static extern int PropVariantClear(ref PropVariant v);

        public static int ZetProces(string id) { return SetCurrentProcessExplicitAppUserModelID(id); }
        public static string LeesProces() {
            IntPtr p; if (GetCurrentProcessExplicitAppUserModelID(out p) != 0 || p == IntPtr.Zero) return null;
            try { return Marshal.PtrToStringUni(p); } finally { Marshal.FreeCoTaskMem(p); }
        }

        static void Zet(IPropertyStore s, uint pid, string waarde) {
            var k = new PropertyKey(Fmt, pid);
            var v = new PropVariant();
            if (waarde != null) { v.vt = 31; v.p = Marshal.StringToCoTaskMemUni(waarde); }   // VT_LPWSTR, of VT_EMPTY = wissen
            try { int hr = s.SetValue(ref k, ref v); if (hr != 0) Marshal.ThrowExceptionForHR(hr); }
            finally { if (v.p != IntPtr.Zero) Marshal.FreeCoTaskMem(v.p); }
        }
        static string Lees(IPropertyStore s, uint pid) {
            var k = new PropertyKey(Fmt, pid); PropVariant v;
            if (s.GetValue(ref k, out v) != 0) return null;
            try { return v.vt == 31 ? Marshal.PtrToStringUni(v.p) : v.vt == 8 ? Marshal.PtrToStringBSTR(v.p) : v.vt == 0 ? null : ("vt=" + v.vt); } finally { PropVariantClear(ref v); }   // VT_LPWSTR of VT_BSTR
        }
        static IPropertyStore Venster(IntPtr h) {
            IPropertyStore s; int hr = SHGetPropertyStoreForWindow(h, ref IidStore, out s);
            if (hr != 0) Marshal.ThrowExceptionForHR(hr);
            return s;
        }

        // Opnieuw-starten-gegevens eerst, het ID als laatste.
        public static void ZetVenster(IntPtr h, string id, string opnieuw, string naam, string icoon) {
            var s = Venster(h);
            try {
                if (!string.IsNullOrEmpty(opnieuw)) { Zet(s, RelaunchCommand, opnieuw); Zet(s, RelaunchNaam, naam); Zet(s, RelaunchIcon, icoon); }
                Zet(s, Id, id);
            } finally { Marshal.ReleaseComObject(s); }
        }
        public static void WisVenster(IntPtr h) {
            var s = Venster(h);
            try { Zet(s, Id, null); Zet(s, RelaunchCommand, null); Zet(s, RelaunchNaam, null); Zet(s, RelaunchIcon, null); }
            finally { Marshal.ReleaseComObject(s); }
        }
        public static string LeesVenster(IntPtr h, uint pid) {
            var s = Venster(h);
            try { return Lees(s, pid); } finally { Marshal.ReleaseComObject(s); }
        }

        // Snelkoppeling (.lnk): app-ID lezen of zetten.
        static object Laad(string lnk, int modus) {
            var link = Activator.CreateInstance(Type.GetTypeFromCLSID(new Guid("00021401-0000-0000-C000-000000000046")));
            ((IPersistFile)link).Load(lnk, modus);
            return link;
        }
        public static string LeesSnelkoppeling(string lnk) {
            var link = Laad(lnk, 0);
            try { return Lees((IPropertyStore)link, Id); } finally { Marshal.ReleaseComObject(link); }
        }
        public static void ZetSnelkoppeling(string lnk, string id) {
            var link = Laad(lnk, 2);   // STGM_READWRITE
            try {
                var s = (IPropertyStore)link;
                Zet(s, Id, id);
                int hr = s.Commit(); if (hr != 0) Marshal.ThrowExceptionForHR(hr);
                ((IPersistFile)link).Save(lnk, true);
            } finally { Marshal.ReleaseComObject(link); }
        }
    }
}
'@
        return $true
    } catch { return $false }
}

# Aanroepen bovenaan elk script met vensters, voordat er een venster is.
function Kliplab-TaakbalkProces {
    if (-not (Kliplab-TaakbalkLaden)) { return $false }
    try { return ([KliplabTaakbalk.Shell]::ZetProces($KliplabAppId) -eq 0) } catch { return $false }
}

# Donkere titelbalk (Windows 10 2004+ kent nummer 20, oudere Windows 10 nummer 19). Ook als het venster al bestaat.
# $global:KliplabTitelHr: 0 = gelukt (de kliktest kijkt hiernaar).
$global:KliplabTitelHr = $null
function Kliplab-DonkereTitel($f) {
    try {
        if (-not ('KliplabTitel.Dwm' -as [type])) {
            Add-Type -Namespace KliplabTitel -Name Dwm -ErrorAction Stop -MemberDefinition '[DllImport("dwmapi.dll")] public static extern int DwmSetWindowAttribute(IntPtr hwnd, int attr, ref int value, int size);'
        }
    } catch { return }
    $zet = { param($s, $e)
        try {
            $een = 1
            $hr = [KliplabTitel.Dwm]::DwmSetWindowAttribute($s.Handle, 20, [ref]$een, 4)
            if ($hr -ne 0) { $hr = [KliplabTitel.Dwm]::DwmSetWindowAttribute($s.Handle, 19, [ref]$een, 4) }
            $global:KliplabTitelHr = $hr
        } catch { }
    }
    $f.Add_HandleCreated($zet)
    if ($f.IsHandleCreated) { & $zet $f $null }
}

# Hoofdvenster: Kliplab-icoon, donkere titelbalk, en in de taakbalk Kliplab (ook bij vastzetten: dan wordt Kliplab.exe vastgezet).
function Kliplab-TaakbalkVenster($form, [string]$Exe = (Join-Path (Split-Path -Parent $KliplabTaakbalkMap) 'Kliplab.exe')) {
    Kliplab-DonkereTitel $form
    $ico = Join-Path $KliplabTaakbalkMap 'Kliplab.ico'
    if (Test-Path -LiteralPath $ico) { try { $form.Icon = New-Object System.Drawing.Icon($ico) } catch { } }
    if (-not (Kliplab-TaakbalkLaden)) { return }
    $id = $KliplabAppId
    $opnieuw = ''; $icoon = ''
    if ($Exe -and (Test-Path -LiteralPath $Exe)) { $opnieuw = '"' + $Exe + '"'; $icoon = $Exe + ',0' }
    $zet = { param($s, $e) try { [KliplabTaakbalk.Shell]::ZetVenster($s.Handle, $id, $opnieuw, 'Kliplab', $icoon) } catch { } }.GetNewClosure()
    $form.Add_HandleCreated($zet)
    if ($form.IsHandleCreated) { & $zet $form $null }
    # Windows vraagt om de gegevens weer weg te halen voordat het venster sluit.
    $form.Add_FormClosed({ param($s, $e) try { [KliplabTaakbalk.Shell]::WisVenster($s.Handle) } catch { } })
}

# Snelkoppelingen naar Kliplab.exe die al vastgezet zijn op de taakbalk of in Start (van voor deze versie): app-ID erbij,
# anders staat een draaiend Kliplab-venster naast de vastgezette knop in plaats van erop. Geeft het aantal terug.
function Kliplab-TaakbalkSnelkoppelingen([string]$Exe) {
    if (-not (Kliplab-TaakbalkLaden)) { return 0 }
    $n = 0
    $mappen = @(
        (Join-Path $env:APPDATA 'Microsoft\Internet Explorer\Quick Launch\User Pinned\TaskBar'),
        (Join-Path $env:APPDATA 'Microsoft\Internet Explorer\Quick Launch\User Pinned\StartMenu'),
        [Environment]::GetFolderPath('Desktop'),
        [Environment]::GetFolderPath('Programs')
    )
    $sh = New-Object -ComObject WScript.Shell
    foreach ($m in $mappen) {
        if (-not $m -or -not (Test-Path -LiteralPath $m)) { continue }
        foreach ($l in @(Get-ChildItem -LiteralPath $m -Filter *.lnk -ErrorAction SilentlyContinue)) {
            try {
                $doel = $sh.CreateShortcut($l.FullName).TargetPath
                if (-not $doel -or $doel -ne $Exe) { continue }
                if ($sh.CreateShortcut($l.FullName).Arguments) { continue }   # bijv. Kliplab.exe /achtergrond: geen venster
                if ([KliplabTaakbalk.Shell]::LeesSnelkoppeling($l.FullName) -eq $KliplabAppId) { continue }
                [KliplabTaakbalk.Shell]::ZetSnelkoppeling($l.FullName, $KliplabAppId); $n++
            } catch { }
        }
    }
    return $n
}
