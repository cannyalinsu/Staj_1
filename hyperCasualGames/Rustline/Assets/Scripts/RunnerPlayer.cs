using UnityEngine;

// Karakter otomatik ileri koşar. Kaçış hareketleri (şerit, atlama, kayma) QTE sistemi tarafından çağrılır.
// Not: atlama/kayma şimdilik basit kod hareketi; animasyonlar sonra eklenecek.
public class RunnerPlayer : MonoBehaviour
{
    public const float LaneWidth = 2.5f;
    const float GroundY = 1f;

    enum Move { None, Jump, Slide }

    [SerializeField] float speed = 10f;          // başlangıç hızı
    [SerializeField] float maxBaseSpeed = 15f;   // zamanla ulaşılan temel hız
    [SerializeField] float rampDuration = 180f;  // başlangıçtan en yükseğe geçiş süresi (sn)
    [SerializeField] float laneChangeSpeed = 18f;
    [SerializeField] float jumpHeight = 2.4f;
    [SerializeField] float levelEase = 0.6f; // hız seviyesine geçiş hızı (1/sn), ani sıçrama olmasın

    int lane; // -1 sol, 0 orta, 1 sağ
    float speedLevel = 1f;
    float speedLevelTarget = 1f;
    Move move;
    float moveStart, moveDuration;

    float elapsed;

    /// Süre ilerledikçe yavaşça artan temel hız.
    public float BaseSpeed => Mathf.Lerp(speed, maxBaseSpeed, elapsed / rampDuration);
    /// Temel hız × vuruşlarla kazanılan kalıcı hız seviyesi. Geçici hızlanma yok: hız sadece ıskada biraz düşer.
    public float Speed => BaseSpeed * speedLevel;
    public float StartSpeed => speed;
    public bool Running { get; set; } = true;

    public void SetLane(int value) => lane = Mathf.Clamp(value, -1, 1);

    /// Kalıcı hız seviyesi; karakter bu değere yumuşakça yaklaşır.
    public void SetSpeedLevel(float value) => speedLevelTarget = value;

    public void Jump(float duration) => StartMove(Move.Jump, duration);
    public void Slide(float duration) => StartMove(Move.Slide, duration);

    void StartMove(Move m, float duration)
    {
        move = m;
        moveStart = Time.time;
        moveDuration = duration;
    }

    void Update()
    {
        if (!Running) return;
        elapsed += Time.deltaTime;
        speedLevel = Mathf.MoveTowards(speedLevel, speedLevelTarget, levelEase * Time.deltaTime);

        var p = transform.position;
        p.z += Speed * Time.deltaTime;
        p.x = Mathf.MoveTowards(p.x, lane * LaneWidth, laneChangeSpeed * Time.deltaTime);

        float arc = 0f;
        if (move != Move.None)
        {
            float t = (Time.time - moveStart) / moveDuration;
            if (t >= 1f) move = Move.None;
            else arc = Mathf.Sin(t * Mathf.PI);
        }
        p.y = GroundY + (move == Move.Jump ? arc * jumpHeight : 0f) - (move == Move.Slide ? arc * 0.5f : 0f);
        transform.localScale = new Vector3(1f, move == Move.Slide ? 1f - arc * 0.5f : 1f, 1f);
        transform.position = p;
    }
}
