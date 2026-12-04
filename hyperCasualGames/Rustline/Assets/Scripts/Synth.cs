using UnityEngine;

// Ses dosyası kullanmadan, kodla üretilen kirli endüstriyel sesler (lisans derdi yok, boyut küçük).
// Her ses bir kez üretilir ve önbellekte tutulur. Aynı tohum = her açılışta aynı ses.
public static class Synth
{
    public const int Rate = 44100;

    static float[] Buffer(float seconds) => new float[Mathf.CeilToInt(seconds * Rate)];

    static AudioClip Clip(string name, float[] data)
    {
        // Yumuşak sınırlayıcı: üst üste binen katmanlar patlamasın.
        for (int i = 0; i < data.Length; i++) data[i] = (float)System.Math.Tanh(data[i]);
        var clip = AudioClip.Create(name, data.Length, 1, Rate, false);
        clip.SetData(data, 0);
        return clip;
    }

    static float Env(float t, float attack, float decay) =>
        t < attack ? t / attack : Mathf.Exp(-(t - attack) / decay);

    // ---------------- Efektler ----------------

    /// Silah: kısa gürültü patlaması + alçak darbe.
    public static AudioClip Shot()
    {
        var d = Buffer(0.25f);
        var rnd = new System.Random(1);
        for (int i = 0; i < d.Length; i++)
        {
            float t = i / (float)Rate;
            float noise = (float)(rnd.NextDouble() * 2 - 1) * Env(t, 0.001f, 0.03f);
            float thump = Mathf.Sin(2 * Mathf.PI * Mathf.Lerp(140f, 50f, t * 6f) * t) * Env(t, 0.002f, 0.06f);
            d[i] = noise * 0.9f + thump * 1.2f;
        }
        return Clip("Shot", d);
    }

    /// Kafa vuruşu: metalik çınlama (uyumsuz kısmi sesler) — tatmin edici "ding".
    public static AudioClip HeadHit()
    {
        var d = Buffer(0.6f);
        float[] f = { 1180f, 1730f, 2620f, 3410f };
        for (int i = 0; i < d.Length; i++)
        {
            float t = i / (float)Rate, s = 0f;
            for (int k = 0; k < f.Length; k++) s += Mathf.Sin(2 * Mathf.PI * f[k] * t) * Env(t, 0.001f, 0.18f / (k + 1)) / (k + 1);
            d[i] = s * 0.8f;
        }
        return Clip("HeadHit", d);
    }

    /// Gövde vuruşu: tok, et/metal karışık darbe.
    public static AudioClip BodyHit()
    {
        var d = Buffer(0.3f);
        var rnd = new System.Random(2);
        for (int i = 0; i < d.Length; i++)
        {
            float t = i / (float)Rate;
            float body = Mathf.Sin(2 * Mathf.PI * Mathf.Lerp(220f, 90f, t * 5f) * t) * Env(t, 0.002f, 0.07f);
            float grit = (float)(rnd.NextDouble() * 2 - 1) * Env(t, 0.001f, 0.02f) * 0.4f;
            d[i] = (body + grit) * 1.1f;
        }
        return Clip("BodyHit", d);
    }

    /// Iska: bozuk, aşağı inen alçak darbe.
    public static AudioClip Miss()
    {
        var d = Buffer(0.7f);
        for (int i = 0; i < d.Length; i++)
        {
            float t = i / (float)Rate;
            float f = Mathf.Lerp(160f, 40f, t / 0.7f);
            float s = Mathf.Sign(Mathf.Sin(2 * Mathf.PI * f * t)) * 0.5f + Mathf.Sin(2 * Mathf.PI * f * 0.5f * t);
            d[i] = s * Env(t, 0.003f, 0.22f) * 1.3f;
        }
        return Clip("Miss", d);
    }

    /// Erken dokunuş: kısa, kuru vızıltı ("olmadı").
    public static AudioClip Buzz()
    {
        var d = Buffer(0.12f);
        for (int i = 0; i < d.Length; i++)
        {
            float t = i / (float)Rate;
            d[i] = Mathf.Sign(Mathf.Sin(2 * Mathf.PI * 95f * t)) * Env(t, 0.002f, 0.05f) * 0.45f;
        }
        return Clip("Buzz", d);
    }

    /// Kombo: üç yükselen kare dalga notası.
    public static AudioClip Combo()
    {
        var d = Buffer(0.42f);
        float[] notes = { 392f, 523.25f, 783.99f };
        for (int i = 0; i < d.Length; i++)
        {
            float t = i / (float)Rate;
            int n = Mathf.Min(2, (int)(t / 0.09f));
            float lt = t - n * 0.09f;
            d[i] = Mathf.Sign(Mathf.Sin(2 * Mathf.PI * notes[n] * t)) * Env(lt, 0.003f, n == 2 ? 0.15f : 0.06f) * 0.35f;
        }
        return Clip("Combo", d);
    }

