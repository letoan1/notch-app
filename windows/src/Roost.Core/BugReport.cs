using System.IO.Compression;
using System.Text;

namespace Roost.Core;

/// <summary>
/// Gói báo lỗi cho người thử: log + thông tin máy + ảnh chụp notch, nén thành một zip để đính vào issue.
/// Không có settings.json hay vault.bin trong gói.
/// </summary>
public static class BugReport
{
    public static string Create(string outputDir, string? logDir, IReadOnlyDictionary<string, string> info,
                                byte[]? screenshotPng = null, DateTime? now = null)
    {
        System.IO.Directory.CreateDirectory(outputDir);
        var stamp = (now ?? DateTime.Now).ToString("yyyyMMdd-HHmmss");
        var zipPath = Path.Combine(outputDir, $"roost-report-{stamp}.zip");
        if (File.Exists(zipPath)) File.Delete(zipPath);

        using var zip = ZipFile.Open(zipPath, ZipArchiveMode.Create);

        var text = new StringBuilder();
        foreach (var (k, v) in info) text.Append(k).Append(": ").Append(v).Append('\n');
        WriteEntry(zip, "info.txt", Encoding.UTF8.GetBytes(text.ToString()));

        if (logDir != null && System.IO.Directory.Exists(logDir))
        {
            foreach (var f in System.IO.Directory.GetFiles(logDir, "roost.log*"))
            {
                // Đọc chung để không đụng tiến trình đang ghi log.
                using var fs = new FileStream(f, FileMode.Open, FileAccess.Read, FileShare.ReadWrite);
                using var ms = new MemoryStream();
                fs.CopyTo(ms);
                WriteEntry(zip, "logs/" + Path.GetFileName(f), ms.ToArray());
            }
        }

        if (screenshotPng is { Length: > 0 }) WriteEntry(zip, "notch.png", screenshotPng);
        return zipPath;
    }

    private static void WriteEntry(ZipArchive zip, string name, byte[] data)
    {
        using var s = zip.CreateEntry(name, CompressionLevel.Optimal).Open();
        s.Write(data);
    }
}
