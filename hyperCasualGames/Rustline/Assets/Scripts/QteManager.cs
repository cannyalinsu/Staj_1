using System.Collections;
using UnityEngine;
using UnityEngine.SceneManagement;

// QTE: yaratık dört yönden gelir; tek dokunuşla karakter uygun kaçışı yapıp ateş eder.
// Sağ/sol → karşı şeride kaç, üst → altından kay, alt → üstünden atla.
// Erken dokunuş = kafa, geç = gövde (ikisi de kalıcı hız ekler, kafa daha çok), kaçırma = can −1.
// Akış: art arda doğru QTE hızı artırır ve tepki süresini kısaltır; ıska seriyi sıfırlar (testere dişi).
public class QteManager : MonoBehaviour
{
    [Header("Yaratıklar")]
    [SerializeField] RunnerPlayer player;
    [SerializeField] Creature sidePrefab;
    [SerializeField] Creature topPrefab;
    [SerializeField] Creature bottomPrefab;
    [SerializeField] Creature swarmPrefab;    // Sürü üyesi (küçültülür)
    [SerializeField] Creature flyerPrefab;    // Gözcü (uçan)
    [SerializeField] Creature feintPrefab;    // Aldatıcı
    [SerializeField] Creature throwerPrefab;  // Fırlatıcı
    [SerializeField] int swarmSize = 3;
    [SerializeField] float swarmMaxWindow = 0.6f;  // sürü üyeleri hızlı gelir
    [SerializeField] float flyerTime = 1.5f;  // Gözcü: 3 vuruş için toplam süre, bitince ışın
    [SerializeField, Range(0.1f, 1f)] float multiHitSlowMo = 0.45f; // Sürü sırasında zaman hızı
    [SerializeField] Material holeMaterial;
    [SerializeField] float firstSpawnZ = 80f;
    [SerializeField] Vector2 spawnGap = new(60f, 100f); // başlangıç hızındaki aralık (birim)
    [SerializeField, Range(0f, 1f)] float gapFollowsSpeed = 0.85f; // 1 = süre aralığı sabit, 0 = mesafe sabit

    [Header("QTE")]
    [SerializeField] float baseWindow = 1f;    // ilk QTE tepki süresi (sn)
    [SerializeField] float windowStep = 0.2f;  // her doğru QTE'de kısalma
    [SerializeField] float minWindow = 0.4f;
    [SerializeField] float headWindow = 0.45f; // atılışın ilk %45'i kafa
    [SerializeField] float dodgeTime = 0.5f;
    [SerializeField] float earlyTapLock = 0.3f; // erken dokunuş cezası

    [Header("Seri")]
    [SerializeField] float headSpeedGain = 0.16f; // kafa vuruşu kalıcı hız kazancı
    [SerializeField] float bodySpeedGain = 0.14f; // gövde vuruşu kalıcı hız kazancı
    [SerializeField] float maxSpeedLevel = 2.6f;
    [SerializeField] float missSpeedPenalty = 0.2f; // ıskada hızdan düşülen (sıfırlamaz)

    [SerializeField] int maxHealth = 3;        // yükseltmesiz başlangıç canı (Zırh ekler)

    [Header("Kombo: son 3 vuruş (K = kafa, G = gövde)")]
    [SerializeField] ComboReward[] combos = ComboReward.Defaults();
    [SerializeField] int fullHealthScrap = 15; // can doluyken iyileşme hurdaya döner

    [Header("Hurda")]
    [SerializeField] int killScrap = 1;        // her öldürülen yaratık
    [SerializeField] int flyerScrap = 8;       // Gözcü (risk primi: ıskada ölüm)
    [SerializeField] int zoneScrap = 25;       // yeni bölgeye giriş (kilometre taşı)

    const float DamageFlash = 0.35f;
    const string BestKey = "rekor_m";

    readonly System.Collections.Generic.List<bool> chain = new(); // true = kafa
    int scrap;
    bool shield;
    string comboText = "";
    float comboUntil;
    float startZ;
    float bonusDistance;
    int bestBefore;
    float deadAt;