    /// Kalkan: parlak, ışıltılı tını.
    public static AudioClip Shield()
    {
        var d = Buffer(0.5f);
        for (int i = 0; i < d.Length; i++)
        {
            float t = i / (float)Rate;
            float s = Mathf.Sin(2 * Mathf.PI * 1568f * t) + 0.6f * Mathf.Sin(2 * Mathf.PI * 2093f * t * (1 + 0.003f * Mathf.Sin(40 * t)));
            d[i] = s * Env(t, 0.01f, 0.2f) * 0.35f;
        }
        return Clip("Shield", d);
    }

    /// Gözcü ışını: yükselen sert testere + gürültü.
    public static AudioClip Beam()
    {
        var d = Buffer(0.6f);
        var rnd = new System.Random(3);
        float phase = 0f;
        for (int i = 0; i < d.Length; i++)
        {
            float t = i / (float)Rate;
            phase += Mathf.Lerp(300f, 1400f, t / 0.6f) / Rate;
            float saw = (phase % 1f) * 2f - 1f;
            float noise = (float)(rnd.NextDouble() * 2 - 1);
            d[i] = (saw * 0.7f + noise * 0.5f) * Env(t, 0.01f, 0.25f) * 1.2f;
        }
        return Clip("Beam", d);
    }

    /// Parçalanma: uzun gürültü + metal saçılması.
    public static AudioClip Shatter()
    {
        var d = Buffer(0.8f);
        var rnd = new System.Random(4);
        for (int i = 0; i < d.Length; i++)
        {
            float t = i / (float)Rate;
            float noise = (float)(rnd.NextDouble() * 2 - 1) * Env(t, 0.002f, 0.18f);
            float clank = Mathf.Sin(2 * Mathf.PI * 870f * t) * Mathf.Sin(2 * Mathf.PI * 1310f * t) * Env(t, 0.002f, 0.25f);
            d[i] = noise * 0.8f + clank * 0.6f;
        }
        return Clip("Shatter", d);
    }

    /// Yeni bölge: derin gong.
    public static AudioClip Gong()
    {
        var d = Buffer(2.5f);
        float[] f = { 82f, 131f, 197f, 263f, 349f };
        for (int i = 0; i < d.Length; i++)
        {
            float t = i / (float)Rate, s = 0f;
            for (int k = 0; k < f.Length; k++) s += Mathf.Sin(2 * Mathf.PI * f[k] * t) * Env(t, 0.005f, 1.2f / (k + 1)) / (k + 1);
            d[i] = s * 0.7f;
        }
        return Clip("Gong", d);
    }

    /// Arayüz: kısa mekanik tık.
    public static AudioClip Click()
    {
        var d = Buffer(0.05f);
        for (int i = 0; i < d.Length; i++)
        {
            float t = i / (float)Rate;
            d[i] = Mathf.Sin(2 * Mathf.PI * 1900f * t) * Env(t, 0.0005f, 0.008f) * 0.5f;
        }
        return Clip("Click", d);
    }


    // ---------------- Müzik parçaları ----------------
    // Telefon hoparlörü ~150 Hz altını vermez: her parçanın duyulan bir orta/tiz kısmı var, 30 Hz'lik alt sinüs yok.

    static float Drive(float x, float amount) => (float)System.Math.Tanh(x * amount) / (float)System.Math.Tanh(amount);

    /// Bas davul: alçak gövde + 2-3 kHz tık + doyurma (telefonda da "pres" gibi duyulsun).
    public static AudioClip Kick(bool heavy = false)
    {
        var d = Buffer(0.38f);
        float phase = 0f;
        for (int i = 0; i < d.Length; i++)
        {
            float t = i / (float)Rate;
            phase += Mathf.Lerp(160f, 52f, Mathf.Clamp01(t * 14f)) / Rate;
            float body = Mathf.Sin(2 * Mathf.PI * phase) * Env(t, 0.001f, heavy ? 0.2f : 0.15f);
            float click = Mathf.Sin(2 * Mathf.PI * 2600f * t) * Env(t, 0.0003f, 0.004f) * 0.6f;
            d[i] = Drive(body + click, heavy ? 3.5f : 2.2f) * 1.1f;
        }
        return Clip(heavy ? "KickHeavy" : "Kick", d);
    }

    /// Örs: metal çekiç vuruşu. Varyantlar farklı kısmi sesler kullanır, tekrar makineli tüfek gibi duyulmaz.
    public static AudioClip Anvil(int variant)
    {
        var d = Buffer(0.5f);
        var rnd = new System.Random(50 + variant);
        float[][] sets =
        {
            new[] { 520f, 787f, 1093f, 1600f },
            new[] { 610f, 905f, 1260f, 1880f },
            new[] { 470f, 699f, 1012f, 1475f },
        };
        var f = sets[variant % sets.Length];
        for (int i = 0; i < d.Length; i++)
        {
            float t = i / (float)Rate, s = 0f;
            for (int k = 0; k < f.Length; k++) s += Mathf.Sin(2 * Mathf.PI * f[k] * t) * Env(t, 0.001f, 0.12f / (k * 0.5f + 1));
            float noise = (float)(rnd.NextDouble() * 2 - 1) * Env(t, 0.001f, 0.015f);
            d[i] = (s * 0.35f + noise * 0.6f) * 0.8f;
        }
        return Clip("Anvil" + variant, d);
    }

