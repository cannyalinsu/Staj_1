using UnityEngine;

// Karakter otomatik ileri koşar. Kaçış hareketleri (şerit, atlama, kayma) QTE sistemi tarafından çağrılır.
// Not: atlama/kayma şimdilik basit kod hareketi; animasyonlar sonra eklenecek.
public class RunnerPlayer : MonoBehaviour
{
    public const float LaneWidth = 2.5f;
    const float GroundY = 1f;

    enum Move { None, Jump, Slide }

    [SerializeField] float speed = 10f;
    [SerializeField] float laneChangeSpeed = 18f;
    [SerializeField] float jumpHeight = 2.4f;
    [SerializeField] float streakAcceleration = 0.6f; // seri çarpanına geçiş hızı (1/sn)
    [SerializeField] float boostEase = 2.5f;          // kafa hızlanmasının giriş/çıkış hızı (1/sn)

    int lane; // -1 sol, 0 orta, 1 sağ
    float boostMultiplier = 1f;
    float boostUntil;
    float boostCurrent = 1f;
    float streakMultiplier = 1f;
    float streakTarget = 1f;
    Move move;
    float moveStart, moveDuration;

    public float Speed => speed * streakMultiplier * boostCurrent;
    public bool Running { get; set; } = true;

    public void SetLane(int value) => lane = Mathf.Clamp(value, -1, 1);

    public void Boost(float multiplier, float duration)
    {
        boostMultiplier = multiplier;
        boostUntil = Time.time + duration;
    }

    /// Seri arttıkça temel hız yavaşça bu çarpana yaklaşır.
    public void SetStreakMultiplier(float value) => streakTarget = value;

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
        streakMultiplier = Mathf.MoveTowards(streakMultiplier, streakTarget, streakAcceleration * Time.deltaTime);
        // Kafa hızlanması ani değil, yumuşak girip çıkar.
        float boostTarget = Time.time < boostUntil ? boostMultiplier : 1f;
        boostCurrent = Mathf.MoveTowards(boostCurrent, boostTarget, boostEase * Time.deltaTime);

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
