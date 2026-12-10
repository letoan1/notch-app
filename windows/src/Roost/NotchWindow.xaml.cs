using System.Diagnostics;
using System.Runtime.InteropServices;
using Microsoft.UI.Composition;
using Microsoft.UI.Windowing;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Hosting;
using Microsoft.UI.Xaml.Input;
using Microsoft.UI.Xaml.Media;
using Roost.Core;
using Windows.Graphics;
using WinRT.Interop;
using static Roost.Core.Strings;

namespace Roost;

/// <summary>
/// Notch / đảo trên màn hình chính, tương đương NotchController + NotchView bản Mac (bản thử Phase 0).
/// Cửa sổ ôm sát khung notch: thu gọn thì nhỏ, mở thì lớn, nên chỗ khác trên màn hình vẫn bấm xuyên được.
/// Không timer lặp: hover theo sự kiện con trỏ, hẹn đóng là timer một lần.
/// </summary>
public sealed partial class NotchWindow : Window
{
    private readonly nint _hwnd;
    private readonly NotchVisual _visual;
    private readonly Visual _cardVisual;
    private readonly Compositor _compositor;
    private readonly Microsoft.UI.Dispatching.DispatcherQueueTimer _collapseTimer;
    private readonly Microsoft.UI.Dispatching.DispatcherQueueTimer _bannerTimer;
    private readonly bool _pinned;
    private readonly bool _regionShape;

    private NotchStyle _style;
    private bool _expanded;
    private double _scale;

    public NotchWindow(NotchStyle style, bool pinnedOpen, bool regionShape = true, bool debugShape = false)
    {
        InitializeComponent();
        _style = style;
        _pinned = pinnedOpen;
        _regionShape = regionShape;
        _expanded = pinnedOpen;
        _hwnd = WindowNative.GetWindowHandle(this);

        Title = "Roost";
        // Không ExtendsContentIntoTitleBar: cửa sổ không có thanh tiêu đề, cờ này làm Windows 11 vẽ dải sáng ở mép trên.
        SystemBackdrop = new WinUIEx.TransparentTintBackdrop();
        AppWindow.IsShownInSwitchers = false;
        if (AppWindow.Presenter is OverlappedPresenter p)
        {
            p.SetBorderAndTitleBar(false, false);
            p.IsResizable = false;
            p.IsMaximizable = false;
            p.IsMinimizable = false;
            p.IsAlwaysOnTop = true;
        }
        Native.MakeOverlay(_hwnd);
        _scale = Native.ScaleFor(_hwnd);

        _visual = new NotchVisual(ShapeHost, debugShape, shadow: !regionShape);
        _cardVisual = ElementCompositionPreview.GetElementVisual(Card);
        _compositor = _cardVisual.Compositor;
        _cardVisual.Opacity = _expanded ? 1 : 0;
        Card.IsHitTestVisible = _expanded;

        _collapseTimer = DispatcherQueue.CreateTimer();
        _collapseTimer.Interval = TimeSpan.FromMilliseconds(300);
        _collapseTimer.IsRepeating = false;
        _collapseTimer.Tick += (_, _) => Collapse();

        // Bản thử: kết quả hiện ~1,6 giây rồi thẻ giả quay về chờ (bản Mac: thẻ rời đi).
        _bannerTimer = DispatcherQueue.CreateTimer();
        _bannerTimer.Interval = TimeSpan.FromMilliseconds(1600);
        _bannerTimer.IsRepeating = false;
        _bannerTimer.Tick += (_, _) => ShowWaiting();

        Root.PointerMoved += (_, _) => _collapseTimer.Stop();
        Root.Loaded += (_, _) => Root.XamlRoot.Changed += OnXamlRootChanged;

        ApplyTexts();
        ApplyStyle();
        Log.Info($"Notch sẵn sàng: kiểu {_style}, tỉ lệ {_scale:0.##}, ghim mở {_pinned}, cắt vùng {_regionShape}");
        Log.Info("Cửa sổ: " + Native.Diagnose(_hwnd));
        Activated += (_, _) => Log.Info("Sau khi hiện: " + Native.Diagnose(_hwnd));
    }

