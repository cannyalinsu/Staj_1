using System.Globalization;
using System.Text;
using Mizan.Domain.Companies;
using Mizan.Domain.Documents;

namespace Mizan.Domain.Books;

/// <summary>Beyanname taslağının bir satırı: tutar ya da sayı.</summary>
public sealed record ReturnRow(string Label, decimal? Amount = null, int? Count = null, bool Strong = false);

public sealed record ReturnSection(string Title, IReadOnlyList<ReturnRow> Rows);

/// <summary>Doldurulmuş taslak. Gönderilmez; müşavir e-Beyanname'ye aktarır.</summary>
public sealed record ReturnDraft(string Title, string Period, DateOnly Due, IReadOnlyList<ReturnSection> Sections, decimal Payable)
{
    /// <summary>Paylaşmak için düz metin (Flutter asText).</summary>
    public string AsText(string company)
    {
        var b = new StringBuilder();
        b.Append(CultureInfo.InvariantCulture, $"{Title}\n{company} · {Period}\nSon gün: {Due.Day}.{Due.Month}.{Due.Year}\n");
        foreach (var s in Sections)
        {
            b.Append(CultureInfo.InvariantCulture, $"\n{s.Title}\n");
            foreach (var r in s.Rows)
            {
                var v = r.Amount is { } a ? Money.Tl(a) : r.Count?.ToString(CultureInfo.InvariantCulture) ?? "";
                b.Append(CultureInfo.InvariantCulture, $"  {r.Label}: {v}\n");
            }
        }
        b.Append("\nTaslaktır; müşavir kontrol edip e-Beyanname ile verir.\n");
        return b.ToString();
    }
}

/// <summary>Beyanname taslakları (Flutter: lib/domain/returns.dart; aynı girdi aynı sonucu vermeli).</summary>
public static class Returns
{
    /// <summary>KDV-1 taslağı. <paramref name="pending"/> true ise onay bekleyenler de sayılır.</summary>
    public static ReturnDraft Kdv(IEnumerable<Document> docs, int year, int month, bool pending = false)
    {
        var all = Ledger.VatMonths(docs, year, month, pending);
        var m = all.FirstOrDefault(x => x.Year == year && x.Month == month) ?? new VatMonth(year, month);
        var rates = m.Calculated.Keys.OrderDescending().ToList();
        var baseTotal = Money.R2(m.Calculated.Values.Sum(v => v.Base));
        var next = new DateOnly(year, month, 1).AddMonths(1);
        string Pct(int r) => r.ToString(CultureInfo.InvariantCulture);
        return new ReturnDraft(
            "KDV Beyannamesi (KDV-1) taslağı",
            TaxCalendar.Period(year, month),
            TaxCalendar.Workday(new DateOnly(next.Year, next.Month, 28)),
            [
                new("MATRAH", [
                    .. rates.Select(r => new ReturnRow($"Teslim ve hizmetler %{Pct(r)} · matrah", m.Calculated[r].Base)),
                    .. rates.Select(r => new ReturnRow($"Hesaplanan KDV %{Pct(r)}", m.Calculated[r].Vat)),
                    new ReturnRow("Matrah toplamı", baseTotal),
                    new ReturnRow("Hesaplanan KDV toplamı", m.CalculatedTotal, Strong: true),
                ]),
                new("İNDİRİMLER", [
                    new ReturnRow("Önceki dönemden devreden indirilecek KDV", m.CarryIn),
                    new ReturnRow("Bu döneme ait indirilecek KDV", m.Deductible),
                    new ReturnRow("İndirimler toplamı", Money.R2(m.CarryIn + m.Deductible), Strong: true),
                ]),
                new("SONUÇ", [
                    new ReturnRow("Bu dönemde ödenmesi gereken KDV", m.Payable, Strong: true),
                    new ReturnRow("Sonraki döneme devreden KDV", m.CarryOut),
                ]),
            ],
            m.Payable);
    }

    /// <summary>Muhtasar ve prim hizmet beyannamesi (MUHSGK) taslağı: ücretler, stopajlar, SGK.</summary>
    public static ReturnDraft Muhtasar(IReadOnlyCollection<Payslip> slips, IEnumerable<Document> docs, Company company, int year, int month,
        PostingConfig? config = null)
    {
        ArgumentNullException.ThrowIfNull(slips);
        ArgumentNullException.ThrowIfNull(docs);
        config ??= new PostingConfig();
        decimal Sum(Func<Payslip, decimal> f) => Money.R2(slips.Sum(f));
        var withheldBase = 0m;
        var withheld = 0m;
        foreach (var d in docs)
        {
            if (d.IsSale || !d.Status.Booked() || d.Day.Year != year || d.Day.Month != month) continue;
            var tax = Posting.Suggest(d, company, config).Where(e => e.Account == "360").Sum(e => e.Credit);
            if (tax > 0)
            {
                withheldBase += d.BaseTotal;
                withheld += tax;
            }
        }
        var incomeTax = Sum(s => s.IncomeTax);
        var stamp = Sum(s => s.Stamp);
        var sgk = Sum(s => s.SgkTotal);
        var taxes = Money.R2(incomeTax + Money.R2(withheld));
        var next = new DateOnly(year, month, 1).AddMonths(1);
        return new ReturnDraft(
            "Muhtasar ve Prim Hizmet Beyannamesi taslağı",
            TaxCalendar.Period(year, month),
            TaxCalendar.Workday(new DateOnly(next.Year, next.Month, 26)),
            [
                new("ÜCRET ÖDEMELERİ", [
                    new ReturnRow("Çalışan sayısı", Count: slips.Count),
                    new ReturnRow("Gayrisafi ücret", Sum(s => s.Gross)),
                    new ReturnRow("Hesaplanan gelir vergisi", Sum(s => s.GrossTax)),
                    new ReturnRow("Asgari ücret istisnası", Sum(s => s.TaxExemption)),
                    new ReturnRow("Kesilen gelir vergisi", incomeTax, Strong: true),
                    new ReturnRow("Kesilen damga vergisi", stamp),
                ]),
                new("DİĞER STOPAJLAR", [
                    new ReturnRow("Serbest meslek ve kira · gayrisafi", Money.R2(withheldBase)),
                    new ReturnRow("Kesilen vergi", Money.R2(withheld), Strong: true),
                ]),
                new("SGK PRİM HİZMET", [
                    new ReturnRow("Sigortalı sayısı", Count: slips.Count),
                    new ReturnRow("Prim günü toplamı", Count: slips.Sum(s => s.Days)),
                    new ReturnRow("Prime esas kazanç toplamı", Sum(s => s.SgkBase)),
                    new ReturnRow("Sigortalı payı (SGK + işsizlik)", Sum(s => s.EmployeeSgk + s.EmployeeUnemployment)),
                    new ReturnRow("İşveren payı (SGK + işsizlik)", Sum(s => s.EmployerSgk + s.EmployerUnemployment)),
                    new ReturnRow("Teşvik indirimi", Sum(s => s.Incentive)),
                    new ReturnRow("Ödenecek prim", sgk, Strong: true),
                ]),
                new("ÖDENECEK", [
                    new ReturnRow("Gelir vergisi stopajı", taxes),
                    new ReturnRow("Damga vergisi", stamp),
                    new ReturnRow("Vergi toplamı", Money.R2(taxes + stamp), Strong: true),
                    new ReturnRow("SGK primi (ayrı ödenir)", sgk),
                ]),
            ],
            Money.R2(taxes + stamp));
    }
}
