using System.Globalization;
using Avalonia;
using Avalonia.Controls;
using Avalonia.Input;
using Avalonia.Media;
using Avalonia.Media.Imaging;
using Prometheus.Simulation;

namespace Prometheus.Presentation;

/// <summary>
/// Draws a scene with a skin and reports which tiles the pointer touches. Knows no rules, so the editor,
/// preview and player app can share it. Sizes inside <see cref="Render"/> are in art pixels.
/// </summary>
public sealed class BoardView : Control
{
    public static readonly StyledProperty<BoardScene?> SceneProperty = AvaloniaProperty.Register<BoardView, BoardScene?>(nameof(Scene));
    public static readonly StyledProperty<Skin?> SkinProperty = AvaloniaProperty.Register<BoardView, Skin?>(nameof(Skin));

    /// <summary>Room for the column and row numbers, and for sprites that overlap the tile above.</summary>
    private const double Edge = 12;

    private static readonly IBrush Shade = new SolidColorBrush(Color.Parse("#D0101418"));
    private static readonly IBrush ReachableFill = new SolidColorBrush(Color.Parse("#702A7FFF"));
    private static readonly IBrush TargetFill = new SolidColorBrush(Color.Parse("#70E02020"));
    private static readonly IPen GridLine = new Pen(new SolidColorBrush(Color.Parse("#30000000")), 0.25);
    private static readonly IPen Dark = new Pen(Brushes.Black, 0.6);
    private static readonly IPen RingEdge = new Pen(Brushes.Black, 0.4);

    private Tile? _pressed;

    static BoardView()
    {
        AffectsRender<BoardView>(SceneProperty, SkinProperty);
        FocusableProperty.OverrideDefaultValue<BoardView>(true);
        ClipToBoundsProperty.OverrideDefaultValue<BoardView>(true);
    }

    public BoardView() => RenderOptions.SetBitmapInterpolationMode(this, BitmapInterpolationMode.None);

    public BoardScene? Scene { get => GetValue(SceneProperty); set => SetValue(SceneProperty, value); }
    public Skin? Skin { get => GetValue(SkinProperty); set => SetValue(SkinProperty, value); }

    /// <summary>The main button or a touch went down on a tile.</summary>
    public event Action<Tile>? TilePressed;
    /// <summary>The pointer crossed into a tile while down. No tile on the way is skipped.</summary>
    public event Action<Tile>? TileDragged;
    /// <summary>The pointer was released, on a tile or off the map.</summary>
    public event Action<Tile?>? Released;
    /// <summary>The press was taken away, for example by another window. Nothing should be committed.</summary>
    public event Action? Cancelled;
    public event Action<Tile?>? Hovered;

    private int Columns => Scene!.Pack.Grid[0].Length;
    private int Rows => Scene!.Pack.Grid.Count;

    /// <summary>The middle of a tile in this control's coordinates.</summary>
    public Point CentreOf(Tile tile)
    {
        var (scale, origin) = Layout();
        return origin + new Point((tile.Column + 0.5) * Skin!.TileSize, (tile.Row + 0.5) * Skin.TileSize) * scale;
    }

    /// <summary>The tile at a point in this control, or null off the map.</summary>
    public Tile? TileAt(Point point)
    {
        if (Scene is null || Skin is null) return null;
        var (scale, origin) = Layout();
        var (column, row) = ((point.X - origin.X) / scale / Skin.TileSize, (point.Y - origin.Y) / scale / Skin.TileSize);
        return column >= 0 && row >= 0 && column < Columns && row < Rows ? new Tile((int)column, (int)row) : null;
    }

    /// <summary>The largest scale where one art pixel covers a whole number of screen pixels.</summary>
    private (double Scale, Point Origin) Layout()
    {
        var screen = TopLevel.GetTopLevel(this)?.RenderScaling ?? 1;
        var (width, height) = (Columns * Skin!.TileSize + 2 * Edge, Rows * Skin.TileSize + 2 * Edge);
        var fit = Math.Min(Bounds.Width / width, Bounds.Height / height);
        var scale = Math.Max(1, Math.Floor(fit * screen)) / screen;
        var left = Math.Max(0, Math.Round((Bounds.Width - width * scale) / 2 * screen) / screen);
        var top = Math.Max(0, Math.Round((Bounds.Height - height * scale) / 2 * screen) / screen);
        return (scale, new Point(left + Edge * scale, top + Edge * scale));
    }

