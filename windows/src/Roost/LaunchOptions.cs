using Roost.Core;

namespace Roost;

/// <summary>
/// Cờ dòng lệnh cho bản thử và chụp ảnh trên CI:
///   --style notch|island   kiểu lúc mở (không ghi vào cài đặt)
///   --expanded             mở sẵn, ghim, không đóng khi rời chuột
///   --lang vi|en           ngôn ngữ (không ghi vào cài đặt)
///   --quit-after GIÂY      tự thoát (CI)
///   --shape alpha          chỉ dùng nền trong suốt theo alpha, không cắt vùng (thử nghiệm; WinUI 3 hiện ra khối đen)
/// </summary>
public sealed record LaunchOptions(NotchStyle? Style, bool Expanded, AppLanguage? Language, int QuitAfterSeconds,
                                   bool RegionShape = true)
{
    public static LaunchOptions Parse(IReadOnlyList<string> args)
    {
        NotchStyle? style = null;
        AppLanguage? lang = null;
        var expanded = false;
        var quitAfter = 0;
        var region = true;
        for (var i = 0; i < args.Count; i++)
        {
            var next = i + 1 < args.Count ? args[i + 1] : "";
            switch (args[i])
            {
                case "--style":
                    style = next == "island" ? NotchStyle.Island : NotchStyle.Notch; i++; break;
                case "--expanded":
                    expanded = true; break;
                case "--lang":
                    lang = next == "vi" ? AppLanguage.Vietnamese : AppLanguage.English; i++; break;
                case "--shape":
                    region = next != "alpha"; i++; break;
                case "--quit-after":
                    int.TryParse(next, out quitAfter); i++; break;
            }
        }
        return new LaunchOptions(style, expanded, lang, quitAfter, region);
    }
}
