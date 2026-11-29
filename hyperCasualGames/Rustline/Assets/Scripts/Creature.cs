using UnityEngine;

// Artık: pusuda bekler, oyuncu yaklaşınca dört yönden birinden atılır.
// Atılış süresi = QTE tepki penceresi (QteManager belirler).
public class Creature : MonoBehaviour
{
    public enum State { Lurking, Leaping, Dead, Done }
    public enum Approach { Left, Right, Top, Bottom }

    [SerializeField] Transform head;
    [SerializeField] float triggerDistance = 14f;

    public State Current { get; private set; } = State.Lurking;
    public Approach Kind { get; private set; }
    /// 0 → atılış başı, 1 → çarpma anı.
    public float Progress { get; private set; }
    public int Side => Kind == Approach.Left ? -1 : Kind == Approach.Right ? 1 : 0;

    Transform player;
    Vector3 start;
    float leapStart;
    float leapDuration = 1f;

    public void Init(Transform target, Approach kind, float window)
    {
        player = target;
        Kind = kind;
        leapDuration = window;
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

    void Leap(float playerZ)
    {
        Vector3 end, p;
        switch (Kind)
        {
            case Approach.Top:
                // Yukarıdan sallanarak kafa hizasına iner.
                end = new Vector3(0f, 1.9f, playerZ + 1.2f);
                transform.position = Vector3.Lerp(start, end, Progress * Progress);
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

    public void Kill() => Current = State.Dead;

    public Vector3 HeadPosition => head ? head.position : transform.position + Vector3.up;
}
