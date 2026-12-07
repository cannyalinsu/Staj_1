namespace Mizan.Domain.Documents;

/// <summary>Bir KDV oranındaki matrah ve vergi.</summary>
public sealed record VatLine(int Rate, decimal Base, decimal Vat)
{
    public decimal Gross => Money.R2(Base + Vat);

    /// <summary>KDV dahil tutardan ayırır.</summary>
    public static VatLine FromGross(int rate, decimal gross)
    {
        var vat = Money.R2(gross * rate / (100 + rate));
        return new VatLine(rate, Money.R2(gross - vat), vat);
    }
}
