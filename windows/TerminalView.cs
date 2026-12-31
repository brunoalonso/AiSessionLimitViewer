using System.Globalization;
using System.Windows;
using System.Windows.Media;
using System.Windows.Media.Imaging;

namespace AiSessionLimitViewer;

/// <summary>
/// Draws the limits and their history in the style of btop, on a grid of character cells.
/// Text uses the font; boxes and dots are drawn as shapes, because fonts leave gaps
/// between them.
/// </summary>
sealed class TerminalView : FrameworkElement
{
    const int Left = 4; // column where meters and graphs start, after the border and the labels
    const double Padding = 2;
    const int MeterDots = 3; // height of a meter

    const int Minute = 60, Hour = 60 * Minute, Day = 24 * Hour;

    // The most useful ones first; the others are shown where there is room
    static readonly (int Age, string Label)[] AllTicks =
        [(Hour, "1h"), (Day, "1d"), (7 * Day, "1w"), (5 * Hour, "5h"), (15 * Minute, "15m"), (3 * Day, "3d"),
         (14 * Day, "2w"), (30 * Minute, "30m"), (5 * Minute, "5m"), (21 * Day, "3w")];

    readonly Settings settings;
    readonly Readings readings;
    readonly Typeface typeface;

    DrawingContext dc = null!;
    double pixels = 1;
    Size cell;
    TimeAxis axis = null!;

    public TerminalView(Settings settings, Readings readings)
    {
        this.settings = settings;
        this.readings = readings;
        typeface = new Typeface(new FontFamily(settings.Font + ", Consolas, Courier New"),
            FontStyles.Normal, FontWeights.Normal, FontStretches.Normal);
        RenderOptions.SetBitmapScalingMode(this, BitmapScalingMode.NearestNeighbor);
    }

    /// <summary>Current time in Unix seconds.</summary>
    public long Now { get; set; }

    /// <summary>Whether the user is dragging the window to a new place.</summary>
    public bool Moving { get; set; }

    int GraphColumns => settings.GraphColumns;
    int Right => Left + GraphColumns; // first column after the content
    int Columns => Right + 2;

    bool ShowGraph => settings.SessionGraph || settings.WeekGraph;
    bool Mirrored => settings.SessionGraph && settings.WeekGraph;
    int GraphRows => Mirrored ? 8 : 5;

    // A narrow graph needs the room for older time
    int MinutesPerDot => GraphColumns < Settings.MediumWidth ? 2 : 1;

    int BarRows => (settings.SessionBar ? 1 : 0) + (settings.WeekBar ? 1 : 0);
    bool ShowLimits => BarRows > 0 || !ShowGraph;
    int LimitsRows => ShowLimits ? BarRows + 2 : 0;
    int HistoryRows => ShowGraph ? GraphRows + 2 : 0;

    /// <summary>Short text for the tray icon, such as "S 78% | W 41%".</summary>
    public string Summary =>
        string.Join(" | ", new[] { ("S", "session"), ("W", "week") }
            .Select(l => (Name: l.Item1, Reading: readings.Latest(l.Item2)))
            .Where(l => l.Reading?.ResetsAt > Now)
            .Select(l => $"{l.Name} {l.Reading!.Used:0}%"));

    protected override Size MeasureOverride(Size available)
    {
        pixels = VisualTreeHelper.GetDpi(this).PixelsPerDip;
        var sample = Format("0000000000", Theme.Text);
        cell = new Size(Snap(sample.Width / 10), Snap(sample.Height));
        axis = new TimeAxis(Dots, MinutesPerDot, Range);
        return new Size(Columns * cell.Width + 2 * Padding, (LimitsRows + HistoryRows) * cell.Height + 2 * Padding);
    }

