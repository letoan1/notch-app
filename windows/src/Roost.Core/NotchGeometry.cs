namespace Roost.Core;

public readonly record struct Pt(float X, float Y);

/// <summary>Một đoạn đường vẽ. App đổi sang CanvasPathBuilder (Win2D) để làm CompositionPath.</summary>
public abstract record Seg;
public sealed record MoveTo(Pt P) : Seg;
public sealed record LineTo(Pt P) : Seg;
public sealed record QuadTo(Pt C, Pt P) : Seg;
public sealed record CubicTo(Pt C1, Pt C2, Pt P) : Seg;
public sealed record Close : Seg;

/// <summary>Khung của notch trong cửa sổ (đơn vị DIP). Cửa sổ ôm sát khung + lề bóng đổ của đảo.</summary>
public readonly record struct NotchFrame(
    float WindowWidth, float WindowHeight,
    float ShapeTop, float ShapeWidth, float ShapeHeight,
    float TopRadius, float BottomRadius);

/// <summary>
/// Hình notch / đảo, port từ Sources/Notch/NotchShape.swift và số đo ở NotchModel.swift.
/// Toạ độ X tính từ đường giữa (từ -w/2 tới w/2), Y từ mép trên của khung: đổi bề rộng cửa sổ không phải dựng lại đường.
/// Mỗi kiểu luôn ra cùng một chuỗi lệnh ở mọi kích thước, để PathKeyFrameAnimation nội suy được.
/// </summary>
public static class NotchGeometry
{
    // Màn không có notch thật: notch vẽ 190 x 30 (bản Mac dùng chiều cao menu bar, Windows không có).
    public const float CollapsedWidth = 190;
    public const float CollapsedHeight = 30;
    public const float ExpandedWidth = 620;
    public const float ExpandedBodyHeight = 154;
    public const float IslandGap = 5;
    /// <summary>Lề để bóng đổ của đảo không bị cắt.</summary>
    public const float IslandShadowMargin = 18;

    public static float TopRadius(bool card) => card ? 14 : 6;

    public static float BottomRadius(NotchStyle style, bool card) =>
        style == NotchStyle.Island ? (card ? 22 : 99) : (card ? 24 : 10);

    public static NotchFrame Frame(NotchStyle style, bool expanded)
    {
        var top = TopRadius(expanded);
        var bottom = BottomRadius(style, expanded);
        // Như bản Mac: khung gồm hai "tai" mỗi bên rộng topRadius; đảo lùi thân vào đúng chừng đó.
        var w = expanded ? ExpandedWidth : CollapsedWidth + top * 2;
        var h = expanded ? CollapsedHeight + ExpandedBodyHeight : CollapsedHeight;
        if (style == NotchStyle.Notch)
            return new NotchFrame(w, h, 0, w, h, top, bottom);
        var m = IslandShadowMargin;
        return new NotchFrame(w + m * 2, IslandGap + h + m, IslandGap, w, h, top, bottom);
    }

    public static IReadOnlyList<Seg> Build(NotchStyle style, float width, float height, float topRadius, float bottomRadius) =>
        style == NotchStyle.Island
            ? Island(width - topRadius * 2, height, bottomRadius)
            : Notch(width, height, topRadius, bottomRadius);

    public static IReadOnlyList<Seg> Build(NotchStyle style, NotchFrame f) =>
        Build(style, f.ShapeWidth, f.ShapeHeight, f.TopRadius, f.BottomRadius);

    /// <summary>
    /// Làm phẳng đường cong thành đa giác (cho SetWindowRgn ở chế độ cắt vùng). Mỗi đường cong chia `steps` đoạn.
    /// </summary>
    public static List<Pt> Flatten(IReadOnlyList<Seg> segs, int steps = 8)
    {
        var pts = new List<Pt>();
        var cur = new Pt(0, 0);
        foreach (var s in segs)
        {
            switch (s)
            {
                case MoveTo m: cur = m.P; pts.Add(cur); break;
                case LineTo l: cur = l.P; pts.Add(cur); break;
                case QuadTo q:
                    for (var i = 1; i <= steps; i++)
                    {
                        float t = (float)i / steps, u = 1 - t;
                        pts.Add(new Pt(u * u * cur.X + 2 * u * t * q.C.X + t * t * q.P.X,
                                       u * u * cur.Y + 2 * u * t * q.C.Y + t * t * q.P.Y));
                    }
                    cur = q.P;
                    break;
                case CubicTo c:
                    for (var i = 1; i <= steps; i++)
                    {
                        float t = (float)i / steps, u = 1 - t;
                        float a = u * u * u, b = 3 * u * u * t, d = 3 * u * t * t, e = t * t * t;
                        pts.Add(new Pt(a * cur.X + b * c.C1.X + d * c.C2.X + e * c.P.X,
                                       a * cur.Y + b * c.C1.Y + d * c.C2.Y + e * c.P.Y));
                    }
                    cur = c.P;
                    break;
            }
        }
        return pts;
    }

    /// <summary>Mép trên phẳng, hai góc lõm ("tai"), đáy bo tròn. Giống NotchShape.path (không pixel).</summary>
    private static IReadOnlyList<Seg> Notch(float w, float h, float t, float b)
    {
        float minX = -w / 2, maxX = w / 2;
        b = Math.Min(b, Math.Max(0, (w - t * 2) / 2));
        b = Math.Min(b, Math.Max(0, h - t));
        return new Seg[]
        {
            new MoveTo(new Pt(minX, 0)),
            new QuadTo(new Pt(minX + t, 0), new Pt(minX + t, t)),
            new LineTo(new Pt(minX + t, h - b)),
            new QuadTo(new Pt(minX + t, h), new Pt(minX + t + b, h)),
            new LineTo(new Pt(maxX - t - b, h)),
            new QuadTo(new Pt(maxX - t, h), new Pt(maxX - t, h - b)),
            new LineTo(new Pt(maxX - t, t)),
            new QuadTo(new Pt(maxX - t, 0), new Pt(maxX, 0)),
            new Close(),
        };
    }

    /// <summary>Viên nổi: bo cả bốn góc, bán kính kẹp ở nửa chiều cao (thu gọn = con nhộng).</summary>
    private static IReadOnlyList<Seg> Island(float w, float h, float radius)
    {
        var r = Math.Max(0, Math.Min(radius, Math.Min(h / 2, w / 2)));
        // Hệ số xấp xỉ cung tròn bằng Bézier bậc ba.
        var k = r * 0.5523f;
        float l = -w / 2, rt = w / 2, top = 0, bot = h;
        return new Seg[]
        {
            new MoveTo(new Pt(l + r, top)),
            new LineTo(new Pt(rt - r, top)),
            new CubicTo(new Pt(rt - r + k, top), new Pt(rt, top + r - k), new Pt(rt, top + r)),
            new LineTo(new Pt(rt, bot - r)),
            new CubicTo(new Pt(rt, bot - r + k), new Pt(rt - r + k, bot), new Pt(rt - r, bot)),
            new LineTo(new Pt(l + r, bot)),
            new CubicTo(new Pt(l + r - k, bot), new Pt(l, bot - r + k), new Pt(l, bot - r)),
            new LineTo(new Pt(l, top + r)),
            new CubicTo(new Pt(l, top + r - k), new Pt(l + r - k, top), new Pt(l + r, top)),
            new Close(),
        };
    }
}
