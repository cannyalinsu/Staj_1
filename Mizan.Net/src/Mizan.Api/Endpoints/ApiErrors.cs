using Microsoft.AspNetCore.Diagnostics;
using Mizan.Domain;
using Mizan.Infrastructure.Companies;
using Mizan.Infrastructure.Documents;
using Mizan.Infrastructure.Offices;

namespace Mizan.Api.Endpoints;

/// <summary>
/// İş kuralı ihlali 400 (iletisi kullanıcıya gösterilir), görülemeyen kayıt 404 (var mı yok mu belli olmaz).
/// Diğer hatalar genel 500; ayrıntı istemciye gitmez.
/// </summary>
internal sealed class ApiErrors(IProblemDetailsService problems) : IExceptionHandler
{
    public async ValueTask<bool> TryHandleAsync(HttpContext http, Exception exception, CancellationToken cancellationToken)
    {
        var (status, title, detail) = exception switch
        {
            DomainException ex => (StatusCodes.Status400BadRequest, "İşlem yapılamadı", ex.Message),
            CompanyNotFoundException or DocumentNotFoundException or OfficeNotFoundException => (StatusCodes.Status404NotFound, "Bulunamadı", null),
            _ => (0, null, null),
        };
        if (status == 0) return false;

        http.Response.StatusCode = status;
        return await problems.TryWriteAsync(new ProblemDetailsContext
        {
            HttpContext = http,
            ProblemDetails = { Status = status, Title = title, Detail = detail },
        }).ConfigureAwait(false);
    }
}
