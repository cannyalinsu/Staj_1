using UnityEngine;
using UnityEngine.Events;
using UnityEngine.EventSystems;
using UnityEngine.UI;

// Dikey (mobil) arayüz: oyun içi göstergeler, ölüm ekranı, atölye ve ayarlar.
// Tamamı koddan kurulur; referans çözünürlük 1080x1920, her şey telefonun güvenli alanının içinde.
// Oyun sırasında düğme yok (ekranın her yeri dokunuş); düğmeler yalnız ölüm ekranında, başparmak bölgesinde.
public class Hud : MonoBehaviour
{
    static readonly Color Cream = new(0.9f, 0.84f, 0.7f);
    static readonly Color Quiet = new(0.9f, 0.84f, 0.7f, 0.6f);
    static readonly Color Red = new(0.72f, 0.14f, 0.1f);
    static readonly Color Dark = new(0.22f, 0.12f, 0.11f);
    static readonly Color Backdrop = new(0.07f, 0.035f, 0.03f, 0.94f);
    static readonly Color Row = new(0.16f, 0.08f, 0.07f, 1f);
    static readonly Color Rust = new(0.45f, 0.17f, 0.1f);
    static readonly Color Accent = new(0.86f, 0.42f, 0.1f);

    const int MaxLives = 5;

    Font font;
    RectTransform safe;
    Rect lastSafe;
    ZoneManager zones;

    // Oyun içi
    GameObject play;
    readonly Image[] lives = new Image[MaxLives];
    readonly Image[] slots = new Image[3];
    Text distanceText, streakText, scrapText, feedbackText, comboText, introTitle, introHint, bannerText, tapText;
    RectTransform barFill;
    GameObject barBack;
    Image barFillImage, damage;
    const float BarWidth = 520f;

    // Ekranlar
    GameObject deathPanel, workshopPanel, settingsPanel, skinsPanel;
    Text skinsInfo, skinsButtonText;
    Text[] skinStatus;
    Image[] skinCards;
    Text deathScore, deathRecord, deathNearMiss, deathScrap, workshopButtonText, workshopScrap;
    readonly Text[] rowValue = new Text[6];
    readonly Text[] rowPrice = new Text[6];
    readonly Button[] rowBuy = new Button[6];
    readonly Image[][] rowPips = new Image[6][];
    Text vibrationText, shakeText, filterText, fpsText;
    bool deathShown;

    void Awake()
    {
        font = Resources.GetBuiltinResource<Font>("LegacyRuntime.ttf");
        BuildCanvas();
        BuildPlay();
        BuildDeath();
        BuildWorkshop();
        BuildSettings();
        BuildSkins(); // atölyenin üstünde açılır
    }

    void Start() => zones = FindAnyObjectByType<ZoneManager>();

    // ---------------- Kurulum yardımcıları ----------------

    static RectTransform Node(string name, Transform parent, Vector2 anchor, Vector2 pos, Vector2 size)
    {
        var go = new GameObject(name, typeof(RectTransform));
        var rt = (RectTransform)go.transform;
        rt.SetParent(parent, false);
        rt.anchorMin = rt.anchorMax = anchor;
        rt.pivot = new Vector2(0.5f, 0.5f);
        rt.anchoredPosition = pos;
        rt.sizeDelta = size;
        return rt;
    }

    static RectTransform Stretch(string name, Transform parent)
    {
        var rt = Node(name, parent, Vector2.zero, Vector2.zero, Vector2.zero);
        rt.anchorMin = Vector2.zero;
        rt.anchorMax = Vector2.one;
        return rt;
    }

    Text Label(Transform parent, string name, string text, int size, Vector2 anchor, Vector2 pos, Vector2 box,
        TextAnchor align = TextAnchor.MiddleCenter, bool bold = false, bool outline = true)
    {
        var t = Node(name, parent, anchor, pos, box).gameObject.AddComponent<Text>();
        t.font = font;
        t.text = text;
        t.fontSize = size;
        t.fontStyle = bold ? FontStyle.Bold : FontStyle.Normal;
        t.alignment = align;
        t.color = Cream;
        t.raycastTarget = false;
        t.horizontalOverflow = HorizontalWrapMode.Overflow;
        if (outline)
        {
            var o = t.gameObject.AddComponent<Outline>();
            o.effectColor = new Color(0f, 0f, 0f, 0.6f);
            o.effectDistance = new Vector2(2f, -2f);
        }
        return t;
    }

