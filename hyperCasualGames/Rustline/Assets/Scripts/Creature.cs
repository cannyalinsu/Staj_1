using UnityEngine;

// Artık: pusuda bekler, oyuncu yaklaşınca atılır. Atılış süresi = QTE tepki penceresi (QteManager belirler).
// Türler (her birinin ayrı silueti, rengi ve bekleme hareketi var):
//   Normal    — Sürüngen (kıpraşır) / Asılı (sallanır): dört yönden biri.
//   Swarm     — Sürü: küçük dikenli; zıplar; QteManager sırayla çağırır.
//   Flyer     — Gözcü: dalıp oyuncunun önünde birlikte uçar; 1,5 sn içinde 3 nokta (sol kanat → sağ kanat → göz)
//               vurulmazsa gözünden tek ışınla öldürür. Kanatlar kopar, son vuruşta parçalanır.
//   Feint     — Aldatıcı: soğuk renkli, titreyip görünüp kaybolur; sahte atılış yapar, karşı taraftan gelir.
//   Thrower   — Fırlatıcı: yol dışında kolunu savurur, elindeki kızgın perçini atar; perçin vurulur.
public class Creature : MonoBehaviour
{
    public enum State { Lurking, Feinting, Leaping, Dead, Done }
    public enum Approach { Left, Right, Top, Bottom, Air }
    public enum Type { Normal, Swarm, Flyer, Feint, Thrower }

    [SerializeField] Transform head;
    [SerializeField] Transform[] weakPoints;     // Gözcü: sırayla vurulan noktalar
    [SerializeField] Transform[] breakParts;     // Gözcü: nokta vurulunca kopan parça (kanat); boşsa yalnız nokta söner
    [SerializeField] Material weakDimMaterial;   // sırası gelmemiş noktalar sönük görünür
    [SerializeField] float hoverAhead = 8f;      // Gözcü: oyuncunun ne kadar önünde uçar
    [SerializeField] float hoverHeight = 3.2f;
    [SerializeField] Transform arm;              // Fırlatıcı: savrulan kol
    [SerializeField] Transform handRivet;        // Fırlatıcı: atılmadan önce elde parlayan perçin
    [SerializeField] float bodyHeight;           // gövde vuruşunda nişan yüksekliği (pivot'tan)
    [SerializeField] float triggerDistance = 14f;
    [SerializeField] float feintTime = 0.45f;    // Aldatıcı: sahte atılış süresi

    [Header("Uyarı ışığı")]
    [SerializeField] float warnLeadTime = 2.1f;  // atılıştan kaç sn önce ışık yanmaya başlar (hızdan bağımsız)
    [SerializeField] float warnIntensity = 3.5f;
    [SerializeField] float warnRange = 9f;
    [SerializeField] float warnScale = 1f;       // Gözcü'de daha büyük/güçlü
    [SerializeField] Color warnOverride = Color.clear; // boş değilse bölge rengi yerine bu (Aldatıcı: soğuk renk)

    public State Current { get; private set; } = State.Lurking;
    public Approach Kind { get; private set; }
    public Type Variant { get; private set; }
    /// 0 → atılış başı, 1 → çarpma anı.
    public float Progress { get; private set; }
    public int Side => Kind == Approach.Left ? -1 : Kind == Approach.Right ? 1 : 0;
    public bool IsMultiHit => Variant == Type.Flyer && weakPoints != null && weakPoints.Length > 0;
    /// Gözcü'de sırada başka nokta varsa true: bu vuruş öldürmez.
    public bool HasMorePoints => IsMultiHit && pointIndex < weakPoints.Length - 1;
    public int PointIndex => pointIndex;

    Transform player;
    RunnerPlayer runner;
    Vector3 start;
    Vector3 lurkBase;
    Vector3 throwFrom;
    float startAhead;   // atılış başında oyuncunun ne kadar önündeydi
    float throwAhead;   // perçin atıldığında oyuncunun ne kadar önündeydi
    float leapStart;
    float leapDuration = 1f;
    float idleSeed;
    LineRenderer aim;   // Gözcü: gözden oyuncuya nişan lazeri
    bool waitForCall;
    bool feinted;
    int pointIndex;
    Vector3[] pointScales;
    Transform projectile;
    Renderer[] renderers;
    Light warn;