    // MARK: hover

    private void OnPointerEntered(object sender, PointerRoutedEventArgs e)
    {
        _collapseTimer.Stop();
        Expand();
    }

    /// <summary>Sự kiện nổi bọt từ nút con cũng tới đây; PointerMoved ngay sau đó huỷ hẹn đóng.</summary>
    private void OnPointerExited(object sender, PointerRoutedEventArgs e)
    {
        if (!_pinned) _collapseTimer.Start();
    }

    private void Expand()
    {
        if (_expanded) return;
        _expanded = true;
        var target = NotchGeometry.Frame(_style, expanded: true);
        // Phóng cửa sổ trước (phần thêm trong suốt), rồi để compositor nội suy hình.
        Place(target);
        ApplyRegion(target);
        _visual.Resize(target.WindowWidth, target.WindowHeight, target);
        _visual.Animate(_style, target);
        FadeCard(1, delayMs: 110);
        Card.IsHitTestVisible = true;
    }

    private void Collapse()
    {
        if (!_expanded || _pinned) return;
        _expanded = false;
        Card.IsHitTestVisible = false;
        FadeCard(0, delayMs: 0);
        ShowWaiting();
        var target = NotchGeometry.Frame(_style, expanded: false);
        _visual.Animate(_style, target, onDone: () => DispatcherQueue.TryEnqueue(() =>
        {
            // Rê chuột vào lại giữa chừng thì giữ cửa sổ lớn.
            if (_expanded) return;
            Place(target);
            ApplyRegion(target);
            _visual.Resize(target.WindowWidth, target.WindowHeight, target);
        }));
    }

    private void FadeCard(float to, int delayMs)
    {
        var a = _compositor.CreateScalarKeyFrameAnimation();
        a.InsertKeyFrame(1f, to);
        a.Duration = TimeSpan.FromMilliseconds(to > 0 ? 200 : 120);
        a.DelayTime = TimeSpan.FromMilliseconds(delayMs);
        _cardVisual.StartAnimation("Opacity", a);
    }

    // MARK: khung, kiểu, DPI

    /// <summary>Đặt cửa sổ giữa mép trên màn hình chính (toạ độ pixel thật).</summary>
    private void Place(NotchFrame f)
    {
        var w = (int)Math.Round(f.WindowWidth * _scale);
        var h = (int)Math.Round(f.WindowHeight * _scale);
        var area = DisplayArea.Primary.OuterBounds;
        AppWindow.MoveAndResize(new RectInt32(area.X + (area.Width - w) / 2, area.Y, w, h));
    }

    private void ApplyStyle()
    {
        var f = NotchGeometry.Frame(_style, _expanded);
        Place(f);
        ApplyRegion(f);
        _visual.Set(_style, f, f.WindowWidth, f.WindowHeight);

        // Thân notch / đảo không gồm hai tai; lề 20 nằm trong thẻ (như PermissionCard bản Mac).
        var open = NotchGeometry.Frame(_style, expanded: true);
        Card.Width = open.ShapeWidth - open.TopRadius * 2;
        Card.Height = NotchGeometry.ExpandedBodyHeight;
        Card.Margin = new Thickness(0, open.ShapeTop + NotchGeometry.CollapsedHeight, 0, 0);

        NotchStyleItem.IsChecked = _style == NotchStyle.Notch;
        IslandStyleItem.IsChecked = _style == NotchStyle.Island;
    }

