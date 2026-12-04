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

    /// Bas davul: alçak, sert, dökümhane presi gibi.
    public static AudioClip Kick()
    {
        var d = Buffer(0.4f);
        float phase = 0f;
        for (int i = 0; i < d.Length; i++)
        {
            float t = i / (float)Rate;
            phase += Mathf.Lerp(120f, 42f, Mathf.Clamp01(t * 12f)) / Rate;
            d[i] = Mathf.Sin(2 * Mathf.PI * phase) * Env(t, 0.001f, 0.16f) * 1.6f;
        }
        return Clip("Kick", d);
    }

    /// Örs: metal çekiç vuruşu (vuruş 2 ve 4).
    public static AudioClip Anvil()
    {
        var d = Buffer(0.5f);
        var rnd = new System.Random(5);
        float[] f = { 520f, 787f, 1093f, 1600f };
        for (int i = 0; i < d.Length; i++)
        {
            float t = i / (float)Rate, s = 0f;
            for (int k = 0; k < f.Length; k++) s += Mathf.Sin(2 * Mathf.PI * f[k] * t) * Env(t, 0.001f, 0.12f / (k * 0.5f + 1));
            float noise = (float)(rnd.NextDouble() * 2 - 1) * Env(t, 0.001f, 0.015f);
            d[i] = (s * 0.35f + noise * 0.6f) * 0.8f;
        }
        return Clip("Anvil", d);
    }

    /// Buhar/hi-hat: kısa tıslama.
    public static AudioClip Hiss()
    {
        var d = Buffer(0.09f);
        var rnd = new System.Random(6);
        float prev = 0f;
        for (int i = 0; i < d.Length; i++)
        {
            float t = i / (float)Rate;
            float n = (float)(rnd.NextDouble() * 2 - 1);
            float hp = n - prev; // basit yüksek geçiren: tiz kalsın
            prev = n;
            d[i] = hp * Env(t, 0.001f, 0.02f) * 0.35f;
        }
        return Clip("Hiss", d);
    }

    /// Uğultu: bir ölçü süren, döngüye tam oturan karanlık drone (iki hafif akortsuz testere + alt oktav).
    public static AudioClip Drone(float seconds, float freq)
    {
        var d = Buffer(seconds);
        int n = d.Length;
        // Döngü dikişsiz olsun: frekansları ölçüye tam devir sığacak şekilde yuvarla.
        float f1 = Mathf.Round(freq * seconds) / seconds;
        float f2 = Mathf.Round(freq * 1.006f * seconds) / seconds;
        float f0 = Mathf.Round(freq * 0.5f * seconds) / seconds;
        for (int i = 0; i < n; i++)
        {
            float t = i / (float)Rate;
            float a = ((f1 * t) % 1f) * 2f - 1f;
            float b = ((f2 * t) % 1f) * 2f - 1f;
            float sub = Mathf.Sin(2 * Mathf.PI * f0 * t);
            d[i] = (a + b) * 0.12f + sub * 0.35f;
        }
        return Clip("Drone", d);
    }

    /// Bas notası: kısa, kirli kare dalga.
    public static AudioClip Bass(float freq)
    {
        var d = Buffer(0.22f);
        for (int i = 0; i < d.Length; i++)
        {
            float t = i / (float)Rate;
            float sq = Mathf.Sign(Mathf.Sin(2 * Mathf.PI * freq * t));
            d[i] = (sq * 0.4f + Mathf.Sin(2 * Mathf.PI * freq * t) * 0.5f) * Env(t, 0.003f, 0.09f);
        }
        return Clip("Bass" + freq, d);
    }
}
