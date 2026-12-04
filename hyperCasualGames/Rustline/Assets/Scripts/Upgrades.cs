using UnityEngine;

public enum UpgradeId { Armor, Aim, SteadyHand, Adrenaline, SlowMo, Magnet }

// Atölye: hurdayla alınan kalıcı yükseltmeler (Earn to Die tarzı). Her koşu, ölse bile bir sonrakini güçlendirir.
// Seviyeler ve hurda PlayerPrefs'te tutulur. Kumar benzeri mekanik yok: her fiyat ve etki açıkça görünür.
public static class Upgrades
{
    public sealed class Info
    {
        public string Name;
        public string[] Values; // her seviyedeki değer, ekranda "şimdi → sonra" diye gösterilir
        public int[] Prices;    // seviye atlatma fiyatları (hurda)
    }

    public static readonly Info[] All =
    {
        new() { Name = "Zırh", Values = new[] { "3 can", "4 can", "5 can" }, Prices = new[] { 150, 500 } },
        new() { Name = "Nişan alanı", Values = new[] { "kafa %45", "kafa %52", "kafa %60" }, Prices = new[] { 100, 320 } },
        new() { Name = "Sakin el", Values = new[] { "en az 0,40 sn", "en az 0,45 sn", "en az 0,50 sn" }, Prices = new[] { 120, 350 } },
        new() { Name = "Adrenalin", Values = new[] { "ıska −0,20 hız", "ıska −0,12 hız", "ıska −0,05 hız" }, Prices = new[] { 60, 200 } },
        new() { Name = "Ağır çekim", Values = new[] { "Sürü 0,45 · Gözcü +0", "Sürü 0,40 · Gözcü +0,15 sn", "Sürü 0,35 · Gözcü +0,25 sn" }, Prices = new[] { 120, 350 } },
        new() { Name = "Hurda mıknatısı", Values = new[] { "hurda ×1", "hurda ×1,25", "hurda ×1,5" }, Prices = new[] { 200, 500 } },
    };

    const string ScrapKey = "hurda";

    public static int Scrap
    {
        get => PlayerPrefs.GetInt(ScrapKey);
        set { PlayerPrefs.SetInt(ScrapKey, Mathf.Max(0, value)); PlayerPrefs.Save(); }
    }

    public static int Level(UpgradeId id) => PlayerPrefs.GetInt("yukseltme_" + id, 0);
    public static int MaxLevel(UpgradeId id) => All[(int)id].Prices.Length;
    public static bool IsMax(UpgradeId id) => Level(id) >= MaxLevel(id);
    public static int NextPrice(UpgradeId id) => IsMax(id) ? -1 : All[(int)id].Prices[Level(id)];

    public static bool TryBuy(UpgradeId id)
    {
        int price = NextPrice(id);
        if (price < 0 || Scrap < price) return false;
        Scrap -= price;
        PlayerPrefs.SetInt("yukseltme_" + id, Level(id) + 1);
        bool allMaxed = true;
        for (int i = 0; i < All.Length; i++) if (!IsMax((UpgradeId)i)) allMaxed = false;
        Stats.RecordPurchase(allMaxed);
        PlayerPrefs.Save();
        return true;
    }

    // Oyuna etkileri (QteManager koşu başında okur).
    public static int ExtraHealth => Level(UpgradeId.Armor);
    public static float HeadWindow => Pick(UpgradeId.Aim, 0.45f, 0.52f, 0.60f);
    public static float MinWindow => Pick(UpgradeId.SteadyHand, 0.40f, 0.45f, 0.50f);
    public static float MissPenalty => Pick(UpgradeId.Adrenaline, 0.20f, 0.12f, 0.05f);
    public static float SwarmSlowMo => Pick(UpgradeId.SlowMo, 0.45f, 0.40f, 0.35f);
    public static float FlyerExtraTime => Pick(UpgradeId.SlowMo, 0f, 0.15f, 0.25f);
    public static float ScrapMultiplier => Pick(UpgradeId.Magnet, 1f, 1.25f, 1.5f);

    static float Pick(UpgradeId id, float l0, float l1, float l2)
    {
        int l = Level(id);
        return l <= 0 ? l0 : l == 1 ? l1 : l2;
    }
}
