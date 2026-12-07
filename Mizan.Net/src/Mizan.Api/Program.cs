using Mizan.Infrastructure;

var builder = WebApplication.CreateBuilder(args);

builder.Services.AddInfrastructure();
builder.Services.AddOpenApi();
builder.Services.AddProblemDetails();

var app = builder.Build();

if (app.Environment.IsDevelopment())
{
    app.MapOpenApi();
}
else
{
    app.UseExceptionHandler();
    app.UseHsts();
}

app.UseHttpsRedirection();

// Ayakta mı denetimi (yük dengeleyici ve testler için); veri döndürmez.
app.MapGet("/health", () => TypedResults.Ok(new { status = "ok" }));

await app.RunAsync().ConfigureAwait(false);

/// <summary>Testlerde WebApplicationFactory için görünür giriş noktası.</summary>
public partial class Program;