    public void Init(RunnerPlayer target, Approach kind, float window, Type type = Type.Normal, bool waitForCall = false)
    {
        runner = target;
        player = target.transform;
        Kind = kind;
        Variant = type;
        leapDuration = window;
        this.waitForCall = waitForCall;
        lurkBase = transform.position;
        idleSeed = Random.value * 10f;
        renderers = GetComponentsInChildren<Renderer>();

        // Yola doğru dön (yan taraftakiler ortaya, öndekiler oyuncuya bakar).
        transform.rotation = Quaternion.Euler(0f, Side == -1 ? 90f : Side == 1 ? -90f : 180f, 0f);

        warn = new GameObject("WarnLight").AddComponent<Light>();
        warn.transform.SetParent(transform, false);
        warn.type = LightType.Point;
        warn.color = WarnColor;
        warn.range = warnRange * warnScale;
        warn.intensity = 0f;

        // Işıma anahtarı kapalı kalmasın (renk değerleri olsa bile anahtarsız parlamaz).
        foreach (var r in renderers)
            if (r.sharedMaterial && r.sharedMaterial.GetColor("_EmissionColor").maxColorComponent > 0.01f)
                r.sharedMaterial.EnableKeyword("_EMISSION");

        // Zayıf noktalar bölgeye göre renk alır (Çekirdek'te akkor beyaz).
        var hm = ZoneManager.HeadMaterial;
        if (hm)
        {
            if (head && head.TryGetComponent<Renderer>(out var hr)) hr.sharedMaterial = hm;
            if (handRivet && handRivet.TryGetComponent<Renderer>(out var rr)) rr.sharedMaterial = hm;
        }

        if (IsMultiHit)
        {
            pointScales = new Vector3[weakPoints.Length];
            for (int i = 0; i < weakPoints.Length; i++) pointScales[i] = weakPoints[i].localScale;
            HighlightPoints();
        }

        if (Variant == Type.Flyer)
        {
            aim = new GameObject("Aim").AddComponent<LineRenderer>();
            aim.transform.SetParent(transform, false);
            aim.material = new Material(Shader.Find("Sprites/Default"));
            aim.positionCount = 2;
            aim.enabled = false;
        }
    }

    // Nişan lazeri süre azaldıkça kalınlaşır ve beyazlaşır; son anda titrer.
    void UpdateAim()
    {
        if (!aim) return;
        aim.enabled = Current == State.Leaping && (Progress < 0.8f || Random.value > 0.3f);
        if (!aim.enabled) return;
        aim.SetPosition(0, EyePosition);
        aim.SetPosition(1, player.position + Vector3.up * 0.5f);
        aim.widthMultiplier = Mathf.Lerp(0.04f, 0.14f, Progress * Progress);
        var c = Color.Lerp(new Color(1f, 0.15f, 0.08f, 0.5f), new Color(1f, 0.95f, 0.85f, 1f), Progress);
        aim.startColor = aim.endColor = c;
    }

    public Vector3 EyePosition => head ? head.position : transform.position;

    // Yalnız sıradaki nokta parlar; sonrakiler sönük bekler.
    void HighlightPoints()
    {
        for (int i = 0; i < weakPoints.Length; i++)
        {
            if (!weakPoints[i] || !weakPoints[i].TryGetComponent<Renderer>(out var r)) continue;
            bool current = i == pointIndex;
            if (current && ZoneManager.HeadMaterial) r.sharedMaterial = ZoneManager.HeadMaterial;
            else if (!current && weakDimMaterial) r.sharedMaterial = weakDimMaterial;
        }
    }

    public Vector3 WeakPointPosition => IsMultiHit && weakPoints[pointIndex] ? weakPoints[pointIndex].position : BodyPosition;

    Color WarnColor => warnOverride.a > 0f ? warnOverride : ZoneManager.WarnColor;

    /// Sürü üyesini sırası gelince atılmaya başlatır.
    public void Call()
    {
        if (Current == State.Lurking) BeginLeap();
    }

