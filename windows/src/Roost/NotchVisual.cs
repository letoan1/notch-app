using System.Numerics;
using Microsoft.Graphics.Canvas;
using Microsoft.Graphics.Canvas.Geometry;
using Microsoft.UI;
using Microsoft.UI.Composition;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Hosting;
using Roost.Core;

namespace Roost;

/// <summary>
/// Hình notch / đảo vẽ bằng Composition: một ShapeVisual trong LayerVisual (để có bóng đổ cho đảo).
/// Animation chạy trên luồng compositor như Core Animation; lúc đứng yên không tốn CPU.
/// </summary>
internal sealed class NotchVisual
{
    private static readonly TimeSpan Duration = TimeSpan.FromMilliseconds(320);

    private readonly Compositor _compositor;
    private readonly LayerVisual _layer;
    private readonly ShapeVisual _shapes;
    private readonly CompositionSpriteShape _sprite;
    private readonly CompositionPathGeometry _geometry;
    private readonly DropShadow _shadow;
    private readonly bool _shadowEnabled;
    private readonly CompositionEasingFunction _easing;

    /// <param name="debugFill">Tô màu cam thay vì đen để thấy hình có được vẽ không (cờ --debug-shape).</param>
    /// <param name="shadow">Chỉ bật khi cửa sổ trong suốt thật; cắt vùng thì bóng không lộ ra ngoài mà còn loang thành dải mờ ở mép trên.</param>
    public NotchVisual(UIElement host, bool debugFill = false, bool shadow = false)
    {
        _shadowEnabled = shadow;
        _compositor = ElementCompositionPreview.GetElementVisual(host).Compositor;
        _geometry = _compositor.CreatePathGeometry();
        _sprite = _compositor.CreateSpriteShape(_geometry);
        _sprite.FillBrush = _compositor.CreateColorBrush(
            debugFill ? Microsoft.UI.ColorHelper.FromArgb(255, 217, 120, 87) : Colors.Black);
        _shapes = _compositor.CreateShapeVisual();
        _shapes.Shapes.Add(_sprite);
        _shadow = _compositor.CreateDropShadow();
        _shadow.BlurRadius = 16;
        _shadow.Offset = new Vector3(0, 3, 0);
        _shadow.Color = Colors.Black;
        _layer = _compositor.CreateLayerVisual();
        _layer.Children.InsertAtTop(_shapes);
        // Gần giống spring mở notch của bản Mac: vọt nhanh, dừng mềm.
        _easing = _compositor.CreateCubicBezierEasingFunction(new Vector2(0.2f, 0.9f), new Vector2(0.25f, 1f));
        ElementCompositionPreview.SetElementChildVisual(host, _layer);
    }

    /// <summary>Đặt hình ngay, không animation (lúc mở app, đổi kiểu).</summary>
    public void Set(NotchStyle style, NotchFrame frame, float windowWidth, float windowHeight)
    {
        Resize(windowWidth, windowHeight, frame);
        try
        {
            _geometry.Path = ToPath(NotchGeometry.Build(style, frame));
        }
        catch (Exception e)
        {
            Log.Error("Không dựng được đường notch", e);
        }
        // Chỉ đảo có bóng, và chỉ khi không cắt vùng: bóng mờ 16 loang thành dải ~12 px ở mép trên hình.
        _shadow.Opacity = 0.35f;
        _layer.Shadow = _shadowEnabled && style == NotchStyle.Island ? _shadow : null;
        Log.Info($"Hình notch: kiểu {style}, cửa sổ {windowWidth}x{windowHeight}, khung {frame.ShapeWidth}x{frame.ShapeHeight}");
    }

    /// <summary>Đổi cỡ vùng vẽ khi cửa sổ đổi cỡ. Đường vẽ tính từ đường giữa nên chỉ dời Offset.</summary>
    public void Resize(float windowWidth, float windowHeight, NotchFrame frame)
    {
        var size = new Vector2(windowWidth, windowHeight);
        _layer.Size = size;
        _shapes.Size = size;
        _sprite.Offset = new Vector2(windowWidth / 2, frame.ShapeTop);
    }

    /// <summary>Nội suy đường vẽ sang khung mới (cùng kiểu). onDone chạy trên luồng UI khi animation xong.</summary>
    public void Animate(NotchStyle style, NotchFrame target, Action? onDone = null)
    {
        var batch = _compositor.CreateScopedBatch(CompositionBatchTypes.Animation);
        var anim = _compositor.CreatePathKeyFrameAnimation();
        anim.InsertKeyFrame(1f, ToPath(NotchGeometry.Build(style, target)), _easing);
        anim.Duration = Duration;
        _geometry.StartAnimation("Path", anim);
        batch.End();
        if (onDone != null) batch.Completed += (_, _) => onDone();
    }

    private static CompositionPath ToPath(IReadOnlyList<Seg> segs)
    {
        using var builder = new CanvasPathBuilder(CanvasDevice.GetSharedDevice());
        var open = false;
        foreach (var s in segs)
        {
            switch (s)
            {
                case MoveTo m:
                    if (open) builder.EndFigure(CanvasFigureLoop.Closed);
                    builder.BeginFigure(V(m.P));
                    open = true;
                    break;
                case LineTo l: builder.AddLine(V(l.P)); break;
                case QuadTo q: builder.AddQuadraticBezier(V(q.C), V(q.P)); break;
                case CubicTo c: builder.AddCubicBezier(V(c.C1), V(c.C2), V(c.P)); break;
                case Close:
                    builder.EndFigure(CanvasFigureLoop.Closed);
                    open = false;
                    break;
            }
        }
        if (open) builder.EndFigure(CanvasFigureLoop.Closed);
        return new CompositionPath(CanvasGeometry.CreatePath(builder));
    }

    private static Vector2 V(Pt p) => new(p.X, p.Y);
}