    // ---- Arayüzün (Hud) okuduğu durum ----
    public static QteManager I { get; private set; }
    public int Health => health;
    public int MaxHealth => maxHealth;
    public int Streak => streak;
    public System.Collections.Generic.IReadOnlyList<bool> Chain => chain;
    public bool Shield => shield;
    public int RunScrap => scrap;
    /// Skor: koşulan mesafe + kombo bonusları (metre).
    public int Distance => Mathf.Max(0, Mathf.RoundToInt(player.transform.position.z - startZ + bonusDistance));
    public bool Leaping => active != null && active.Current == Creature.State.Leaping;
    public float LeapProgress => active != null ? active.Progress : 0f;
    public float HeadWindowShare => headWindow;
    public float SpeedLevel => speedLevel; // müzik yoğunluğu bunu okur
    /// Gözcü saldırıda: müzik davulları susturup siren çalar.
    public bool FlyerThreat => active != null && active.Variant == Creature.Type.Flyer && active.Current == Creature.State.Leaping;
    public string Feedback => Time.time < feedbackUntil ? feedback : null;
    public string ComboText => Time.time < comboUntil ? comboText : null;
    public string IntroTitle => Time.time < introUntil ? introTitle : null;
    public string IntroHint => introHint;
    public float DamageAlpha => Mathf.Clamp01((damageUntil - Time.unscaledTime) / DamageFlash);
    public bool Dead => dead;
    public float DeadFor => dead ? Time.unscaledTime - deadAt : 0f;
    public int BestBefore => bestBefore;
    public bool NewRecord => dead && Distance > bestBefore;

    Creature active;
    readonly System.Collections.Generic.Queue<Creature> swarmQueue = new(); // sırası bekleyen sürü üyeleri
    readonly System.Collections.Generic.HashSet<Creature.Type> seenTypes = new();
    string introTitle = "", introHint = "";
    float introUntil;
    float nextSpawnZ;
    float returnAt = -1f;
    int health;
    int streak;
    float speedLevel = 1f; // seriden ayrı tutulur: ıska seriyi sıfırlar ama hızı az düşürür
    int spawnCount;
    float lockUntil;
    string feedback = "";
    float feedbackUntil;
    float damageUntil;
    LineRenderer tracer;
    float tracerUntil;
    LineRenderer beamLine;
    float beamUntil;
    bool dead;
    bool flyerMercy = true;   // koşunun ilk Gözcü ışını öldürmez
    float scrapRemainder;     // mıknatıs küsuratı
    int infazThisRun, runHeads, runHits;

    float CurrentWindow => Mathf.Max(minWindow, baseWindow - windowStep * streak);

    void Awake() => I = this;

    void OnDestroy()
    {
        if (I == this) I = null;
    }

    void Start()
    {
        // Atölye yükseltmeleri koşu başında uygulanır.
        maxHealth += Upgrades.ExtraHealth;
        headWindow = Upgrades.HeadWindow;
        minWindow = Upgrades.MinWindow;
        missSpeedPenalty = Upgrades.MissPenalty;
        multiHitSlowMo = Upgrades.SwarmSlowMo;
        flyerTime += Upgrades.FlyerExtraTime;

        health = maxHealth;
        startZ = player.transform.position.z;
        bestBefore = PlayerPrefs.GetInt(BestKey, 0);
        nextSpawnZ = firstSpawnZ;
        tracer = new GameObject("Tracer").AddComponent<LineRenderer>();
        tracer.widthMultiplier = 0.06f;
        tracer.material = new Material(Shader.Find("Sprites/Default"));
        tracer.startColor = tracer.endColor = Cosmetics.Current.Color; // seçili silah görünümü
        tracer.enabled = false;

        beamLine = new GameObject("Beam").AddComponent<LineRenderer>();
        beamLine.widthMultiplier = 0.35f;
        beamLine.material = tracer.material;
        beamLine.startColor = beamLine.endColor = new Color(1f, 0.95f, 0.85f);
        beamLine.enabled = false;
    }