    static Image Box(Transform parent, string name, Color color, Vector2 anchor, Vector2 pos, Vector2 size)
    {
        var img = Node(name, parent, anchor, pos, size).gameObject.AddComponent<Image>();
        img.color = color;
        img.raycastTarget = false;
        return img;
    }

    Button Btn(Transform parent, string name, string label, int fontSize, Color bg, Vector2 anchor, Vector2 pos, Vector2 size,
        UnityAction onClick, out Text text)
    {
        var rt = Node(name, parent, anchor, pos, size);
        var img = rt.gameObject.AddComponent<Image>();
        img.color = bg;
        var b = rt.gameObject.AddComponent<Button>();
        b.targetGraphic = img;
        var cb = b.colors;
        cb.pressedColor = new Color(0.75f, 0.75f, 0.75f);
        cb.disabledColor = new Color(0.45f, 0.45f, 0.45f, 0.7f);
        b.colors = cb;
        b.onClick.AddListener(() => SoundFx.Play(SoundFx.Id.Click, 0.8f));
        b.onClick.AddListener(onClick);
        text = Label(rt, "Text", label, fontSize, new Vector2(0.5f, 0.5f), Vector2.zero, size, TextAnchor.MiddleCenter, true, false);
        if (bg == Accent) text.color = new Color(0.12f, 0.05f, 0.03f); // turuncu üstünde koyu yazı daha okunur
        return b;
    }

    GameObject Screen_(string name, bool opaque = true)
    {
        var rt = Stretch(name, safe);
        var bg = rt.gameObject.AddComponent<Image>();
        var color = Backdrop;
        if (opaque) color.a = 1f; // atölye/ayarlar alttaki ölüm ekranını tamamen örter
        bg.color = color; // arkasındaki oyuna dokunulmasın
        rt.gameObject.SetActive(false);
        return rt.gameObject;
    }

    void BuildCanvas()
    {
        var canvas = gameObject.AddComponent<Canvas>();
        canvas.renderMode = RenderMode.ScreenSpaceOverlay;
        canvas.sortingOrder = 10;
        var scaler = gameObject.AddComponent<CanvasScaler>();
        scaler.uiScaleMode = CanvasScaler.ScaleMode.ScaleWithScreenSize;
        scaler.referenceResolution = new Vector2(1080f, 1920f);
        scaler.matchWidthOrHeight = 0f; // dikey ekran: genişlik her telefonda 1080 birim, uzun ekranda yükseklik artar
        gameObject.AddComponent<GraphicRaycaster>();

        if (!FindAnyObjectByType<EventSystem>())
            new GameObject("EventSystem", typeof(EventSystem), typeof(StandaloneInputModule));

        // Hasar parlaması tüm ekranı kaplar (güvenli alan dışı dahil).
        damage = Box(transform, "DamageFlash", new Color(0.6f, 0.05f, 0.03f, 0f), Vector2.zero, Vector2.zero, Vector2.zero);
        damage.rectTransform.anchorMin = Vector2.zero;
        damage.rectTransform.anchorMax = Vector2.one;

        safe = Stretch("SafeArea", transform);
        ApplySafeArea();
    }

    void ApplySafeArea()
    {
        var r = Screen.safeArea;
        if (r == lastSafe || Screen.width == 0 || Screen.height == 0) return;
        lastSafe = r;
        safe.anchorMin = new Vector2(r.xMin / Screen.width, r.yMin / Screen.height);
        safe.anchorMax = new Vector2(r.xMax / Screen.width, r.yMax / Screen.height);
    }

    // ---------------- Oyun içi göstergeler ----------------

