using UnityEngine;

// Ayarlar menüsü: değerler PlayerPrefs'te; Apply() oyuna uygular (açılışta ve her değişiklikte).
// Hick yasası gereği kısa: 6 madde. Dil seçimi, oyun metinleri çevrilince eklenecek.
public static class GameSettings
{
    public static readonly string[] ShakeNames = { "Tam", "Az", "Kapalı" };
    public static readonly string[] FilterNames = { "Tam", "Hafif", "Kapalı" };

    public static float Music
    {
        get => PlayerPrefs.GetFloat("ayar_muzik", 0.8f);
        set { PlayerPrefs.SetFloat("ayar_muzik", Mathf.Clamp01(value)); Apply(); }
    }

    public static float Effects
    {
        get => PlayerPrefs.GetFloat("ayar_efekt", 1f);
        set { PlayerPrefs.SetFloat("ayar_efekt", Mathf.Clamp01(value)); Apply(); }
    }

    public static bool Vibration
    {
        get => PlayerPrefs.GetInt("ayar_titresim", 1) == 1;
        set { PlayerPrefs.SetInt("ayar_titresim", value ? 1 : 0); Apply(); }
    }

    /// 0 = tam, 1 = az, 2 = kapalı
    public static int Shake
    {
        get => PlayerPrefs.GetInt("ayar_sarsinti", 0);
        set { PlayerPrefs.SetInt("ayar_sarsinti", (int)Mathf.Repeat(value, 3)); Apply(); }
    }

    /// 0 = tam, 1 = hafif, 2 = kapalı
    public static int Filter
    {
        get => PlayerPrefs.GetInt("ayar_filtre", 0);
        set { PlayerPrefs.SetInt("ayar_filtre", (int)Mathf.Repeat(value, 3)); Apply(); }
    }

    public static int Fps
    {
        get => PlayerPrefs.GetInt("ayar_fps", 60);
        set { PlayerPrefs.SetInt("ayar_fps", value == 30 ? 30 : 60); Apply(); }
    }

    [RuntimeInitializeOnLoadMethod(RuntimeInitializeLoadType.AfterSceneLoad)]
    public static void Apply()
    {
        CameraFollow.ShakeScale = Shake == 0 ? 1f : Shake == 1 ? 0.5f : 0f;
        RetroCamera.Mode = Filter;
        Application.targetFrameRate = Fps;
        // Ses: müzik (MusicDirector) ve efektler (SoundFx) kendi düzeylerini her çalışta okur.
        PlayerPrefs.Save();
    }
}