    void Update()
    {
        if (beamLine.enabled && Time.unscaledTime > beamUntil) beamLine.enabled = false;
        if (dead) return;

        // Hız arttıkça daha uzakta oluşur; uyarı ışığı bir anda belirmez.
        if (active == null && player.transform.position.z + 120f * SpeedRatio > nextSpawnZ) Spawn();

        if (Tapped() && Time.unscaledTime >= lockUntil)
        {
            if (active != null && active.Current == Creature.State.Leaping) Hit(active.Progress <= headWindow);
            else { lockUntil = Time.unscaledTime + earlyTapLock; Show("ERKEN"); SoundFx.Play(SoundFx.Id.Buzz); }
        }
        if (active != null && active.Current == Creature.State.Done) Miss();
        UpdateMultiHitSlowMo();

        if (returnAt > 0f && Time.time >= returnAt) { player.SetLane(0); returnAt = -1f; }
        if (tracer.enabled && Time.time > tracerUntil) tracer.enabled = false;
    }

    static bool Tapped() => Input.GetMouseButtonDown(0);

    // Art arda vuruş isteyen düşmanlarda (Sürü, Dev) saldırı sürerken ağır çekim; tek vuruşlularda yok.
    void UpdateMultiHitSlowMo()
    {
        var feel = GameFeel.I;
        if (feel == null) return;
        bool multi = active != null && active.Current == Creature.State.Leaping
            && active.Variant == Creature.Type.Swarm; // Gözcü'de yok: gerilimi süre verir
        if (multi) feel.BeginHold(multiHitSlowMo);
        else if (feel.Holding) feel.EndHold();
    }

    // Tanıt → geliştir: önce yanlar, sonra üst, sonra alt; ardından karışık.
    Creature.Approach PickApproach()
    {
        switch (spawnCount)
        {
            case 0:
            case 1: return Random.value < 0.5f ? Creature.Approach.Left : Creature.Approach.Right;
            case 2: return Creature.Approach.Top;
            case 3: return Creature.Approach.Bottom;
            default: return (Creature.Approach)Random.Range(0, 4);
        }
    }

    // Yeni türler sırayla tanıtılır (Kishōtenketsu), sonra ağırlıklı rastgele gelir.
    Creature.Type PickType()
    {
        switch (spawnCount)
        {
            case 4: return Creature.Type.Swarm;
            case 6: return Creature.Type.Feint;
            case 8: return Creature.Type.Thrower;
            case 10: return Creature.Type.Flyer;
        }
        if (spawnCount < 10) return Creature.Type.Normal;
        float r = Random.value;
        if (r < 0.45f) return Creature.Type.Normal;
        if (r < 0.59f) return Creature.Type.Swarm;
        if (r < 0.73f) return Creature.Type.Feint;
        if (r < 0.87f) return Creature.Type.Thrower;
        return Creature.Type.Flyer;
    }

    static Creature.Approach RandomSide() => Random.value < 0.5f ? Creature.Approach.Left : Creature.Approach.Right;
    static float SideX(Creature.Approach a, float distance) => (a == Creature.Approach.Left ? -1f : 1f) * distance;

    Creature Make(Creature prefab, Vector3 pos, Creature.Approach kind, float window, Creature.Type type, bool waitForCall = false)
    {
        var c = Instantiate(prefab, pos, Quaternion.identity);
        c.Init(player, kind, window, type, waitForCall);
        return c;
    }

    void Spawn()
    {
        var type = PickType();
        float sideX = RunnerPlayer.LaneWidth * 1.6f;
        switch (type)
        {
            case Creature.Type.Swarm:
                // İlki mesafeyle tetiklenir, diğerleri öncekinin sonucu belli olunca çağrılır.
                float w = Mathf.Min(CurrentWindow, swarmMaxWindow);
                for (int i = 0; i < swarmSize; i++)
                {
                    var side = RandomSide();
                    var c = Make(swarmPrefab, new Vector3(SideX(side, sideX), 0.3f, nextSpawnZ + i * 3f), side, w, type, i > 0);
                    if (i == 0) active = c; else swarmQueue.Enqueue(c);
                }
                break;
            case Creature.Type.Flyer:
                // Yüksekte süzülerek bekler, yaklaşınca dalıp oyuncunun önüne geçer.
                active = Make(flyerPrefab, new Vector3(0f, 9f, nextSpawnZ), Creature.Approach.Air, flyerTime, type);
                break;
            case Creature.Type.Feint:
                var fs = RandomSide();
                active = Make(feintPrefab, new Vector3(SideX(fs, sideX), 0f, nextSpawnZ), fs, CurrentWindow, type);
                break;
            case Creature.Type.Thrower:
                // Yol dışında, erimiş metal kanalının ötesinde durur.
                var ts = RandomSide();
                active = Make(throwerPrefab, new Vector3(SideX(ts, 7f), -0.2f, nextSpawnZ), ts, CurrentWindow, type);
                break;
            default:
                SpawnNormal();
                break;
        }
        spawnCount++;
        IntroduceIfNew(type);

        // Hız arttıkça aralık da açılır; yaratıklar zamanda fazla sıklaşmaz, akış korunur.
        nextSpawnZ += Random.Range(spawnGap.x, spawnGap.y) * Mathf.Lerp(1f, SpeedRatio, gapFollowsSpeed);
    }

