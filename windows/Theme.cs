using System.Windows.Media;

namespace AiSessionLimitViewer;

/// <summary>Colors from btop's default theme.</summary>
static class Theme
{
    public static readonly Brush Text = Solid(0xCCCCCC);
    public static readonly Brush Title = Solid(0xEEEEEE);
    public static readonly Brush Dim = Solid(0x8A8A8A);
    public static readonly Brush Warning = Solid(0xFFB814);
    public static readonly Brush Critical = Solid(0xFF4769);
    public static readonly Brush Shadow = Solid(0x000000, 0.75);

    public static readonly Brush LimitsBox = Solid(0x6C6C4B);
    public static readonly Brush HistoryBox = Solid(0x556D59);

    public static readonly Color GridDots = Rgb(0x484848);
    public static readonly Color Pace = Rgb(0xFFFFFF);

    public static readonly Gradient Session = new(0x77CA9B, 0xCBC06C, 0xDC4C4C);
    public static readonly Gradient Week = new(0x2B6C94, 0x26C5FF, 0xFF0000);

    public static SolidColorBrush Solid(int rgb, double opacity = 1) => Solid(Rgb(rgb), opacity);

    public static SolidColorBrush Solid(Color color, double opacity = 1)
    {
        var brush = new SolidColorBrush(color) { Opacity = opacity };
        brush.Freeze();
        return brush;
    }

    public static Color Rgb(int rgb) => Color.FromRgb((byte)(rgb >> 16), (byte)(rgb >> 8), (byte)rgb);
}

/// <summary>Blends three colors, from 0 to 1.</summary>
sealed class Gradient(int start, int middle, int end)
{
    public Color At(double position) => position < 0.5
        ? Blend(Theme.Rgb(start), Theme.Rgb(middle), position * 2)
        : Blend(Theme.Rgb(middle), Theme.Rgb(end), position * 2 - 1);

    static Color Blend(Color a, Color b, double amount)
    {
        byte Mix(byte x, byte y) => (byte)Math.Round(x + (y - x) * Math.Clamp(amount, 0, 1));
        return Color.FromRgb(Mix(a.R, b.R), Mix(a.G, b.G), Mix(a.B, b.B));
    }
}
