using System.Collections.Generic;
using UnityEngine;

// Kodla üretilen karanlık endüstriyel müzik (120 BPM, 16'lık adımlar). Tekrara düşmesin diye:
//  - 8 ölçülük frazlar, Intro / A / B bölümleri, 4. ve 8. ölçülerde doldurma, fraz başında zil
//  - kalıplar olasılıklı (her koşu farklı tohum), her vuruşta küçük perde/güç oynaması
//  - akor ilerlemesi i–bII–i–bVII (La frigyen: La–Si♭–La–Sol), her akor 2 ölçü; bas ve ostinato akoru izler
//  - yoğunluk hız + seriden gelir ve yalnız fraz sınırında, adım adım değişir (ıskada inebilir)
//  - bölge karakteri: Kazan seyrek, Pres Hattı 3-3-2 örs ve yarım ses yukarı, Çekirdek ağır davul, bozuk bas, yarım tempo
//  - olaylar: ıskada müzik kısılır + boğuklaşır + 1 ölçü ara; Gözcü saldırırken davullar susar, siren yükselir;
//    kombo bir sonraki vuruşa oturan nağme çalar; ölünce her şey bant gibi yavaşlar.
// Yaratıklar atılışa 8'lik vuruşta başlar (Creature EighthIndex'i okur). Telefon hoparlörü düşünülerek miks edildi.
public class MusicDirector : MonoBehaviour
{
    public const float Bpm = 120f;
    public static double StepLength => 60.0 / Bpm / 4.0; // 16'lık nota

    static double startDsp = -1;
    static MusicDirector instance;

    /// 8'lik nota sayacı (gerçek zamana göre; ağır çekimden etkilenmez). Müzik yoksa -1.
    public static int EighthIndex => startDsp < 0 ? -1 : (int)((AudioSettings.dspTime - startDsp) / (StepLength * 2));

    public static void OnMiss() { if (instance) instance.Miss(); }
    public static void OnCombo() { if (instance) instance.Combo(); }

    static readonly float[] Progression = { 55f, 58.27f, 55f, 49f };            // La1, Si♭1, La1, Sol1 (kök)
    static readonly float[] Ostinato = { 1f, 1.1892f, 1.4983f, 1.3348f, 1.1892f }; // kök, küçük 3'lü, 5'li, 4'lü, küçük 3'lü

    // 16 karakterlik kalıplar: rakam = o adımda çalma olasılığı (9 = her zaman), nokta = hiç.
    sealed class Section { public string Kick, Anvil, Hiss, Open, Bass, Pipe; }

    static readonly Section Intro = new()
    {
        Kick = "9.......9.......", Anvil = "................", Hiss = "..3...3...3...3.",
        Open = "................", Bass = "................", Pipe = "................",
    };
    static readonly Section PartA = new()
    {
        Kick = "9.......9..5....", Anvil = "....9.......9...", Hiss = ".7.7.7.7.7.7.7.7",
        Open = "..............5.", Bass = "9..6..9...6..5..", Pipe = "................",
    };
    static readonly Section PartB = new()
    {
        Kick = "9...9...9...9..4", Anvil = "....9..3....9.5.", Hiss = "5757575757575757",
        Open = "......6.......6.", Bass = "9..9..9.9..9..7.", Pipe = "9..6..7...6..5..",
    };
    const string PressAnvil = "9..9..9.9..9..9."; // Pres Hattı: 3-3-2 senkop
    const string FillKick = "9.89";              // doldurma: son 4 adım davul rulosu

    AudioClip kick, kickHeavy, crash, openHiss, bass, bassDirty, pipe;
    readonly AudioClip[] anvil = new AudioClip[3];
    readonly AudioClip[] hiss = new AudioClip[3];
    readonly Dictionary<int, AudioClip> drones = new();

    GameObject musicGo;
    AudioLowPassFilter lowPass;
    readonly AudioSource[] pool = new AudioSource[32];
    readonly float[] poolVolume = new float[32];
    readonly AudioSource[] droneSrc = new AudioSource[2];
    int next, nextDrone;

    System.Random rng;
    double nextStepTime;
    long step;
    long breakUntil = -1;
    int intensity, target, zone, transpose, ostinatoIndex;
    Section section = Intro;
    bool stopped;
    float missAt = -10f;

    void Awake() => instance = this;

    void Start()
    {
        kick = Synth.Kick();
        kickHeavy = Synth.Kick(true);
        crash = Synth.Crash();
        openHiss = Synth.Hiss(9, true);
        bass = Synth.Bass(false);
        bassDirty = Synth.Bass(true);
        pipe = Synth.Pipe();
        for (int i = 0; i < 3; i++) { anvil[i] = Synth.Anvil(i); hiss[i] = Synth.Hiss(i); }

        // Müzik ayrı nesnede: boğuklaştırma (low-pass) efektleri etkilemesin.
        musicGo = new GameObject("Music");
        musicGo.transform.SetParent(transform, false);
        for (int i = 0; i < pool.Length; i++) pool[i] = NewSource();
        for (int i = 0; i < droneSrc.Length; i++) droneSrc[i] = NewSource();
        lowPass = musicGo.AddComponent<AudioLowPassFilter>();
        lowPass.cutoffFrequency = 22000f;
        Restart();
    }

