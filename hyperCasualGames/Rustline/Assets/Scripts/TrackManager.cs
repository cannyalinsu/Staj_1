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

    readonly Queue<Transform> segments = new();
    float nextZ;

    void Start()
    {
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
