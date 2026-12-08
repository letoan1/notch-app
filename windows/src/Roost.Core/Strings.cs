using System.Globalization;

namespace Roost.Core;

public enum AppLanguage { Auto, Vietnamese, English }

/// <summary>Chuỗi song ngữ, cùng quy ước L("tiếng Việt", "English") của bản macOS.</summary>
public static class Strings
{
    public static AppLanguage Language { get; set; } = AppLanguage.Auto;

    public static bool IsVietnamese => Language switch
    {
        AppLanguage.Vietnamese => true,
        AppLanguage.English => false,
        _ => CultureInfo.CurrentUICulture.TwoLetterISOLanguageName == "vi",
    };

    public static string L(string vi, string en) => IsVietnamese ? vi : en;
}
