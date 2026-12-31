using System.IO;
using System.Text.Json;
using System.Text.Json.Serialization;

namespace AiSessionLimitViewer;

/// <summary>User preferences, saved in ~/.ai-session-limit-viewer/windows.json.</summary>
sealed class Settings
{
    public const int NarrowWidth = 44, MediumWidth = 64;

    static readonly JsonSerializerOptions Options = new()
    {
        WriteIndented = true,
        AllowTrailingCommas = true,
        ReadCommentHandling = JsonCommentHandling.Skip,
    };

    string path = "";

    public bool SessionBar { get; set; } = true;
    public bool WeekBar { get; set; } = true;
    public bool SessionGraph { get; set; } = true;
    public bool WeekGraph { get; set; } = true;
    public int GraphDays { get; set; } = 14;

    /// <summary>Width of the graph in characters; the rest of the window follows it.</summary>
    public int GraphColumns { get; set; } = NarrowWidth;

    public string Font { get; set; } = "Cascadia Mono";
    public double FontSize { get; set; } = 12;
    public double Opacity { get; set; } = 1;
    public double Background { get; set; } = 0.35;

    /// <summary>No transparency at all; Opacity and Background are ignored.</summary>
    public bool Solid { get; set; }

    public bool HideOnFullScreen { get; set; } = true;
    public bool SnapToEdges { get; set; } = true;

    /// <summary>Position in screen pixels, or null for the default corner.</summary>
    public Anchor? Position { get; set; }

    public static Settings Load(string path)
    {
        Settings? settings = null;
        try
        {
            settings = JsonSerializer.Deserialize<Settings>(File.ReadAllText(path), Options);
        }
        catch (Exception e) when (e is IOException or JsonException or UnauthorizedAccessException)
        {
            // Missing or broken file: use the defaults
        }

        settings ??= new Settings();
        settings.path = path;
        settings.GraphDays = Math.Clamp(settings.GraphDays, 1, 35);
        settings.GraphColumns = Math.Clamp(settings.GraphColumns, 30, 200);
        settings.FontSize = Math.Clamp(settings.FontSize, 6, 48);
        settings.Opacity = Math.Clamp(settings.Opacity, 0.1, 1);
        settings.Background = Math.Clamp(settings.Background, 0, 1);
        return settings;
    }

    public void Save()
    {
        Directory.CreateDirectory(Path.GetDirectoryName(path)!);
        File.WriteAllText(path, JsonSerializer.Serialize(this, Options));
    }
}

/// <summary>
/// The window corner nearest to a screen corner. It stays in place when the size changes,
/// so the window grows away from the screen edges.
/// </summary>
sealed record Anchor(int X, int Y, bool Right, bool Bottom);
