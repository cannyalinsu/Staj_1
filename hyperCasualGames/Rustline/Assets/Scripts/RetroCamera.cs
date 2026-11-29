using UnityEngine;

// Kamerayı düşük çözünürlükte çizip dither'lı kirli retro filtreden geçirir.
[ExecuteAlways, RequireComponent(typeof(Camera))]
public class RetroCamera : MonoBehaviour
{
    [SerializeField] Shader shader;
    [SerializeField] int targetHeight = 540;
    [SerializeField, Range(2, 16)] float levels = 14f;
    [SerializeField, Range(0, 2)] float ditherStrength = 0.5f;
    [SerializeField, Range(0, 2)] float saturation = 0.9f;
    [SerializeField, Range(0.5f, 2)] float contrast = 1.05f;
    [SerializeField, Range(0, 4)] float vignette = 1.4f;
    [SerializeField] Color shadowTint = new(0.95f, 0.72f, 0.7f);
    [SerializeField] Color highlightTint = new(1.05f, 0.98f, 0.85f);
    [Tooltip("PS1 köşe titremesi: köşeler kaç düşük çözünürlük pikseline yapışsın (0 = kapalı).")]
    [SerializeField, Range(0, 4)] float vertexSnapPixels = 1.5f;

    /// Ayarlardaki "Retro filtre": 0 = tam, 1 = hafif (daha net, az dither), 2 = kapalı.
    public static int Mode;

    Material material;
    static readonly int PsxSnapId = Shader.PropertyToID("_PSXSnap");

    // Sahne çizilmeden önce PSXLit shader'ına köşe ızgarasını ver.
    void OnPreCull()
    {
        var cam = GetComponent<Camera>();
        if (!shader || Mode == 2 || vertexSnapPixels <= 0f) { Shader.SetGlobalVector(PsxSnapId, Vector4.zero); return; }
        LowRes(cam.pixelWidth, cam.pixelHeight, out int w, out int h);
        float snap = Mode == 1 ? vertexSnapPixels * 0.5f : vertexSnapPixels;
        Shader.SetGlobalVector(PsxSnapId, new Vector4(w * 0.5f / snap, h * 0.5f / snap, 0f, 0f));
    }

    // Çözünürlük kısa kenara göre: dikey telefonda da yatayda da aynı piksel iriliği.
    void LowRes(int srcW, int srcH, out int w, out int h)
    {
        int shortSide = Mathf.Min(srcW, srcH);
        float scale = Mathf.Min(1f, (Mode == 1 ? targetHeight * 1.5f : targetHeight) / shortSide);
        w = Mathf.Max(1, Mathf.RoundToInt(srcW * scale));
        h = Mathf.Max(1, Mathf.RoundToInt(srcH * scale));
    }

    void OnRenderImage(RenderTexture src, RenderTexture dst)
    {
        if (!shader || Mode == 2) { Graphics.Blit(src, dst); return; }
        if (!material) material = new Material(shader) { hideFlags = HideFlags.HideAndDontSave };

        material.SetFloat("_Levels", levels);
        material.SetFloat("_DitherStrength", Mode == 1 ? ditherStrength * 0.5f : ditherStrength);
        material.SetFloat("_Saturation", saturation);
        material.SetFloat("_Contrast", contrast);
        material.SetFloat("_Vignette", vignette);
        material.SetColor("_Shadow", shadowTint);
        material.SetColor("_Highlight", highlightTint);

        LowRes(src.width, src.height, out int w, out int h);
        var low = RenderTexture.GetTemporary(w, h, 0, src.format);
        var result = RenderTexture.GetTemporary(w, h, 0, src.format);
        result.filterMode = FilterMode.Point;

        Graphics.Blit(src, low);
        Graphics.Blit(low, result, material);
        Graphics.Blit(result, dst);

        RenderTexture.ReleaseTemporary(low);
        RenderTexture.ReleaseTemporary(result);
    }

    void OnDisable()
    {
        Shader.SetGlobalVector(PsxSnapId, Vector4.zero);
        if (material) DestroyImmediate(material);
    }
}