    void BuildPlay()
    {
        play = Stretch("Play", safe).gameObject;
        var p = play.transform;
        var topLeft = new Vector2(0f, 1f);
        var topCenter = new Vector2(0.5f, 1f);
        var topRight = new Vector2(1f, 1f);

        for (int i = 0; i < MaxLives; i++)
            lives[i] = Box(p, "Life" + i, Red, topLeft, new Vector2(80f + i * 84f, -56f), new Vector2(70f, 22f));
        scrapText = Label(p, "Scrap", "", 34, topLeft, new Vector2(300f, -108f), new Vector2(520f, 50f), TextAnchor.MiddleLeft);

        for (int i = 0; i < 3; i++)
            slots[i] = Box(p, "Slot" + i, Dark, topCenter, new Vector2((i - 1) * 72f, -60f), new Vector2(54f, 54f));

        distanceText = Label(p, "Distance", "0 m", 60, topRight, new Vector2(-250f, -60f), new Vector2(440f, 80f), TextAnchor.MiddleRight, true);
        streakText = Label(p, "Streak", "", 34, topRight, new Vector2(-250f, -118f), new Vector2(440f, 50f), TextAnchor.MiddleRight);

        comboText = Label(p, "Combo", "", 56, new Vector2(0.5f, 0.8f), Vector2.zero, new Vector2(1000f, 160f), TextAnchor.MiddleCenter, true);
        comboText.horizontalOverflow = HorizontalWrapMode.Wrap;
        feedbackText = Label(p, "Feedback", "", 64, new Vector2(0.5f, 0.7f), Vector2.zero, new Vector2(1000f, 90f), TextAnchor.MiddleCenter, true);
        bannerText = Label(p, "Banner", "", 76, new Vector2(0.5f, 0.62f), Vector2.zero, new Vector2(1000f, 110f), TextAnchor.MiddleCenter, true);
        introTitle = Label(p, "IntroTitle", "", 68, new Vector2(0.5f, 0.55f), Vector2.zero, new Vector2(1000f, 90f), TextAnchor.MiddleCenter, true);
        introHint = Label(p, "IntroHint", "", 38, new Vector2(0.5f, 0.55f), new Vector2(0f, -70f), new Vector2(1000f, 60f));

        // Karakterin hemen üstünde: gözün zaten baktığı yer.
        tapText = Label(p, "Tap", "DOKUN!", 64, new Vector2(0.5f, 0.47f), Vector2.zero, new Vector2(800f, 90f), TextAnchor.MiddleCenter, true);
        barBack = Box(p, "BarBack", Dark, new Vector2(0.5f, 0.47f), new Vector2(0f, -62f), new Vector2(BarWidth, 18f)).gameObject;
        barFillImage = Box(p, "BarFill", Red, new Vector2(0.5f, 0.47f), new Vector2(-BarWidth / 2f, -62f), new Vector2(BarWidth, 18f));
        barFill = barFillImage.rectTransform;
        barFill.pivot = new Vector2(0f, 0.5f);
    }

    // ---------------- Ölüm ekranı ----------------

    void BuildDeath()
    {
        deathPanel = Screen_("Death", false); // oyun arkada hafifçe görünür
        var p = deathPanel.transform;

        var died = Label(p, "Title", "ÖLDÜN", 96, new Vector2(0.5f, 0.82f), Vector2.zero, new Vector2(1000f, 130f), TextAnchor.MiddleCenter, true);
        died.color = Red;
        deathScore = Label(p, "Score", "", 140, new Vector2(0.5f, 0.69f), Vector2.zero, new Vector2(1000f, 180f), TextAnchor.MiddleCenter, true);
        deathRecord = Label(p, "Record", "", 44, new Vector2(0.5f, 0.6f), Vector2.zero, new Vector2(1000f, 70f), TextAnchor.MiddleCenter, true);
        deathNearMiss = Label(p, "NearMiss", "", 40, new Vector2(0.5f, 0.555f), Vector2.zero, new Vector2(1000f, 60f));
        deathScrap = Label(p, "Scrap", "", 40, new Vector2(0.5f, 0.49f), Vector2.zero, new Vector2(1000f, 60f));

        Btn(p, "Settings", "AYARLAR", 34, Dark, new Vector2(1f, 1f), new Vector2(-170f, -70f), new Vector2(280f, 96f), OpenSettings, out _);
        Btn(p, "Workshop", "ATÖLYE", 46, Rust, new Vector2(0.5f, 0.3f), Vector2.zero, new Vector2(700f, 130f), OpenWorkshop, out workshopButtonText);
        // En sık dokunulan düğme en altta, başparmağın önünde ve en büyük (Fitts).
        Btn(p, "Retry", "TEKRAR", 64, Accent, new Vector2(0.5f, 0.15f), Vector2.zero, new Vector2(800f, 190f), Retry, out _);
    }

