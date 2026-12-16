using System;
using System.Runtime.InteropServices;
using Accessibility;

public static class MoiAccessTest {
    [DllImport("oleacc.dll")]
    static extern int AccessibleObjectFromWindow(IntPtr hwnd, uint id, ref Guid riid,
                                                [MarshalAs(UnmanagedType.Interface)] out IAccessible acc);

    static IAccessible Client(IntPtr hwnd) {
        IAccessible acc;
        Guid guid = typeof(IAccessible).GUID;
        Marshal.ThrowExceptionForHR(AccessibleObjectFromWindow(hwnd, 0xfffffffc, ref guid, out acc));
        return acc;
    }
    public static string Read(IntPtr hwnd, bool fromEnd) {
        IAccessible acc = Client(hwnd);
        try {
            string s = "";
            int count = acc.accChildCount;
            for (int j = 0; j < count; j++) {
                int i = fromEnd ? count - j : j + 1;
                string row = "|" + acc.get_accName(i) + "/" + acc.get_accRole(i) + "/" + acc.get_accState(i);
                s = fromEnd ? row + s : s + row;
            }
            return s;
        } finally { Marshal.ReleaseComObject(acc); }
    }
    public static void SetValue(IntPtr hwnd, int index, string value) {
        IAccessible acc = Client(hwnd);
        try { acc.set_accValue(index, value); }
        finally { Marshal.ReleaseComObject(acc); }
    }
    public static void Activate(IntPtr hwnd, int index) {
        IAccessible acc = Client(hwnd);
        try { acc.accDoDefaultAction(index); }
        finally { Marshal.ReleaseComObject(acc); }
    }
    public static int Main(string[] args) {
        Console.OutputEncoding = new System.Text.UTF8Encoding(false);
        var hwnd = new IntPtr(long.Parse(args[0]));
        try {
            switch (args[1]) {
            case "read": Console.Write(Read(hwnd, args.Length > 2)); break;
            case "activate": Activate(hwnd, int.Parse(args[2])); break;
            case "set": SetValue(hwnd, int.Parse(args[2]), args[3]); break;
            default: return 2;
            }
        } catch (COMException e) {
            Console.Error.WriteLine(e.Message);
            return 1;
        }
        return 0;
    }
}
