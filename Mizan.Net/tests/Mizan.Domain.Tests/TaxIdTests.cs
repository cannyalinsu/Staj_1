using Mizan.Domain.TaxIds;

namespace Mizan.Domain.Tests;

// Flutter sürümündeki test/domain_test.dart ile aynı örnekler: iki sürüm aynı sonucu vermeli.
public class TaxIdTests
{
    [Theory]
    [InlineData("1234567890", true)]
    [InlineData("1234567891", false)]
    [InlineData("123456789", false)]
    [InlineData("12345678a0", false)]
    [InlineData("١٢٣٤٥٦٧٨٩٠", false)] // Arapça rakamlar: yalnız ASCII rakam kabul edilir
    public void Vkn(string value, bool valid) => Assert.Equal(valid, TaxId.IsValidVkn(value));

    [Theory]
    [InlineData("10000000146", true)]
    [InlineData("10000000147", false)]
    [InlineData("00000000146", false)]
    [InlineData("1000000014", false)]
    public void Tckn(string value, bool valid) => Assert.Equal(valid, TaxId.IsValidTckn(value));

    [Fact]
    public void NihaiTuketiciYerTutucusuGecerli()
    {
        Assert.True(TaxId.IsValid("1111111111"));
        Assert.True(TaxId.IsValid("11111111111"));
    }

    [Fact]
    public void HerDokuzHaneliGovdeIcinTamOlarakBirKontrolHanesiGecerli()
    {
        foreach (var body in new[] { "123456789", "742044232", "000000000", "999999999" })
        {
            var valid = Enumerable.Range(0, 10).Count(i => TaxId.IsValidVkn($"{body}{i}"));
            Assert.Equal(1, valid);
        }
    }
}