    public override void Render(DrawingContext context)
    {
        context.FillRectangle(Brushes.Transparent, new Rect(Bounds.Size)); // Makes the empty area respond to clicks.
        if (Scene is not { } scene || Skin is not { } skin) return;

        var (scale, origin) = Layout();
        using var _ = context.PushTransform(Matrix.CreateScale(scale, scale) * Matrix.CreateTranslation(origin.X, origin.Y));
        double size = skin.TileSize;
        Rect Area(Tile tile) => new(tile.Column * size, tile.Row * size, size, size);

        for (var row = 0; row < Rows; row++)
            for (var column = 0; column < Columns; column++)
            {
                var area = Area(new Tile(column, row));
                DrawImage(context, skin.Terrain(scene.Pack.Terrain[scene.Pack.Grid[row][column].ToString()].Id), null, area);
                context.DrawRectangle(GridLine, area);
            }
        for (var column = 0; column < Columns; column++)
            DrawText(context, $"{column}", new Point((column + 0.5) * size, -Edge / 2 - 2), 6, Brushes.LightGray);
        for (var row = 0; row < Rows; row++)
            DrawText(context, $"{row}", new Point(-Edge / 2, (row + 0.5) * size), 6, Brushes.LightGray);

        bool OnMap(Tile tile) => tile.Column >= 0 && tile.Row >= 0 && tile.Column < Columns && tile.Row < Rows;
        var objectives = scene.Objectives.Where(OnMap).ToList();
        foreach (var tile in objectives) DrawImage(context, skin.Objective, null, Area(tile));
        foreach (var tile in scene.Reachable) context.FillRectangle(ReachableFill, Area(tile));
        foreach (var tile in scene.Targets) context.FillRectangle(TargetFill, Area(tile));

        // Lower rows last, because a sprite may overlap the tile above it.
        var units = scene.Units.Where(u => OnMap(u.Tile)).OrderBy(u => u.Tile.Row).ToList();
        foreach (var unit in units) DrawUnit(context, skin, unit, Area(unit.Tile));

        // Borders go over the units, so a unit never hides the objective or a problem.
        foreach (var tile in objectives) Outline(context, Area(tile), Brushes.Gold, 1.2);
        if (scene.Selected is { } selected && OnMap(selected)) Outline(context, Area(selected).Deflate(1), Brushes.White, 0.9);
        if (scene.Destination is { } destination) Outline(context, Area(destination).Deflate(1), Brushes.Cyan, 0.9);
        foreach (var unit in units) DrawHealth(context, unit, Area(unit.Tile));
        foreach (var tile in scene.Problems.Where(OnMap))
        {
            var area = Area(tile);
            Outline(context, area, Brushes.Red, 1.4);
            var badge = new Point(area.Right - 3, area.Top + 3);
            context.DrawEllipse(Brushes.Red, Dark, badge, 3.2, 3.2);
            DrawText(context, "!", badge, 5.5, Brushes.White);
        }
    }

    private static void DrawUnit(DrawingContext context, Skin skin, BoardUnit unit, Rect area)
    {
        var ring = new Point(area.Center.X, area.Bottom - 3.1);
        context.DrawEllipse(new SolidColorBrush(skin.Ring(unit.Faction) ?? Colors.Magenta), RingEdge, ring, 7.8, 3.1);

        var frame = skin.Frame;
        var place = new Rect(area.Center.X - frame.Width / 2.0, area.Bottom - frame.GroundLine, frame.Width, frame.Height);
        using (context.PushOpacity(unit.HasActed ? 0.5 : 1))
        {
            if (skin.Sprite(unit.Sprite) is { } image) DrawImage(context, image, skin.FrontFrame, place);
            else DrawImage(context, null, null, area.Deflate(new Thickness(3, 0.5, 3, 4.5)));
        }
    }

