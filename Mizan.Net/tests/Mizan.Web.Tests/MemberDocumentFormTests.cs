using Mizan.Web.Documents;

namespace Mizan.Web.Tests;

// Formdaki tutarlar Türkçe biçimde; makine kültürüne bırakılmaz, belirsiz yazım reddedilir.
public class MemberDocumentFormTests
{
    [Theory]
    [InlineData("1.234,56", "1234.56")]
    [InlineData("1234,56", "1234.56")]
    [InlineData("1234", "1234")]
    [InlineData("1.000", "1000")]
    [InlineData("12.345.678,9", "12345678.9")]
    [InlineData(" ₺ 1.180,00 ", "1180.00")]
    [InlineData("0,5", "0.5")]
    public void TurkceTutarOkunur(string text, string expected)
    {
        Assert.True(MemberDocumentForm.TryParseAmount(text, out var value));
        Assert.Equal(decimal.Parse(expected, System.Globalization.CultureInfo.InvariantCulture), value);
    }

    [Theory]
    [InlineData("12.5")]
    [InlineData("1.23")]
    [InlineData("1234.56")]
    [InlineData("1,234")]
    [InlineData("-5")]
    [InlineData("1e3")]
    [InlineData("12,345,6")]
    public void BelirsizYaDaGecersizTutarReddedilir(string text) =>
        Assert.False(MemberDocumentForm.TryParseAmount(text, out _));

    [Fact]
    public void BosTutarYoktur()
    {
        Assert.True(MemberDocumentForm.TryParseAmount("  ", out var value));
        Assert.Null(value);
    }

    [Fact]
    public void TutarTurkceYazilir() => Assert.Equal("1.234,50", MemberDocumentForm.Format(1234.5m));
}
