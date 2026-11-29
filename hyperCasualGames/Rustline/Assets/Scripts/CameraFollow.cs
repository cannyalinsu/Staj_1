using UnityEngine;

// Koşu oyunu kamerası: arkadan ve yukarıdan yumuşak takip + sarsıntı.
// Dikey (mobil) ekran için görüş açısı en-boy oranına göre ayarlanır: 3 şerit her telefonda tam sığar,
// uzun ekranlarda kalan yer yolun ilerisini gösterir.
[RequireComponent(typeof(Camera))]
public class CameraFollow : MonoBehaviour
{
    /// Ayarlardaki "Ekran sarsıntısı" (1 = tam, 0,5 = az, 0 = kapalı).
    public static float ShakeScale = 1f;

    [SerializeField] Transform target;
    [SerializeField] Vector3 offset = new(0f, 9f, -12f);
    [SerializeField] float lookAhead = 6f;
    [SerializeField] float sideFollow = 0.5f;   // şerit değişiminde yarı takip
    [SerializeField] float smooth = 8f;
    [SerializeField] float fitHalfWidth = 5f;   // oyuncunun hizasında görünmesi gereken yarı genişlik (3 şerit + kenar)
    [SerializeField] Vector2 fovLimits = new(50f, 80f);

    Camera cam;
    Vector3 basePosition;
    float shakeStrength, shakeDuration, shakeUntil;

    void Awake() => cam = GetComponent<Camera>();

    void Start() => basePosition = transform.position;

    public void Shake(float strength, float duration)
    {
        strength *= ShakeScale;
        if (strength <= 0f) return;
        // Süren sarsıntıdan güçlüyse yenisini başlat.
        float remaining = Time.unscaledTime < shakeUntil ? shakeStrength * (shakeUntil - Time.unscaledTime) / shakeDuration : 0f;
        if (strength < remaining) return;
        shakeStrength = strength;
        shakeDuration = duration;
        shakeUntil = Time.unscaledTime + duration;
    }

    // Unity'nin görüş açısı dikeydir; dar (dikey) ekranda yatay görüş daralır. Yatay genişlik sabit kalsın diye dikey açıyı ayarla.
    void FitWidth()
    {
        float dist = offset.magnitude;
        float vFov = 2f * Mathf.Atan(fitHalfWidth / dist / cam.aspect) * Mathf.Rad2Deg;
        cam.fieldOfView = Mathf.Clamp(vFov, fovLimits.x, fovLimits.y);
    }

    void LateUpdate()
    {
        if (!target) return;
        FitWidth();
        var t = target.position;
        var desired = new Vector3(t.x * sideFollow + offset.x, t.y + offset.y, t.z + offset.z);
        float k = smooth * Time.deltaTime;
        basePosition.x = Mathf.Lerp(basePosition.x, desired.x, k);
        basePosition.y = Mathf.Lerp(basePosition.y, desired.y, k);
        basePosition.z = desired.z; // ileri eksende titreme olmasın
        transform.position = basePosition;
        transform.LookAt(new Vector3(t.x * sideFollow, t.y, t.z + lookAhead));

        if (Time.unscaledTime < shakeUntil)
        {
            float fade = (shakeUntil - Time.unscaledTime) / shakeDuration;
            float n = Time.unscaledTime * 35f;
            var jitter = new Vector3(Mathf.PerlinNoise(n, 0f) - 0.5f, Mathf.PerlinNoise(0f, n) - 0.5f, 0f) * 2f;
            transform.position += transform.rotation * jitter * (shakeStrength * fade);
        }
    }
}
