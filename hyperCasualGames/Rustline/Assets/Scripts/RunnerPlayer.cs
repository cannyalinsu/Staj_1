using UnityEngine;

// Karakter otomatik ileri koşar; şerit değişimi QTE sistemi tarafından çağrılır.
public class RunnerPlayer : MonoBehaviour
{
    public const float LaneWidth = 2.5f;

    [SerializeField] float speed = 10f;
    [SerializeField] float laneChangeSpeed = 12f;

    int lane; // -1 sol, 0 orta, 1 sağ

    public float Speed => speed;

    public void SetLane(int value) => lane = Mathf.Clamp(value, -1, 1);

    void Update()
    {
        var p = transform.position;
        p.z += speed * Time.deltaTime;
        p.x = Mathf.MoveTowards(p.x, lane * LaneWidth, laneChangeSpeed * Time.deltaTime);
        transform.position = p;
    }
}
