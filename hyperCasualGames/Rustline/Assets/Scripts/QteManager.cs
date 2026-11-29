using UnityEngine;
using UnityEngine.SceneManagement;

// QTE: yaratık atılır → dokun → yana kaç + ateş et → orta şeride dön.
// Erken dokunuş = kafa (2x hız), geç = gövde (1x), kaçırma = can −1.
public class QteManager : MonoBehaviour
{
    [SerializeField] RunnerPlayer player;
    [SerializeField] Creature creaturePrefab;
    [SerializeField] float firstSpawnZ = 40f;
    [SerializeField] Vector2 spawnGap = new(30f, 50f);
    [SerializeField] float headWindow = 0.45f; // atılışın ilk %45'i kafa
    [SerializeField] float dodgeTime = 0.5f;
    [SerializeField] int maxHealth = 3;

    Creature active;
    float nextSpawnZ;
    float returnAt = -1f;
    int health;
    float runTime;
    string feedback = "";
    float feedbackUntil;
    LineRenderer tracer;
    float tracerUntil;
    bool dead;
    float damageUntil;
    const float DamageFlash = 0.35f;

    void Start()
    {
        health = maxHealth;
        nextSpawnZ = firstSpawnZ;
        tracer = new GameObject("Tracer").AddComponent<LineRenderer>();
        tracer.widthMultiplier = 0.06f;
        tracer.material = new Material(Shader.Find("Sprites/Default"));
        tracer.startColor = tracer.endColor = new Color(1f, 0.7f, 0.2f);
        tracer.enabled = false;
    }

    void Update()
    {
        if (dead) return;
        runTime += Time.deltaTime;

        if (active == null && player.transform.position.z + 60f > nextSpawnZ) Spawn();

        if (active != null && active.Current == Creature.State.Leaping && Tapped())
            Hit(active.Progress <= headWindow);
        else if (active != null && active.Current == Creature.State.Done)
            Miss();

        if (returnAt > 0f && Time.time >= returnAt) { player.SetLane(0); returnAt = -1f; }
        if (tracer.enabled && Time.time > tracerUntil) tracer.enabled = false;
    }

    static bool Tapped() => Input.GetMouseButtonDown(0);

    void Spawn()
    {
        int side = Random.value < 0.5f ? -1 : 1;
        var pos = new Vector3(side * RunnerPlayer.LaneWidth * 1.6f, 0.4f, nextSpawnZ);
        active = Instantiate(creaturePrefab, pos, Quaternion.identity);
        active.gameObject.SetActive(true);
        active.Init(player.transform, side);
        nextSpawnZ += Random.Range(spawnGap.x, spawnGap.y);
    }

    void Hit(bool head)
    {
        // Yaratığın karşı tarafına kaç, ateş et.
        player.SetLane(-active.Side);
        returnAt = Time.time + dodgeTime;
        var target = head ? active.HeadPosition : active.transform.position;
        tracer.SetPosition(0, player.transform.position + Vector3.up * 0.5f);
        tracer.SetPosition(1, target);
        tracer.enabled = true;
        tracerUntil = Time.time + 0.08f;
        var chunkColor = active.GetComponentInChildren<Renderer>().sharedMaterial.color;
        active.Kill();
        active = null;
        if (head) player.Boost(2f, 1.5f);
        Show(head ? "KAFA! x2" : "GÖVDE");

        var feel = GameFeel.I;
        if (feel == null) return;
        feel.MuzzleFlash(player.transform.position + Vector3.up * 0.8f);
        if (head)
        {
            feel.Burst(target, chunkColor, 30, 14);
            feel.SlowMo(0.15f, 0.18f); // kafa: kısa ağır çekim
            feel.Shake(0.25f, 0.2f);
            GameFeel.Vibrate(40);
        }
        else
        {
            feel.Burst(target, chunkColor, 16, 8);
            feel.SlowMo(0.05f, 0.05f); // gövde: anlık donma
            feel.Shake(0.12f, 0.12f);
            GameFeel.Vibrate(20);
        }
    }

    void Miss()
    {
        Destroy(active.gameObject);
        active = null;
        health = Mathf.Max(0, health - 1);
        Show("ISKA  −1");
        damageUntil = Time.unscaledTime + DamageFlash;
        var feel = GameFeel.I;
        if (feel != null) feel.Shake(0.5f, 0.35f);
        GameFeel.Vibrate(120);
        if (health <= 0)
        {
            dead = true;
            player.Running = false;
            Show("ÖLDÜN");
            if (feel != null) feel.SlowMo(0.3f, 0.5f);
            StartCoroutine(RestartAfter(1f));
        }
    }

    // Ağır çekimden etkilenmesin diye gerçek zamanla bekler.
    System.Collections.IEnumerator RestartAfter(float seconds)
    {
        yield return new WaitForSecondsRealtime(seconds);
        SceneManager.LoadScene(SceneManager.GetActiveScene().buildIndex);
    }

    void Show(string text) { feedback = text; feedbackUntil = Time.time + 0.8f; }

    void OnGUI()
    {
        float s = Screen.height / 1000f;
        var style = new GUIStyle(GUI.skin.label) { fontSize = (int)(48 * s), fontStyle = FontStyle.Bold, alignment = TextAnchor.MiddleCenter };
        style.normal.textColor = new Color(0.9f, 0.84f, 0.7f);

        // Hasar alınca kısa kırmızı parlama
        if (Time.unscaledTime < damageUntil)
        {
            GUI.color = new Color(0.6f, 0.05f, 0.03f, 0.45f * (damageUntil - Time.unscaledTime) / DamageFlash);
            GUI.DrawTexture(new Rect(0, 0, Screen.width, Screen.height), Texture2D.whiteTexture);
        }

        for (int i = 0; i < maxHealth; i++)
        {
            GUI.color = i < health ? new Color(0.7f, 0.14f, 0.1f) : new Color(0.22f, 0.12f, 0.11f);
            GUI.DrawTexture(new Rect((20 + i * 70) * s, 20 * s, 60 * s, 18 * s), Texture2D.whiteTexture);
        }
        GUI.color = Color.white;
        GUI.Label(new Rect(0, 10 * s, Screen.width - 20 * s, 60 * s), runTime.ToString("0.0") + " sn",
            new GUIStyle(style) { alignment = TextAnchor.UpperRight, fontSize = (int)(36 * s) });

        if (active != null && active.Current == Creature.State.Leaping)
            GUI.Label(new Rect(0, Screen.height * 0.6f, Screen.width, 80 * s), "DOKUN!", style);
        if (Time.time < feedbackUntil)
            GUI.Label(new Rect(0, Screen.height * 0.3f, Screen.width, 80 * s), feedback, style);
    }
}
