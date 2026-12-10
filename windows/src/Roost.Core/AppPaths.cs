namespace Roost.Core;

/// <summary>Thư mục dữ liệu. Biến ROOST_DATA_DIR đổi gốc (dùng cho test và chụp ảnh trên CI).</summary>
public sealed class AppPaths
{
    public string Roaming { get; }   // %APPDATA%\Roost: settings.json, vault.bin
    public string Local { get; }     // %LOCALAPPDATA%\Roost: logs

    public AppPaths(string roaming, string local)
    {
        Roaming = roaming;
        Local = local;
    }

    public string SettingsFile => Path.Combine(Roaming, "settings.json");
    public string VaultFile => Path.Combine(Roaming, "vault.bin");
    public string LogDir => Path.Combine(Local, "logs");

    public static AppPaths Default()
    {
        var overrideDir = Environment.GetEnvironmentVariable("ROOST_DATA_DIR");
        if (!string.IsNullOrEmpty(overrideDir))
            return new AppPaths(Path.Combine(overrideDir, "roaming"), Path.Combine(overrideDir, "local"));
        return new AppPaths(
            Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "Roost"),
            Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Roost"));
    }
}
