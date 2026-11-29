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

    Material material;

    void OnRenderImage(RenderTexture src, RenderTexture dst)
    {
        if (!shader) { Graphics.Blit(src, dst); return; }
        if (!material) material = new Material(shader) { hideFlags = HideFlags.HideAndDontSave };

        material.SetFloat("_Levels", levels);
        material.SetFloat("_DitherStrength", ditherStrength);
        material.SetFloat("_Saturation", saturation);
        material.SetFloat("_Contrast", contrast);
        material.SetFloat("_Vignette", vignette);
        material.SetColor("_Shadow", shadowTint);
        material.SetColor("_Highlight", highlightTint);

        int h = Mathf.Min(targetHeight, src.height);
        int w = Mathf.RoundToInt(h * (float)src.width / src.height);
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
        if (material) DestroyImmediate(material);
    }
}
