using UnityEngine;

// Artık: Sürüngen. Yan şeritte pusuda bekler, oyuncu yaklaşınca orta şeride atılır.
public class Creature : MonoBehaviour
{
    public enum State { Lurking, Leaping, Dead, Done }

    [SerializeField] Transform head;
    [SerializeField] float triggerDistance = 14f;
    [SerializeField] float leapDuration = 0.9f; // QTE penceresi

    public State Current { get; private set; } = State.Lurking;
    /// 0 → atılış başı, 1 → çarpma anı.
    public float Progress { get; private set; }
    public int Side { get; private set; }

    Transform player;
    Vector3 start;
    float leapStart;

    public void Init(Transform target, int side)
    {
        player = target;
        Side = side;
    }

    void Update()
    {
        switch (Current)
        {
            case State.Lurking:
                if (transform.position.z - player.position.z < triggerDistance)
                {
                    Current = State.Leaping;
                    start = transform.position;
                    leapStart = Time.time;
                }
                break;
            case State.Leaping:
                Progress = Mathf.Clamp01((Time.time - leapStart) / leapDuration);
                // Oyuncunun önündeki noktaya yay çizerek atıl.
                var end = new Vector3(0f, 1f, player.position.z + 1.5f);
                var p = Vector3.Lerp(start, end, Progress);
                p.y += Mathf.Sin(Progress * Mathf.PI) * 2f;
                transform.position = p;
                transform.LookAt(new Vector3(end.x, transform.position.y, end.z));
                if (Progress >= 1f) Current = State.Done;
                break;
            case State.Dead:
                transform.localScale = Vector3.MoveTowards(transform.localScale, Vector3.zero, 6f * Time.deltaTime);
                transform.position += Vector3.down * 3f * Time.deltaTime;
                if (transform.localScale.x <= 0.01f) Destroy(gameObject);
                break;
        }
    }

    public void Kill() => Current = State.Dead;

    public Vector3 HeadPosition => head ? head.position : transform.position + Vector3.up;
}
