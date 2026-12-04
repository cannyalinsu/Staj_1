using UnityEngine;
using static UnityEngine.ParticleSystem;

// Dökümhane bölgeleri: Kazan Dairesi → Pres Hattı → Çekirdek.
// Kontrol noktasını geçince sis, ışık, erimiş metal ve havadaki kıvılcım/kül yumuşakça yeni bölgenin rengine döner.
public class ZoneManager : MonoBehaviour
{
    [System.Serializable]
    public class Zone
    {
        public string name;
        public float startDistance;
        public Color fog;
        public Color ambient;
        public Color light;
        [ColorUsage(false, true)] public Color molten;
        public Color ember;
        public float emberRate;
        public Color headColor;                        // yaratık kafası (zayıf nokta)
        [ColorUsage(false, true)] public Color headGlow;
        public Color warnColor;                        // yaklaşan yaratığın uyarı ışığı
    }

    static readonly Color RedHead = new(0.85f, 0.15f, 0.1f);
    static readonly Color RedGlow = new(0.8f, 0.08f, 0.04f);
    static readonly Color RedWarn = new(1f, 0.15f, 0.08f);

    /// Tüm yaratık kafalarının paylaştığı çalışma anı malzemesi (bölgeye göre renk alır).
    public static Material HeadMaterial { get; private set; }
    public static Color WarnColor { get; private set; } = RedWarn;

    [SerializeField] Material headMaterial;

    [SerializeField] Transform player;
    [SerializeField] Light sun;
    [SerializeField] TrackManager track;
    [SerializeField] Material particleMaterial;
    [SerializeField] float blendDistance = 200f; // renk geçişi bu kadar birimde tamamlanır
    [SerializeField] Zone[] zones = Defaults();

    ParticleSystem embers;
    Camera cam;
    int current = -1;

    /// Müzik bölge karakterini fraz başında buradan okur (0 Kazan, 1 Pres, 2 Çekirdek).
    public static int CurrentIndex { get; private set; }
    string banner = "";
    float bannerStart = -10f;
    const float BannerTime = 2.5f;

    public static Zone[] Defaults() => new[]
    {
        new Zone
        {
            name = "KAZAN DAİRESİ", startDistance = 0f,
            fog = new Color(0.24f, 0.07f, 0.035f), ambient = new Color(0.3f, 0.15f, 0.1f), light = new Color(1f, 0.66f, 0.42f),
            molten = new Color(1.5f, 0.42f, 0.05f), ember = new Color(1f, 0.55f, 0.15f), emberRate = 50f,
            headColor = RedHead, headGlow = RedGlow, warnColor = RedWarn,
        },
        new Zone
        {
            name = "PRES HATTI", startDistance = 2500f,
            fog = new Color(0.11f, 0.12f, 0.1f), ambient = new Color(0.2f, 0.2f, 0.18f), light = new Color(0.85f, 0.88f, 0.8f),
            molten = new Color(0.9f, 0.28f, 0.04f), ember = new Color(0.6f, 0.58f, 0.52f), emberRate = 70f,
            headColor = RedHead, headGlow = RedGlow, warnColor = RedWarn,
        },
        new Zone
        {
            name = "ÇEKİRDEK", startDistance = 5500f,
            fog = new Color(0.2f, 0.015f, 0.02f), ambient = new Color(0.26f, 0.05f, 0.05f), light = new Color(1f, 0.32f, 0.28f),
            molten = new Color(1.7f, 0.12f, 0.05f), ember = new Color(1f, 0.15f, 0.08f), emberRate = 90f,
            // Kırmızı ortamda kaybolmasın: kafalar akkor beyaz, uyarı akkor sarı
            headColor = new Color(1f, 0.95f, 0.85f), headGlow = new Color(2.4f, 2.1f, 1.5f), warnColor = new Color(1f, 0.85f, 0.5f),
        },
    };

    void Awake()
    {
        if (headMaterial)
        {
            HeadMaterial = new Material(headMaterial);
            HeadMaterial.EnableKeyword("_EMISSION"); // yoksa ışıma rengi hiç uygulanmaz
        }
    }

    void OnDestroy()
    {
        HeadMaterial = null;
        WarnColor = RedWarn;
    }

    void Start()
    {
        cam = Camera.main;
        embers = CreateEmbers();
    }