    void ShowDeath()
    {
        var q = QteManager.I;
        deathShown = true;
        deathScore.text = q.Distance + " m";
        if (q.NewRecord)
        {
            deathRecord.text = "YENİ REKOR!";
            deathRecord.color = Accent;
            deathNearMiss.text = q.BestBefore > 0 ? "eski rekor: " + q.BestBefore + " m" : "";
        }
        else
        {
            deathRecord.text = "Rekor: " + q.BestBefore + " m";
            deathRecord.color = Cream;
            int gap = q.BestBefore - q.Distance;
            // Az kalsın etkisi: rekora yakınsa söyle, tekrar oynatır.
            deathNearMiss.text = gap > 0 && gap <= Mathf.Max(100, q.BestBefore / 4) ? "Rekoruna " + gap + " m kaldı!" : "";
        }
        RefreshDeathScrap();
        deathPanel.SetActive(true);
    }

    void RefreshDeathScrap()
    {
        var q = QteManager.I;
        deathScrap.text = "+" + q.RunScrap + " hurda  ·  toplam " + Upgrades.Scrap;
        bool canBuy = false;
        for (int i = 0; i < Upgrades.All.Length; i++)
        {
            int price = Upgrades.NextPrice((UpgradeId)i);
            if (price >= 0 && price <= Upgrades.Scrap) canBuy = true;
        }
        foreach (var s in Cosmetics.All)
            if (!Cosmetics.Owns(s) && s.Price > 0 && s.Price <= Upgrades.Scrap) canBuy = true;
        workshopButtonText.text = canBuy ? "ATÖLYE  ·  alınabilir!" : "ATÖLYE";
    }

    void Retry() => QteManager.I.Restart();

    // ---------------- Atölye ----------------

    void BuildWorkshop()
    {
        workshopPanel = Screen_("Workshop");
        var p = workshopPanel.transform;
        var top = new Vector2(0.5f, 1f);
        Label(p, "Title", "ATÖLYE", 76, top, new Vector2(0f, -90f), new Vector2(1000f, 110f), TextAnchor.MiddleCenter, true);
        workshopScrap = Label(p, "Scrap", "", 44, top, new Vector2(0f, -170f), new Vector2(1000f, 60f), TextAnchor.MiddleCenter, true);
        workshopScrap.color = Accent;

        for (int i = 0; i < Upgrades.All.Length; i++)
        {
            int idx = i;
            var row = Box(p, "Row" + i, Row, top, new Vector2(0f, -300f - i * 200f), new Vector2(1000f, 180f)).transform;
            var left = new Vector2(0f, 0.5f);
            Label(row, "Name", Upgrades.All[i].Name, 44, left, new Vector2(270f, 34f), new Vector2(500f, 60f), TextAnchor.MiddleLeft, true, false);
            // Uzun açıklama fiyat düğmesinin altına girmesin: iki satıra kayar.
            rowValue[i] = Label(row, "Value", "", 30, left, new Vector2(350f, -36f), new Vector2(640f, 84f), TextAnchor.MiddleLeft, false, false);
            rowValue[i].horizontalOverflow = HorizontalWrapMode.Wrap;
            rowValue[i].color = Quiet;
            int max = Upgrades.All[i].Prices.Length;
            rowPips[i] = new Image[max];
            for (int k = 0; k < max; k++)
                rowPips[i][k] = Box(row, "Pip" + k, Dark, left, new Vector2(560f + k * 40f, 34f), new Vector2(28f, 28f));
            rowBuy[i] = Btn(row, "Buy", "", 38, Accent, new Vector2(1f, 0.5f), new Vector2(-150f, 0f), new Vector2(240f, 120f),
                () => Buy((UpgradeId)idx), out rowPrice[i]);
        }

        Btn(p, "Skins", "GÖRÜNÜMLER", 46, Rust, new Vector2(0.5f, 0f), new Vector2(0f, 290f), new Vector2(600f, 130f), OpenSkins, out skinsButtonText);
        Btn(p, "Back", "GERİ", 50, Dark, new Vector2(0.5f, 0f), new Vector2(0f, 110f), new Vector2(600f, 140f), CloseOverlays, out _);
    }

