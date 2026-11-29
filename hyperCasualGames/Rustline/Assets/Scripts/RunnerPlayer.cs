using UnityEngine;

// Karakter otomatik ileri koşar; şerit değişimi QTE sistemi tarafından çağrılır.
public class RunnerPlayer : MonoBehaviour
{
    public const float LaneWidth = 2.5f;

    [SerializeField] float speed = 10f;
    [SerializeField] float laneChangeSpeed = 18f;

    int lane; // -1 sol, 0 orta, 1 sağ
    float boostMultiplier = 1f;
    float boostUntil;

    public float Speed => speed * (Time.time < boostUntil ? boostMultiplier : 1f);
    public bool Running { get; set; } = true;

    public void SetLane(int value) => lane = Mathf.Clamp(value, -1, 1);

    public void Boost(float multiplier, float duration)
    {
        boostMultiplier = multiplier;
        boostUntil = Time.time + duration;
    }

    void Update()
    {
        if (!Running) return;
        var p = transform.position;
        p.z += Speed * Time.deltaTime;
        p.x = Mathf.MoveTowards(p.x, lane * LaneWidth, laneChangeSpeed * Time.deltaTime);
        transform.position = p;
    }
}