    protected override void OnRender(DrawingContext context)
    {
        dc = context;
        if (Moving || settings.Solid)
        {
            // Fully transparent pixels cannot be clicked, so moving needs a visible background
            dc.DrawRectangle(Theme.Solid(0x000000, settings.Solid ? 1 : 0.7),
                Moving ? new Pen(Theme.Warning, 2) : null, new Rect(RenderSize));
        }
        if (ShowLimits && !settings.Solid)
            DrawBackground(Y(0), Y(LimitsRows - 0.5));
        if (ShowGraph && !settings.Solid)
            DrawBackground(Y(LimitsRows), Y(LimitsRows + HistoryRows));


        var session = readings.Latest("session");
        var week = readings.Latest("week");
        long age = Now - Math.Max(session?.T ?? 0, week?.T ?? 0);
        var status = Moving ? new Title("drag to move", Theme.Warning)
            : new Title(session == null && week == null ? "no data yet"
                : session?.ResetsAt <= Now ? "waiting for data"
                : (ShowLimits ? "updated " : "") + Ago(age), Theme.Dim);

        if (ShowLimits)
        {
            DrawBox(0, LimitsRows, Theme.LimitsBox, [new("Limits", Theme.Title)], status);
            int row = 1;
            if (settings.SessionBar)
                DrawBar(row++, "S", session, Theme.Session);
            if (settings.WeekBar)
                DrawBar(row, "W", week, Theme.Week);
        }
        if (ShowGraph)
            DrawHistory(LimitsRows, session, week, ShowLimits ? null : status);
    }

    void DrawBar(int row, string label, Reading? reading, Gradient colors)
    {
        Text(2, row, label, Theme.Text);
        if (reading == null || reading.ResetsAt <= Now)
            return; // nothing is known since the reset

        int percentEnd = Right - 7;
        DrawMeter(row, percentEnd - 5 - Left, reading, colors);
        double pace = reading.PaceAt(Now);
        var level = reading.Used >= 90 ? Theme.Critical
            : reading.Used >= 75 || reading.Used > pace + 10 ? Theme.Warning
            : Theme.Text;
        TextRight(percentEnd, row, $"{reading.Used:0}%", level);
        TextRight(Right, row, TimeLeft(reading.ResetsAt - Now), Theme.Text);
    }

    /// <summary>Draws a row of dots that fills up with usage, with the pace in white.</summary>
    void DrawMeter(int row, int width, Reading reading, Gradient colors)
    {
        var dots = new DotImage(width * cell.Width, cell.Height, this);
        int columns = dots.Width / DotPitch;
        int filled = (int)Math.Ceiling(Math.Clamp(reading.Used, 0, 100) / 100 * columns);
        int pace = Math.Clamp((int)(reading.PaceAt(Now) / 100 * columns), 0, columns - 1);
        int top = (dots.Height - (MeterDots - 1) * DotPitch - DotSize) / 2;

        for (int column = 0; column < columns; column++)
        {
            if (Math.Abs(column - pace) == 1)
                continue; // a gap on each side makes the pace stand out
            var color = column == pace ? Theme.Pace
                : column < filled ? colors.At((double)column / (columns - 1))
                : Theme.GridDots;
            for (int i = 0; i < MeterDots; i++)
                dots.Add(column * DotPitch, top + i * DotPitch, color);
        }
        dots.Draw(Left, row);
    }

    void DrawHistory(int top, Reading? session, Reading? week, Title? status)
    {
        // A graph without its bar shows its value in the title
        var titles = new List<Title> { new("History", Theme.Title) };
        if (settings.SessionGraph && !settings.SessionBar && session?.ResetsAt > Now)
            titles.Add(new($"S {session.Used:0}%", Theme.Solid(Theme.Session.At(0))));
        if (settings.WeekGraph && !settings.WeekBar && week?.ResetsAt > Now)
            titles.Add(new($"W {week.Used:0}%", Theme.Solid(Theme.Week.At(0.5))));

        var labels = new List<(int Column, string Text)> { (Left, RangeLabel(settings.GraphDays)) };
        var ticks = new List<int>();
        foreach (var (age, label) in AllTicks.Where(t => t.Age < Range))
        {
            int start = (int)(Left + GraphColumns * (1 - (axis.ColumnAt(age) + 0.5) / Dots)) - label.Length / 2;
            int end = start + label.Length;
            if (end >= Right || labels.Any(l => start <= l.Column + l.Text.Length && end >= l.Column))
                continue;
            ticks.Add(age);
            labels.Add((start, label));
        }

        DrawBox(top, HistoryRows, Theme.HistoryBox, titles, status, labels);

        int first = top + 1, middle = first + GraphRows / 2;
        if (Mirrored)
        {
            Text(2, middle - 2, "S", Theme.Text);
            Text(2, middle + 1, "W", Theme.Text);
        }
        else
        {
            Text(2, middle, settings.SessionGraph ? "S" : "W", Theme.Text);
        }

        DrawDots(first, ticks);
    }