    /// Buhar/hi-hat. open = uzun kuyruklu açık buhar.
    public static AudioClip Hiss(int seed, bool open = false)
    {
        var d = Buffer(open ? 0.32f : 0.09f);
        var rnd = new System.Random(60 + seed);
        float prev = 0f;
        for (int i = 0; i < d.Length; i++)
        {
            float t = i / (float)Rate;
            float n = (float)(rnd.NextDouble() * 2 - 1);
            float hp = n - prev; // basit yüksek geçiren: tiz kalsın
            prev = n;
            d[i] = hp * Env(t, 0.001f, open ? 0.11f : 0.02f) * (open ? 0.3f : 0.35f);
        }
        return Clip((open ? "OpenHiss" : "Hiss") + seed, d);
    }

    /// Zil/çarpma: fraz başlarını işaretler.
    public static AudioClip Crash()
    {
        var d = Buffer(1.4f);
        var rnd = new System.Random(70);
        float prev = 0f;
        for (int i = 0; i < d.Length; i++)
        {
            float t = i / (float)Rate;
            float n = (float)(rnd.NextDouble() * 2 - 1);
            float hp = n - prev;
            prev = n;
            float metal = Mathf.Sin(2 * Mathf.PI * 3170f * t) * Mathf.Sin(2 * Mathf.PI * 4430f * t);
            d[i] = (hp * 0.5f + metal * 0.25f) * Env(t, 0.002f, 0.45f) * 0.45f;
        }
        return Clip("Crash", d);
    }

    /// Bas: 110 Hz (La2) temel, üst harmoniklerle zengin; perde (pitch) ile her akora taşınır.
    /// dirty = Çekirdek için bozuk, doyurulmuş tını.
    public const float BassBase = 110f;
    public static AudioClip Bass(bool dirty)
    {
        var d = Buffer(0.26f);
        for (int i = 0; i < d.Length; i++)
        {
            float t = i / (float)Rate;
            float w = 2 * Mathf.PI * BassBase * t;
            float s = Mathf.Sin(w) * 0.6f + Mathf.Sin(2 * w) * 0.35f + Mathf.Sin(3 * w) * 0.2f + Mathf.Sin(4 * w) * 0.12f;
            d[i] = Drive(s * Env(t, 0.003f, 0.11f), dirty ? 4f : 1.6f) * 0.9f;
        }
        return Clip(dirty ? "BassDirty" : "Bass", d);
    }

    /// Metal boru çanı (FM): orta frekansta ostinato ve kombo nağmesi. Temel 440 Hz, perde ile taşınır.
    public const float PipeBase = 440f;
    public static AudioClip Pipe()
    {
        var d = Buffer(0.7f);
        for (int i = 0; i < d.Length; i++)
        {
            float t = i / (float)Rate;
            float mod = Mathf.Sin(2 * Mathf.PI * PipeBase * 1.41f * t) * 2.2f * Env(t, 0.001f, 0.12f);
            d[i] = Mathf.Sin(2 * Mathf.PI * PipeBase * t + mod) * Env(t, 0.002f, 0.28f) * 0.45f;
        }
        return Clip("Pipe", d);
    }

    /// Akor uğultusu: iki akortsuz testere (kök x2) + üst oktav, yavaş nefes alır; alt sinüs yok.
    /// Uçları 25 ms yumuşak açılıp kapanır: art arda çalınan akorlar tıklamadan birbirine geçer.
    public const int DroneRate = 22050; // uğultu için yarı örnekleme: bellek yarıya iner
    public static AudioClip DroneChord(float rootHz, float seconds)
    {
        int n = Mathf.CeilToInt(seconds * DroneRate);
        var d = new float[n];
        float f1 = rootHz * 2f, f2 = rootHz * 2f * 1.007f, f3 = rootHz * 4f;
        float fade = 0.025f;
        for (int i = 0; i < n; i++)
        {
            float t = i / (float)DroneRate;
            float a = ((f1 * t) % 1f) * 2f - 1f;
            float b = ((f2 * t) % 1f) * 2f - 1f;
            float c = ((f3 * t) % 1f) * 2f - 1f;
            float breathe = 0.75f + 0.25f * Mathf.Sin(2 * Mathf.PI * 0.25f * t);
            float edge = Mathf.Clamp01(Mathf.Min(t / fade, (seconds - t) / fade));
            d[i] = ((a + b) * 0.16f + c * 0.06f * breathe) * edge;
        }
        for (int i = 0; i < n; i++) d[i] = (float)System.Math.Tanh(d[i]);
        var clip = AudioClip.Create("Drone" + rootHz.ToString("0.0"), n, 1, DroneRate, false);
        clip.SetData(d, 0);
        return clip;
    }
}
