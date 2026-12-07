using System.Globalization;
using System.Text.Json;
using Mizan.Domain.Reading;

namespace Mizan.Tests.Shared;

/// <summary>Flutter'daki fiş veri seti (test_data/receipts; görseller ve OCR çıktısı git dışı).</summary>
internal static class ReceiptDataset
{
    public static string? Folder
    {
        get
        {
            for (var d = new DirectoryInfo(AppContext.BaseDirectory); d is not null; d = d.Parent)
            {
                var path = Path.Combine(d.FullName, "FisOkuma_app", "test_data", "receipts");
                if (Directory.Exists(path)) return path;
            }
            return null;
        }
    }

    /// <summary>Alan başına doğru okuma sayısı; işaretsiz yanlışlar <paramref name="silent"/>'a.</summary>
    public static Dictionary<string, int> Score(Func<string, ReadResult?> read, out List<string> silent)
    {
        ArgumentNullException.ThrowIfNull(read);
        var manifest = JsonElement.Parse(File.ReadAllText(Path.Combine(Folder!, "manifest.json")));
        var score = new Dictionary<string, int> { ["total"] = 0, ["date"] = 0, ["taxId"] = 0 };
        silent = [];
        foreach (var m in manifest.EnumerateArray())
        {
            var file = m.GetProperty("file").GetString()!;
            if (!File.Exists(Path.Combine(Folder!, file))) continue;
            var r = read(file);
            var expect = m.GetProperty("expect");
            foreach (var f in score.Keys.ToList())
            {
                if (!expect.TryGetProperty(f, out var want)) continue;
                var ok = f switch
                {
                    "total" => want.ValueKind == JsonValueKind.Number && r?.Total is { } t && Math.Abs(want.GetDecimal() - t) < 0.005m,
                    "date" => want.ValueKind == JsonValueKind.String && r?.Date?.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture) == want.GetString(),
                    _ => want.ValueKind == JsonValueKind.String && r?.PartyTaxId == want.GetString(),
                };
                if (ok) score[f]++;
                else if (r is not null && Have(r, f) && !r.Uncertain.Contains(f)) silent.Add($"{file} {f}: beklenen {want}, okunan {Show(r, f)}");
            }
        }
        return score;
    }

    private static bool Have(ReadResult r, string f) => f switch
    {
        "total" => r.Total is not null,
        "date" => r.Date is not null,
        _ => r.PartyTaxId is not null,
    };

    private static string? Show(ReadResult r, string f) => f switch
    {
        "total" => r.Total?.ToString(CultureInfo.InvariantCulture),
        "date" => r.Date?.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture),
        _ => r.PartyTaxId,
    };
}
