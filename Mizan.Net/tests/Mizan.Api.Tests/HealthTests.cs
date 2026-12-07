using System.Net;
using Microsoft.AspNetCore.Mvc.Testing;

namespace Mizan.Api.Tests;

// API'nin gerçek HTTP hattıyla (ara katmanlar dahil) ayağa kalktığını doğrular.
public class HealthTests(WebApplicationFactory<Program> factory) : IClassFixture<WebApplicationFactory<Program>>
{
    [Fact]
    public async Task SaglikUcNoktasiCevapVerir()
    {
        using var client = factory.CreateClient();
        using var response = await client.GetAsync(new Uri("/health", UriKind.Relative), TestContext.Current.CancellationToken);
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
    }

    [Fact]
    public async Task OlmayanAdres404()
    {
        using var client = factory.CreateClient();
        using var response = await client.GetAsync(new Uri("/yok", UriKind.Relative), TestContext.Current.CancellationToken);
        Assert.Equal(HttpStatusCode.NotFound, response.StatusCode);
    }
}
