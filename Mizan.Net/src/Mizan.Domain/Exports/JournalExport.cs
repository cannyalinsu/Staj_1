using System.Globalization;
using Mizan.Domain.Companies;
using Mizan.Domain.Documents;

namespace Mizan.Domain.Exports;

/// <summary>
/// Onaylı belgelerin tahmini yevmiye aktarımı (Flutter export.dart journalFiles): her belgenin önerilen kaydı
/// (<see cref="Posting.Suggest"/>) fişlere bölünür. <see cref="JournalLayout.MaxFis"/> aşılınca birden çok dosya döner.
/// </summary>
public static class JournalExport
{
    public static IReadOnlyList<ExportTable> Tables(IEnumerable<Document> docs, Company company, PostingConfig config, JournalLayout l)
    {
        ArgumentNullException.ThrowIfNull(docs);
        ArgumentNullException.ThrowIfNull(company);
        ArgumentNullException.ThrowIfNull(config);
        ArgumentNullException.ThrowIfNull(l);

        var header = l.Header ? l.Columns.Select(c => c.Header).ToList() : null;
        var files = new List<ExportTable>();
        List<IReadOnlyList<ExportCell>>? rows = null;
        int fisInFile = 0, fisNo = 0, rowsInFis = 0;
        string? fisKey = null;

        ExportCell Amount(decimal v)
        {
            if (v == 0 && l.ZeroBlank) return new ExportCell("");
            var s = Money.R2(v).ToString("0.00", CultureInfo.InvariantCulture);
            return new ExportCell(l.DecimalComma ? s.Replace('.', ',') : s, Money.R2(v));
        }

        string Day(DateOnly t) => string.Join(l.DateSeparator,
            t.Day.ToString("00", CultureInfo.InvariantCulture), t.Month.ToString("00", CultureInfo.InvariantCulture),
            t.Year.ToString(CultureInfo.InvariantCulture));

        void NewFis(string key)
        {
            fisNo++;
            fisKey = key;
            rowsInFis = 0;
            if (rows is null || (l.MaxFis > 0 && fisInFile == l.MaxFis))
            {
                if (rows is not null) files.Add(new ExportTable(header, rows));
                rows = [];
                fisInFile = 0;
            }
            fisInFile++;
        }

        foreach (var d in docs.OrderBy(d => d.Day).ThenBy(d => d.CreatedAt))
        {
            var entries = Posting.Suggest(d, company, config);
            if (entries.Count == 0) continue;
            var date = Day(d.Day);
            var key = l.Group == FisGroup.Day ? date : d.Id.ToString();
            if (key != fisKey || rowsInFis + entries.Count > l.MaxRows) NewFis(key);
            rowsInFis += entries.Count;
            var what = string.Join(" - ", string.IsNullOrWhiteSpace(d.PartyName) ? d.Type.Label() : d.PartyName,
                d.IsSale ? "Satış" : d.Category.Label());
            foreach (var e in entries)
            {
                ExportCell Value(JournalField f) => f switch
                {
                    JournalField.FisNo => new ExportCell(fisNo.ToString(CultureInfo.InvariantCulture), fisNo),
                    JournalField.FisDate or JournalField.DocDate => date,
                    JournalField.Account => l.AccountMap.GetValueOrDefault(e.Account, e.Account),
                    JournalField.AccountName => e.Name,
                    JournalField.DocNo => d.Number ?? "",
                    JournalField.Note => e.Note is null ? what : $"{what} ({e.Note})",
                    JournalField.Debit => Amount(e.Debit),
                    JournalField.Credit => Amount(e.Credit),
                    JournalField.Quantity => "",
                    JournalField.DocType => l.DocTypeCodes.GetValueOrDefault(d.Type, ""),
                    _ => d.PartyTaxId ?? "",
                };
                rows!.Add([.. l.Columns.Select(c => Value(c.Field))]);
            }
        }
        if (rows is not null) files.Add(new ExportTable(header, rows));
        if (files.Count == 0) files.Add(new ExportTable(header, []));
        return files;
    }
}
