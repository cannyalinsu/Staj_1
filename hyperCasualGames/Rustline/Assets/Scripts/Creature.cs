using UnityEngine;

// Artık: pusuda bekler, oyuncu yaklaşınca atılır. Atılış süresi = QTE tepki penceresi (QteManager belirler).
// Türler:
//   Normal    — Sürüngen / Asılı: dört yönden biri.
//   Swarm     — Sürü: küçük; QteManager sırayla çağırır (3 hızlı dokunuş).
//   Giant     — Dev: önden saldırır; ilk vuruş zırhı kırar, ikinci vuruş öldürür.
//   Feint     — Aldatıcı: ışığı titreyerek sahte atılış yapar, sonra karşı taraftan gelir.
//   Thrower   — Fırlatıcı: yol dışında durur, kızgın perçin atar; vurulan perçindir.
public class Creature : MonoBehaviour
{
    public enum State { Lurking, Feinting, Leaping, Dead, Done }
    public enum Approach { Left, Right, Top, Bottom, Front }
    public enum Type { Normal, Swarm, Giant, Feint, Thrower }

    [SerializeField] Transform head;
    [SerializeField] Transform armor;            // Dev: ilk vuruşta kırılan zırh
    [SerializeField] float bodyHeight;           // gövde vuruşunda nişan yüksekliği (pivot'tan)
    [SerializeField] float triggerDistance = 14f;
    [SerializeField] float feintTime = 0.45f;    // Aldatıcı: sahte atılış süresi

    [Header("Uyarı ışığı")]
    [SerializeField] float warnLeadTime = 2.1f;  // atılıştan kaç sn önce ışık yanmaya başlar (hızdan bağımsız)
    [SerializeField] float warnIntensity = 3.5f;
    [SerializeField] float warnRange = 9f;

    public State Current { get; private set; } = State.Lurking;
    public Approach Kind { get; private set; }
    public Type Variant { get; private set; }
    /// 0 → atılış başı, 1 → çarpma anı.
    public float Progress { get; private set; }
    public int Side => Kind == Approach.Left ? -1 : Kind == Approach.Right ? 1 : 0;
    public bool Armored => armorIntact;

    Transform player;
    RunnerPlayer runner;
    Vector3 start;
    float leapStart;
    float leapDuration = 1f;
    bool waitForCall;
    bool feinted;
    bool armorIntact;
    Transform projectile;
    Light warn;

    public void Init(RunnerPlayer target, Approach kind, float window, Type type = Type.Normal, bool waitForCall = false)
    {
        runner = target;
        player = target.transform;
        Kind = kind;
        Variant = type;
        leapDuration = window;
        this.waitForCall = waitForCall;
        armorIntact = type == Type.Giant && armor;
        if (type == Type.Swarm) transform.localScale = Vector3.one * 0.6f;

        warn = new GameObject("WarnLight").AddComponent<Light>();
        warn.transform.SetParent(transform, false);
        warn.type = LightType.Point;
        warn.color = ZoneManager.WarnColor;
        warn.range = warnRange;
        warn.intensity = 0f;

        // Kafa rengi bölgeye göre değişir (Çekirdek'te akkor beyaz).
        if (head && ZoneManager.HeadMaterial && head.TryGetComponent<Renderer>(out var hr))
            hr.sharedMaterial = ZoneManager.HeadMaterial;
    }

    /// Sürü üyesini sırası gelince atılmaya başlatır.
    public void Call()
    {
        if (Current == State.Lurking) BeginLeap();
    }

    void BeginLeap()
    {
        start = transform.position;
        leapStart = Time.time;
        Progress = 0f;
        if (Variant == Type.Feint && !feinted)
        {
            Current = State.Feinting;
            return;
        }
        Current = State.Leaping;
        if (Variant == Type.Thrower) CreateProjectile();
    }