    void BeginLeap()
    {
        // Oyuncu atılan yaratığı geçmesin diye atılış oyuncuya göre hesaplanır: önünde başlar, önünde biter.
        var pos = transform.position;
        float minAhead = triggerDistance * 0.5f;
        if (pos.z - player.position.z < minAhead) pos.z = player.position.z + minAhead;
        transform.position = pos;
        start = pos;
        startAhead = start.z - player.position.z;
        leapStart = Time.time;
        Progress = 0f;
        if (Variant == Type.Feint && !feinted)
        {
            Current = State.Feinting;
            return;
        }
        SetVisible(true);
        Current = State.Leaping;
        if (Variant == Type.Thrower) CreateProjectile();
    }

    // Ritim: atılış bir sonraki 8'lik vuruşta başlar (120 BPM'de en çok 0,25 sn bekler).
    // Beklerken oyuncuyla aynı mesafede kalır; müzik yoksa hemen atılır.
    int beatWait = int.MinValue;
    float beatAhead;

    void LeapOnBeat()
    {
        int beat = MusicDirector.EighthIndex;
        if (beat < 0) { BeginLeap(); return; }
        if (beatWait == int.MinValue)
        {
            beatWait = beat;
            beatAhead = transform.position.z - player.position.z;
        }
        if (beat != beatWait) { BeginLeap(); return; }
        var p = transform.position;
        p.z = player.position.z + beatAhead;
        transform.position = p;
        lurkBase.z = p.z;
    }

    void Update()
    {
        UpdateWarnLight();
        PulseWeakPoint();
        UpdateAim();
        switch (Current)
        {
            case State.Lurking:
                Idle();
                if (transform.position.z - player.position.z < triggerDistance)
                {
                    if (!waitForCall) LeapOnBeat();
                    else KeepPaceAhead(); // sırasını bekleyen sürü üyesi oyuncunun önünde koşar, geride kalmaz
                }
                break;
            case State.Feinting:
                Feint();
                break;
            case State.Leaping:
                Progress = Mathf.Clamp01((Time.time - leapStart) / leapDuration);
                Leap(player.position.z);
                if (Progress >= 1f) Current = State.Done;
                break;
            case State.Dead:
                transform.localScale = Vector3.MoveTowards(transform.localScale, Vector3.zero, 6f * Time.deltaTime);
                transform.position += Vector3.down * 3f * Time.deltaTime;
                if (transform.localScale.x <= 0.01f) Destroy(gameObject);
                break;
        }
    }

    // Her türün kendine özgü bekleme hareketi: uzaktan bile ne geldiği anlaşılsın.
    void Idle()
    {
        float t = Time.time + idleSeed;
        float baseYaw = Side == -1 ? 90f : Side == 1 ? -90f : 180f;
        switch (Variant)
        {
            case Type.Swarm: // hızlı, sabırsız zıplama
                transform.position = lurkBase + Vector3.up * Mathf.Abs(Mathf.Sin(t * 9f)) * 0.35f;
                break;
            case Type.Feint: // süzülür, titreyip görünüp kaybolur
                transform.position = lurkBase + Vector3.up * Mathf.Sin(t * 2f) * 0.15f;
                SetVisible(Random.value > 0.15f);
                break;
            case Type.Flyer: // yüksekte süzülür, kanat çırpar gibi yalpalar
                transform.position = lurkBase + Vector3.up * Mathf.Sin(t * 3f) * 0.4f;
                transform.rotation = Quaternion.Euler(0f, 180f, Mathf.Sin(t * 6f) * 10f);
                break;
            case Type.Thrower: // kolunu savurur
                if (arm) arm.localRotation = Quaternion.Euler(Mathf.Sin(t * 5f) * 45f, 0f, 0f);
                transform.rotation = Quaternion.Euler(0f, baseYaw, 0f);
                break;
            default:
                if (Kind == Approach.Top) // zincirde sallanır
                    transform.rotation = Quaternion.Euler(0f, 0f, Mathf.Sin(t * 2f) * 12f);
                else // kıpraşır
                    transform.rotation = Quaternion.Euler(0f, baseYaw + Mathf.Sin(t * 7f) * 12f, 0f);
                break;
        }
    }


