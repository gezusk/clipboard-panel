# Shared by the page tests: Windows' own Internet Explorer engine, and the stand-ins only compiled code can give it.
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
# Hands the page a "System" object from outside, as the sidebar does. The newest page modes turn it into plain text,
# which is why the page must stay in the older mode.
Add-Type -ReferencedAssemblies System.Windows.Forms -TypeDefinition @'
using System; using System.Runtime.InteropServices; using System.Windows.Forms;
[ComVisible(true)] public class SidebarGadget { public string path = "C:\\Gadgets\\Clipboard Panel.gadget"; }
[ComVisible(true)] public class SidebarSystem { public SidebarGadget Gadget = new SidebarGadget(); }
public static class Sidebar {
    [ComImport, Guid("A6EF9860-C720-11D0-9337-00A0C90DCAA9"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IDispatchEx {
        void A(); void B(); void C(); void D();
        void GetDispID([MarshalAs(UnmanagedType.BStr)] string name, uint flags, out int id);
        void InvokeEx(int id, uint locale, ushort flags, ref Params p, IntPtr result, IntPtr error, IntPtr caller);
    }
    [StructLayout(LayoutKind.Sequential)] struct Params { public IntPtr args, names; public uint argCount, nameCount; }
    static readonly SidebarSystem system = new SidebarSystem();
    public static void GiveTo(WebBrowser web) {
        IDispatchEx window = (IDispatchEx)web.Document.Window.DomWindow;
        int id; window.GetDispID("System", 3, out id);
        IntPtr value = Marshal.AllocCoTaskMem(24), name = Marshal.AllocCoTaskMem(4);
        try {
            Marshal.GetNativeVariantForObject(new DispatchWrapper(system), value); Marshal.WriteInt32(name, -3);
            Params p = new Params { args = value, names = name, argCount = 1, nameCount = 1 };
            window.InvokeEx(id, 1033, 4, ref p, IntPtr.Zero, IntPtr.Zero, IntPtr.Zero);
        } finally { Marshal.FreeCoTaskMem(value); Marshal.FreeCoTaskMem(name); }
    }
}
'@
# Drops something on the page the way Windows does, by calling the drop target Internet Explorer's engine registers.
Add-Type -ReferencedAssemblies System.Windows.Forms, System.Drawing -TypeDefinition @'
using System; using System.Collections.Generic; using System.Drawing; using System.Runtime.InteropServices; using System.Windows.Forms;
using ComTypes = System.Runtime.InteropServices.ComTypes;
public static class Dropper {
    [ComImport, Guid("00000122-0000-0000-C000-000000000046"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface ITarget {
        void DragEnter(ComTypes.IDataObject d, int keys, long at, ref int effect);
        void DragOver(int keys, long at, ref int effect);
        void DragLeave();
        void Drop(ComTypes.IDataObject d, int keys, long at, ref int effect);
    }
    delegate bool Each(IntPtr w, IntPtr p);
    [DllImport("user32.dll")] static extern bool EnumChildWindows(IntPtr w, Each e, IntPtr p);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr GetProp(IntPtr w, string name);
    [DllImport("user32.dll")] static extern bool ClientToScreen(IntPtr w, ref Point p);
    [DllImport("user32.dll")] static extern IntPtr GetAncestor(IntPtr w, uint which);
    public static IntPtr Outermost(IntPtr w) { return GetAncestor(w, 2); }
    delegate IntPtr Hook(int code, IntPtr w, IntPtr l);
    [DllImport("user32.dll")] static extern IntPtr SetWindowsHookEx(int kind, Hook hook, IntPtr module, uint thread);
    [DllImport("user32.dll")] static extern IntPtr CallNextHookEx(IntPtr hook, int code, IntPtr w, IntPtr l);
    [DllImport("kernel32.dll")] static extern uint GetCurrentThreadId();
    static readonly Hook refuse = (code, w, l) => code == 5 ? new IntPtr(1) : CallNextHookEx(IntPtr.Zero, code, w, l); // HCBT_ACTIVATE
    // Stops this script's own windows from coming to the front, which would take the keyboard from whoever is at the PC.
    public static void StayBack() { if (SetWindowsHookEx(5, refuse, IntPtr.Zero, GetCurrentThreadId()) == IntPtr.Zero) throw new Exception("The page tests could take the keyboard."); }
    // Says which effect the page offered while the pointer was over it, 1 being a copy.
    public static string On(Control web, DataObject data, int x, int y) {
        IntPtr target = IntPtr.Zero, window = IntPtr.Zero;
        EnumChildWindows(web.Handle, (w, p) => { IntPtr t = GetProp(w, "OleDropTargetInterface"); if (t != IntPtr.Zero) { target = t; window = w; } return true; }, IntPtr.Zero);
        if (target == IntPtr.Zero) return "no drop target";
        Point at = new Point(x, y); ClientToScreen(window, ref at);
        long both = ((long)at.Y << 32) | (uint)at.X;
        ITarget it = (ITarget)Marshal.GetObjectForIUnknown(target);
        int enter = 1, over = 1, drop = 1;
        it.DragEnter(data, 1, both, ref enter); it.DragOver(1, both, ref over); it.Drop(data, 0, both, ref drop);
        return over.ToString();
    }
}
'@
# Draws the page to a picture. The usual way gives a blank one once the cursor has been in a box.
Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @'
using System; using System.Drawing; using System.Runtime.InteropServices;
public static class PageView {
    [StructLayout(LayoutKind.Sequential)] struct Edges { public int L, T, R, B; }
    [ComImport, Guid("0000010D-0000-0000-C000-000000000046"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IViewObject { void Draw(uint aspect, int index, IntPtr a, IntPtr b, IntPtr c, IntPtr to, ref Edges bounds, IntPtr d, IntPtr e, IntPtr f); }
    public static void Save(object document, int width, int height, string file) {
        using (Bitmap b = new Bitmap(width, height)) {
            using (Graphics g = Graphics.FromImage(b)) {
                IntPtr to = g.GetHdc(); Edges all = new Edges { R = width, B = height };
                try { ((IViewObject)document).Draw(1, -1, IntPtr.Zero, IntPtr.Zero, IntPtr.Zero, to, ref all, IntPtr.Zero, IntPtr.Zero, IntPtr.Zero); }
                finally { g.ReleaseHdc(to); }
            }
            b.Save(file);
        }
    }
}
'@
# Waits for the page's checks, prints them, and gives back how many failed.
function Get-Report($Web, [string]$Name) {
    $t = [Diagnostics.Stopwatch]::StartNew(); $report = $null
    while (-not $report -and $t.Elapsed.TotalSeconds -lt 30) {
        [Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 15
        if ($Web.ReadyState -eq 'Complete') { $report = $Web.Document.InvokeScript('testReport') }
    }
    if (-not $report) { Write-Host "FAIL  $Name page: the test did not finish. Got to: $($Web.Document.InvokeScript('testProgress'))"; return 1 }
    Write-Host $report
    ([regex]::Matches($report, '(?m)^FAIL')).Count
}