    /// <summary>
    /// Cắt cửa sổ đúng hình notch (mặc định). WinUI 3 không cho nền ghép theo alpha (CI ra khối đen dù DWM báo ổn),
    /// nên dùng region: chạy cả khi Windows tắt hiệu ứng trong suốt, ngoài hình bấm xuyên được.
    /// Đánh đổi: mép không khử răng cưa, đảo không có bóng đổ.
    /// </summary>
    private void ApplyRegion(NotchFrame f)
    {
        if (!_regionShape) return;
        var flat = NotchGeometry.Flatten(NotchGeometry.Build(_style, f), steps: 10);
        var poly = flat.Select(p => new Native.PointInt
        {
            X = (int)Math.Round((p.X + f.WindowWidth / 2) * _scale),
            Y = (int)Math.Round((p.Y + f.ShapeTop) * _scale),
        }).ToArray();
        Native.SetRegion(_hwnd, poly);
    }

    private void SetStyle(NotchStyle style)
    {
        if (style == _style) return;
        _style = style;
        App.Settings.Update(s => s.NotchStyle = style);
        // Hai kiểu khác cấu trúc đường vẽ nên đổi thẳng, không nội suy.
        ApplyStyle();
        Log.Info($"Đổi kiểu: {style}");
    }

    private void OnXamlRootChanged(XamlRoot sender, XamlRootChangedEventArgs args)
    {
        if (Math.Abs(sender.RasterizationScale - _scale) < 0.001) return;
        _scale = sender.RasterizationScale;
        Log.Info($"Đổi tỉ lệ màn hình: {_scale:0.##}");
        ApplyStyle();
    }

    // MARK: thẻ xin quyền giả

    /// <summary>Chuỗi giống hệt bản Mac (PermissionCenter.kindTitle, CountdownBadge, ScopeLine, AllowScope.whereText).</summary>
    private void ApplyTexts()
    {
        TitleText.Text = L("Claude muốn chạy lệnh", "Claude wants to run a command");
        CountdownText.Text = L("còn 94 giây", "94s left");
        SessionText.Text = L("Thêm bản Windows", "Add the Windows port");
        DetailText.Text = L("Chạy bộ test trước khi commit", "Run the tests before committing");
        ScopeLead.Text = L("Luôn cho phép: ", "Always allow: ");
        ScopeWhere.Text = L(", lưu vào .claude/settings.local.json của notch-app",
                            ", saved to notch-app/.claude/settings.local.json");
        HostText.Text = L("Mở Windows Terminal", "Open Windows Terminal");
        DetailButton.Content = L("Chi tiết", "Details");
        DenyButton.Content = L("Từ chối", "Deny");
        AlwaysButton.Content = L("Luôn cho phép", "Always allow");
        AllowButton.Content = L("Cho phép", "Allow");

        NotchStyleItem.Text = L("Kiểu notch", "Notch style");
        IslandStyleItem.Text = L("Kiểu đảo (Dynamic Island)", "Island style (Dynamic Island)");
        ReportItem.Text = L("Gửi báo lỗi", "Report a bug");
        QuitItem.Text = L("Thoát Roost", "Quit Roost");
    }

    private static readonly SolidColorBrush Green = new(Microsoft.UI.ColorHelper.FromArgb(255, 48, 209, 88));
    private static readonly SolidColorBrush Red = new(Microsoft.UI.ColorHelper.FromArgb(255, 255, 107, 97));
    private static readonly SolidColorBrush Muted = new(Microsoft.UI.ColorHelper.FromArgb(166, 255, 255, 255));

    private void OnAllow(object sender, RoutedEventArgs e) => FakeDecision("\uE73E", L("Đã cho phép", "Allowed"), Green, "allow");
    private void OnDeny(object sender, RoutedEventArgs e) => FakeDecision("\uE711", L("Đã từ chối", "Denied"), Red, "deny");
    private void OnAlways(object sender, RoutedEventArgs e) => FakeDecision("\uE73E", L("Đã luôn cho phép", "Always allowed"), Green, "always");
    private void OnHost(object sender, RoutedEventArgs e) => Log.Info("Thẻ giả: mở app (chưa làm ở Phase 0)");
    private void OnDetail(object sender, RoutedEventArgs e) => Log.Info("Thẻ giả: chi tiết (chưa làm ở Phase 0)");

    private void FakeDecision(string glyph, string text, Brush color, string kind)
    {
        ShowBanner(glyph, text, color);
        Log.Info($"Thẻ giả: {kind}");
    }