    void SetVisible(bool visible)
    {
        if (renderers == null) return;
        foreach (var r in renderers) if (r) r.enabled = visible;
    }

    // Aldatıcı: orta şeride doğru yarım atılır, geri çekilir, sonra karşı taraftan gerçekten gelir.
    void Feint()
    {
        float t = (Time.time - leapStart) / feintTime;
        var p = start;
        p.x = Mathf.Lerp(start.x, 0f, Mathf.Sin(Mathf.Clamp01(t) * Mathf.PI) * 0.35f);
        p.z = player.position.z + (start.z - player.position.z); // oyuncuyla aynı mesafede kalır
        transform.position = p;
        SetVisible(Random.value > 0.35f); // sahte atılışta daha çok titrer
        if (t < 1f) return;

        feinted = true;
        transform.position = new Vector3(-start.x, start.y, transform.position.z);
        Kind = Kind == Approach.Left ? Approach.Right : Approach.Left;
        BeginLeap();
    }

    void KeepPaceAhead()
    {
        var p = transform.position;
        p.z = player.position.z + triggerDistance;
        transform.position = p;
        lurkBase.z = p.z;
    }

    // x/y başlangıçtan hedefe, z ise oyuncunun önündeki mesafe üzerinden: hız ne olursa olsun yaratık önde kalır.
    Vector3 Along(float endX, float endY, float endAhead, float t, float playerZ) => new(
        Mathf.Lerp(start.x, endX, t),
        Mathf.Lerp(start.y, endY, t),
        playerZ + Mathf.Lerp(startAhead, endAhead, t));

    void Leap(float playerZ)
    {
        if (Variant == Type.Thrower)
        {
            // Perçin elden oyuncunun göğsüne yay çizerek uçar; fırlatıcı yerinde kalır, perçin hep önde.
            if (!projectile) return;
            var pp = new Vector3(
                Mathf.Lerp(throwFrom.x, player.position.x, Progress),
                Mathf.Lerp(throwFrom.y, 1.2f, Progress) + Mathf.Sin(Progress * Mathf.PI) * 1.5f,
                playerZ + Mathf.Lerp(throwAhead, 1.2f, Progress));
            projectile.position = pp;
            return;
        }

        Vector3 p;
        switch (Kind)
        {
            case Approach.Top:
                // Yukarıdan sallanarak kafa hizasına iner.
                transform.position = Along(0f, 1.9f, 1.2f, Progress * Progress, playerZ);
                return;
            case Approach.Air:
            {
                // Gözcü: ilk 0,3 sn'de dalıp oyuncunun önüne geçer, sonra salınarak onunla birlikte uçar.
                float elapsed = Time.time - leapStart;
                float dive = Mathf.SmoothStep(0f, 1f, elapsed / 0.3f);
                var hover = new Vector3(Mathf.Sin(elapsed * 1.6f) * 2.2f, hoverHeight + Mathf.Sin(elapsed * 3.1f) * 0.3f, 0f);
                p = new Vector3(
                    Mathf.Lerp(start.x, hover.x, dive),
                    Mathf.Lerp(start.y, hover.y, dive),
                    playerZ + Mathf.Lerp(startAhead, hoverAhead, dive));
                transform.position = p;
                transform.LookAt(player.position + Vector3.up * 0.5f);
                return;
            }
            case Approach.Bottom:
                // Delikten fırlar, bel hizasına doğru yay çizer.
                p = Along(0f, 0.6f, 1.5f, Progress, playerZ);
                p.y += Mathf.Sin(Progress * Mathf.PI) * 1.5f;
                break;
            default:
                p = Along(0f, 1f, 1.5f, Progress, playerZ);
                p.y += Mathf.Sin(Progress * Mathf.PI) * 2f;
                break;
        }
        transform.position = p;
        transform.LookAt(new Vector3(0f, p.y, playerZ + 1.5f));
    }

