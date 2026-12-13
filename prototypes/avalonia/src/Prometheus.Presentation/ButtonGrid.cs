using Avalonia;
using Avalonia.Controls;

namespace Prometheus.Presentation;

/// <summary>Buttons in two equal columns. An odd one out takes the whole last row.</summary>
public sealed class ButtonGrid : Panel
{
    private const double Gap = 6;

    /// <summary>Below this width there is only one column.</summary>
    public double SingleBelow { get; set; }

    protected override Size MeasureOverride(Size available)
    {
        var height = 0.0;
        foreach (var row in Rows(available.Width))
        {
            foreach (var child in row) child.Measure(new Size(WidthOf(row, available.Width), double.PositiveInfinity));
            height += row.Max(c => c.DesiredSize.Height) + Gap;
        }
        var width = double.IsInfinity(available.Width)
            ? Children.Select(c => c.DesiredSize.Width).DefaultIfEmpty().Max() * 2 + Gap : available.Width;
        return new Size(width, Math.Max(0, height - Gap));
    }

    protected override Size ArrangeOverride(Size final)
    {
        var top = 0.0;
        foreach (var row in Rows(final.Width))
        {
            var (left, width, height) = (0.0, WidthOf(row, final.Width), row.Max(c => c.DesiredSize.Height));
            foreach (var child in row)
            {
                child.Arrange(new Rect(left, top, width, height));
                left += width + Gap;
            }
            top += height + Gap;
        }
        return final;
    }

    private IEnumerable<Control[]> Rows(double width) => Children.Where(c => c.IsVisible).Chunk(width < SingleBelow ? 1 : 2);

    private static double WidthOf(Control[] row, double width) => row.Length == 1 ? width : Math.Max(0, (width - Gap) / 2);
}
