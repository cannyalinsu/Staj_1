using UnityEngine;

// Efekt sesleri: kodla üretilir (Synth), küçük bir kaynak havuzundan çalınır.
// Sahneye elle eklemeye gerek yok: oyun açılınca kendini kurar ve sahne yeniden yüklenince de yaşar.
public class SoundFx : MonoBehaviour
{
    public enum Id { Shot, HeadHit, BodyHit, Miss, Buzz, Combo, Shield, Beam, Shatter, Gong, Click }

    static SoundFx instance;
    AudioClip[] clips;
    AudioSource[] pool;
    int next;

    [RuntimeInitializeOnLoadMethod(RuntimeInitializeLoadType.AfterSceneLoad)]
    static void Boot()
    {
        if (instance) return;
        var go = new GameObject("Audio");
        DontDestroyOnLoad(go);
        instance = go.AddComponent<SoundFx>();
        go.AddComponent<MusicDirector>();
    }

    void Awake()
    {
        clips = new[]
        {
            Synth.Shot(), Synth.HeadHit(), Synth.BodyHit(), Synth.Miss(), Synth.Buzz(), Synth.Combo(),
            Synth.Shield(), Synth.Beam(), Synth.Shatter(), Synth.Gong(), Synth.Click(),
        };
        pool = new AudioSource[10];
        for (int i = 0; i < pool.Length; i++)
        {
            pool[i] = gameObject.AddComponent<AudioSource>();
            pool[i].playOnAwake = false;
            pool[i].spatialBlend = 0f;
        }
    }

    /// Efekti çalar. pitch hafif oynar ki tekrar eden ses makineli tüfek gibi aynı duyulmasın.
    public static void Play(Id id, float volume = 1f, float pitchJitter = 0.06f)
    {
        if (!instance) return;
        var s = instance.pool[instance.next];
        instance.next = (instance.next + 1) % instance.pool.Length;
        s.clip = instance.clips[(int)id];
        s.volume = volume * GameSettings.Effects;
        s.pitch = 1f + Random.Range(-pitchJitter, pitchJitter);
        s.Play();
    }
}
