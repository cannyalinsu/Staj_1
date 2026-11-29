using System.Text;
using UnityEngine;

// Art arda 3 vuruşun dizilimine (K = kafa, G = gövde) göre verilen ödül.
[System.Serializable]
public class ComboReward
{
    public string pattern = "GGG";
    public string name = "Kombo";
    public int scrap;          // hurda (yükseltmeler için para birimi)
    public int distanceBonus;  // skora eklenen metre (sonsuz koşu: skor = mesafe)
    public int heal;           // can
    public bool shield;        // sonraki ıskayı affeder
    public float speedBonus;   // kalıcı hız seviyesi kazancı (0,15 = +%15)

    /// healAsScrap > 0 ise can dolu demektir: iyileşme yerine o kadar hurda yazılır.
    public string Describe(int healAsScrap = 0)
    {
        var sb = new StringBuilder();
        bool healed = heal > 0 && healAsScrap == 0;
        int totalScrap = scrap + (heal > 0 ? healAsScrap : 0);
        if (healed) sb.Append("+").Append(heal).Append(" can  ");
        if (totalScrap > 0) sb.Append("+").Append(totalScrap).Append(" hurda  ");
        if (distanceBonus > 0) sb.Append("+").Append(distanceBonus).Append(" m  ");
        if (shield) sb.Append("kalkan  ");
        if (speedBonus > 0) sb.Append("+%").Append(Mathf.RoundToInt(speedBonus * 100)).Append(" hız  ");
        return sb.ToString().TrimEnd();
    }

    // Kafa sayısı arttıkça (zorlaştıkça) ödül büyür.
    public static ComboReward[] Defaults() => new[]
    {
        new ComboReward { pattern = "GGG", name = "KASAP", scrap = 5 },
        new ComboReward { pattern = "KGG", name = "AÇILIŞ", scrap = 10 },
        new ComboReward { pattern = "GKG", name = "SANDVİÇ", distanceBonus = 50 },
        new ComboReward { pattern = "GGK", name = "BİTİRİCİ", shield = true },
        new ComboReward { pattern = "KKG", name = "ÇİFT TETİK", speedBonus = 0.3f },
        new ComboReward { pattern = "KGK", name = "AYNA", distanceBonus = 100 },
        new ComboReward { pattern = "GKK", name = "TIRMANIŞ", heal = 1 },
        new ComboReward { pattern = "KKK", name = "İNFAZ", heal = 1, scrap = 25, distanceBonus = 150 },
    };
}
