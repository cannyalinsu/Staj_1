// Kirli retro görünüm: renk ayarı + bölünmüş tonlama + Bayer dither + kısıtlı renk seviyesi + vinyet.
Shader "Hidden/Rustline/RetroDither"
{
    Properties { _MainTex ("", 2D) = "white" {} }
    SubShader
    {
        Cull Off ZWrite Off ZTest Always
        Pass
        {
            CGPROGRAM
            #pragma vertex vert_img
            #pragma fragment frag
            #include "UnityCG.cginc"

            sampler2D _MainTex;
            float4 _MainTex_TexelSize;
            float _Levels, _DitherStrength, _Saturation, _Contrast, _Vignette;
            float4 _Shadow, _Highlight;

            static const float bayer[16] = { 0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5 };

            float4 frag (v2f_img i) : SV_Target
            {
                float3 c = tex2D(_MainTex, i.uv).rgb;
                #if !defined(UNITY_COLORSPACE_GAMMA)
                c = LinearToGammaSpace(c);
                #endif

                float l = dot(c, float3(0.299, 0.587, 0.114));
                c = lerp(l.xxx, c, _Saturation);
                c = (c - 0.5) * _Contrast + 0.5;
                // Gölgeler bordoya, ışıklar kreme kayar.
                c *= lerp(_Shadow.rgb, _Highlight.rgb, saturate(l * 1.4));

                float2 v = i.uv - 0.5;
                c *= saturate(1 - dot(v, v) * _Vignette);

                int2 px = int2(i.uv * _MainTex_TexelSize.zw) % 4;
                float d = (bayer[px.x + px.y * 4] + 0.5) / 16.0 - 0.5;
                c = saturate(c + d * _DitherStrength / _Levels);
                c = floor(c * _Levels + 0.5) / _Levels;

                #if !defined(UNITY_COLORSPACE_GAMMA)
                c = GammaToLinearSpace(c);
                #endif
                return float4(c, 1);
            }
            ENDCG
        }
    }
}