    // ---------------- Görünümler (silah) ----------------
    // 2 sütun kart: renk örneği, ad, durum (fiyat / SEÇ / SEÇİLİ / başarı koşulu). Kart dokununca alır ya da seçer.

    void BuildSkins()
    {
        skinsPanel = Screen_("Skins");
        var p = skinsPanel.transform;
        var top = new Vector2(0.5f, 1f);
        Label(p, "Title", "GÖRÜNÜMLER", 72, top, new Vector2(0f, -90f), new Vector2(1000f, 110f), TextAnchor.MiddleCenter, true);
        skinsInfo = Label(p, "Info", "", 38, top, new Vector2(0f, -170f), new Vector2(1000f, 60f), TextAnchor.MiddleCenter, true);
        skinsInfo.color = Accent;

        int n = Cosmetics.All.Length;
        skinStatus = new Text[n];
        skinCards = new Image[n];
        for (int i = 0; i < n; i++)
        {
            var skin = Cosmetics.All[i];
            float x = i % 2 == 0 ? -255f : 255f, y = -330f - (i / 2) * 240f;
            var card = Btn(p, "Skin" + i, "", 30, Row, top, new Vector2(x, y), new Vector2(490f, 220f), () => PickSkin(skin), out _);
            skinCards[i] = card.GetComponent<Image>();
            Box(card.transform, "Swatch", skin.Color, new Vector2(0f, 0.5f), new Vector2(80f, 0f), new Vector2(100f, 100f));
            Label(card.transform, "Name", skin.Name, 40, new Vector2(0f, 0.5f), new Vector2(310f, 30f), new Vector2(320f, 56f), TextAnchor.MiddleLeft, true, false);
            skinStatus[i] = Label(card.transform, "Status", "", 26, new Vector2(0f, 0.5f), new Vector2(310f, -40f), new Vector2(320f, 70f), TextAnchor.MiddleLeft, false, false);
            skinStatus[i].horizontalOverflow = HorizontalWrapMode.Wrap;
        }

        Btn(p, "Back", "GERİ", 50, Dark, new Vector2(0.5f, 0f), new Vector2(0f, 110f), new Vector2(600f, 140f), CloseSkins, out _);
    }

    void OpenSkins()
    {
        RefreshSkins();
        skinsPanel.SetActive(true);
    }

    void CloseSkins()
    {
        skinsPanel.SetActive(false);
        RefreshWorkshop();
    }

    void PickSkin(Cosmetics.Skin skin)
    {
        if (Cosmetics.Owns(skin)) Cosmetics.Select(skin);
        else if (Cosmetics.TryBuy(skin))
        {
            Cosmetics.Select(skin);
            GameFeel.Vibrate(30);
            SoundFx.Play(SoundFx.Id.Combo, 0.9f, 0f);
        }
        RefreshSkins();
        RefreshDeathScrap();
    }

