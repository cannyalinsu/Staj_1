using UnityEngine;

// Silah görünümleri: hurdanın yükseltmeler bittikten sonraki harcama yeri.
// Fiyatlar sabit ve görünür; kutu, şans ya da süreli teklif yok. Bazıları satılmaz, başarıyla açılır.
// Silah modeli gelene kadar görünüm atış izinin, namlu ışığının ve kıvılcımların rengini belirler.
public static class Cosmetics
{
    public sealed class Skin
    {
        public string Id, Name;
        public Color Color;
        public int Price;          // 0 = satılmaz (varsayılan ya da başarı ödülü)
        public string Achievement; // boş değilse bu başarıyla açılır
    }

    public static readonly Skin[] All =
    {
        new() { Id = "standart", Name = "Standart", Color = new Color(1f, 0.7f, 0.2f) },
        new() { Id = "pas", Name = "Pas", Color = new Color(0.78f, 0.36f, 0.16f), Price = 300 },
        new() { Id = "bakir", Name = "Bakır", Color = new Color(0.95f, 0.55f, 0.35f), Price = 300 },
        new() { Id = "kurum", Name = "Kurum", Color = new Color(0.55f, 0.5f, 0.48f), Price = 300 },
        new() { Id = "krom", Name = "Krom", Color = new Color(0.8f, 0.9f, 1f), Price = 750 },
        new() { Id = "komur", Name = "Kömür", Color = new Color(0.95f, 0.25f, 0.1f), Price = 750 },
        new() { Id = "akkor", Name = "Akkor", Color = new Color(1f, 0.97f, 0.85f), Price = 1500 },
        new() { Id = "obsidyen", Name = "Obsidyen", Color = new Color(0.6f, 0.3f, 1f), Price = 1500 },
        new() { Id = "cekirdek", Name = "Çekirdek", Color = new Color(0.3f, 1f, 0.6f), Achievement = "Çekirdek bölgesine ulaş" },
        new() { Id = "infaz", Name = "Cellat", Color = new Color(1f, 0.1f, 0.25f), Achievement = "Bir koşuda 5 İNFAZ yap" },
    };

    static string OwnKey(string id) => "gorunum_" + id;

    public static bool Owns(Skin s) => s.Id == "standart" || PlayerPrefs.GetInt(OwnKey(s.Id), 0) == 1;
    public static int OwnedCount { get { int n = 0; foreach (var s in All) if (Owns(s)) n++; return n; } }

    public static Skin Current
    {
        get
        {
            string id = PlayerPrefs.GetString("gorunum_secili", "standart");
            foreach (var s in All) if (s.Id == id && Owns(s)) return s;
            return All[0];
        }
    }

    public static void Select(Skin s)
    {
        if (!Owns(s)) return;
        PlayerPrefs.SetString("gorunum_secili", s.Id);
        PlayerPrefs.Save();
    }

    public static bool TryBuy(Skin s)
    {
        if (Owns(s) || s.Price <= 0 || Upgrades.Scrap < s.Price) return false;
        Upgrades.Scrap -= s.Price;
        PlayerPrefs.SetInt(OwnKey(s.Id), 1);
        PlayerPrefs.Save();
        return true;
    }

    /// Başarı ödülü açılır; ilk kez açıldıysa true döner (ekranda duyurmak için).
    public static bool Unlock(string id)
    {
        if (PlayerPrefs.GetInt(OwnKey(id), 0) == 1) return false;
        PlayerPrefs.SetInt(OwnKey(id), 1);
        PlayerPrefs.Save();
        return true;
    }
}

// Ekonomi metrikleri (economy-designer önerisi): denge kararları tahminle değil veriyle verilsin.
public static class Stats
{
    public static int Runs => PlayerPrefs.GetInt("stat_kosu", 0);
    public static int TotalScrap => PlayerPrefs.GetInt("stat_hurda", 0);
    public static float AverageScrap => Runs > 0 ? TotalScrap / (float)Runs : 0f;
    public static float HeadRatio
    {
        get { int hits = PlayerPrefs.GetInt("stat_vurus", 0); return hits > 0 ? PlayerPrefs.GetInt("stat_kafa", 0) / (float)hits : 0f; }
    }
    /// İlk yükseltmenin / tüm yükseltmelerin alındığı koşu numarası (0 = henüz değil).
    public static int RunOfFirstUpgrade => PlayerPrefs.GetInt("stat_ilk_alim", 0);
    public static int RunOfAllUpgrades => PlayerPrefs.GetInt("stat_tum_alim", 0);

    public static void RecordRun(int scrap, int heads, int hits)
    {
        PlayerPrefs.SetInt("stat_kosu", Runs + 1);
        PlayerPrefs.SetInt("stat_hurda", TotalScrap + scrap);
        PlayerPrefs.SetInt("stat_kafa", PlayerPrefs.GetInt("stat_kafa", 0) + heads);
        PlayerPrefs.SetInt("stat_vurus", PlayerPrefs.GetInt("stat_vurus", 0) + hits);
        PlayerPrefs.Save();
    }

    public static void RecordPurchase(bool allMaxed)
    {
        if (RunOfFirstUpgrade == 0) PlayerPrefs.SetInt("stat_ilk_alim", Mathf.Max(1, Runs));
        if (allMaxed && RunOfAllUpgrades == 0) PlayerPrefs.SetInt("stat_tum_alim", Mathf.Max(1, Runs));
        PlayerPrefs.Save();
    }
}
