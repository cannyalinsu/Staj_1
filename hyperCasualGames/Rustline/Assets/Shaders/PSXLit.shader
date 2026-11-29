// Standard ışıklandırma + PS1 tarzı köşe titremesi (vertex snapping).
// Köşeler ekranda kaba bir ızgaraya yapıştırılır; ızgara boyutunu RetroCamera global _PSXSnap ile verir (0 = kapalı).
// Özellik adları Standard ile aynı: malzemeyi bu shader'a geçirince renk/parlama korunur.
Shader "Rustline/PSXLit"
{
    Properties
    {
        _Color ("Renk", Color) = (1,1,1,1)
        _MainTex ("Doku", 2D) = "white" {}
        _Glossiness ("Parlaklık", Range(0,1)) = 0.5
        _Metallic ("Metalik", Range(0,1)) = 0
        [HDR] _EmissionColor ("Işıma", Color) = (0,0,0,1)
        _Jitter ("Titreme (zemine yapışık yüzeylerde 0)", Range(0,1)) = 1
    }
    SubShader
    {
        Tags { "RenderType"="Opaque" }
        LOD 200

        CGPROGRAM
        #pragma surface surf Standard fullforwardshadows vertex:vert
        #pragma target 3.0

        sampler2D _MainTex;
        fixed4 _Color;
        half _Glossiness, _Metallic, _Jitter;
        half4 _EmissionColor;
        float4 _PSXSnap; // xy: NDC ızgara yarı-çözünürlüğü (global)

        struct Input { float2 uv_MainTex; };

        void vert(inout appdata_full v)
        {
            if (_PSXSnap.x <= 0 || _Jitter <= 0) return;
            float4 view = float4(UnityObjectToViewPos(v.vertex.xyz), 1);
            float4 clip = mul(UNITY_MATRIX_P, view);
            if (clip.w <= 0.0001) return;

            float2 ndc = clip.xy / clip.w;
            float2 snapped = round(ndc * _PSXSnap.xy) / _PSXSnap.xy;
            clip.xy = lerp(ndc, snapped, _Jitter) * clip.w;

            // Aynı derinlikte kalarak görüş uzayına geri çöz.
            view.xy = (clip.xy - UNITY_MATRIX_P._m02_m12 * view.z - UNITY_MATRIX_P._m03_m13)
                    / float2(UNITY_MATRIX_P._m00, UNITY_MATRIX_P._m11);
            float3 world = mul(UNITY_MATRIX_I_V, view).xyz;
            v.vertex.xyz = mul(unity_WorldToObject, float4(world, 1)).xyz;
        }

        void surf(Input IN, inout SurfaceOutputStandard o)
        {
            fixed4 c = tex2D(_MainTex, IN.uv_MainTex) * _Color;
            o.Albedo = c.rgb;
            o.Metallic = _Metallic;
            o.Smoothness = _Glossiness;
            o.Emission = _EmissionColor.rgb;
            o.Alpha = c.a;
        }
        ENDCG
    }
    FallBack "Diffuse"
}
