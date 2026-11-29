using System.Collections.Generic;
using UnityEngine;

// Sonsuz yol: oyuncunun önünde parça üretir, geride kalanı başa taşır (havuz).
public class TrackManager : MonoBehaviour
{
    [SerializeField] Transform player;
    [SerializeField] float segmentLength = 20f;
    [SerializeField] int segmentCount = 8;
    [SerializeField] Material groundMaterial;
    [SerializeField] Material lineMaterial;
    [SerializeField] Material edgeMaterial;
    [SerializeField] Material sideMaterial;
    [Header("Dökümhane atmosferi")]
    [SerializeField] Material moltenMaterial;  // yol kenarındaki erimiş metal kanalları
    [SerializeField] Material pillarMaterial;  // sisteki baca/kolon siluetleri

    readonly Queue<Transform> segments = new();
    float nextZ;

    /// Çalışma anı kopyası: bölge renkleri değiştirirken asıl malzeme dosyası bozulmaz.
    public Material Molten => moltenMaterial;

    void Awake()
    {
        if (moltenMaterial)
        {
            moltenMaterial = new Material(moltenMaterial);
            moltenMaterial.EnableKeyword("_EMISSION");
        }
    }

    void Start()
    {
        nextZ = -2f * segmentLength; // kamera karakterin gerisini de görür: yol orada da olsun
        for (int i = 0; i < segmentCount; i++) segments.Enqueue(CreateSegment(i));
    }

    void Update()
    {
        var first = segments.Peek();
        if (player.position.z - first.position.z > segmentLength * 1.5f)
        {
            segments.Dequeue();
            first.position = new Vector3(0, 0, nextZ);
            nextZ += segmentLength;
            segments.Enqueue(first);
        }
    }

    Transform CreateSegment(int index)
    {
        var root = new GameObject($"Segment_{index}").transform;
        root.SetParent(transform);
        root.position = new Vector3(0, 0, nextZ);
        nextZ += segmentLength;

        float width = RunnerPlayer.LaneWidth * 3f;
        var ground = GameObject.CreatePrimitive(PrimitiveType.Cube);
        ground.name = "Ground";
        ground.transform.SetParent(root, false);
        ground.transform.localPosition = new Vector3(0, -0.5f, segmentLength / 2f);
        ground.transform.localScale = new Vector3(width, 1f, segmentLength);
        if (groundMaterial) ground.GetComponent<Renderer>().sharedMaterial = groundMaterial;

        // Yan zemin ve kenar çerçevesi
        Block(root, "Side", new Vector3(0, -0.7f, segmentLength / 2f), new Vector3(60f, 1f, segmentLength), sideMaterial);
        for (int s = -1; s <= 1; s += 2)
            Block(root, "Edge", new Vector3(s * (width / 2f + 0.3f), 0.1f, segmentLength / 2f), new Vector3(0.6f, 0.6f, segmentLength), edgeMaterial);

        // Şerit çizgileri
        for (int s = -1; s <= 1; s += 2)
        {
            var line = GameObject.CreatePrimitive(PrimitiveType.Cube);
            line.name = "LaneLine";
            Destroy(line.GetComponent<Collider>());
            line.transform.SetParent(root, false);
            line.transform.localPosition = new Vector3(s * RunnerPlayer.LaneWidth / 2f, 0.01f, segmentLength / 2f);
            line.transform.localScale = new Vector3(0.08f, 0.02f, segmentLength);
            if (lineMaterial) line.GetComponent<Renderer>().sharedMaterial = lineMaterial;
        }

        // Erimiş metal kanalları (parlak, oyun alanının dışında)
        for (int s = -1; s <= 1; s += 2)
            Block(root, "Molten", new Vector3(s * (width / 2f + 1.5f), -0.18f, segmentLength / 2f), new Vector3(0.9f, 0.05f, segmentLength), moltenMaterial);

        // Sisin içinde yükselen bacalar: uzaktakiler kırmızı siluete dönüşür
        for (int s = -1; s <= 1; s += 2)
        {
            if (Random.value < 0.35f) continue;
            float h = Random.Range(8f, 30f), w = Random.Range(1.5f, 4f);
            var pos = new Vector3(s * Random.Range(9f, 26f), h / 2f - 0.5f, Random.Range(0f, segmentLength));
            Block(root, "Pillar", pos, new Vector3(w, h, w), pillarMaterial);
            if (Random.value < 0.4f) // ağzı közlü baca
                Block(root, "Ember", pos + Vector3.up * (h / 2f), new Vector3(w * 0.8f, 0.4f, w * 0.8f), moltenMaterial);
        }
        return root;
    }

    static void Block(Transform parent, string name, Vector3 pos, Vector3 scale, Material mat)
    {
        var go = GameObject.CreatePrimitive(PrimitiveType.Cube);
        go.name = name;
        Destroy(go.GetComponent<Collider>());
        go.transform.SetParent(parent, false);
        go.transform.localPosition = pos;
        go.transform.localScale = scale;
        if (mat) go.GetComponent<Renderer>().sharedMaterial = mat;
    }
}
