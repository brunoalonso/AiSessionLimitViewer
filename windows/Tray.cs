using System.Drawing;
using System.IO;
using System.Windows.Forms;
using Microsoft.Win32;

namespace AiSessionLimitViewer;

/// <summary>The tray icon and its menu, the only way to control a click-through window.</summary>
sealed class Tray : IDisposable
{
    const string RunKey = @"Software\Microsoft\Windows\CurrentVersion\Run";
    const string RunName = "AiSessionLimitViewer";

    readonly Overlay overlay;
    readonly Settings settings;
    readonly NotifyIcon icon;

    public Tray(Overlay overlay, Settings settings)
    {
        this.overlay = overlay;
        this.settings = settings;

        var opacity = Choices("Opacity", [("100%", 1), ("80%", 0.8), ("60%", 0.6), ("40%", 0.4)],
            () => settings.Opacity, value => settings.Opacity = value);
        var background = Choices("Background", [("0%", 0), ("20%", 0.2), ("35%", 0.35), ("60%", 0.6), ("85%", 0.85)],
            () => settings.Background, value => settings.Background = value);

        var menu = new ContextMenuStrip();
        menu.Opening += (_, _) => opacity.Enabled = background.Enabled = !settings.Solid;
        menu.Items.AddRange([
            new ToolStripMenuItem("Show / hide", null, (_, _) => overlay.ToggleVisible())
            {
                ShortcutKeyDisplayString = overlay.HasHotkey ? "Ctrl+Alt+U" : "",
            },
            new ToolStripSeparator(),
            Toggle("Session bar", () => settings.SessionBar, on => settings.SessionBar = on),
            Toggle("Week bar", () => settings.WeekBar, on => settings.WeekBar = on),
            Toggle("Session graph", () => settings.SessionGraph, on => settings.SessionGraph = on),
            Toggle("Week graph", () => settings.WeekGraph, on => settings.WeekGraph = on),
            Choices("Graph range",
                [("24 hours", 1), ("1 week", 7), ("2 weeks", 14), ("3 weeks", 21), ("4 weeks", 28), ("5 weeks", 35)],
                () => settings.GraphDays, value => settings.GraphDays = (int)value),
            Choices("Width", [("Narrow", Settings.NarrowWidth), ("Medium", Settings.MediumWidth), ("Wide", 88), ("Extra wide", 120)],
                () => settings.GraphColumns, value => settings.GraphColumns = (int)value),
            new ToolStripSeparator(),
            Item("Move", () => overlay.Moving, () => overlay.SetMoving(!overlay.Moving)),
            Toggle("Snap to edges", () => settings.SnapToEdges, on => settings.SnapToEdges = on),
            Toggle("No transparency", () => settings.Solid, on => settings.Solid = on),
            opacity,
            background,
            Toggle("Hide during full-screen apps", () => settings.HideOnFullScreen, on => settings.HideOnFullScreen = on),
            Item("Start with Windows", StartsWithWindows, () => StartWithWindows(!StartsWithWindows())),
            new ToolStripSeparator(),
            new ToolStripMenuItem("Clear history...", null, (_, _) => ClearHistory()),
            new ToolStripMenuItem("Exit", null, (_, _) => System.Windows.Application.Current.Shutdown()),
        ]);

        icon = new NotifyIcon { Icon = DrawIcon(), ContextMenuStrip = menu, Visible = true };
        icon.MouseMove += (_, _) => UpdateTooltip();
        UpdateTooltip();
    }

    public void Dispose() => icon.Dispose();

    void UpdateTooltip() => icon.Text = overlay.Summary is { Length: > 0 } text ? text : "AI Session Limit Viewer: no data yet";

    ToolStripMenuItem Toggle(string text, Func<bool> get, Action<bool> set) =>
        Item(text, get, () => Apply(() => set(!get())));

    ToolStripMenuItem Choices(string text, (string Label, double Value)[] options, Func<double> get, Action<double> set)
    {
        var menu = new ToolStripMenuItem(text);
        foreach (var (label, value) in options)
            menu.DropDownItems.Add(Item(label, () => Math.Abs(get() - value) < 0.001, () => Apply(() => set(value))));
        return menu;
    }

    /// <summary>A menu item whose check mark is read again each time the menu is drawn.</summary>
    static ToolStripMenuItem Item(string text, Func<bool> isChecked, Action click)
    {
        var item = new ToolStripMenuItem(text, null, (_, _) => click());
        item.OwnerChanged += (_, _) =>
        {
            if (item.Owner is ToolStripDropDown owner)
                owner.Opening += (_, _) => item.Checked = isChecked();
        };
        return item;
    }

    void Apply(Action change)
    {
        change();
        settings.Save();
        overlay.Refresh();
    }

    void ClearHistory()
    {
        const string title = "AI Session Limit Viewer";
        var answer = MessageBox.Show(
            "Delete all saved readings? This cannot be undone.\n\nThe overlay stays empty until the next data capture.",
            title, MessageBoxButtons.YesNo, MessageBoxIcon.Warning, MessageBoxDefaultButton.Button2);
        if (answer != DialogResult.Yes)
            return;
        try
        {
            overlay.ClearHistory();
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException)
        {
            MessageBox.Show("Could not clear the history: " + e.Message, title, MessageBoxButtons.OK, MessageBoxIcon.Error);
        }
    }

    static bool StartsWithWindows()
    {
        using var key = Registry.CurrentUser.OpenSubKey(RunKey);
        return key?.GetValue(RunName) as string == $"\"{Environment.ProcessPath}\"";
    }

    static void StartWithWindows(bool enabled)
    {
        using var key = Registry.CurrentUser.CreateSubKey(RunKey);
        if (enabled)
            key.SetValue(RunName, $"\"{Environment.ProcessPath}\"");
        else
            key.DeleteValue(RunName, throwOnMissingValue: false);
    }

    static Icon DrawIcon()
    {
        using var bitmap = new Bitmap(32, 32);
        using (var graphics = Graphics.FromImage(bitmap))
        {
            graphics.Clear(Color.FromArgb(12, 14, 18));
            graphics.FillRectangle(new SolidBrush(Color.FromArgb(127, 216, 143)), 4, 7, 22, 7);
            graphics.FillRectangle(new SolidBrush(Color.FromArgb(79, 195, 247)), 4, 18, 13, 7);
        }
        return Icon.FromHandle(bitmap.GetHicon());
    }
}
