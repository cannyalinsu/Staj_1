using UnityEngine;

// Koşu oyunu kamerası: arkadan ve yukarıdan yumuşak takip + sarsıntı.
public class CameraFollow : MonoBehaviour
{
    [SerializeField] Transform target;
    [SerializeField] Vector3 offset = new(0f, 5f, -8f);
    [SerializeField] float lookAhead = 6f;
    [SerializeField] float sideFollow = 0.5f; // şerit değişiminde yarı takip
    [SerializeField] float smooth = 8f;

    Vector3 basePosition;
    float shakeStrength, shakeDuration, shakeUntil;

    void Start() => basePosition = transform.position;

    public void Shake(float strength, float duration)
    {
        // Süren sarsıntıdan güçlüyse yenisini başlat.
        float remaining = Time.unscaledTime < shakeUntil ? shakeStrength * (shakeUntil - Time.unscaledTime) / shakeDuration : 0f;
        if (strength < remaining) return;
        shakeStrength = strength;
        shakeDuration = duration;
        shakeUntil = Time.unscaledTime + duration;
    }

    void LateUpdate()
    {
        if (!target) return;
        var t = target.position;
        var desired = new Vector3(t.x * sideFollow + offset.x, t.y + offset.y, t.z + offset.z);
        float k = smooth * Time.deltaTime;
        basePosition.x = Mathf.Lerp(basePosition.x, desired.x, k);
        basePosition.y = Mathf.Lerp(basePosition.y, desired.y, k);
        basePosition.z = desired.z; // ileri eksende titreme olmasın
        transform.position = basePosition;
        transform.LookAt(new Vector3(t.x * sideFollow, t.y + 1f, t.z + lookAhead));

        if (Time.unscaledTime < shakeUntil)
        {
            float fade = (shakeUntil - Time.unscaledTime) / shakeDuration;
            float n = Time.unscaledTime * 35f;
            var jitter = new Vector3(Mathf.PerlinNoise(n, 0f) - 0.5f, Mathf.PerlinNoise(0f, n) - 0.5f, 0f) * 2f;
            transform.position += transform.rotation * jitter * (shakeStrength * fade);
        }
    }
}