    void SpawnNormal()
    {
        var kind = PickApproach();
        Creature prefab;
        Vector3 pos;
        switch (kind)
        {
            case Creature.Approach.Top:
                prefab = topPrefab;
                pos = new Vector3(0f, 7f, nextSpawnZ);
                break;
            case Creature.Approach.Bottom:
                prefab = bottomPrefab;
                pos = new Vector3(0f, -1.2f, nextSpawnZ);
                CreateHole(nextSpawnZ);
                break;
            default:
                prefab = sidePrefab;
                int side = kind == Creature.Approach.Left ? -1 : 1;
                pos = new Vector3(side * RunnerPlayer.LaneWidth * 1.6f, 0.4f, nextSpawnZ);
                break;
        }
        active = Make(prefab, pos, kind, CurrentWindow, Creature.Type.Normal);
    }

    // Yeni tür ilk kez gelince adı ve tek satırlık ipucu belirir (metinle değil kısa ipucuyla öğret).
    void IntroduceIfNew(Creature.Type type)
    {
        if (type == Creature.Type.Normal || !seenTypes.Add(type)) return;
        switch (type)
        {
            case Creature.Type.Swarm: introTitle = "SÜRÜ"; introHint = "üç kez, hızlı vur"; break;
            case Creature.Type.Feint: introTitle = "ALDATICI"; introHint = "titrerken dokunma"; break;
            case Creature.Type.Thrower: introTitle = "FIRLATICI"; introHint = "perçini havada vur"; break;
            case Creature.Type.Flyer: introTitle = "GÖZCÜ"; introHint = "ışın atmadan 3 kez vur"; break;
        }
        introUntil = Time.time + 2.2f;
    }

    // Sürüde sıradaki üyeyi hemen saldırıya geçirir.
    void NextInSwarm()
    {
        if (swarmQueue.Count == 0) return;
        active = swarmQueue.Dequeue();
        active.Call();
    }

    // Alttan gelecek yaratığı önceden belli eden delik.
    void CreateHole(float z)
    {
        var hole = GameObject.CreatePrimitive(PrimitiveType.Cylinder);
        hole.name = "Hole";
        Destroy(hole.GetComponent<Collider>());
        hole.transform.position = new Vector3(0f, 0.01f, z);
        hole.transform.localScale = new Vector3(1.8f, 0.01f, 1.8f);
        if (holeMaterial) hole.GetComponent<Renderer>().sharedMaterial = holeMaterial;
        Destroy(hole, 20f);
    }

