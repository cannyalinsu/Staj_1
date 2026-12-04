using UnityEngine;

// Kodla üretilen karanlık endüstriyel ritim (120 BPM, 16'lık adımlar).
// Katmanlar oyuncu hızlandıkça yoğunlaşır: uğultu + bas davul → örs ve buhar → dörtlü davul ve bas → sık buhar.
// Yaratıklar atılışa 8'lik vuruşun üstünde başlar (Creature, EighthIndex'i okur): QTE'ler müziğe oturur.
// Ölünce müzik bant yavaşlaması gibi durur; yeni koşuda vuruşla yeniden başlar.
public class MusicDirector : MonoBehaviour
{
    public const float Bpm = 120f;
    public static double StepLength => 60.0 / Bpm / 4.0; // 16'lık nota

    static double startDsp = -1;

    /// 8'lik nota sayacı (gerçek zamana göre; ağır çekimden etkilenmez). Müzik yoksa -1.
    public static int EighthIndex => startDsp < 0 ? -1 : (int)((AudioSettings.dspTime - startDsp) / (StepLength * 2));

    static readonly float[] BassRiff = { 55f, 55f, 65.41f, 49f }; // A1, A1, C2, G1 — her ölçü bir nota

    AudioClip kick, anvil, hiss;
    AudioClip[] bass;
    AudioSource drone;
    readonly AudioSource[] pool = new AudioSource[24];
    int next;
    double nextStepTime;
    long step;
    int intensity;
    bool stopped;

    void Start()
    {
        kick = Synth.Kick();
        anvil = Synth.Anvil();
        hiss = Synth.Hiss();
        bass = new AudioClip[BassRiff.Length];
        for (int i = 0; i < BassRiff.Length; i++) bass[i] = Synth.Bass(BassRiff[i] * 2f);

        drone = gameObject.AddComponent<AudioSource>();
        drone.clip = Synth.Drone((float)(StepLength * 16), 55f); // bir ölçü, dikişsiz döngü
        drone.loop = true;
        drone.playOnAwake = false;
        for (int i = 0; i < pool.Length; i++)
        {
            pool[i] = gameObject.AddComponent<AudioSource>();
            pool[i].playOnAwake = false;
        }
        Restart();
    }

    void Restart()
    {
        stopped = false;
        startDsp = AudioSettings.dspTime + 0.1;
        nextStepTime = startDsp;
        step = 0;
        drone.pitch = 1f;
        drone.Stop();
        drone.PlayScheduled(startDsp);
    }

    void Update()
    {
        var q = QteManager.I;
        drone.volume = 0.55f * GameSettings.Music;

        if (q && q.Dead)
        {
            // Bant yavaşlaması: uğultu aşağı kayar, davullar susar.
            stopped = true;
            drone.pitch = Mathf.MoveTowards(drone.pitch, 0.25f, 1.2f * Time.unscaledDeltaTime);
            return;
        }
        if (stopped) Restart(); // yeni koşu başladı

        // Yoğunluk oyuncunun kazandığı hızla artar (1,0 → 2,6 kat).
        intensity = q ? Mathf.Clamp(Mathf.FloorToInt((q.SpeedLevel - 1f) / 0.4f), 0, 3) : 0;

        // Biraz ileriyi planla: zamanlama ses saatine (dspTime) bağlı, kare hızından bağımsız.
        double horizon = AudioSettings.dspTime + 0.12;
        while (nextStepTime < horizon)
        {
            ScheduleStep(step, nextStepTime);
            nextStepTime += StepLength;
            step++;
        }
    }

    void ScheduleStep(long s, double t)
    {
        int p = (int)(s % 16);
        int bar = (int)(s / 16);
        float v = GameSettings.Music;

        if (p % 8 == 0 || (intensity >= 2 && p % 4 == 0)) Play(kick, t, 0.9f * v);
        if (intensity >= 1 && (p == 4 || p == 12)) Play(anvil, t, 0.6f * v);
        if (intensity >= 3 || (intensity >= 1 && p % 2 == 1)) Play(hiss, t, (p % 2 == 1 ? 0.5f : 0.3f) * v);
        if (intensity >= 2 && (p == 0 || p == 3 || p == 6 || p == 10)) Play(bass[bar % bass.Length], t, 0.55f * v);
    }

    void Play(AudioClip clip, double t, float volume)
    {
        if (volume <= 0.001f) return;
        var src = pool[next];
        next = (next + 1) % pool.Length;
        src.clip = clip;
        src.volume = volume;
        src.PlayScheduled(t);
    }

    void OnDestroy() => startDsp = -1;
}