    /// <summary>Như StateBanner bản Mac: kết quả thay chỗ hàng nút quyết định.</summary>
    private void ShowBanner(string glyph, string text, Brush color)
    {
        StateIcon.Glyph = glyph;
        StateIcon.Foreground = color;
        StateText.Text = text;
        StateText.Foreground = color;
        DecisionButtons.Visibility = Visibility.Collapsed;
        LeftButtons.Visibility = Visibility.Collapsed;
        StateBanner.Visibility = Visibility.Visible;
        _bannerTimer.Stop();
        _bannerTimer.Start();
    }

    private void ShowWaiting()
    {
        _bannerTimer.Stop();
        StateBanner.Visibility = Visibility.Collapsed;
        DecisionButtons.Visibility = Visibility.Visible;
        LeftButtons.Visibility = Visibility.Visible;
    }

    private void OnNotchStyle(object sender, RoutedEventArgs e) => SetStyle(NotchStyle.Notch);
    private void OnIslandStyle(object sender, RoutedEventArgs e) => SetStyle(NotchStyle.Island);
    private void OnQuit(object sender, RoutedEventArgs e) => Application.Current.Exit();

    // MARK: báo lỗi

    private async void OnReport(object sender, RoutedEventArgs e)
    {
        try
        {
            var area = DisplayArea.Primary.OuterBounds;
            var info = new Dictionary<string, string>
            {
                ["Roost"] = typeof(App).Assembly.GetName().Version?.ToString() ?? "?",
                ["Windows"] = Environment.OSVersion.Version.ToString(),
                ["Kiến trúc máy"] = RuntimeInformation.OSArchitecture.ToString(),
                ["Kiến trúc app"] = RuntimeInformation.ProcessArchitecture.ToString(),
                ["Tỉ lệ màn hình"] = $"{_scale * 100:0}%",
                ["Màn hình chính"] = $"{area.Width}x{area.Height} tại {area.X},{area.Y}",
                ["Số màn hình"] = Native.MonitorCount().ToString(),
                ["Kiểu notch"] = _style.ToString(),
                ["Ngôn ngữ"] = IsVietnamese ? "vi" : "en",
            };
            var desktop = Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory);
            var zip = BugReport.Create(desktop, Log.Directory, info, CaptureNotch());
            Log.Info($"Đã tạo gói báo lỗi {Path.GetFileName(zip)}");
            Expand();
            ShowBanner("\uE73E", L("Đã lưu gói báo lỗi ra Desktop", "Bug report saved to Desktop"), Muted);
            Process.Start(new ProcessStartInfo("explorer.exe", $"/select,\"{zip}\"") { UseShellExecute = true });
            await Windows.System.Launcher.LaunchUriAsync(
                new Uri("https://github.com/letoan1/notch-app/issues/new?template=windows-bug.yml"));
        }
        catch (Exception ex)
        {
            Log.Error("Tạo gói báo lỗi thất bại", ex);
            ShowBanner("\uE783", L("Không tạo được gói báo lỗi", "Couldn't create the bug report"), Red);
        }
    }

    /// <summary>Chụp đúng vùng cửa sổ notch trên màn hình (đã qua compositor nên thấy cả bóng đổ).</summary>
    private byte[]? CaptureNotch()
    {
        try
        {
            var pos = AppWindow.Position;
            var size = AppWindow.Size;
            using var bmp = new System.Drawing.Bitmap(size.Width, size.Height);
            using (var g = System.Drawing.Graphics.FromImage(bmp))
                g.CopyFromScreen(pos.X, pos.Y, 0, 0, new System.Drawing.Size(size.Width, size.Height));
            using var ms = new MemoryStream();
            bmp.Save(ms, System.Drawing.Imaging.ImageFormat.Png);
            return ms.ToArray();
        }
        catch (Exception ex)
        {
            Log.Warn($"Không chụp được notch: {ex.GetType().Name}");
            return null;
        }
    }
}
