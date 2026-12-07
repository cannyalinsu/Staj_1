namespace Mizan.Domain;

internal static class Text
{
    /// <summary>Boşlukları kırpar; boş ya da <paramref name="max"/> karakterden uzunsa reddeder.</summary>
    public static string Required(string? value, int max, string what)
    {
        var trimmed = value?.Trim() ?? "";
        if (trimmed.Length == 0) throw new DomainException($"{what} boş olamaz.");
        if (trimmed.Length > max) throw new DomainException($"{what} en çok {max} karakter olabilir.");
        return trimmed;
    }

    /// <summary>Boş olabilen metin; yalnız uzunluğu denetlenir.</summary>
    public static string Optional(string? value, int max, string what)
    {
        var trimmed = value?.Trim() ?? "";
        if (trimmed.Length > max) throw new DomainException($"{what} en çok {max} karakter olabilir.");
        return trimmed;
    }
}
