using System.Runtime.InteropServices;

namespace Roost;

/// <summary>Win32 cho cửa sổ notch: không chiếm focus, không lên Alt+Tab, không viền / bóng / bo góc của DWM.</summary>
internal static partial class Native
{
    private const int GWL_EXSTYLE = -20;
    private const long WS_EX_TOOLWINDOW = 0x00000080;
    private const long WS_EX_NOACTIVATE = 0x08000000;
    private const long WS_EX_APPWINDOW = 0x00040000;

    private const int DWMWA_WINDOW_CORNER_PREFERENCE = 33;   // Windows 11
    private const int DWMWCP_DONOTROUND = 1;
    private const int DWMWA_BORDER_COLOR = 34;               // Windows 11
    private const uint DWMWA_COLOR_NONE = 0xFFFFFFFE;

    [LibraryImport("user32.dll", EntryPoint = "GetWindowLongPtrW")]
    private static partial nint GetWindowLongPtr(nint hwnd, int index);

    [LibraryImport("user32.dll", EntryPoint = "SetWindowLongPtrW")]
    private static partial nint SetWindowLongPtr(nint hwnd, int index, nint value);

    [LibraryImport("user32.dll")]
    internal static partial uint GetDpiForWindow(nint hwnd);

    private const int SM_CMONITORS = 80;

    [LibraryImport("user32.dll")]
    private static partial int GetSystemMetrics(int index);

    /// <summary>Số màn hình (DisplayArea.FindAll từng lỗi ép kiểu trong C#, nên dùng Win32).</summary>
    public static int MonitorCount() => GetSystemMetrics(SM_CMONITORS);

    [LibraryImport("dwmapi.dll")]
    private static partial int DwmSetWindowAttribute(nint hwnd, int attr, ref int value, int size);

    [LibraryImport("dwmapi.dll", EntryPoint = "DwmSetWindowAttribute")]
    private static partial int DwmSetWindowAttributeUInt(nint hwnd, int attr, ref uint value, int size);

    private const uint DWM_BB_ENABLE = 0x1;
    private const uint DWM_BB_BLURREGION = 0x2;

    [StructLayout(LayoutKind.Sequential)]
    private struct DwmBlurBehind
    {
        public uint Flags;
        public int Enable;
        public nint RgnBlur;
        public int TransitionOnMaximized;
    }

    [LibraryImport("dwmapi.dll")]
    private static partial int DwmEnableBlurBehindWindow(nint hwnd, ref DwmBlurBehind blur);

    [LibraryImport("gdi32.dll")]
    private static partial nint CreateRectRgn(int left, int top, int right, int bottom);

