using System.IO.Compression;
using System.Text;
using Roost.Core;

namespace Roost.Tests;

public sealed class TempDir : IDisposable
{
    public string Path { get; } = System.IO.Path.Combine(System.IO.Path.GetTempPath(), "roost-test-" + Guid.NewGuid().ToString("N"));
    public TempDir() => Directory.CreateDirectory(Path);
    public string File(string name) => System.IO.Path.Combine(Path, name);
    public void Dispose() { try { Directory.Delete(Path, recursive: true); } catch (IOException) { } }
}

/// <summary>Bản giả của DPAPI: đảo bit, đủ để chắc file không chứa chữ rõ.</summary>
public sealed class XorProtector : ISecretProtector
{
    public byte[] Protect(byte[] plain) => plain.Select(b => (byte)(b ^ 0x5A)).ToArray();
    public byte[] Unprotect(byte[] cipher) => cipher.Length > 0 && cipher[0] == 0xFF
        ? throw new InvalidDataException("hỏng")
        : cipher.Select(b => (byte)(b ^ 0x5A)).ToArray();
}

public class SettingsTests
{
    [Fact]
    public void MissingFileGivesDefaults()
    {
        using var d = new TempDir();
        var s = new SettingsStore(d.File("settings.json"));
        Assert.Equal(NotchStyle.Notch, s.Data.NotchStyle);
        Assert.Equal(AppLanguage.Auto, s.Data.Language);
    }

    [Fact]
    public void CorruptFileGivesDefaults()
    {
        using var d = new TempDir();
        File.WriteAllText(d.File("settings.json"), "{ không phải json");
        Assert.Equal(NotchStyle.Notch, new SettingsStore(d.File("settings.json")).Data.NotchStyle);
    }

    [Fact]
    public void UpdatePersistsAndNotifies()
    {
        using var d = new TempDir();
        var file = d.File("sub/settings.json");
        var s = new SettingsStore(file);
        var fired = 0;
        s.Changed += () => fired++;
        s.Update(x => { x.NotchStyle = NotchStyle.Island; x.Language = AppLanguage.English; });

        Assert.Equal(1, fired);
        var again = new SettingsStore(file);
        Assert.Equal(NotchStyle.Island, again.Data.NotchStyle);
        Assert.Equal(AppLanguage.English, again.Data.Language);
        Assert.Contains("\"Island\"", File.ReadAllText(file));
    }
}

public class VaultTests
{
    [Fact]
    public void WriteReadDelete()
    {
        using var d = new TempDir();
        var v = new Vault(d.File("vault.bin"), new XorProtector());
        Assert.Null(v.Read("anthropic"));
        v.Write("anthropic", "sk-test-123");
        Assert.Equal("sk-test-123", v.Read("anthropic"));

        var fresh = new Vault(d.File("vault.bin"), new XorProtector());
        Assert.Equal("sk-test-123", fresh.Read("anthropic"));

        fresh.Write("anthropic", null);
        Assert.Null(new Vault(d.File("vault.bin"), new XorProtector()).Read("anthropic"));
    }

    [Fact]
    public void FileHoldsNoPlaintext()
    {
        using var d = new TempDir();
        new Vault(d.File("vault.bin"), new XorProtector()).Write("k", "bi-mat-rat-dai");
        Assert.DoesNotContain("bi-mat-rat-dai", Encoding.UTF8.GetString(File.ReadAllBytes(d.File("vault.bin"))));
    }

    [Fact]
    public void CorruptFileIsTreatedAsEmpty()
    {
        using var d = new TempDir();
        File.WriteAllBytes(d.File("vault.bin"), new byte[] { 0xFF, 1, 2, 3 });
        var v = new Vault(d.File("vault.bin"), new XorProtector());
        Assert.Null(v.Read("k"));
        v.Write("k", "moi");
        Assert.Equal("moi", new Vault(d.File("vault.bin"), new XorProtector()).Read("k"));
    }
}

public class LogTests
{
    [Fact]
    public void RotatesAndKeepsLimitedFiles()
    {
        using var d = new TempDir();
        Log.Configure(d.Path);
        var line = new string('x', 10_000);
        for (var i = 0; i < 450; i++) Log.Info(line);

        var files = Directory.GetFiles(d.Path, "roost.log*");
        Assert.Contains(d.File("roost.log"), files);
        Assert.True(files.Length <= Log.Keep + 1);
        Assert.All(files, f => Assert.True(new FileInfo(f).Length <= Log.MaxBytes + 20_000));
    }
}

public class BugReportTests
{
    [Fact]
    public void ZipHasInfoLogsAndScreenshotButNoSecrets()
    {
        using var d = new TempDir();
        var logs = Path.Combine(d.Path, "logs");
        Directory.CreateDirectory(logs);
        File.WriteAllText(Path.Combine(logs, "roost.log"), "dong log\n");
        File.WriteAllText(Path.Combine(d.Path, "vault.bin"), "khong duoc vao goi");

        var zipPath = BugReport.Create(Path.Combine(d.Path, "out"), logs,
            new Dictionary<string, string> { ["Windows"] = "10.0.26100", ["DPI"] = "150%" },
            screenshotPng: new byte[] { 0x89, 0x50, 0x4E, 0x47 },
            now: new DateTime(2026, 12, 8, 10, 0, 0));

        Assert.EndsWith("roost-report-20261208-100000.zip", zipPath);
        using var zip = ZipFile.OpenRead(zipPath);
        var names = zip.Entries.Select(e => e.FullName).ToList();
        Assert.Contains("info.txt", names);
        Assert.Contains("logs/roost.log", names);
        Assert.Contains("notch.png", names);
        Assert.DoesNotContain(names, n => n.Contains("vault") || n.Contains("settings"));

        using var r = new StreamReader(zip.GetEntry("info.txt")!.Open());
        Assert.Contains("DPI: 150%", r.ReadToEnd());
    }
}

public class StringsTests
{
    [Fact]
    public void PicksLanguageFromSetting()
    {
        var old = Strings.Language;
        try
        {
            Strings.Language = AppLanguage.Vietnamese;
            Assert.Equal("Cho phép", Strings.L("Cho phép", "Allow"));
            Strings.Language = AppLanguage.English;
            Assert.Equal("Allow", Strings.L("Cho phép", "Allow"));
        }
        finally { Strings.Language = old; }
    }
}