    AudioSource NewSource()
    {
        var s = musicGo.AddComponent<AudioSource>();
        s.playOnAwake = false;
        return s;
    }

    void Restart()
    {
        stopped = false;
        rng = new System.Random(System.Environment.TickCount);
        intensity = target = 0;
        zone = transpose = 0;
        section = Intro;
        breakUntil = -1;
        foreach (var s in pool) { s.Stop(); s.pitch = 1f; }
        foreach (var s in droneSrc) { s.Stop(); s.pitch = 1f; }
        startDsp = AudioSettings.dspTime + 0.1;
        nextStepTime = startDsp;
        step = 0;
    }

    void Update()
    {
        var q = QteManager.I;
        if (q && q.Dead)
        {
            // Bant yavaşlaması: her şey aşağı kayar, yeni vuruş planlanmaz.
            stopped = true;
            float p = Mathf.MoveTowards(droneSrc[0].pitch, 0.25f, 1.2f * Time.unscaledDeltaTime);
            foreach (var s in pool) s.pitch = Mathf.Min(s.pitch, p);
            foreach (var s in droneSrc) s.pitch = p;
            return;
        }
        if (stopped) Restart(); // yeni koşu başladı

        // Yoğunluk hedefi: kazanılan hız + o anki seri. Seri ıskada sıfırlanır, müzik de nefes alır.
        if (q)
        {
            float score = (q.SpeedLevel - 1f) / 0.45f + Mathf.Min(q.Streak, 12) / 4f;
            target = Mathf.Clamp(Mathf.FloorToInt(score), 0, 3);
        }

        // Iska: kısa kısılma + boğuklaşma, sonra açılır.
        float sinceMiss = Time.unscaledTime - missAt;
        float recover = Mathf.Clamp01((sinceMiss - 0.25f) / 0.6f);
        float missDuck = Mathf.Lerp(0.5f, 1f, recover);
        lowPass.cutoffFrequency = Mathf.Lerp(700f, 22000f, recover * recover);
        for (int i = 0; i < pool.Length; i++) if (pool[i].isPlaying) pool[i].volume = poolVolume[i] * missDuck;

        // Sidechain: uğultu her vuruşta kısa süre kısılır, davul öne çıkar.
        double beat = (AudioSettings.dspTime - startDsp) / (StepLength * 4);
        float phase = (float)(beat - System.Math.Floor(beat));
        float pump = intensity >= 1 ? Mathf.Lerp(0.55f, 1f, Mathf.Clamp01(phase / 0.3f)) : 1f;
        foreach (var s in droneSrc) s.volume = 0.32f * GameSettings.Music * pump * missDuck;

        // Biraz ileriyi planla: zamanlama ses saatine (dspTime) bağlı, kare hızından bağımsız.
        double horizon = AudioSettings.dspTime + 0.12;
        while (nextStepTime < horizon)
        {
            ScheduleStep(step, nextStepTime);
            nextStepTime += StepLength;
            step++;
        }
    }

    bool Chance(char c)
    {
        if (c < '1' || c > '9') return false;
        return c == '9' || rng.NextDouble() < (c - '0') / 9.0;
    }

    float ChordRoot(long s) => Progression[(int)((s / 32) % Progression.Length)] * Mathf.Pow(2f, transpose / 12f);

