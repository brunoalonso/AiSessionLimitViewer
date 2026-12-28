using System.IO;
using System.Windows;

namespace AiSessionLimitViewer;

static class Program
{
    [STAThread]
    static void Main(string[] args)
    {
        // Another readings file can be given to view sample data
        string? sample = args.FirstOrDefault();
        using var single = new Mutex(true, sample == null ? "AiSessionLimitViewer" : "AiSessionLimitViewer sample", out bool first);
        if (!first)
            return;

        string folder = Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), ".ai-session-limit-viewer");
        var settings = Settings.Load(Path.Combine(folder, "windows.json"));
        var readings = new Readings(sample ?? Path.Combine(folder, "readings.jsonl"));

        var app = new Application { ShutdownMode = ShutdownMode.OnExplicitShutdown };
        var overlay = new Overlay(settings, readings);
        overlay.Show();
        using var tray = new Tray(overlay, settings);
        app.Run();
    }
}
