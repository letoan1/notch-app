using System.Text;

namespace Roost.Core;

/// <summary>
/// Log file xoay vòng (roost.log, tối đa 1 MB, giữ 3 file cũ). Không bao giờ ghi token hay nội dung lệnh Claude Code.
/// Chưa Configure thì chỉ bỏ qua.
/// </summary>
public static class Log
{
    public const long MaxBytes = 1_000_000;
    public const int Keep = 3;

    private static readonly object Lock = new();
    private static string? _dir;

    public static string? Directory => _dir;
    public static string? CurrentFile => _dir == null ? null : Path.Combine(_dir, "roost.log");

    public static void Configure(string dir)
    {
        lock (Lock)
        {
            System.IO.Directory.CreateDirectory(dir);
            _dir = dir;
        }
    }

    public static void Info(string message) => Write("INFO", message);
    public static void Warn(string message) => Write("WARN", message);
    public static void Error(string message, Exception? e = null) =>
        Write("ERROR", e == null ? message : $"{message}: {e.GetType().Name}: {e.Message}");

    private static void Write(string level, string message)
    {
        lock (Lock)
        {
            if (_dir == null) return;
            try
            {
                var file = Path.Combine(_dir, "roost.log");
                if (File.Exists(file) && new FileInfo(file).Length > MaxBytes) Rotate(file);
                File.AppendAllText(file, $"{DateTime.Now:yyyy-MM-dd HH:mm:ss.fff} {level} {message}\n", Encoding.UTF8);
            }
            catch (IOException) { }
            catch (UnauthorizedAccessException) { }
        }
    }

    private static void Rotate(string file)
    {
        for (var i = Keep; i >= 1; i--)
        {
            var src = i == 1 ? file : $"{file}.{i - 1}";
            var dst = $"{file}.{i}";
            if (File.Exists(src)) File.Move(src, dst, overwrite: true);
        }
    }
}