    /// <summary>The number and a bar, in the top corner so that the team ring stays clear.</summary>
    private static void DrawHealth(DrawingContext context, BoardUnit unit, Rect area)
    {
        var tag = new Rect(area.Left + 1.3, area.Top + 1.3, unit.Hp > 99 ? 8.2 : 5.8, 5.6);
        context.FillRectangle(Shade, tag);
        DrawText(context, $"{unit.Hp}", new Point(tag.Center.X, tag.Top + 2.2), 4, Brushes.White);
        var share = Math.Clamp(unit.Hp / (double)Math.Max(1, unit.MaxHp), 0, 1);
        var bar = new Rect(tag.Left + 0.4, tag.Bottom - 1.2, tag.Width - 0.8, 0.8);
        context.FillRectangle(share > 0.5 ? Brushes.LimeGreen : share > 0.25 ? Brushes.Orange : Brushes.Red, bar.WithWidth(bar.Width * share));
    }

    /// <summary>Draw art, or a magenta box with a question mark where it is missing.</summary>
    private static void DrawImage(DrawingContext context, Bitmap? image, Rect? source, Rect area)
    {
        if (image is not null)
        {
            context.DrawImage(image, source ?? new Rect(image.Size), area);
            return;
        }
        context.DrawRectangle(Brushes.Magenta, Dark, area);
        DrawText(context, "?", area.Center, area.Height * 0.7, Brushes.Black);
    }

    private static void Outline(DrawingContext context, Rect area, IBrush brush, double thickness)
    {
        context.DrawRectangle(new Pen(Brushes.Black, thickness + 0.6), area.Deflate(thickness / 2));
        context.DrawRectangle(new Pen(brush, thickness), area.Deflate(thickness / 2));
    }

    private static void DrawText(DrawingContext context, string text, Point centre, double size, IBrush brush)
    {
        var shape = new FormattedText(text, CultureInfo.InvariantCulture, FlowDirection.LeftToRight,
            new Typeface(FontFamily.Default, weight: FontWeight.Bold), size, brush);
        context.DrawText(shape, centre - new Point(shape.Width / 2, shape.Height / 2));
    }

    protected override void OnPointerPressed(PointerPressedEventArgs e)
    {
        base.OnPointerPressed(e);
        if (!e.GetCurrentPoint(this).Properties.IsLeftButtonPressed || TileAt(e.GetPosition(this)) is not { } tile) return;
        Focus();
        e.Pointer.Capture(this);
        _pressed = tile;
        TilePressed?.Invoke(tile);
        e.Handled = true;
    }

    protected override void OnPointerMoved(PointerEventArgs e)
    {
        base.OnPointerMoved(e);
        var tile = TileAt(e.GetPosition(this));
        Hovered?.Invoke(tile);
        if (_pressed is not { } last || tile is not { } next) return;
        while (last != next)
        {
            var (across, down) = (next.Column - last.Column, next.Row - last.Row);
            last = Math.Abs(across) >= Math.Abs(down)
                ? last with { Column = last.Column + Math.Sign(across) }
                : last with { Row = last.Row + Math.Sign(down) };
            _pressed = last;
            TileDragged?.Invoke(last);
        }
    }

    protected override void OnPointerReleased(PointerReleasedEventArgs e)
    {
        base.OnPointerReleased(e);
        if (_pressed is null) return;
        _pressed = null; // Before releasing the capture, so that losing it is not taken for an interruption.
        e.Pointer.Capture(null);
        Released?.Invoke(TileAt(e.GetPosition(this)));
        e.Handled = true;
    }

    protected override void OnPointerCaptureLost(PointerCaptureLostEventArgs e)
    {
        base.OnPointerCaptureLost(e);
        if (_pressed is null) return;
        _pressed = null;
        Cancelled?.Invoke();
    }

    protected override void OnPointerExited(PointerEventArgs e)
    {
        base.OnPointerExited(e);
        Hovered?.Invoke(null);
    }
}