    void Hit(bool head)
    {
        var c = active;
        bool flyer = c.IsMultiHit;
        bool morePoints = c.HasMorePoints; // Gözcü'de sırada başka nokta varsa bu vuruş öldürmez
        int point = c.PointIndex;

        if (!morePoints) Dodge(c);

        // Gözcü'de dokunuş sıradaki parlayan noktayı vurur (nişan gerekmez, tek parmak).
        var target = flyer ? c.WeakPointPosition : head ? c.HeadPosition : c.BodyPosition;
        tracer.SetPosition(0, player.transform.position + Vector3.up * 0.5f);
        tracer.SetPosition(1, target);
        tracer.enabled = true;
        tracerUntil = Time.time + 0.08f;
        var chunkColor = c.GetComponentInChildren<Renderer>().sharedMaterial.color;

        if (morePoints)
        {
            c.HitWeakPoint(); // kanat kopar, sıradaki nokta parlar; süre işlemeye devam eder
        }
        else
        {
            if (flyer) c.Shatter(); else c.Kill();
            active = null;
            NextInSwarm();
            AddScrap(flyer ? flyerScrap : killScrap);
        }

        streak++;
        runHits++;
        if (head) runHeads++;
        // Geçici hızlanma yok: her vuruş kendi hızına kalıcı eklenir (kafa > gövde).
        AddSpeed(head ? headSpeedGain : bodySpeedGain);
        if (flyer) Show(point < 2 ? "KANAT!" : "PARÇALANDI!");
        else Show(head ? "KAFA!" : "GÖVDE");

        chain.Add(head);
        if (chain.Count == 3)
        {
            ApplyCombo();
            chain.Clear();
        }

        SoundFx.Play(SoundFx.Id.Shot, 0.8f);
        SoundFx.Play(flyer && !morePoints ? SoundFx.Id.Shatter : head ? SoundFx.Id.HeadHit : SoundFx.Id.BodyHit);

        var feel = GameFeel.I;
        if (feel == null) return;
        feel.MuzzleFlash(player.transform.position + Vector3.up * 0.8f);
        // Akış bölünmesin diye vuruşta ağır çekim yok; his sarsıntı + parçacıkla verilir.
        if (head)
        {
            feel.Burst(target, chunkColor, 30, 14);
            feel.Shake(0.25f, 0.2f);
            GameFeel.Vibrate(40);
        }
        else
        {
            feel.Burst(target, chunkColor, 16, 8);
            feel.Shake(0.12f, 0.12f);
            GameFeel.Vibrate(20);
        }
        if (flyer && !morePoints) // Gözcü parçalandı
        {
            feel.Burst(target, chunkColor, 40, 24);
            feel.Shake(0.45f, 0.3f);
            GameFeel.Vibrate(90);
        }
    }

    void Dodge(Creature c)
    {
        if (c.Variant == Creature.Type.Thrower) return; // perçin havada vurulur, kaçmaya gerek yok
        switch (c.Kind)
        {
            case Creature.Approach.Top: player.Slide(dodgeTime); break;
            case Creature.Approach.Bottom: player.Jump(dodgeTime); break;
            case Creature.Approach.Air: break; // Gözcü havada vurulur, kaçmaya gerek yok
            default:
                player.SetLane(-c.Side);
                returnAt = Time.time + dodgeTime;
                break;
        }
    }

    void Miss()
    {
        bool beam = active.Variant == Creature.Type.Flyer;
        if (beam) { FireBeam(active.EyePosition); SoundFx.Play(SoundFx.Id.Beam); }
        Destroy(active.gameObject);
        active = null;
        chain.Clear();
        // Sürüde ıska: kalanlar dağılır (tek ıska için tek can gider).
        while (swarmQueue.Count > 0) swarmQueue.Dequeue().Kill();
        var feel = GameFeel.I;

        // Kalkan ıskayı tamamen affeder (can, seri ve hız korunur).
        if (shield)
        {
            shield = false;
            Show("KALKAN!");
            SoundFx.Play(SoundFx.Id.Shield);
            if (feel != null) feel.Shake(0.2f, 0.2f);
            GameFeel.Vibrate(40);
            return;
        }

        // Gözcü'nün ışını tek atışta öldürür (kalkan varsa yukarıda affedildi).
        // İstisna: koşunun ilk Gözcü'sü yalnız 1 can alır; yeni oyuncu ışını öğrenirken koşusu bitmesin.
        bool lethal = beam && !flyerMercy;
        if (beam) flyerMercy = false;
        health = lethal ? 0 : Mathf.Max(0, health - 1);
        SoundFx.Play(SoundFx.Id.Miss, 0.8f, 0.02f);
        MusicDirector.OnMiss();
        streak = 0; // tepki süresi rahatlar (nefes)
        AddSpeed(-missSpeedPenalty);
        Show(beam && !lethal ? "IŞIN!  −1  (sonraki öldürür)" : "ISKA  −1");
        damageUntil = Time.unscaledTime + DamageFlash;
        if (feel != null) feel.Shake(0.5f, 0.35f);
        GameFeel.Vibrate(120);
        if (health <= 0) Die();
    }

