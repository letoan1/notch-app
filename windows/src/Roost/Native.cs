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

    public static void MakeOverlay(nint hwnd)
    {
        var ex = (long)GetWindowLongPtr(hwnd, GWL_EXSTYLE);
        ex = (ex | WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE) & ~WS_EX_APPWINDOW;
        SetWindowLongPtr(hwnd, GWL_EXSTYLE, (nint)ex);

        // Không tắt DWMWA_NCRENDERING_POLICY: tắt thì Windows tự vẽ khung (viền sáng) và nền hết trong suốt.
        // Blur-behind với vùng rỗng: DWM ghép cửa sổ theo alpha từng pixel (WinUIEx cũng làm vậy; gọi lại cho chắc).
        var region = CreateRectRgn(-2, -2, -1, -1);
        var bb = new DwmBlurBehind { Flags = DWM_BB_ENABLE | DWM_BB_BLURREGION, Enable = 1, RgnBlur = region };
        DwmEnableBlurBehindWindow(hwnd, ref bb);
        DeleteObject(region);
        // Hai thuộc tính dưới chỉ có trên Windows 11; Windows 10 trả lỗi và bỏ qua.
        var corner = DWMWCP_DONOTROUND;
        DwmSetWindowAttribute(hwnd, DWMWA_WINDOW_CORNER_PREFERENCE, ref corner, sizeof(int));
        var border = DWMWA_COLOR_NONE;
        DwmSetWindowAttributeUInt(hwnd, DWMWA_BORDER_COLOR, ref border, sizeof(uint));
    }

    public static double ScaleFor(nint hwnd)
    {
        var dpi = GetDpiForWindow(hwnd);
        return dpi == 0 ? 1.0 : dpi / 96.0;
    }
}