    void Update()
    {
        UpdateWarnLight();
        switch (Current)
        {
            case State.Lurking:
                if (!waitForCall && transform.position.z - player.position.z < triggerDistance) BeginLeap();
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

    // Aldatıcı: orta şeride doğru yarım atılır, geri çekilir, sonra karşı taraftan gerçekten gelir.
    void Feint()
    {
        float t = (Time.time - leapStart) / feintTime;
        var p = start;
        p.x = Mathf.Lerp(start.x, 0f, Mathf.Sin(Mathf.Clamp01(t) * Mathf.PI) * 0.35f);
        p.z = player.position.z + (start.z - player.position.z); // oyuncuyla aynı mesafede kalır
        transform.position = p;
        if (t < 1f) return;

        feinted = true;
        transform.position = new Vector3(-start.x, start.y, transform.position.z);
        Kind = Kind == Approach.Left ? Approach.Right : Approach.Left;
        BeginLeap();
    }

    void Leap(float playerZ)
    {
        if (Variant == Type.Thrower)
        {
            // Perçin elden oyuncunun göğsüne yay çizerek uçar; fırlatıcı yerinde kalır.
            if (!projectile) return;
            var from = start + Vector3.up * 2.4f;
            var to = new Vector3(player.position.x, 1.2f, playerZ + 1.2f);
            var pp = Vector3.Lerp(from, to, Progress);
            pp.y += Mathf.Sin(Progress * Mathf.PI) * 1.5f;
            projectile.position = pp;
            transform.LookAt(new Vector3(player.position.x, transform.position.y, playerZ));
            return;
        }

        Vector3 end, p;
        switch (Kind)
        {
            case Approach.Top:
                // Yukarıdan sallanarak kafa hizasına iner.
                end = new Vector3(0f, 1.9f, playerZ + 1.2f);
                transform.position = Vector3.Lerp(start, end, Progress * Progress);
                return;
            case Approach.Front:
                // Dev: önden yerde koşarak saldırır.
                end = new Vector3(0f, start.y, playerZ + 3f);
                p = Vector3.Lerp(start, end, Progress);
                transform.position = p;
                transform.LookAt(new Vector3(player.position.x, p.y, playerZ));
                return;
            case Approach.Bottom:
                // Delikten fırlar, bel hizasına doğru yay çizer.
                end = new Vector3(0f, 0.6f, playerZ + 1.5f);
                p = Vector3.Lerp(start, end, Progress);
                p.y += Mathf.Sin(Progress * Mathf.PI) * 1.5f;
                break;
            default:
                end = new Vector3(0f, 1f, playerZ + 1.5f);
                p = Vector3.Lerp(start, end, Progress);
                p.y += Mathf.Sin(Progress * Mathf.PI) * 2f;
                break;
        }
        transform.position = p;
        transform.LookAt(new Vector3(end.x, p.y, end.z));
    }

    void CreateProjectile()
    {
        var go = GameObject.CreatePrimitive(PrimitiveType.Sphere);
        go.name = "Rivet";
        Destroy(go.GetComponent<Collider>());
        go.transform.localScale = Vector3.one * 0.45f;
        go.transform.position = transform.position + Vector3.up * 2.4f;
        var mat = ZoneManager.HeadMaterial;
        if (!mat && head && head.TryGetComponent<Renderer>(out var hr)) mat = hr.sharedMaterial;
        if (mat) go.GetComponent<Renderer>().sharedMaterial = mat;
        projectile = go.transform;
    }

    /// Dev: zırh kırılır, geri sendeler ve yeni bir pencereyle tekrar saldırır.
    public void BreakArmor(float newWindow)
    {
        armorIntact = false;
        if (armor) Destroy(armor.gameObject);
        transform.position += Vector3.forward * 8f;
        start = transform.position;
        leapStart = Time.time;
        leapDuration = newWindow;
        Progress = 0f;
        Current = State.Leaping;
    }

    // QTE'nin geldiğini ve yönünü hafif ışıkla belli eder; Aldatıcı'da titrer.
    void UpdateWarnLight()
    {
        if (!warn) return;
        float target = 0f;
        if (Current == State.Lurking)
        {
            // Uyarı mesafesi hızla büyür: her hızda aynı süre önce yanar.
            float warnDistance = triggerDistance + runner.Speed * warnLeadTime;
            target = Mathf.InverseLerp(warnDistance, triggerDistance, transform.position.z - player.position.z) * warnIntensity;
        }
        else if (Current == State.Feinting)
            target = Random.value > 0.5f ? warnIntensity : warnIntensity * 0.15f;
        else if (Current == State.Leaping)
            target = warnIntensity;

        float rate = Current == State.Feinting ? 100f : 6f;
        warn.intensity = Mathf.MoveTowards(warn.intensity, target, warnIntensity * rate * Time.deltaTime);
        warn.color = ZoneManager.WarnColor;

        // Yerin altı/üstünde kalınca yolu aydınlatabilmesi için yüksekliği sınırla.
        var p = projectile ? projectile.position : transform.position;
        warn.transform.position = new Vector3(p.x, Mathf.Clamp(p.y, 0.8f, 3f), p.z);
    }

    public void Kill()
    {
        Current = State.Dead;
        if (projectile) Destroy(projectile.gameObject);
    }

    void OnDestroy()
    {
        if (projectile) Destroy(projectile.gameObject);
    }

    public Vector3 HeadPosition => projectile ? projectile.position : head ? head.position : transform.position + Vector3.up;
    public Vector3 BodyPosition => projectile ? projectile.position : transform.position + Vector3.up * bodyHeight;
}