    void CreateProjectile()
    {
        throwFrom = handRivet ? handRivet.position : transform.position + Vector3.up * 2.4f;
        throwAhead = Mathf.Max(throwFrom.z - player.position.z, triggerDistance * 0.5f);
        throwFrom.z = player.position.z + throwAhead;
        if (handRivet) handRivet.gameObject.SetActive(false); // elden çıktı
        if (arm) arm.localRotation = Quaternion.Euler(-60f, 0f, 0f); // fırlatma duruşu

        var go = GameObject.CreatePrimitive(PrimitiveType.Sphere);
        go.name = "Rivet";
        Destroy(go.GetComponent<Collider>());
        go.transform.localScale = Vector3.one * 0.45f;
        go.transform.position = throwFrom;
        var mat = ZoneManager.HeadMaterial;
        if (!mat && head && head.TryGetComponent<Renderer>(out var hr)) mat = hr.sharedMaterial;
        if (mat) go.GetComponent<Renderer>().sharedMaterial = mat;
        projectile = go.transform;
    }

    // Sıradaki zayıf nokta nabız gibi atar: nereye vurulacağı hep belli.
    void PulseWeakPoint()
    {
        if (!IsMultiHit || Current == State.Dead || !weakPoints[pointIndex]) return;
        float pulse = 1f + Mathf.Sin(Time.unscaledTime * 14f) * 0.2f;
        weakPoints[pointIndex].localScale = pointScales[pointIndex] * pulse;
    }

    /// Gözcü: nokta vurulur, ona bağlı parça (kanat) kopup düşer, sıradaki nokta parlar.
    /// 3 sn'lik süre sıfırlanmaz: üç vuruş da aynı süreye sığmalı.
    public void HitWeakPoint()
    {
        var part = breakParts != null && pointIndex < breakParts.Length ? breakParts[pointIndex] : null;
        if (part) Debris.Launch(part, transform.position, 6f);
        else if (weakPoints[pointIndex]) weakPoints[pointIndex].gameObject.SetActive(false);
        pointIndex++;
        HighlightPoints();
    }

    float WarnFactor()
    {
        // Uyarı mesafesi hızla büyür: her hızda aynı süre önce yanar.
        float warnDistance = triggerDistance + runner.Speed * warnLeadTime;
        return Mathf.InverseLerp(warnDistance, triggerDistance, transform.position.z - player.position.z);
    }

    // QTE'nin geldiğini ve yönünü ışıkla belli eder; Aldatıcı'da titrer.
    void UpdateWarnLight()
    {
        if (!warn) return;
        float max = warnIntensity * warnScale;
        float target = 0f;
        if (Current == State.Lurking) target = WarnFactor() * max;
        else if (Current == State.Feinting) target = Random.value > 0.5f ? max : max * 0.15f;
        else if (Current == State.Leaping) target = max;

        float rate = Current == State.Feinting ? 100f : 6f;
        warn.intensity = Mathf.MoveTowards(warn.intensity, target, max * rate * Time.deltaTime);
        warn.color = WarnColor;

        // Yerin altı/üstünde kalınca yolu aydınlatabilmesi için yüksekliği sınırla.
        var p = projectile ? projectile.position : transform.position;
        warn.transform.position = new Vector3(p.x, Mathf.Clamp(p.y, 0.8f, 3f), p.z);
    }

    /// Dev'in sonu: tüm parçalar savrulur.
    public void Shatter(float force = 9f)
    {
        var origin = transform.position + Vector3.up * bodyHeight;
        // İç içe parçalar dahil görünen her parça ayrı savrulur (dünya ölçeği korunur).
        var parts = new System.Collections.Generic.List<Transform>();
        foreach (var r in GetComponentsInChildren<Renderer>())
            if (r.transform != transform && r.gameObject.activeInHierarchy && !(r is LineRenderer)) parts.Add(r.transform);
        foreach (var p in parts) Debris.Launch(p, origin, force);
        if (warn) warn.intensity = 0f;
        Destroy(gameObject);
    }

    public void Kill()
    {
        Current = State.Dead;
        SetVisible(true);
        if (projectile) Destroy(projectile.gameObject);
    }

    void OnDestroy()
    {
        if (projectile) Destroy(projectile.gameObject);
    }

    public Vector3 HeadPosition => projectile ? projectile.position : IsMultiHit ? WeakPointPosition : head ? head.position : transform.position + Vector3.up;
    public Vector3 BodyPosition => projectile ? projectile.position : transform.position + Vector3.up * bodyHeight;
}
