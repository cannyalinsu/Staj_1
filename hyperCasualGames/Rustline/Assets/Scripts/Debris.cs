using UnityEngine;

// Parçalanan yaratığın bir parçası: savrulur, döner, düşer, küçülüp kaybolur.
public class Debris : MonoBehaviour
{
    Vector3 velocity;
    Vector3 spin;
    float life;
    float age;
    Vector3 startScale;

    public static void Launch(Transform piece, Vector3 origin, float force)
    {
        piece.SetParent(null, true);
        var d = piece.gameObject.AddComponent<Debris>();
        var dir = (piece.position - origin).normalized + Random.insideUnitSphere * 0.6f;
        dir.y = Mathf.Abs(dir.y) + 0.5f;
        d.velocity = dir.normalized * force * Random.Range(0.6f, 1.2f);
        d.spin = Random.insideUnitSphere * 720f;
        d.life = Random.Range(0.9f, 1.4f);
        d.startScale = piece.localScale;
    }

    void Update()
    {
        age += Time.deltaTime;
        velocity += Physics.gravity * Time.deltaTime;
        transform.position += velocity * Time.deltaTime;
        transform.Rotate(spin * Time.deltaTime, Space.World);
        if (transform.position.y < 0f) // yere çarpınca seker
        {
            transform.position = new Vector3(transform.position.x, 0f, transform.position.z);
            velocity = new Vector3(velocity.x * 0.5f, -velocity.y * 0.3f, velocity.z * 0.5f);
        }
        float t = age / life;
        transform.localScale = startScale * Mathf.Clamp01(1.5f - t * 1.5f);
        if (t >= 1f) Destroy(gameObject);
    }
}