    void Update()
    {
        float d = player.position.z;
        int i = 0;
        while (i + 1 < zones.Length && d >= zones[i + 1].startDistance) i++;
        if (i != current)
        {
            if (current >= 0)
            {
                if (QteManager.I) QteManager.I.OnZoneEntered(); // ilk bölge hariç, girişte hurda
                SoundFx.Play(SoundFx.Id.Gong, 1f, 0f);
                if (i == zones.Length - 1 && QteManager.I) QteManager.I.OnCoreReached(); // başarı: Çekirdek görünümü
            }
            current = i;
            CurrentIndex = i;
            banner = zones[i].name;
            bannerStart = Time.time;
        }

        var to = zones[i];
        var from = i > 0 ? zones[i - 1] : to;
        float t = i > 0 ? Mathf.SmoothStep(0f, 1f, (d - to.startDistance) / blendDistance) : 1f;
        Apply(from, to, t);

        // Kıvılcımlar hep oyuncunun önündeki hacimde doğar; hızla geçerken hız hissi verir.
        embers.transform.position = new Vector3(0f, 4f, d + 30f);
    }

    void Apply(Zone a, Zone b, float t)
    {
        var fog = Color.Lerp(a.fog, b.fog, t);
        RenderSettings.fogColor = fog;
        if (cam) cam.backgroundColor = fog;
        RenderSettings.ambientLight = Color.Lerp(a.ambient, b.ambient, t);
        if (sun) sun.color = Color.Lerp(a.light, b.light, t);
        if (track && track.Molten) track.Molten.SetColor("_EmissionColor", Color.Lerp(a.molten, b.molten, t));

        if (HeadMaterial)
        {
            HeadMaterial.color = Color.Lerp(a.headColor, b.headColor, t);
            HeadMaterial.SetColor("_EmissionColor", Color.Lerp(a.headGlow, b.headGlow, t));
        }
        WarnColor = Color.Lerp(a.warnColor, b.warnColor, t);

        var main = embers.main;
        main.startColor = Color.Lerp(a.ember, b.ember, t);
        var emission = embers.emission;
        emission.rateOverTime = Mathf.Lerp(a.emberRate, b.emberRate, t);
    }

    ParticleSystem CreateEmbers()
    {
        var go = new GameObject("Embers");
        go.transform.SetParent(transform, false);
        var ps = go.AddComponent<ParticleSystem>();
        ps.Stop(true, ParticleSystemStopBehavior.StopEmittingAndClear);

        var main = ps.main;
        main.loop = true;
        main.startLifetime = new MinMaxCurve(2f, 4f);
        main.startSpeed = new MinMaxCurve(0.3f, 1.2f);
        main.startSize = new MinMaxCurve(0.04f, 0.12f);
        main.gravityModifier = -0.08f; // yukarı süzülür
        main.simulationSpace = ParticleSystemSimulationSpace.World;
        main.maxParticles = 600;

        var shape = ps.shape;
        shape.shapeType = ParticleSystemShapeType.Box;
        shape.scale = new Vector3(30f, 8f, 70f);

        var noise = ps.noise;
        noise.enabled = true;
        noise.strength = 0.6f;
        noise.frequency = 0.4f;

        // Yumuşak belirip söner
        var fade = ps.colorOverLifetime;
        fade.enabled = true;
        var g = new Gradient();
        g.SetKeys(
            new[] { new GradientColorKey(Color.white, 0f), new GradientColorKey(Color.white, 1f) },
            new[] { new GradientAlphaKey(0f, 0f), new GradientAlphaKey(1f, 0.2f), new GradientAlphaKey(1f, 0.7f), new GradientAlphaKey(0f, 1f) });
        fade.color = g;

        var r = go.GetComponent<ParticleSystemRenderer>();
        r.sharedMaterial = particleMaterial;
        r.shadowCastingMode = UnityEngine.Rendering.ShadowCastingMode.Off;

        ps.Play();
        return ps;
    }

    // Bölgeye girince adı kısa süre belirir (Hud çizer): yumuşak girer, yumuşak söner.
    public string Banner => banner;
    public float BannerAlpha
    {
        get
        {
            float age = Time.time - bannerStart;
            if (age > BannerTime || age < 0f) return 0f;
            return Mathf.Clamp01(Mathf.Min(age / 0.3f, (BannerTime - age) / 0.6f));
        }
    }
}