    /// <summary>
    /// Draws the graph as dots, like braille characters. With both limits, the session
    /// grows up from the middle and the week grows down. Each column shows its highest usage.
    /// </summary>
    void DrawDots(int top, IEnumerable<int> tickAges)
    {
        var dots = new DotImage(GraphColumns * cell.Width, GraphRows * cell.Height, this);
        int columns = Dots;
        int baseline = Mirrored ? dots.Height / 2 : dots.Height;
        int levels = baseline / DotPitch;
        var blocks = axis.Blocks(Now);

        void Dot(int column, int level, bool down, Color color) => dots.Add(
            dots.Width - (columns - column) * DotPitch,
            down ? baseline + (level + 1) * DotPitch - DotSize : baseline - level * DotPitch - DotSize,
            color);

        void Graph(string limit, bool down, Gradient colors)
        {
            var peaks = readings.PeaksIn(blocks, limit);
            for (int column = 0; column < columns; column++)
            {
                if (peaks[columns - 1 - column] is not { } used)
                    continue;
                // One dot for zero, to tell it apart from no data
                int count = Math.Clamp((int)Math.Round(used / 100 * levels), 1, levels);
                for (int level = 0; level < count; level++)
                    Dot(column, level, down, colors.At((double)level / (levels - 1)));
            }
        }

        foreach (int age in tickAges)
        {
            int column = columns - 1 - axis.ColumnAt(age);
            for (int level = 0; level < levels; level++)
            {
                Dot(column, level, false, Theme.GridDots);
                if (Mirrored)
                    Dot(column, level, true, Theme.GridDots);
            }
        }
        if (settings.SessionGraph)
            Graph("session", false, Theme.Session);
        if (settings.WeekGraph)
            Graph("week", Mirrored, Theme.Week);

        dots.Draw(Left, top);
    }

    // Dots are spaced like the 2 by 4 dots of a braille character, in whole pixels
    int DotPitch => Math.Max(3, (int)Math.Round(Math.Min(cell.Width / 2, cell.Height / 4) * pixels));
    int DotSize => (DotPitch + 1) / 2;

    /// <summary>A transparent image to put dots on, measured in pixels.</summary>
    sealed class DotImage(double width, double height, TerminalView view)
    {
        public int Width { get; } = (int)Math.Round(width * view.pixels);
        public int Height { get; } = (int)Math.Round(height * view.pixels);

        readonly int[] image = new int[(int)Math.Round(width * view.pixels) * (int)Math.Round(height * view.pixels)];

        public void Add(int x, int y, Color color)
        {
            int argb = 255 << 24 | color.R << 16 | color.G << 8 | color.B;
            for (int i = 0; i < view.DotSize; i++)
                Array.Fill(image, argb, (y + i) * Width + x, view.DotSize);
        }

        public void Draw(int column, int row)
        {
            double dpi = 96 * view.pixels;
            var bitmap = BitmapSource.Create(Width, Height, dpi, dpi, PixelFormats.Pbgra32, null, image, Width * 4);
            view.dc.DrawImage(bitmap, new Rect(view.X(column), view.Y(row), Width / view.pixels, Height / view.pixels));
        }
    }

    /// <summary>Text set into the top border of a box.</summary>
    readonly record struct Title(string Text, Brush Brush)
    {
        public int Length => Text.Length;
    }

    /// <summary>
    /// Fills a box from border to border. It reaches past the top and bottom borders where
    /// text sits on them, which leaves a gap between the boxes.
    /// </summary>
    void DrawBackground(double top, double bottom) =>
        dc.DrawRoundedRectangle(Theme.Solid(0x000000, settings.Background), null,
            new Rect(new Point(X(0.5), top), new Point(X(Columns - 0.5) + LineWidth, bottom + LineWidth)),
            cell.Width / 2, cell.Width / 2);

