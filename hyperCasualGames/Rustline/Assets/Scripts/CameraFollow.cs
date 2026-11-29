using UnityEngine;

// Koşu oyunu kamerası: arkadan ve yukarıdan yumuşak takip.
public class CameraFollow : MonoBehaviour
{
    [SerializeField] Transform target;
    [SerializeField] Vector3 offset = new(0f, 5f, -8f);
    [SerializeField] float lookAhead = 6f;
    [SerializeField] float sideFollow = 0.5f; // şerit değişiminde yarı takip
    [SerializeField] float smooth = 8f;

    void LateUpdate()
    {
        if (!target) return;
        var t = target.position;
        var desired = new Vector3(t.x * sideFollow + offset.x, t.y + offset.y, t.z + offset.z);
        var p = transform.position;
        p.x = Mathf.Lerp(p.x, desired.x, smooth * Time.deltaTime);
        p.y = Mathf.Lerp(p.y, desired.y, smooth * Time.deltaTime);
        p.z = desired.z; // ileri eksende titreme olmasın
        transform.position = p;
        transform.LookAt(new Vector3(t.x * sideFollow, t.y + 1f, t.z + lookAhead));
    }
}
