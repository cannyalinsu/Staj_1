using Mizan.Domain.Documents;

namespace Mizan.Domain.Tests;

// Alan güveni: okunan alan yeşil, emin olunmayan sarı, okunamayan kırmızı; elle girilende işaret yok.
public class FieldConfidenceTests
{
    private static readonly DateTimeOffset Now = new(2026, 12, 7, 9, 0, 0, TimeSpan.FromHours(3));

    private static Document Doc(DocSource source, string[] uncertain, decimal? total = 1180m, string? number = "F-1",
        string? zNo = null, string? partyName = "Petrol Ofisi") =>
        Document.Create(Guid.Empty, Guid.CreateVersion7(), source,
            new DocumentData(Direction.Purchase, DocType.Receipt, partyName, "1234567890", null, number, zNo, null,
                new DateOnly(2026, 12, 3), [new VatLine(20, 1000m, 200m)], total, Payment.Card, Category.Other, uncertain),
            Now);

    [Theory]
    [InlineData(DocSource.Ocr, true, true, Confidence.Unsure)]
    [InlineData(DocSource.Ocr, true, false, Confidence.Missing)]
    [InlineData(DocSource.Ocr, false, true, Confidence.Sure)]
    [InlineData(DocSource.Ocr, false, false, Confidence.Missing)]
    [InlineData(DocSource.Xml, false, true, Confidence.Sure)]
    [InlineData(DocSource.Manual, false, true, Confidence.None)]
    [InlineData(DocSource.Manual, false, false, Confidence.None)]
    [InlineData(DocSource.Manual, true, true, Confidence.Unsure)]
    [InlineData(DocSource.Manual, true, false, Confidence.Missing)]
    public void GuvenKaynakIsaretVeDegerdenCikar(DocSource source, bool flagged, bool hasValue, Confidence expected) =>
        Assert.Equal(expected, FieldConfidence.Of(source, flagged, hasValue));

    [Fact]
    public void OkunanBelgedeAlanlarAyriAyriIsaretlenir()
    {
        var d = Doc(DocSource.Ocr, ["seller", "total"], total: null);

        Assert.Equal(Confidence.Unsure, FieldConfidence.Of(d, "seller"));
        Assert.Equal(Confidence.Missing, FieldConfidence.Of(d, "total"));
        Assert.Equal(Confidence.Sure, FieldConfidence.Of(d, "date"));
        Assert.Equal(Confidence.Sure, FieldConfidence.Of(d, "lines"));
        Assert.Equal((1, 1), FieldConfidence.Count(d));
    }

    [Fact]
    public void OkunamayanDosyaTumAlanlariKirmiziYapar()
    {
        var d = Doc(DocSource.Manual, [.. Document.UncertainKeys], total: null, number: null, partyName: null);
        var empty = Document.Create(Guid.Empty, Guid.CreateVersion7(), DocSource.Manual,
            new DocumentData(Direction.Purchase, DocType.Receipt, null, null, null, null, null, null, null, [], null,
                Payment.Card, Category.Other, [.. Document.UncertainKeys]), Now);

        Assert.Equal((0, 6), FieldConfidence.Count(empty));
        Assert.Equal(Confidence.Missing, FieldConfidence.Of(d, "number"));
    }

    [Fact]
    public void ElleGirilenBelgedeIsaretYok() =>
        Assert.Equal((0, 0), FieldConfidence.Count(Doc(DocSource.Manual, [], total: null, number: null)));

    [Fact]
    public void ZNoBelgeNoSayilir() =>
        Assert.Equal(Confidence.Sure, FieldConfidence.Of(Doc(DocSource.Ocr, [], number: null, zNo: "0042"), "number"));

    [Fact]
    public void DegistirilenAlaninIsaretiKalkarDigerleriKalir() =>
        Assert.Equal(["date", "total"], FieldConfidence.Keep(["total", "seller", "date", "seller"], k => k == "seller"));

    [Fact]
    public void BilinmeyenAlanAdiHatadir() =>
        Assert.Throws<ArgumentOutOfRangeException>(() => FieldConfidence.HasValue(Doc(DocSource.Ocr, []), "iban"));
}