    void RefreshSkins()
    {
        // Koleksiyon ilerlemesi: hurda yükseltmeler bitince de anlamlı kalsın.
        skinsInfo.text = "Koleksiyon " + Cosmetics.OwnedCount + "/" + Cosmetics.All.Length + "   ·   " + Upgrades.Scrap + " hurda";
        var current = Cosmetics.Current;
        for (int i = 0; i < Cosmetics.All.Length; i++)
        {
            var s = Cosmetics.All[i];
            bool owned = Cosmetics.Owns(s);
            if (s == current) { skinStatus[i].text = "SEÇİLİ"; skinStatus[i].color = Accent; }
            else if (owned) { skinStatus[i].text = "SEÇ"; skinStatus[i].color = Cream; }
            else if (!string.IsNullOrEmpty(s.Achievement)) { skinStatus[i].text = s.Achievement; skinStatus[i].color = Quiet; }
            else
            {
                skinStatus[i].text = s.Price + " hurda";
                skinStatus[i].color = s.Price <= Upgrades.Scrap ? Accent : Quiet;
            }
            skinCards[i].color = s == current ? new Color(0.3f, 0.14f, 0.08f) : Row;
        }
    }

    void OpenWorkshop()
    {
        RefreshWorkshop();
        workshopPanel.SetActive(true);
    }

    void Buy(UpgradeId id)
    {
        if (!Upgrades.TryBuy(id)) return;
        GameFeel.Vibrate(30);
        SoundFx.Play(SoundFx.Id.Combo, 0.9f, 0f);
        RefreshWorkshop();
        RefreshDeathScrap();
    }

    void RefreshWorkshop()
    {
        workshopScrap.text = Upgrades.Scrap + " hurda";
        skinsButtonText.text = "GÖRÜNÜMLER  " + Cosmetics.OwnedCount + "/" + Cosmetics.All.Length;
        for (int i = 0; i < Upgrades.All.Length; i++)
        {
            var id = (UpgradeId)i;
            var info = Upgrades.All[i];
            int level = Upgrades.Level(id);
            bool max = Upgrades.IsMax(id);
            rowValue[i].text = max ? info.Values[level] + "  ·  en üst seviye" : info.Values[level] + "  →  " + info.Values[level + 1];
            for (int k = 0; k < rowPips[i].Length; k++) rowPips[i][k].color = k < level ? Accent : Dark;
            int price = Upgrades.NextPrice(id);
            rowPrice[i].text = max ? "TAM" : price.ToString();
            rowBuy[i].interactable = !max && price <= Upgrades.Scrap;
        }
    }

    // ---------------- Ayarlar ----------------

    void BuildSettings()
    {
        settingsPanel = Screen_("Settings");
        var p = settingsPanel.transform;
        var top = new Vector2(0.5f, 1f);
        Label(p, "Title", "AYARLAR", 76, top, new Vector2(0f, -90f), new Vector2(1000f, 110f), TextAnchor.MiddleCenter, true);

        float y = -260f;
        SliderRow(p, "Müzik", y, GameSettings.Music, v => GameSettings.Music = v); y -= 170f;
        SliderRow(p, "Efektler", y, GameSettings.Effects, v => GameSettings.Effects = v); y -= 170f;
        CycleRow(p, "Titreşim", y, () => GameSettings.Vibration = !GameSettings.Vibration, out vibrationText); y -= 170f;
        CycleRow(p, "Ekran sarsıntısı", y, () => GameSettings.Shake++, out shakeText); y -= 170f;
        CycleRow(p, "Retro filtre", y, () => GameSettings.Filter++, out filterText); y -= 170f;
        CycleRow(p, "Kare hızı", y, () => GameSettings.Fps = GameSettings.Fps == 60 ? 30 : 60, out fpsText);

        Btn(p, "Back", "GERİ", 50, Dark, new Vector2(0.5f, 0f), new Vector2(0f, 110f), new Vector2(600f, 140f), CloseOverlays, out _);
    }

    RectTransform SettingRow(Transform p, string name, float y)
    {
        var row = Box(p, "Row " + name, Row, new Vector2(0.5f, 1f), new Vector2(0f, y), new Vector2(1000f, 150f)).transform;
        Label(row, "Name", name, 42, new Vector2(0f, 0.5f), new Vector2(240f, 0f), new Vector2(420f, 60f), TextAnchor.MiddleLeft, true, false);
        return (RectTransform)row;
    }

