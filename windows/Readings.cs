using System.IO;
using System.Text;
using System.Text.Json;

namespace AiSessionLimitViewer;

/// <summary>One line of readings.jsonl. Times are Unix seconds. See docs/readings-format.md.</summary>
sealed record Reading(long T, string Provider, string Limit, double Used, long ResetsAt, long Window)
{
    const long GapAfter = 3600;

    /// <summary>Until when this reading says something about usage, unless a newer one arrives.</summary>
    public long ValidUntil => Math.Min(ResetsAt, T + GapAfter);

    /// <summary>Percentage that would be used by now if usage were spread evenly over the window.</summary>
    public double PaceAt(long now) => Math.Clamp(100.0 * (1 - (double)(ResetsAt - now) / Window), 0, 100);
}

/// <summary>Reads the end of readings.jsonl, which can hold months of readings.</summary>
sealed class Readings(string path)
{
    const int TailBytes = 2 * 1024 * 1024; // several weeks of heavy use

    static readonly JsonSerializerOptions Options = new() { PropertyNamingPolicy = JsonNamingPolicy.SnakeCaseLower };

    (long Length, DateTime Written) loaded;
    ILookup<string, Reading> byLimit = Array.Empty<Reading>().ToLookup(r => r.Limit);

    /// <summary>Loads the file again if it changed, and returns whether it did.</summary>
    public bool Refresh()
    {
        try
        {
            var info = new FileInfo(path);
            var state = info.Exists ? (info.Length, info.LastWriteTimeUtc) : default;
            if (state == loaded)
                return false;
            byLimit = (info.Exists ? ReadTail() : []).ToLookup(r => r.Limit);
            loaded = state;
            return true;
        }
        catch (IOException)
        {
            // Keep the previous readings and try again on the next refresh
            return false;
        }
    }

    /// <summary>Empties the file. The collector fills it again from the next reading on.</summary>
    public void Clear()
    {
        if (File.Exists(path))
            using (new FileStream(path, FileMode.Truncate, FileAccess.Write, FileShare.ReadWrite | FileShare.Delete)) { }
        Refresh();
    }

    public Reading? Latest(string limit) => byLimit[limit].LastOrDefault();

    /// <summary>
    /// The highest usage in each block of time, or null where nothing is known: before the
    /// first reading, after a reset, and after an hour without readings.
    /// </summary>
    public double?[] PeaksIn((long From, long To)[] blocks, string limit)
    {
        var all = byLimit[limit].ToArray();

        int FirstSince(long time)
        {
            int low = 0, high = all.Length;
            while (low < high)
            {
                int middle = (low + high) / 2;
                if (all[middle].T < time)
                    low = middle + 1;
                else
                    high = middle;
            }
            return low;
        }

        double? PeakIn((long From, long To) block)
        {
            int next = FirstSince(block.From);
            // The reading before the block still counts at its start
            double? peak = next > 0 && all[next - 1].ValidUntil > block.From ? all[next - 1].Used : null;
            for (; next < all.Length && all[next].T < block.To; next++)
                peak = Math.Max(peak ?? 0, all[next].Used);
            return peak;
        }

        return blocks.Select(PeakIn).ToArray();
    }

    List<Reading> ReadTail()
    {
        // The collector may be appending at the same time, so share everything
        using var file = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete);
        file.Seek(-Math.Min(TailBytes, file.Length), SeekOrigin.End);
        using var reader = new StreamReader(file, Encoding.UTF8);

        var readings = new List<Reading>();
        while (reader.ReadLine() is { } line)
        {
            try
            {
                if (JsonSerializer.Deserialize<Reading>(line, Options) is { Provider: "claude", Limit: not null, Window: > 0 } reading)
                    readings.Add(reading);
            }
            catch (JsonException)
            {
                // Cut-off or damaged line
            }
        }
        return readings;
    }
}
