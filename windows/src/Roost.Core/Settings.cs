using System.Text.Json;
using System.Text.Json.Serialization;

namespace Roost.Core;

/// <summary>Notch dính mép trên hoặc đảo nổi, như NoNotchStyle (.notch / .pill) bản macOS.</summary>
public enum NotchStyle { Notch, Island }

public sealed class SettingsData
{
    [JsonConverter(typeof(JsonStringEnumConverter))]
    public NotchStyle NotchStyle { get; set; } = NotchStyle.Notch;

    [JsonConverter(typeof(JsonStringEnumConverter))]
    public AppLanguage Language { get; set; } = AppLanguage.Auto;

    /// <summary>Cờ "đã có bí mật": lúc mở app đọc cờ này, không đọc kho (xem docs/KEYCHAIN.md).</summary>
    public Dictionary<string, bool> HasKey { get; set; } = new();
}

/// <summary>Cài đặt trong settings.json. File hỏng hoặc thiếu thì dùng mặc định, không ném lỗi.</summary>
public sealed class SettingsStore
{
    private static readonly JsonSerializerOptions Json = new() { WriteIndented = true };
    private readonly string _file;

    public SettingsData Data { get; private set; }
    public event Action? Changed;

    public SettingsStore(string file)
    {
        _file = file;
        Data = Load(file);
    }

    public static SettingsData Load(string file)
    {
        try
        {
            if (!File.Exists(file)) return new SettingsData();
            return JsonSerializer.Deserialize<SettingsData>(File.ReadAllText(file), Json) ?? new SettingsData();
        }
        catch (Exception e) when (e is JsonException or IOException or UnauthorizedAccessException)
        {
            Log.Warn($"settings.json không đọc được, dùng mặc định: {e.Message}");
            return new SettingsData();
        }
    }

    public void Update(Action<SettingsData> change)
    {
        change(Data);
        Save();
        Changed?.Invoke();
    }

    private void Save()
    {
        Directory.CreateDirectory(Path.GetDirectoryName(_file)!);
        var tmp = _file + ".tmp";
        File.WriteAllText(tmp, JsonSerializer.Serialize(Data, Json));
        File.Move(tmp, _file, overwrite: true);
    }
}
