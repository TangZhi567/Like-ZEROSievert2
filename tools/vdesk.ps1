# Helper: move a top-level window to another Windows 10 virtual desktop (by 0-based index).
# Uses the shell's internal virtual-desktop COM interfaces (Windows 10 build 19041+ layout).
# Usage: . .\tools\vdesk.ps1; [VDesk]::Count(); [VDesk]::MoveToDesktop($hwnd, 1)

if (-not ("VDesk" -as [type])) {
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;

[ComImport, InterfaceType(ComInterfaceType.InterfaceIsIUnknown), Guid("6D5140C1-7436-11CE-8034-00AA006009FA")]
interface IVDServiceProvider {
    [return: MarshalAs(UnmanagedType.IUnknown)]
    object QueryService(ref Guid service, ref Guid riid);
}

[ComImport, InterfaceType(ComInterfaceType.InterfaceIsIUnknown), Guid("92CA9DCD-5622-4BBA-A805-5E9F541BD8C9")]
interface IVDObjectArray {
    void GetCount(out int count);
    void GetAt(int index, ref Guid iid, out IntPtr obj);
}

[ComImport, InterfaceType(ComInterfaceType.InterfaceIsIUnknown), Guid("1841C6D7-4F9D-42C0-AF41-8747538F10E5")]
interface IVDApplicationViewCollection {
    int GetViews(out IntPtr array);
    int GetViewsByZOrder(out IntPtr array);
    int GetViewsByAppUserModelId([MarshalAs(UnmanagedType.LPWStr)] string id, out IntPtr array);
    int GetViewForHwnd(IntPtr hwnd, out IntPtr view);
}

[ComImport, InterfaceType(ComInterfaceType.InterfaceIsIUnknown), Guid("F31574D6-B682-4CDC-BD56-1827860ABEC6")]
interface IVDManagerInternal {
    int GetCount(out int count);
    int MoveViewToDesktop(IntPtr view, IntPtr desktop);
    int CanViewMoveDesktops(IntPtr view, out bool result);
    int GetCurrentDesktop(out IntPtr desktop);
    int GetDesktops(out IVDObjectArray desktops);
    [PreserveSig] int GetAdjacentDesktop(IntPtr desktop, int direction, out IntPtr other);
    [PreserveSig] int SwitchDesktop(IntPtr desktop);
    [PreserveSig] int CreateDesktopW(out IntPtr desktop);
}

public static class VDesk {
    static readonly Guid CLSID_ImmersiveShell = new Guid("C2F03A33-21F5-47FA-B4BB-156362A2F239");
    static readonly Guid CLSID_VDManagerInternal = new Guid("C5E0CDCA-7B6E-41B2-9FC4-D93975CC467B");
    static readonly Guid IID_VirtualDesktop = new Guid("FF72FFDD-BE7E-43FC-9C03-AD81681E88E4");

    static IVDServiceProvider Shell() {
        return (IVDServiceProvider)Activator.CreateInstance(Type.GetTypeFromCLSID(CLSID_ImmersiveShell));
    }
    static IVDManagerInternal Manager(IVDServiceProvider sp) {
        Guid clsid = CLSID_VDManagerInternal;
        Guid iid = typeof(IVDManagerInternal).GUID;
        return (IVDManagerInternal)sp.QueryService(ref clsid, ref iid);
    }

    public static int Count() {
        int n;
        Manager(Shell()).GetCount(out n);
        return n;
    }

    // Explicit opt-in for a requested second test desktop on this Win10 build.
    // Do not activate it, move any existing window, or remove any desktop.
    public static void EnsureSecondForTests() {
        if (Count() >= 2) return;
        if (Environment.OSVersion.Version.Build != 19045 || Count() != 1)
            throw new NotSupportedException("A second virtual desktop is needed.");
        IntPtr desktop;
        int hr = Manager(Shell()).CreateDesktopW(out desktop);
        Marshal.ThrowExceptionForHR(hr);
        if (desktop != IntPtr.Zero) Marshal.Release(desktop);
        if (Count() < 2) throw new InvalidOperationException("No test desktop.");
    }

    /// 0-based index of the desktop that is on screen now, -1 if unknown.
    public static int Current() {
        var mgr = Manager(Shell());
        IntPtr cur;
        mgr.GetCurrentDesktop(out cur);
        IVDObjectArray desks;
        mgr.GetDesktops(out desks);
        int n;
        desks.GetCount(out n);
        int found = -1;
        for (int i = 0; i < n; i++) {
            Guid did = IID_VirtualDesktop;
            IntPtr d;
            desks.GetAt(i, ref did, out d);
            if (d == cur) found = i;
            Marshal.Release(d);
        }
        Marshal.Release(cur);
        return found;
    }

    public static string MoveToDesktop(IntPtr hwnd, int index) {
        var sp = Shell();
        var mgr = Manager(sp);
        Guid vcid = typeof(IVDApplicationViewCollection).GUID;
        var views = (IVDApplicationViewCollection)sp.QueryService(ref vcid, ref vcid);
        IVDObjectArray desks;
        mgr.GetDesktops(out desks);
        int n;
        desks.GetCount(out n);
        if (index >= n) return "only " + n + " desktops";
        IntPtr desk;
        Guid did = IID_VirtualDesktop;
        desks.GetAt(index, ref did, out desk);
        IntPtr view;
        int hr = views.GetViewForHwnd(hwnd, out view);
        if (hr != 0 || view == IntPtr.Zero) return "no view (hr=" + hr + ")";
        hr = mgr.MoveViewToDesktop(view, desk);
        Marshal.Release(view);
        Marshal.Release(desk);
        return hr == 0 ? "ok" : "move failed hr=" + hr;
    }
}
"@
}
