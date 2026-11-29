using System.Collections;
using UnityEngine;
using static UnityEngine.ParticleSystem;

// Oyun hissi: sarsıntı, ağır çekim / anlık donma, kıvılcım + parça, namlu ışığı, titreşim.
public class GameFeel : MonoBehaviour
{
    public static GameFeel I { get; private set; }

    [SerializeField] CameraFollow cameraFollow;
    [SerializeField] Material particleMaterial;

    ParticleSystem sparks, chunks;
    Light flash;
    Coroutine slowMo;

    void Awake()
    {
        I = this;
        sparks = CreateSystem("Sparks", new Color(1f, 0.85f, 0.5f), new Color(1f, 0.45f, 0.15f), 6f, 14f, 0.05f, 0.12f, 1.5f, 0.35f);
        chunks = CreateSystem("Chunks", Color.white, Color.white, 3f, 7f, 0.12f, 0.28f, 3f, 0.7f);
        sparks.GetComponent<ParticleSystemRenderer>().renderMode = ParticleSystemRenderMode.Stretch;
        sparks.GetComponent<ParticleSystemRenderer>().velocityScale = 0.04f;

        flash = new GameObject("MuzzleFlash").AddComponent<Light>();
        flash.transform.SetParent(transform);
        flash.type = LightType.Point;
        flash.color = new Color(1f, 0.7f, 0.35f);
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
    }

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
        Time.timeScale = 1f;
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
    }

    public void MuzzleFlash(Vector3 position)
    {
        flash.transform.position = position;
        flash.intensity = 6f;
    }

    public static void Vibrate(long ms)
    {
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
