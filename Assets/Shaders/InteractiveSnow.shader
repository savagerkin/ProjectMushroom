Shader "Custom/Snow Interactive" {
    Properties{
        [Header(Main)]
        
        _Noise("Snow Noise", 2D) = "gray" {}
        
        _NoiseScale("Noise Scale", Range(0,2)) = 0.1
        _NoiseWeight("Noise Weight", Range(0,2)) = 0.1
        [HDR]_ShadowColor("Shadow Color", Color) = (0.5,0.5,0.5,1)
 
        [Space]
        [Header(Tesselation)]
        _MaxTessDistance("Max Tessellation Distance", Range(10,100)) = 50
        _Tess("Tessellation", Range(1,500)) = 20
    
        [Space]
        [Header(Snow)]
        [HDR]_Color("Snow Color", Color) = (0.5,0.5,0.5,1)
        [HDR]_PathColorIn("Snow Path Color In", 2D) = "white" {}
        [HDR]_PathColorOut("Snow Path Color Out", Color) = (0.5,0.5,0.7,1)
        _PathBlending("Snow Path Blending", Range(0,3)) = 0.3
        _MainTex("Snow Texture", 2D) = "white" {}
        _SnowHeight("Snow Height", Range(0,2)) = 0.3
        _SnowDepth("Snow Path Depth", Range(-2,2)) = 0.3
        _SnowTextureOpacity("Snow Texture Opacity", Range(0,1)) = 0.3
        _SnowTextureScale("Snow Texture Scale", Range(0,2)) = 0.3
        _Normal("Snow Normal", 2D) = "bump" {}
        _SnowNormalStrength("Snow Normal Strength", Range(0,1)) = 0.3
 
        [Space]
        [Header(Sparkles)]
        _SparkleScale("Sparkle Scale", Range(0,10)) = 10
        _SparkCutoff("Sparkle Cutoff", Range(0,2)) = 0.8
        _SparkleNoise("Sparkle Noise", 2D) = "gray" {}
 
        [Space]
        [Header(Rim)]
        _RimPower("Rim Power", Range(0,20)) = 20
        [HDR]_RimColor("Rim Color Snow", Color) = (0.5,0.5,0.5,1)
    }
    HLSLINCLUDE
 
    // Includes
    #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"
    #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Lighting.hlsl"
    #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Shadows.hlsl"
    #include "SnowTessellation.hlsl"
    
    #pragma vertex TessellationVertexProgram
    #pragma hull hull
    #pragma domain domain
    #pragma require tessellation tessHW
    #pragma instancing_options renderinglayer
    
    // Keywords
    #pragma multi_compile _ _MAIN_LIGHT_SHADOWS _MAIN_LIGHT_SHADOWS_CASCADE _MAIN_LIGHT_SHADOWS_SCREEN
    #pragma multi_compile _ _ADDITIONAL_LIGHT_SHADOWS
    #pragma multi_compile _ _SHADOWS_SOFT
    #pragma multi_compile_fragment _ _LIGHT_LAYERS
    #pragma multi_compile_fog
    #pragma multi_compile_fragment _ _DBUFFER_MRT1 _DBUFFER_MRT2 _DBUFFER_MRT3
 
    ControlPoint TessellationVertexProgram(Attributes2 v)
    {
        ControlPoint p;
        p.vertex = v.vertex;
        p.uv = v.uv;
        p.normal = v.normal;
        p.tangent = v.tangent;
        return p;
    }
    ENDHLSL
 
    SubShader{
        Tags{   "RenderType" = "Opaque"
                "RenderPipeline" = "UniversalPipeline"
                "TerrainCompatible" = "True"
                "SplatCount" = "4" }
 
        Pass{
            Tags { "LightMode" = "UniversalForward" }
 
            HLSLPROGRAM
            #pragma target 4.6
            #pragma fragment frag
            
            // Texture declarations for Unity 6
            TEXTURE2D(_MainTex);
            SAMPLER(sampler_MainTex);
            TEXTURE2D(_SparkleNoise);
            SAMPLER(sampler_SparkleNoise);
            
            // Properties
            float4 _Color, _RimColor;
            float _RimPower;
            float4 _PathColorIn, _PathColorOut;
            float _PathBlending;
            float _SparkleScale, _SparkCutoff;
            float _SnowTextureOpacity, _SnowTextureScale;
            float4 _ShadowColor;
            float _SnowNormalStrength;
            
            half4 frag(Varyings2 IN) : SV_Target{
 
                // Effects RenderTexture Reading
                float2 uv = IN.worldPos.xz - _Position.xz;
                uv /= (_OrthographicCamSize * 2);
                uv += 0.5;
 
                // Effects texture - using Unity 6 texture sampling
                float4 effect = SAMPLE_TEXTURE2D(_GlobalEffectRT, sampler_GlobalEffectRT, uv);
 
                // Mask to prevent bleeding
                effect *= smoothstep(0.99, 0.9, uv.x) * smoothstep(0.99, 0.9, 1 - uv.x);
                effect *= smoothstep(0.99, 0.9, uv.y) * smoothstep(0.99, 0.9, 1 - uv.y);
                
                // Worldspace Snow texture
                float3 snowtexture = SAMPLE_TEXTURE2D(_MainTex, sampler_MainTex, IN.worldPos.xz * _SnowTextureScale).rgb;
 
                // Snow normal
                float3 snownormal = UnpackNormal(SAMPLE_TEXTURE2D(_Normal, sampler_Normal, IN.worldPos.xz * _NoiseScale)).rgb;
                snownormal = snownormal.r * IN.tangent + snownormal.g * IN.bitangent + snownormal.b * IN.normal;
                
                // Lerp between snow color and snow texture
                float3 snowTex = lerp(_Color.rgb, snowtexture * _Color.rgb, _SnowTextureOpacity);
                
                // Lerp the colors using the RT effect path 
                float3 path = lerp(_PathColorOut.rgb * effect.g, _PathColorIn.rgb, saturate(effect.g * _PathBlending));
                float3 mainColors = lerp(snowTex, path, saturate(effect.g));
 
                // Lighting and shadow information
                float shadow = 1.0;
                float4 shadowCoord = TransformWorldToShadowCoord(IN.worldPos);
                
                #if defined(_MAIN_LIGHT_SHADOWS_CASCADE) || defined(_MAIN_LIGHT_SHADOWS)
                    Light mainLight = GetMainLight(shadowCoord);
                    shadow = mainLight.shadowAttenuation;
                #else
                    Light mainLight = GetMainLight();
                #endif
 
                // Extra point lights support
                float3 extraLights = 0;
                int pixelLightCount = GetAdditionalLightsCount();
                for (int j = 0; j < pixelLightCount; ++j) {
                    Light light = GetAdditionalLight(j, IN.worldPos, half4(1, 1, 1, 1));
                    float3 attenuatedLightColor = light.color * (light.distanceAttenuation * light.shadowAttenuation);
                    extraLights += attenuatedLightColor;            
                }
 
                float4 litMainColors = float4(mainColors, 1);
                extraLights *= litMainColors.rgb;
                
                // Add in the sparkles
                float sparklesStatic = SAMPLE_TEXTURE2D(_SparkleNoise, sampler_SparkleNoise, IN.worldPos.xz * _SparkleScale).r;
                float cutoffSparkles = step(_SparkCutoff, sparklesStatic);               
                litMainColors += lerp(cutoffSparkles * 4, 0, saturate(effect.g * 2));
                
                // Add rim light
                half rim = 1.0 - dot(lerp(snownormal, IN.normal, _SnowNormalStrength), normalize(IN.viewDir));
                // No rim inside of the path
                rim = lerp(rim, 0, saturate(effect.g));
                litMainColors += _RimColor * pow(rim, _RimPower);
 
                // Ambient and mainlight colors added
                half4 extraColors;
                extraColors.rgb = litMainColors.rgb * mainLight.color.rgb * (shadow + SampleSH(IN.normal));
                extraColors.a = 1;
                
                // Colored shadows
                float3 coloredShadows = shadow + lerp(_ShadowColor.rgb, 0, shadow);
                litMainColors.rgb = litMainColors.rgb * mainLight.color * coloredShadows;
                
                // Everything together
                float4 final = litMainColors + extraColors + float4(extraLights, 0);
                
                // Add in fog
                final.rgb = MixFog(final.rgb, IN.fogFactor);
                return final;
            }
            ENDHLSL
        }
 
        // Depth only pass
        Pass
        {
            Name "DepthOnly"
            Tags
            {
                "LightMode" = "DepthOnly"
            }
 
            ZWrite On
            ColorMask R
 
            HLSLPROGRAM
            #pragma target 4.6
            #pragma vertex DepthOnlyVertex
            #pragma fragment DepthOnlyFragment
            #pragma shader_feature_local _ALPHATEST_ON
            #pragma multi_compile _ LOD_FADE_CROSSFADE
            #pragma multi_compile_instancing
            #include_with_pragmas "Packages/com.unity.render-pipelines.universal/ShaderLibrary/DOTS.hlsl"
            #include "Packages/com.unity.render-pipelines.universal/Shaders/DepthOnlyPass.hlsl"
            ENDHLSL
        }
 
        // Shadow Casting Pass
        Pass
        {
            Name "ShadowCaster"
            Tags { "LightMode" = "ShadowCaster" }
            ZWrite On
            ZTest LEqual
            ColorMask 0
            
            HLSLPROGRAM
            #pragma target 4.6
            #pragma multi_compile_shadowcaster
            #pragma multi_compile _ LOD_FADE_CROSSFADE
            #pragma multi_compile_vertex _ _CASTING_PUNCTUAL_LIGHT_SHADOW
            #pragma fragment frag
            
            half4 frag(Varyings2 IN) : SV_Target{
                return 0;
            }
            
            ENDHLSL
        }
    }
}