using Mizan.Web.Account;

namespace Mizan.Web.Tests;

public class ReturnUrlTests
{
    [Theory]
    [InlineData("/", "/")]
    [InlineData("/firmalar?sayfa=2", "/firmalar?sayfa=2")]
    [InlineData(null, "/")]
    [InlineData("", "/")]
    [InlineData("firmalar", "/")]
    [InlineData("//kotu.example", "/")]
    [InlineData("/\\kotu.example", "/")]
    [InlineData("https://kotu.example", "/")]
    [InlineData("/\t/kotu.example", "/")]
    public void YalnizSiteIciAdresKabulEdilir(string? input, string expected) =>
        Assert.Equal(expected, AccountPaths.SafeReturnUrl(input));
}
