using Roost.Core;

// Log là static: chạy tuần tự để các test không ghi chồng lên nhau.
[assembly: CollectionBehavior(DisableTestParallelization = true)]

namespace Roost.Tests;

public class NotchGeometryTests
{
    private static IEnumerable<Pt> Points(IReadOnlyList<Seg> segs) => segs.SelectMany(s => s switch
    {
        MoveTo m => new[] { m.P },
        LineTo l => new[] { l.P },
        QuadTo q => new[] { q.C, q.P },
        CubicTo c => new[] { c.C1, c.C2, c.P },
        _ => Array.Empty<Pt>(),
    });

    private static string Shape(IReadOnlyList<Seg> segs) => string.Join(",", segs.Select(s => s.GetType().Name));

    [Theory]
    [InlineData(NotchStyle.Notch)]
    [InlineData(NotchStyle.Island)]
    public void CollapsedAndExpandedHaveSameCommandSequence(NotchStyle style)
    {
        // PathKeyFrameAnimation chỉ nội suy được giữa hai đường cùng cấu trúc.
        var a = NotchGeometry.Build(style, NotchGeometry.Frame(style, expanded: false));
        var b = NotchGeometry.Build(style, NotchGeometry.Frame(style, expanded: true));
        Assert.Equal(Shape(a), Shape(b));
    }

    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public void NotchSpansFullWidthAtTopEdge(bool expanded)
    {
        var f = NotchGeometry.Frame(NotchStyle.Notch, expanded);
        var pts = Points(NotchGeometry.Build(NotchStyle.Notch, f)).ToList();
        Assert.Equal(-f.ShapeWidth / 2, pts.Min(p => p.X), 3);
        Assert.Equal(f.ShapeWidth / 2, pts.Max(p => p.X), 3);
        Assert.Equal(0, pts.Min(p => p.Y), 3);
        Assert.Equal(f.ShapeHeight, pts.Max(p => p.Y), 3);
        // Hai tai bắt đầu và kết thúc ở mép trên.
        Assert.Contains(new Pt(-f.ShapeWidth / 2, 0), pts);
        Assert.Contains(new Pt(f.ShapeWidth / 2, 0), pts);
    }

    [Fact]
    public void NotchFrameSitsFlushAgainstTopEdge()
    {
        var f = NotchGeometry.Frame(NotchStyle.Notch, expanded: false);
        Assert.Equal(0, f.ShapeTop);
        Assert.Equal(f.ShapeWidth, f.WindowWidth);
        Assert.Equal(f.ShapeHeight, f.WindowHeight);
    }

    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public void IslandBodyIsInsetByEarsAndHasShadowRoom(bool expanded)
    {
        var f = NotchGeometry.Frame(NotchStyle.Island, expanded);
        Assert.Equal(NotchGeometry.IslandGap, f.ShapeTop);
        Assert.True(f.WindowWidth > f.ShapeWidth);
        Assert.True(f.WindowHeight > f.ShapeTop + f.ShapeHeight);

        var pts = Points(NotchGeometry.Build(NotchStyle.Island, f)).ToList();
        var body = f.ShapeWidth - f.TopRadius * 2;
        Assert.Equal(-body / 2, pts.Min(p => p.X), 3);
        Assert.Equal(body / 2, pts.Max(p => p.X), 3);
    }

    [Fact]
    public void CollapsedIslandIsACapsule()
    {
        // Bán kính 99 bị kẹp về nửa chiều cao: hai đầu tròn hẳn.
        var f = NotchGeometry.Frame(NotchStyle.Island, expanded: false);
        var segs = NotchGeometry.Build(NotchStyle.Island, f);
        var firstCorner = (CubicTo)segs[2];
        Assert.Equal(f.ShapeHeight / 2, firstCorner.P.Y, 3);
    }

    [Fact]
    public void BodyWidthMatchesBetweenStylesWhenCollapsed()
    {
        // Đổi kiểu không làm nội dung trong notch lệch chỗ.
        var notch = NotchGeometry.Frame(NotchStyle.Notch, false);
        var island = NotchGeometry.Frame(NotchStyle.Island, false);
        Assert.Equal(notch.ShapeWidth - notch.TopRadius * 2, island.ShapeWidth - island.TopRadius * 2, 3);
        Assert.Equal(NotchGeometry.CollapsedWidth, notch.ShapeWidth - notch.TopRadius * 2, 3);
    }

    [Fact]
    public void RadiiMatchMacNotchModel()
    {
        Assert.Equal(6, NotchGeometry.TopRadius(card: false));
        Assert.Equal(14, NotchGeometry.TopRadius(card: true));
        Assert.Equal(10, NotchGeometry.BottomRadius(NotchStyle.Notch, card: false));
        Assert.Equal(24, NotchGeometry.BottomRadius(NotchStyle.Notch, card: true));
        Assert.Equal(99, NotchGeometry.BottomRadius(NotchStyle.Island, card: false));
        Assert.Equal(22, NotchGeometry.BottomRadius(NotchStyle.Island, card: true));
    }

    [Theory]
    [InlineData(NotchStyle.Notch)]
    [InlineData(NotchStyle.Island)]
    public void FlattenKeepsEndpointsAndBounds(NotchStyle style)
    {
        var f = NotchGeometry.Frame(style, expanded: false);
        var segs = NotchGeometry.Build(style, f);
        var flat = NotchGeometry.Flatten(segs, steps: 6);
        var curves = segs.Count(s => s is QuadTo or CubicTo);
        var lines = segs.Count(s => s is MoveTo or LineTo);
        Assert.Equal(lines + curves * 6, flat.Count);

        // Điểm cuối của từng đoạn phải có trong đa giác.
        foreach (var s in segs)
        {
            var end = s switch { MoveTo m => m.P, LineTo l => l.P, QuadTo q => q.P, CubicTo c => c.P, _ => (Pt?)null };
            if (end is { } e) Assert.Contains(flat, p => Math.Abs(p.X - e.X) < 0.01 && Math.Abs(p.Y - e.Y) < 0.01);
        }
        // Bézier nằm trong bao lồi của điểm điều khiển: không vượt khung.
        Assert.All(flat, p => Assert.InRange(p.X, -f.ShapeWidth / 2 - 0.01f, f.ShapeWidth / 2 + 0.01f));
        Assert.All(flat, p => Assert.InRange(p.Y, -0.01f, f.ShapeHeight + 0.01f));
    }

    [Fact]
    public void TinyNotchDoesNotProduceInvertedCurves()
    {
        var segs = NotchGeometry.Build(NotchStyle.Notch, width: 20, height: 8, topRadius: 6, bottomRadius: 24);
        var pts = Points(segs).ToList();
        Assert.All(pts, p => Assert.InRange(p.X, -10f, 10f));
        Assert.All(pts, p => Assert.InRange(p.Y, 0f, 8f));
    }
}