    // Ölüm: koşu durur, rekor kaydedilir; ölüm ekranını Hud gösterir (yeniden başlat, atölye, ayarlar).
    void Die()
    {
        dead = true;
        deadAt = Time.unscaledTime;
        player.Running = false;
        var feel = GameFeel.I;
        if (feel != null) { feel.EndHold(); feel.SlowMo(0.3f, 0.5f); }
        if (Distance > bestBefore) PlayerPrefs.SetInt(BestKey, Distance);
        Stats.RecordRun(scrap, runHeads, runHits);
        PlayerPrefs.Save();
    }

    /// Ölüm ekranındaki TEKRAR düğmesi.
    public void Restart()
    {
        Time.timeScale = 1f;
        SceneManager.LoadScene(SceneManager.GetActiveScene().buildIndex);
    }

    /// Hurda kazanımı: Hurda mıknatısı yükseltmesiyle çarpılır, hemen kalıcı kaydedilir.
    public void AddScrap(int amount)
    {
        if (amount <= 0 || dead) return;
        // Küsurat biriktirilir: ×1,25'te her öldürme 1,25 hurda sayılır (tek tek yuvarlanınca 1'de kalıyordu).
        float exact = amount * Upgrades.ScrapMultiplier + scrapRemainder;
        int gained = Mathf.FloorToInt(exact);
        scrapRemainder = exact - gained;
        if (gained <= 0) return;
        scrap += gained;
        Upgrades.Scrap += gained;
    }

    /// Başarı ödülü görünümü açıldıysa ekranda duyur.
    void UnlockSkin(string id)
    {
        if (!Cosmetics.Unlock(id)) return;
        foreach (var s in Cosmetics.All)
            if (s.Id == id) { comboText = "YENİ GÖRÜNÜM\n" + s.Name; comboUntil = Time.time + 2f; }
        SoundFx.Play(SoundFx.Id.Shield, 1f, 0f);
    }

    /// Çekirdek bölgesine girilince ZoneManager çağırır.
    public void OnCoreReached() => UnlockSkin("cekirdek");

    /// Yeni bölgeye girince ZoneManager çağırır.
    public void OnZoneEntered() => AddScrap(zoneScrap);

    // Gözcü'nün öldürücü ışını: gözden oyuncuya kalın, akkor bir çizgi.
    void FireBeam(Vector3 from)
    {
        beamLine.SetPosition(0, from);
        beamLine.SetPosition(1, player.transform.position + Vector3.up * 0.5f);
        beamLine.enabled = true;
        beamUntil = Time.unscaledTime + 0.35f;
        var feel = GameFeel.I;
        if (feel != null) { feel.MuzzleFlash(player.transform.position + Vector3.up); feel.Shake(0.6f, 0.4f); }
    }

    float SpeedRatio => player.Speed / player.StartSpeed;

    void AddSpeed(float amount)
    {
        speedLevel = Mathf.Clamp(speedLevel + amount, 1f, maxSpeedLevel);
        player.SetSpeedLevel(speedLevel);
    }

    void ApplyCombo()
    {
        var key = "";
        foreach (bool h in chain) key += h ? "K" : "G";
        ComboReward reward = null;
        foreach (var c in combos)
            if (c.pattern == key) { reward = c; break; }
        if (reward == null) return;

        int bonusScrap = reward.scrap;
        int healAsScrap = 0;
        if (reward.heal > 0)
        {
            if (health >= maxHealth) healAsScrap = fullHealthScrap;
            bonusScrap += healAsScrap;
            health = Mathf.Min(maxHealth, health + reward.heal);
        }
        AddScrap(bonusScrap);
        bonusDistance += reward.distanceBonus;
        if (reward.pattern == "KKK" && ++infazThisRun == 5) UnlockSkin("infaz");
        if (reward.shield) shield = true;
        if (reward.speedBonus > 0f) AddSpeed(reward.speedBonus);

        comboText = reward.name + "\n" + reward.Describe(healAsScrap);
        comboUntil = Time.time + 1.4f;
        SoundFx.Play(SoundFx.Id.Combo, 0.6f, 0f);
        MusicDirector.OnCombo();
        GameFeel.Vibrate(60);
    }

    void Show(string text) { feedback = text; feedbackUntil = Time.time + 0.8f; }

}
