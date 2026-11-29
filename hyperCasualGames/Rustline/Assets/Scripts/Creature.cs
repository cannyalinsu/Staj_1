using UnityEngine;

// Artık: pusuda bekler, oyuncu yaklaşınca atılır. Atılış süresi = QTE tepki penceresi (QteManager belirler).
// Türler (her birinin ayrı silueti, rengi ve bekleme hareketi var):
//   Normal    — Sürüngen (kıpraşır) / Asılı (sallanır): dört yönden biri.
//   Swarm     — Sürü: küçük dikenli; zıplar; QteManager sırayla çağırır.
//   Giant     — Dev: yeri sarsarak tepinir; 3 parlayan zayıf nokta sırayla vurulur (bacak → gövde → kafa), sonra parçalanır.
//   Feint     — Aldatıcı: soğuk renkli, titreyip görünüp kaybolur; sahte atılış yapar, karşı taraftan gelir.
//   Thrower   — Fırlatıcı: yol dışında kolunu savurur, elindeki kızgın perçini atar; perçin vurulur.
public class Creature : MonoBehaviour
{
    public enum State { Lurking, Feinting, Leaping, Dead, Done }
    public enum Approach { Left, Right, Top, Bottom, Front }
    public enum Type { Normal, Swarm, Giant, Feint, Thrower }

    [SerializeField] Transform head;
    [SerializeField] Transform[] weakPoints;     // Dev: aşağıdan yukarı sırayla vurulan noktalar
    [SerializeField] Material weakDimMaterial;   // Dev: sırası gelmemiş noktalar sönük görünür
    [SerializeField] Transform arm;              // Fırlatıcı: savrulan kol
    [SerializeField] Transform handRivet;        // Fırlatıcı: atılmadan önce elde parlayan perçin
    [SerializeField] float bodyHeight;           // gövde vuruşunda nişan yüksekliği (pivot'tan)
    [SerializeField] float triggerDistance = 14f;
    [SerializeField] float feintTime = 0.45f;    // Aldatıcı: sahte atılış süresi

    [Header("Uyarı ışığı")]
    [SerializeField] float warnLeadTime = 2.1f;  // atılıştan kaç sn önce ışık yanmaya başlar (hızdan bağımsız)
    [SerializeField] float warnIntensity = 3.5f;
    [SerializeField] float warnRange = 9f;
    [SerializeField] float warnScale = 1f;       // Dev'de daha büyük/güçlü
    [SerializeField] Color warnOverride = Color.clear; // boş değilse bölge rengi yerine bu (Aldatıcı: soğuk renk)

    public State Current { get; private set; } = State.Lurking;
    public Approach Kind { get; private set; }
    public Type Variant { get; private set; }
    /// 0 → atılış başı, 1 → çarpma anı.
    public float Progress { get; private set; }
    public int Side => Kind == Approach.Left ? -1 : Kind == Approach.Right ? 1 : 0;
    public bool IsMultiHit => Variant == Type.Giant && weakPoints != null && weakPoints.Length > 0;
    /// Dev'de sırada başka nokta varsa true: bu vuruş öldürmez.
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
    float nextRumble;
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
    }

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

    void Update()
    {
        UpdateWarnLight();
        PulseWeakPoint();
        switch (Current)
        {
            case State.Lurking:
                Idle();
                if (transform.position.z - player.position.z < triggerDistance)
                {
                    if (!waitForCall) BeginLeap();
                    else KeepPaceAhead(); // sırasını bekleyen sürü üyesi oyuncunun önünde koşar, geride kalmaz
                }
                break;
            case State.Feinting:
                Feint();
                break;
            case State.Leaping:
                Progress = Mathf.Clamp01((Time.time - leapStart) / leapDuration);
                Leap(player.position.z);
                if (Variant == Type.Giant) Rumble(0.1f, 0.3f);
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
            case Type.Giant: // ağır tepinme, yaklaştıkça yer sarsılır
                transform.position = lurkBase + Vector3.up * Mathf.Abs(Mathf.Sin(t * 3f)) * 0.2f;
                if (WarnFactor() > 0.3f) Rumble(0.05f, 0.55f);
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

    void Rumble(float strength, float interval)
    {
        if (Time.time < nextRumble || GameFeel.I == null) return;
        GameFeel.I.Shake(strength, 0.15f);
        nextRumble = Time.time + interval;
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
            case Approach.Front:
                // Dev: önden yerde koşarak saldırır.
                p = Along(0f, start.y, 3f, Progress, playerZ);
                transform.position = p;
                transform.LookAt(new Vector3(player.position.x, p.y, playerZ));
                return;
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

    /// Dev: nokta kırılır, geri sendeler, bir üstteki nokta parlar ve yeni pencereyle tekrar saldırır.
    public void HitWeakPoint(float newWindow)
    {
        if (weakPoints[pointIndex]) weakPoints[pointIndex].gameObject.SetActive(false);
        pointIndex++;
        HighlightPoints();
        transform.position += Vector3.forward * 5f;
        start = transform.position;
        startAhead = start.z - player.position.z;
        leapStart = Time.time;
        leapDuration = newWindow;
        Progress = 0f;
        Current = State.Leaping;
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
        var parts = new System.Collections.Generic.List<Transform>();
        foreach (Transform child in transform)
            if (child.GetComponent<Renderer>() && child.gameObject.activeSelf) parts.Add(child);
        foreach (var p in parts)
        {
            p.localScale = Vector3.Scale(p.localScale, transform.localScale);
            Debris.Launch(p, origin, force);
        }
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
