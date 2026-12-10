using System.Diagnostics;
using Microsoft.UI.Xaml;
using Roost.Core;

namespace Roost;

public partial class App : Application
{
    public static AppPaths Paths { get; } = AppPaths.Default();
    public static SettingsStore Settings { get; private set; } = null!;
    public static Vault Vault { get; private set; } = null!;

    private NotchWindow? _notch;

    public App()
    {
        InitializeComponent();
        UnhandledException += (_, e) => Log.Error("UnhandledException", e.Exception);
    }

    protected override void OnLaunched(LaunchActivatedEventArgs args)
    {
        var started = Stopwatch.StartNew();
        Log.Configure(Paths.LogDir);
        Log.Info($"Roost {typeof(App).Assembly.GetName().Version} khởi động, Windows {Environment.OSVersion.Version}");

        var options = LaunchOptions.Parse(Environment.GetCommandLineArgs().Skip(1).ToList());
        Settings = new SettingsStore(Paths.SettingsFile);
        // Không đọc kho lúc mở app; chỉ tạo đối tượng.
        Vault = new Vault(Paths.VaultFile, new DpapiProtector());
        Strings.Language = options.Language ?? Settings.Data.Language;

        _notch = new NotchWindow(options.Style ?? Settings.Data.NotchStyle, options.Expanded, options.RegionShape, options.DebugShape);
        _notch.Activate();

        if (options.QuitAfterSeconds > 0)
        {
            // Một lần, không lặp: chỉ dùng cho CI.
            var t = _notch.DispatcherQueue.CreateTimer();
            t.Interval = TimeSpan.FromSeconds(options.QuitAfterSeconds);
            t.IsRepeating = false;
            t.Tick += (_, _) => Exit();
            t.Start();
        }
        Log.Info($"Mở xong sau {started.ElapsedMilliseconds} ms");
    }
}
