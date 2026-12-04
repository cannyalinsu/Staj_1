using System.Collections;
using UnityEngine;
using static UnityEngine.ParticleSystem;

// Oyun hissi: sarsıntı, ağır çekim / anlık donma, kıvılcım + parça, namlu ışığı, titreşim.
public class GameFeel : MonoBehaviour
{
    public static GameFeel I { get; private set; }

    [SerializeField] CameraFollow cameraFollow;
    [SerializeField] Material particleMaterial;
    [SerializeField] Material splatMaterial;   // vuruş yerinde kalan pas/yağ lekesi
    [SerializeField] float splatLifetime = 12f;

    MaterialPropertyBlock splatProps;

    ParticleSystem sparks, chunks;
    Light flash;
    Coroutine slowMo;

    void Awake()
    {
        I = this;
        var skin = Cosmetics.Current.Color;
        sparks = CreateSystem("Sparks", Color.Lerp(skin, Color.white, 0.4f), skin, 6f, 14f, 0.05f, 0.12f, 1.5f, 0.35f);
        chunks = CreateSystem("Chunks", Color.white, Color.white, 3f, 7f, 0.12f, 0.28f, 3f, 0.7f);
        sparks.GetComponent<ParticleSystemRenderer>().renderMode = ParticleSystemRenderMode.Stretch;
        sparks.GetComponent<ParticleSystemRenderer>().velocityScale = 0.04f;

        flash = new GameObject("MuzzleFlash").AddComponent<Light>();
        flash.transform.SetParent(transform);
        flash.type = LightType.Point;
        flash.color = Color.Lerp(new Color(1f, 0.7f, 0.35f), Cosmetics.Current.Color, 0.7f); // seçili silah görünümü
        flash.range = 10f;
        flash.intensity = 0f;
    }

    void OnDestroy()
    {
        if (I == this) I = null;
        Time.timeScale = 1f;
    }

    void Update()
    {
        if (flash.intensity > 0f)
            flash.intensity = Mathf.MoveTowards(flash.intensity, 0f, 60f * Time.unscaledDeltaTime);
        // Süreli ağır çekim: hedefe yumuşakça girip çıkar (kısa ağır çekim çalışırken o öncelikli).
        if (slowMo == null)
            Time.timeScale = Mathf.MoveTowards(Time.timeScale, holdTarget, holdEase * Time.unscaledDeltaTime);
    }

    float holdTarget = 1f;
    const float holdEase = 5f; // 1/sn: ~0,1 sn'de girer/çıkar

    /// Çok vuruşlu düşmanlarda (Sürü, Dev) ağır çekimi başlatır; EndHold çağrılana kadar sürer.
    public void BeginHold(float scale) => holdTarget = scale;
    public void EndHold() => holdTarget = 1f;
    public bool Holding => holdTarget < 1f;

    public void Shake(float strength, float duration)
    {
        if (cameraFollow) cameraFollow.Shake(strength, duration);
    }

    /// Zamanı kısa süre yavaşlatır, sonra yumuşakça normale döner.
    public void SlowMo(float scale, float duration)
    {
        if (slowMo != null) StopCoroutine(slowMo);
        slowMo = StartCoroutine(SlowMoRoutine(scale, duration));
    }

    IEnumerator SlowMoRoutine(float scale, float duration)
    {
        Time.timeScale = scale;
        yield return new WaitForSecondsRealtime(duration);
        for (float t = 0f; t < 0.12f; t += Time.unscaledDeltaTime)
        {
            Time.timeScale = Mathf.Lerp(scale, 1f, t / 0.12f);
            yield return null;
        }
        Time.timeScale = holdTarget;
        slowMo = null;
    }

    public void Burst(Vector3 position, Color chunkColor, int sparkCount, int chunkCount)
    {
        sparks.transform.position = position;
        sparks.Emit(sparkCount);
        chunks.transform.position = position;
        var main = chunks.main;
        main.startColor = new MinMaxGradient(chunkColor * 0.7f, chunkColor);
        chunks.Emit(chunkCount);
        Splat(position, chunkColor);
    }

    // Yaratığın düştüğü yerde yolda koyu leke kalır (karakter onun üstünden koşup geçer).
    void Splat(Vector3 position, Color color)
    {
        if (!splatMaterial) return;
        var go = GameObject.CreatePrimitive(PrimitiveType.Cylinder);
        go.name = "Splat";
        Destroy(go.GetComponent<Collider>());
        float size = Random.Range(1.2f, 2.2f);
        go.transform.position = new Vector3(position.x, 0.012f, position.z + Random.Range(0.5f, 2f));
        go.transform.localScale = new Vector3(size, 0.004f, size * Random.Range(1.2f, 2f));
        go.transform.rotation = Quaternion.Euler(0f, Random.Range(-25f, 25f), 0f);
        var r = go.GetComponent<Renderer>();
        r.sharedMaterial = splatMaterial;
        r.shadowCastingMode = UnityEngine.Rendering.ShadowCastingMode.Off;
        splatProps ??= new MaterialPropertyBlock();
        splatProps.SetColor("_Color", Color.Lerp(color, new Color(0.15f, 0.02f, 0.02f), 0.6f));
        r.SetPropertyBlock(splatProps);
        Destroy(go, splatLifetime);
    }

    public void MuzzleFlash(Vector3 position)
    {
        flash.transform.position = position;
        flash.intensity = 6f;
    }

    public static void Vibrate(long ms)
    {
        if (!GameSettings.Vibration) return;
#if UNITY_ANDROID && !UNITY_EDITOR
        if (ms >= 100) { Handheld.Vibrate(); return; }
        using var unity = new AndroidJavaClass("com.unity3d.player.UnityPlayer");
        using var activity = unity.GetStatic<AndroidJavaObject>("currentActivity");
        using var vibrator = activity.Call<AndroidJavaObject>("getSystemService", "vibrator");
        vibrator?.Call("vibrate", ms);
#endif
    }

    ParticleSystem CreateSystem(string name, Color a, Color b, float speedMin, float speedMax,
        float sizeMin, float sizeMax, float gravity, float life)
    {
        var go = new GameObject(name);
        go.transform.SetParent(transform, false);
        var ps = go.AddComponent<ParticleSystem>();
        ps.Stop(true, ParticleSystemStopBehavior.StopEmittingAndClear);

        var main = ps.main;
        main.playOnAwake = false;
        main.loop = false;
        main.startLifetime = new MinMaxCurve(life * 0.5f, life);
        main.startSpeed = new MinMaxCurve(speedMin, speedMax);
        main.startSize = new MinMaxCurve(sizeMin, sizeMax);
        main.startColor = new MinMaxGradient(a, b);
        main.gravityModifier = gravity;
        main.simulationSpace = ParticleSystemSimulationSpace.World;
        main.maxParticles = 300;

        var emission = ps.emission;
        emission.enabled = false;
        var shape = ps.shape;
        shape.shapeType = ParticleSystemShapeType.Sphere;
        shape.radius = 0.2f;
        var size = ps.sizeOverLifetime;
        size.enabled = true;
        size.size = new MinMaxCurve(1f, AnimationCurve.Linear(0f, 1f, 1f, 0f));

        go.GetComponent<ParticleSystemRenderer>().sharedMaterial = particleMaterial;
        return ps;
    }
}
