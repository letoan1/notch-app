using System.Diagnostics;
using System.Runtime.InteropServices;
using Microsoft.UI.Composition;
using Microsoft.UI.Windowing;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Hosting;
using Microsoft.UI.Xaml.Input;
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
    private readonly bool _pinned;

    private NotchStyle _style;
    private bool _expanded;
    private double _scale;

    public NotchWindow(NotchStyle style, bool pinnedOpen)
    {
        InitializeComponent();
        _style = style;
        _pinned = pinnedOpen;
        _expanded = pinnedOpen;
        _hwnd = WindowNative.GetWindowHandle(this);

        Title = "Roost";
        ExtendsContentIntoTitleBar = true;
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

        _visual = new NotchVisual(ShapeHost);
        _cardVisual = ElementCompositionPreview.GetElementVisual(Card);
        _compositor = _cardVisual.Compositor;
        _cardVisual.Opacity = _expanded ? 1 : 0;
        Card.IsHitTestVisible = _expanded;

        _collapseTimer = DispatcherQueue.CreateTimer();
        _collapseTimer.Interval = TimeSpan.FromMilliseconds(300);
        _collapseTimer.IsRepeating = false;
        _collapseTimer.Tick += (_, _) => Collapse();

        Root.PointerMoved += (_, _) => _collapseTimer.Stop();
        Root.Loaded += (_, _) => Root.XamlRoot.Changed += OnXamlRootChanged;

        ApplyTexts();
        ApplyStyle();
        Log.Info($"Notch sẵn sàng: kiểu {_style}, tỉ lệ {_scale:0.##}, ghim mở {_pinned}");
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
        ResultText.Text = "";
        var target = NotchGeometry.Frame(_style, expanded: false);
        _visual.Animate(_style, target, onDone: () => DispatcherQueue.TryEnqueue(() =>
        {
            // Rê chuột vào lại giữa chừng thì giữ cửa sổ lớn.
            if (_expanded) return;
            Place(target);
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
        _visual.Set(_style, f, f.WindowWidth, f.WindowHeight);

        var open = NotchGeometry.Frame(_style, expanded: true);
        Card.Width = open.ShapeWidth - 56;
        Card.Height = NotchGeometry.ExpandedBodyHeight - 16;
        Card.Margin = new Thickness(0, open.ShapeTop + NotchGeometry.CollapsedHeight + 4, 0, 0);

        NotchStyleButton.Opacity = _style == NotchStyle.Notch ? 1 : 0.55;
        IslandStyleButton.Opacity = _style == NotchStyle.Island ? 1 : 0.55;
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

    private void ApplyTexts()
    {
        HeaderText.Text = L("Claude Code xin chạy lệnh", "Claude Code wants to run a command");
        CommandText.Text = "npm test -- --watch=false";
        DenyButton.Content = L("Từ chối", "Deny");
        AlwaysButton.Content = L("Luôn cho phép", "Always allow");
        AllowButton.Content = L("Cho phép", "Allow");
        NotchStyleButton.Content = "Notch";
        IslandStyleButton.Content = L("Đảo", "Island");
        ReportButton.Content = L("Gửi báo lỗi", "Report a bug");
        QuitButton.Content = L("Thoát", "Quit");
    }

    private void OnAllow(object sender, RoutedEventArgs e) => FakeDecision(L("Đã cho phép", "Allowed"), "allow");
    private void OnDeny(object sender, RoutedEventArgs e) => FakeDecision(L("Đã từ chối", "Denied"), "deny");
    private void OnAlways(object sender, RoutedEventArgs e) => FakeDecision(L("Luôn cho phép lệnh này", "Always allowed"), "always");

    private void FakeDecision(string text, string kind)
    {
        ResultText.Text = text;
        Log.Info($"Thẻ giả: {kind}");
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
            ResultText.Text = L("Đã lưu gói báo lỗi ra Desktop", "Bug report saved to Desktop");
            Process.Start(new ProcessStartInfo("explorer.exe", $"/select,\"{zip}\"") { UseShellExecute = true });
            await Windows.System.Launcher.LaunchUriAsync(
                new Uri("https://github.com/letoan1/notch-app/issues/new?template=windows-bug.yml"));
        }
        catch (Exception ex)
        {
            Log.Error("Tạo gói báo lỗi thất bại", ex);
            ResultText.Text = L("Không tạo được gói báo lỗi", "Couldn't create the bug report");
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
