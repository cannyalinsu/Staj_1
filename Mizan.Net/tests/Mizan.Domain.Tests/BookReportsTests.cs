using Mizan.Domain.Books;
using Mizan.Domain.Documents;
using Mizan.Domain.Exports;

namespace Mizan.Domain.Tests;

// Defter raporlarının indirilen tabloları: yevmiye madde numarası, mizan bakiye sütunları, tutarlar sayı hücresi.
public class BookReportsTests
{
    private static readonly DateOnly Day = new(2026, 11, 30);

    [Fact]
    public void YevmiyeAyniKaynaginSatirlariTekMaddeToplamSonda()
    {
        var doc = Guid.NewGuid();
        var fis = Guid.NewGuid();
        JournalLine[] lines =
        [
            new(Day, new Entry("153", Debit: 100m), "Fatura A", DocumentId: doc),
            new(Day, new Entry("191", Debit: 20m), "Fatura A", DocumentId: doc),
            new(Day, new Entry("320", Credit: 120m), "Fatura A", DocumentId: doc),
            new(Day, new Entry("770", Debit: 5.5m), "Masraf", ManualId: fis),
            new(Day, new Entry("102", Credit: 5.5m), "Masraf", ManualId: fis),
        ];

        var t = BookReports.Journal(lines);

        Assert.Equal(["1", "1", "1", "2", "2", ""], t.Rows.Select(r => r[0].Text));
        Assert.Equal(1m, t.Rows[0][0].Number);
        Assert.Equal(("125,50", 125.5m), (t.Rows[^1][5].Text, t.Rows[^1][5].Number!.Value));
        Assert.Equal("125,50", t.Rows[^1][6].Text);
        Assert.Equal("30.11.2026", t.Rows[0][1].Text);
        Assert.Null(t.Rows[0][1].Number); // tarih metin
    }

    [Fact]
    public void MizanBakiyeYonuneGoreIkiSutun()
    {
        var trial = Ledger.TrialBalance(
        [
            new JournalLine(Day, new Entry("100", Debit: 300m), "x"),
            new JournalLine(Day, new Entry("100", Credit: 100m), "x"),
            new JournalLine(Day, new Entry("600", Credit: 200m), "x"),
        ]);

        var t = BookReports.Trial(trial);

        var kasa = t.Rows.Single(r => r[0].Text == "100");
        Assert.Equal([300m, 100m, 200m, 0m], kasa.Skip(2).Select(c => c.Number!.Value));
        var satis = t.Rows.Single(r => r[0].Text == "600");
        Assert.Equal([0m, 200m, 0m, 200m], satis.Skip(2).Select(c => c.Number!.Value));
        Assert.Equal([300m, 300m, 200m, 200m], t.Rows[^1].Skip(2).Select(c => c.Number!.Value));
    }

    [Fact]
    public void MetinFormulOlarakYazilmazCsvde()
    {
        var t = BookReports.Journal([new JournalLine(Day, new Entry("770", Debit: 1m), "=HYPERLINK(\"x\")")]);
        Assert.Contains(";\"'=HYPERLINK", t.ToCsv(";"), StringComparison.Ordinal);
    }
}