    void ScheduleStep(long s, double t)
    {
        int p = (int)(s % 16);
        int bar = (int)(s / 16);
        int barInPhrase = bar % 8;
        int phrase = bar / 8;
        float v = GameSettings.Music;
        var q = QteManager.I;

        if (p == 0 && bar % 4 == 0)
        {
            // Yoğunluk yalnız fraz sınırında ve adım adım değişir (önceki ölçü doldurmayla haber verdi).
            if (target > intensity) intensity++;
            else if (target < intensity) intensity--;
        }
        if (p == 0 && barInPhrase == 0) StartPhrase(phrase, t, v);
        if (s % 32 == 0) ScheduleDrone(s, t);

        float root = ChordRoot(s);
        bool brk = s < breakUntil;

        // Gözcü saldırıyor: davullar susar (stop-time), boru sireni yükselir.
        if (q && q.FlyerThreat)
        {
            if (p % 2 == 0) Play(pipe, t, 0.32f * v, root * 8f / Synth.PipeBase * (1f + q.LeapProgress * 0.6f), false);
            if (p % 4 == 2) Play(hiss[rng.Next(3)], t, 0.35f * v);
            return;
        }

        // Doldurma: 4. ve 8. ölçünün son 4 adımı; sonraki fraza geçiş duyulsun.
        if (intensity >= 1 && (barInPhrase == 3 || barInPhrase == 7) && p >= 12)
        {
            int k = p - 12;
            if (Chance(FillKick[k])) Play(zone == 2 ? kickHeavy : kick, t, (0.5f + 0.12f * k) * v);
            if (k == 2) { Play(anvil[0], t, 0.45f * v); Play(anvil[1], t + 0.03, 0.4f * v); } // örs flam'ı
            Play(hiss[k % 3], t, (0.2f + 0.1f * k) * v);
            return;
        }

        bool halfTime = zone == 2 && section != Intro && phrase % 2 == 1 && barInPhrase >= 6;

        if (!brk && Chance(section.Kick[p]) && (!halfTime || p % 8 == 0))
            Play(zone == 2 ? kickHeavy : kick, t, 0.85f * v);

        string anvilPattern = zone == 1 && section != Intro ? PressAnvil : section.Anvil;
        if (Chance(anvilPattern[p])) Play(anvil[rng.Next(3)], t, 0.5f * v);

        if (Chance(section.Hiss[p])) Play(hiss[rng.Next(3)], t, 0.38f * v);
        if (intensity >= 3 && Chance(section.Open[p])) Play(openHiss, t, 0.3f * v);

        if (!brk && intensity >= 2 && Chance(section.Bass[p]))
            Play(zone == 2 ? bassDirty : bass, t, 0.5f * v, root * 2f / Synth.BassBase);

        // Orta frekans ostinatosu: B bölümünde, yüksek yoğunlukta ya da seri 5'i geçince.
        bool ostinatoOn = section == PartB && (intensity >= 3 || (q && q.Streak >= 5));
        if (ostinatoOn && Chance(section.Pipe[p]))
        {
            float ratio = Ostinato[ostinatoIndex++ % Ostinato.Length];
            Play(pipe, t, 0.3f * v, root * 8f * ratio / Synth.PipeBase);
        }
    }

    void StartPhrase(int phrase, double t, float v)
    {
        // Bölge karakteri fraz başında devreye girer (ortada ton kaymaz).
        zone = ZoneManager.CurrentIndex;
        transpose = zone == 1 ? 1 : 0;

        if (intensity == 0) section = Intro;
        else if (intensity >= 3) section = phrase % 3 == 2 ? PartA : PartB;
        else section = phrase % 2 == 0 ? PartA : PartB;

        if (intensity >= 1) Play(crash, t, 0.4f * v, 1f, false);
    }

    void ScheduleDrone(long s, double t)
    {
        float root = ChordRoot(s);
        int key = Mathf.RoundToInt(root * 100f);
        if (!drones.TryGetValue(key, out var clip))
        {
            // 2 ölçü + uçlarda yumuşak geçiş payı; art arda gelen akorlar üst üste binip tıklamadan geçer.
            clip = Synth.DroneChord(root, (float)(StepLength * 32) + 0.03f);
            drones[key] = clip;
        }
        var src = droneSrc[nextDrone];
        nextDrone = (nextDrone + 1) % droneSrc.Length;
        src.clip = clip;
        src.PlayScheduled(t);
    }

    void Play(AudioClip clip, double t, float volume, float pitch = 1f, bool jitter = true)
    {
        if (volume <= 0.001f) return;
        if (jitter)
        {
            // Her vuruş biraz farklı: makineli tüfek etkisi kaybolur.
            pitch *= 1f + (float)(rng.NextDouble() * 0.06 - 0.03);
            volume *= 1f + (float)(rng.NextDouble() * 0.3 - 0.15);
        }
        int i = next;
        next = (next + 1) % pool.Length;
        var src = pool[i];
        src.clip = clip;
        src.pitch = pitch;
        poolVolume[i] = volume;
        src.volume = volume;
        src.PlayScheduled(t);
    }

    void Miss()
    {
        missAt = Time.unscaledTime;
        breakUntil = step + 16; // planlanmamış ilk ölçüde davul ve bas susar
    }

    // Kombo nağmesi bir sonraki 8'liğe oturur: akorun kökü, küçük 3'lüsü ve 5'lisi.
    void Combo()
    {
        if (stopped || startDsp < 0) return;
        double eighth = StepLength * 2;
        double t = startDsp + (EighthIndex + 1) * eighth;
        long s = (long)((t - startDsp) / StepLength);
        float root = ChordRoot(s) * 8f / Synth.PipeBase;
        float v = GameSettings.Music;
        Play(pipe, t, 0.4f * v, root, false);
        Play(pipe, t + eighth * 0.5, 0.4f * v, root * 1.1892f, false);
        Play(pipe, t + eighth, 0.45f * v, root * 1.4983f, false);
    }

    void OnDestroy()
    {
        if (instance == this) instance = null;
        startDsp = -1;
    }
}