    void SliderRow(Transform p, string name, float y, float value, UnityAction<float> onChange)
    {
        var row = SettingRow(p, name, y);
        var go = DefaultControls.CreateSlider(new DefaultControls.Resources());
        var rt = (RectTransform)go.transform;
        rt.SetParent(row, false);
        rt.anchorMin = rt.anchorMax = new Vector2(1f, 0.5f);
        rt.anchoredPosition = new Vector2(-270f, 0f);
        rt.sizeDelta = new Vector2(440f, 40f);
        foreach (var img in go.GetComponentsInChildren<Image>())
            img.color = img.name == "Fill" ? Accent : img.name == "Handle" ? Cream : Dark;
        var handle = go.transform.Find("Handle Slide Area/Handle") as RectTransform;
        if (handle) handle.sizeDelta = new Vector2(56f, 30f);
        var slider = go.GetComponent<Slider>();
        slider.value = value;
        slider.onValueChanged.AddListener(onChange);
    }

    void CycleRow(Transform p, string name, float y, UnityAction onClick, out Text valueText)
    {
        var row = SettingRow(p, name, y);
        Btn(row, "Value", "", 40, Rust, new Vector2(1f, 0.5f), new Vector2(-200f, 0f), new Vector2(320f, 110f),
            () => { onClick(); RefreshSettings(); }, out valueText);
    }

    void OpenSettings()
    {
        RefreshSettings();
        settingsPanel.SetActive(true);
    }

    void RefreshSettings()
    {
        vibrationText.text = GameSettings.Vibration ? "Açık" : "Kapalı";
        shakeText.text = GameSettings.ShakeNames[GameSettings.Shake];
        filterText.text = GameSettings.FilterNames[GameSettings.Filter];
        fpsText.text = GameSettings.Fps.ToString();
    }

    void CloseOverlays()
    {
        workshopPanel.SetActive(false);
        settingsPanel.SetActive(false);
        skinsPanel.SetActive(false);
    }

    // ---------------- Her kare ----------------

    void LateUpdate()
    {
        ApplySafeArea();
        var q = QteManager.I;
        if (!q) return;

        damage.color = new Color(0.6f, 0.05f, 0.03f, 0.45f * q.DamageAlpha);

        if (q.Dead)
        {
            play.SetActive(false);
            if (!deathShown && q.DeadFor > 0.6f) ShowDeath();
            return;
        }

        for (int i = 0; i < MaxLives; i++)
        {
            lives[i].enabled = i < q.MaxHealth;
            lives[i].color = i < q.Health ? Red : Dark;
        }
        for (int i = 0; i < 3; i++)
            slots[i].color = i < q.Chain.Count ? (q.Chain[i] ? Red : Cream) : Dark;

        scrapText.text = "HURDA " + q.RunScrap + (q.Shield ? "    KALKAN" : "");
        distanceText.text = q.Distance + " m";
        streakText.text = q.Streak >= 2 ? "SERİ x" + q.Streak : "";

        SetText(feedbackText, q.Feedback);
        SetText(comboText, q.ComboText);
        SetText(introTitle, q.IntroTitle);
        SetText(introHint, q.IntroTitle != null ? q.IntroHint : null);

        if (zones && zones.BannerAlpha > 0f)
        {
            bannerText.text = zones.Banner;
            var c = Cream;
            c.a = zones.BannerAlpha;
            bannerText.color = c;
            bannerText.enabled = true;
        }
        else bannerText.enabled = false;

        // Kalan tepki süresi; kırmızıyken dokunmak kafa vuruşu.
        bool leaping = q.Leaping;
        tapText.enabled = leaping;
        barBack.SetActive(leaping);
        barFill.gameObject.SetActive(leaping);
        if (leaping)
        {
            barFill.sizeDelta = new Vector2(BarWidth * (1f - q.LeapProgress), 18f);
            barFillImage.color = q.LeapProgress <= q.HeadWindowShare ? Red : Cream;
        }
    }

    static void SetText(Text t, string value)
    {
        t.enabled = !string.IsNullOrEmpty(value);
        if (t.enabled) t.text = value;
    }
}
