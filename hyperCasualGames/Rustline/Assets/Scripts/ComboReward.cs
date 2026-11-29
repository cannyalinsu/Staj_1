using System.Text;
using UnityEngine;

// Art arda 3 vuruşun dizilimine (K = kafa, G = gövde) göre verilen ödül.
[System.Serializable]
public class ComboReward
{
    public string pattern = "GGG";
    public string name = "Kombo";
    public int scrap;          // hurda (yükseltmeler için para birimi)
    public float timeBonus;    // süreden düşülen saniye
    public int heal;           // can
    public bool shield;        // sonraki ıskayı affeder
    public float adrenaline;   // sn boyunca 2x hız

    public string Describe()
    {
        var sb = new StringBuilder();
        if (heal > 0) sb.Append("+").Append(heal).Append(" can  ");
        if (scrap > 0) sb.Append("+").Append(scrap).Append(" hurda  ");
        if (timeBonus > 0) sb.Append("−").Append(timeBonus.ToString("0.#")).Append(" sn  ");
        if (shield) sb.Append("kalkan  ");
        if (adrenaline > 0) sb.Append("adrenalin  ");
        return sb.ToString().TrimEnd();
    }

    // Kafa sayısı arttıkça (zorlaştıkça) ödül büyür.
    public static ComboReward[] Defaults() => new[]
    {
        new ComboReward { pattern = "GGG", name = "KASAP", scrap = 5 },
        new ComboReward { pattern = "KGG", name = "AÇILIŞ", scrap = 10 },
        new ComboReward { pattern = "GKG", name = "SANDVİÇ", timeBonus = 1f },
        new ComboReward { pattern = "GGK", name = "BİTİRİCİ", shield = true },
        new ComboReward { pattern = "KKG", name = "ÇİFT TETİK", adrenaline = 3f },
        new ComboReward { pattern = "KGK", name = "AYNA", timeBonus = 2f },
        new ComboReward { pattern = "GKK", name = "TIRMANIŞ", heal = 1 },
        new ComboReward { pattern = "KKK", name = "İNFAZ", heal = 1, scrap = 25, timeBonus = 3f },
    };
}