    /// <summary>
    /// Draws a rounded box with titles in its top border, and labels in its bottom border
    /// given as column and text.
    /// </summary>
    void DrawBox(int top, int rows, Brush color, IEnumerable<Title> titles, Title? rightTitle,
        IEnumerable<(int Column, string Text)>? labels = null)
    {
        double line = LineWidth;
        double left = X(0.5), right = X(Columns - 0.5), upper = Y(top + 0.5), lower = Y(top + rows - 0.5);
        double radius = Snap(cell.Width / 2);

        void Horizontal(double from, double to, double y)
        {
            if (to > from)
                dc.DrawRectangle(color, null, new Rect(from, y, to - from, line));
        }
        void Vertical(double x, double from, double to) => dc.DrawRectangle(color, null, new Rect(x, from, line, to - from));

        Vertical(left, upper + radius, lower - radius + line);
        Vertical(right, upper + radius, lower - radius + line);
        var corners = new StreamGeometry();
        using (var path = corners.Open())
        {
            double half = line / 2;
            void Corner(double x, double y, int dx, int dy)
            {
                path.BeginFigure(new Point(x + half, y + half + dy * radius), false, false);
                path.ArcTo(new Point(x + half + dx * radius, y + half), new Size(radius, radius), 0, false,
                    dx == dy ? SweepDirection.Clockwise : SweepDirection.Counterclockwise, true, false);
            }
            Corner(left, upper, 1, 1);
            Corner(right, upper, -1, 1);
            Corner(left, lower, 1, -1);
            Corner(right, lower, -1, -1);
        }
        dc.DrawGeometry(null, new Pen(color, line), corners);

        // Top border: line, then small corners down around each title
        double x = left + radius;
        void DrawTitle(int column, Title title)
        {
            double start = X(column + 0.5), end = X(column + title.Length + 1.5);
            Horizontal(x, start + line, upper);
            Vertical(start, upper, Y(top + 1));
            Vertical(end, upper, Y(top + 1));
            Text(column + 1, top, title.Text, title.Brush, title.Brush == Theme.Title);
            x = end;
        }
        int column = 2;
        int limit = Columns - 3 - (rightTitle is { } r ? r.Length + 2 : 0);
        foreach (var title in titles.Where(t => column + t.Length + 2 <= limit))
        {
            DrawTitle(column, title);
            column += title.Length + 3;
        }
        if (rightTitle is { } last)
            DrawTitle(Columns - 4 - last.Length, last);
        Horizontal(x, right - radius + line, upper);

        x = left + radius;
        foreach (var (at, text) in (labels ?? []).OrderBy(l => l.Column))
        {
            Horizontal(x, X(at - 0.4), lower);
            Text(at, top + rows - 1, text, Theme.Dim);
            x = X(at + text.Length + 0.4);
        }
        Horizontal(x, right - radius + line, lower);
    }

    long Range => (long)settings.GraphDays * Day;

    /// <summary>Width of the graph in dots.</summary>
    int Dots => (int)Math.Round(GraphColumns * cell.Width * pixels) / DotPitch;

    static string RangeLabel(int days) =>
        days == 1 ? "24h" : days % 7 == 0 ? $"{days / 7}w" : $"{days}d";

    static string TimeLeft(long seconds)
    {
        var time = TimeSpan.FromSeconds(seconds);
        return time.Days > 0 ? $"{time.Days}d{time.Hours}h"
            : time.Hours > 0 ? $"{time.Hours}h{time.Minutes:00}m"
            : $"{time.Minutes}m";
    }

    static string Ago(long seconds) => seconds switch
    {
        < 60 => "just now",
        < 3600 => $"{seconds / 60} min ago",
        < 86400 => $"{seconds / 3600}h ago",
        _ => $"{seconds / 86400}d ago",
    };

    /// <summary>Draws text with one character per cell, like a terminal.</summary>
    void Text(int column, int row, string text, Brush brush, bool bold = false)
    {
        for (int i = 0; i < text.Length; i++)
        {
            string character = text[i].ToString();
            var shadow = Format(character, Theme.Shadow, bold);
            var position = new Point(X(column + i), Y(row));
            foreach (var (dx, dy) in new[] { (-1, 0), (1, 0), (0, -1), (0, 1) })
                dc.DrawText(shadow, position + new Vector(dx / pixels, dy / pixels));
            dc.DrawText(Format(character, brush, bold), position);
        }
    }

    void TextRight(int endColumn, int row, string text, Brush brush) =>
        Text(endColumn - text.Length, row, text, brush);

    double LineWidth => Math.Max(1, Math.Round(pixels)) / pixels;

    // Positions of cells, aligned to whole pixels
    double X(double column) => Snap(Padding + column * cell.Width);
    double Y(double row) => Snap(Padding + row * cell.Height);
    double Snap(double value) => Math.Round(value * pixels) / pixels;

    FormattedText Format(string text, Brush brush, bool bold = false)
    {
        var formatted = new FormattedText(text, CultureInfo.InvariantCulture, FlowDirection.LeftToRight,
            typeface, settings.FontSize, brush, pixels);
        if (bold)
            formatted.SetFontWeight(FontWeights.Bold);
        return formatted;
    }
}