    [LibraryImport("gdi32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static partial bool DeleteObject(nint obj);

    private const int GWL_STYLE = -16;
    private const long WS_POPUP = 0x80000000;
    private const long WS_FRAME_BITS = 0x00C00000 /* CAPTION */ | 0x00040000 /* THICKFRAME */ |
                                       0x00080000 /* SYSMENU */ | 0x00800000 /* BORDER */ | 0x00400000 /* DLGFRAME */;
    private const uint SWP_NOSIZE = 0x1, SWP_NOMOVE = 0x2, SWP_NOZORDER = 0x4, SWP_NOACTIVATE = 0x10, SWP_FRAMECHANGED = 0x20;

    [LibraryImport("user32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static partial bool SetWindowPos(nint hwnd, nint after, int x, int y, int cx, int cy, uint flags);

    public static void MakeOverlay(nint hwnd)
    {
        // Popup không khung: bỏ hẳn caption / viền co giãn (để lại đường sáng 1 px ở mép trên).
        var style = (long)GetWindowLongPtr(hwnd, GWL_STYLE);
        SetWindowLongPtr(hwnd, GWL_STYLE, (nint)((style & ~WS_FRAME_BITS) | WS_POPUP));
        SetWindowPos(hwnd, 0, 0, 0, 0, 0, SWP_NOSIZE | SWP_NOMOVE | SWP_NOZORDER | SWP_NOACTIVATE | SWP_FRAMECHANGED);

        var ex = (long)GetWindowLongPtr(hwnd, GWL_EXSTYLE);
        ex = (ex | WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE) & ~WS_EX_APPWINDOW;
        SetWindowLongPtr(hwnd, GWL_EXSTYLE, (nint)ex);

        // Không tắt DWMWA_NCRENDERING_POLICY: tắt thì Windows tự vẽ khung (viền sáng) và nền hết trong suốt.
        // Blur-behind với vùng rỗng: DWM ghép cửa sổ theo alpha từng pixel (WinUIEx cũng làm vậy; gọi lại cho chắc).
        var region = CreateRectRgn(-2, -2, -1, -1);
        var bb = new DwmBlurBehind { Flags = DWM_BB_ENABLE | DWM_BB_BLURREGION, Enable = 1, RgnBlur = region };
        var hrBlur = DwmEnableBlurBehindWindow(hwnd, ref bb);
        DeleteObject(region);
        // Hai thuộc tính dưới chỉ có trên Windows 11; Windows 10 trả lỗi và bỏ qua.
        var corner = DWMWCP_DONOTROUND;
        var hrCorner = DwmSetWindowAttribute(hwnd, DWMWA_WINDOW_CORNER_PREFERENCE, ref corner, sizeof(int));
        var border = DWMWA_COLOR_NONE;
        var hrBorder = DwmSetWindowAttributeUInt(hwnd, DWMWA_BORDER_COLOR, ref border, sizeof(uint));
        LastOverlayResult = $"blur=0x{hrBlur:X8} corner=0x{hrCorner:X8} border=0x{hrBorder:X8}";
    }

    public static string LastOverlayResult { get; private set; } = "";

    // MARK: cắt vùng (dự phòng khi DWM không ghép theo alpha)

    [LibraryImport("gdi32.dll")]
    private static partial nint CreatePolygonRgn([In] PointInt[] points, int count, int fillMode);

    [LibraryImport("user32.dll")]
    private static partial int SetWindowRgn(nint hwnd, nint region, [MarshalAs(UnmanagedType.Bool)] bool redraw);

    [StructLayout(LayoutKind.Sequential)]
    internal struct PointInt { public int X, Y; }

    /// <summary>Cắt cửa sổ theo đa giác (toạ độ pixel trong cửa sổ). Windows giữ region sau khi gán, không xoá.</summary>
    public static void SetRegion(nint hwnd, PointInt[] polygon)
    {
        const int WINDING = 2;
        var rgn = CreatePolygonRgn(polygon, polygon.Length, WINDING);
        if (rgn != 0) SetWindowRgn(hwnd, rgn, true);
    }

    public static void ClearRegion(nint hwnd) => SetWindowRgn(hwnd, 0, true);

    // MARK: chẩn đoán

    private const int SM_REMOTESESSION = 0x1000;

    [LibraryImport("dwmapi.dll")]
    private static partial int DwmIsCompositionEnabled([MarshalAs(UnmanagedType.Bool)] out bool enabled);

    /// <summary>Một dòng cho log: kiểu cửa sổ, DWM, cài đặt trong suốt của Windows, phiên Remote Desktop.</summary>
    public static string Diagnose(nint hwnd)
    {
        const long WS_EX_LAYERED = 0x00080000, WS_EX_NOREDIRECTIONBITMAP = 0x00200000;
        var ex = (long)GetWindowLongPtr(hwnd, GWL_EXSTYLE);
        DwmIsCompositionEnabled(out var composed);
        object? transparency = null;
        try
        {
            transparency = Microsoft.Win32.Registry.GetValue(
                @"HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize",
                "EnableTransparency", null);
        }
        catch (Exception) { }
        var st = (long)GetWindowLongPtr(hwnd, GWL_STYLE);
        return $"style=0x{st:X} exstyle=0x{ex:X} layered={(ex & WS_EX_LAYERED) != 0} noredirect={(ex & WS_EX_NOREDIRECTIONBITMAP) != 0} " +
               $"dwm={composed} transparencySetting={transparency ?? "?"} remote={GetSystemMetrics(SM_REMOTESESSION) != 0} {LastOverlayResult}";
    }

    public static double ScaleFor(nint hwnd)
    {
        var dpi = GetDpiForWindow(hwnd);
        return dpi == 0 ? 1.0 : dpi / 96.0;
    }
}
