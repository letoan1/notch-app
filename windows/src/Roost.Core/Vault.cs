using System.Text;
using System.Text.Json;

namespace Roost.Core;

/// <summary>Mã hoá kho. Trên Windows là DPAPI (CurrentUser); test dùng bản giả.</summary>
public interface ISecretProtector
{
    byte[] Protect(byte[] plain);
    byte[] Unprotect(byte[] cipher);
}

/// <summary>
/// Mọi bí mật trong MỘT file mã hoá, đọc một lần mỗi lần chạy rồi giữ trong bộ nhớ, như Keychain.swift.
/// Không đọc lúc mở app: dùng cờ SettingsData.HasKey. File hỏng thì coi như kho rỗng.
/// </summary>
public sealed class Vault
{
    private readonly string _file;
    private readonly ISecretProtector _protector;
    private readonly object _lock = new();
    private Dictionary<string, string>? _cache;

    public Vault(string file, ISecretProtector protector)
    {
        _file = file;
        _protector = protector;
    }

    public string? Read(string key)
    {
        lock (_lock)
        {
            return LoadLocked().TryGetValue(key, out var v) && v.Length > 0 ? v : null;
        }
    }

    /// <summary>value rỗng hoặc null thì xoá khoá.</summary>
    public void Write(string key, string? value)
    {
        lock (_lock)
        {
            var map = LoadLocked();
            if (string.IsNullOrEmpty(value)) map.Remove(key); else map[key] = value;
            var plain = JsonSerializer.SerializeToUtf8Bytes(map);
            Directory.CreateDirectory(Path.GetDirectoryName(_file)!);
            var tmp = _file + ".tmp";
            File.WriteAllBytes(tmp, _protector.Protect(plain));
            File.Move(tmp, _file, overwrite: true);
        }
    }

    private Dictionary<string, string> LoadLocked()
    {
        if (_cache != null) return _cache;
        _cache = new Dictionary<string, string>();
        try
        {
            if (File.Exists(_file))
            {
                var plain = _protector.Unprotect(File.ReadAllBytes(_file));
                _cache = JsonSerializer.Deserialize<Dictionary<string, string>>(Encoding.UTF8.GetString(plain))
                         ?? new Dictionary<string, string>();
            }
        }
        catch (Exception e)
        {
            // Không ghi nội dung, chỉ loại lỗi.
            Log.Warn($"vault.bin không đọc được ({e.GetType().Name}), coi như rỗng");
        }
        return _cache;
    }
}
