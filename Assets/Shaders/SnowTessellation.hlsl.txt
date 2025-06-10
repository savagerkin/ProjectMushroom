#ifndef TESSELLATION_HLSL_INCLUDED
#define TESSELLATION_HLSL_INCLUDED

#include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"
#include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Shadows.hlsl"
#include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Lighting.hlsl"

#if defined(SHADER_API_D3D11) || defined(SHADER_API_GLES3) || defined(SHADER_API_GLCORE) || defined(SHADER_API_VULKAN) || defined(SHADER_API_METAL) || defined(SHADER_API_PSSL)
    #define UNITY_CAN_COMPILE_TESSELLATION 1
    #define UNITY_domain                 domain
    #define UNITY_partitioning           partitioning
    #define UNITY_outputtopology         outputtopology
    #define UNITY_patchconstantfunc      patchconstantfunc
    #define UNITY_outputcontrolpoints    outputcontrolpoints
#endif

// Shadow Casting Light geometric parameters
float3 _LightDirection;
float3 _LightPosition;

// Tessellation Properties
float _Tess;
float _MaxTessDistance;

// Effect Properties
float3 _Position;
TEXTURE2D(_GlobalEffectRT);
SAMPLER(sampler_GlobalEffectRT);
float _OrthographicCamSize;

// Snow Properties
TEXTURE2D(_Noise);
SAMPLER(sampler_Noise);
TEXTURE2D(_Normal);
SAMPLER(sampler_Normal);
float _NoiseScale;
float _SnowHeight;
float _NoiseWeight;
float _SnowDepth;

struct Varyings2
{       
    float3 worldPos : TEXCOORD1;
    float3 normal : NORMAL;
    float4 vertex : SV_POSITION;
    float2 uv : TEXCOORD0;
    float3 viewDir : TEXCOORD3;
    float fogFactor : TEXCOORD4;
    float3 tangent : TEXCOORD2;
    float3 bitangent : TEXCOORD5;
};

struct TessellationFactors
{
    float edge[3] : SV_TessFactor;
    float inside : SV_InsideTessFactor;
};

struct Attributes2
{
    float4 vertex : POSITION;
    float3 normal : NORMAL;
    float2 uv : TEXCOORD0;    
    float4 tangent : TANGENT;
};

struct ControlPoint
{
    float4 vertex : INTERNALTESSPOS;
    float2 uv : TEXCOORD0;
    float3 normal : NORMAL;   
    float4 tangent : TANGENT;
};

TessellationFactors UnityCalcTriEdgeTessFactors(float3 triVertexFactors)
{
    TessellationFactors tess;
    tess.edge[0] = 0.5 * (triVertexFactors.y + triVertexFactors.z);
    tess.edge[1] = 0.5 * (triVertexFactors.x + triVertexFactors.z);
    tess.edge[2] = 0.5 * (triVertexFactors.x + triVertexFactors.y);
    tess.inside = (triVertexFactors.x + triVertexFactors.y + triVertexFactors.z) / 3.0f;
    return tess;
}

float CalcDistanceTessFactor(float4 vertex, float minDist, float maxDist, float tess)
{
    float3 worldPosition = TransformObjectToWorld(vertex.xyz);
    float dist = distance(worldPosition, GetCameraPositionWS());
    float f = clamp(1.0 - (dist - minDist) / (maxDist - minDist), 0.01, 1.0);
    return (f * tess) + 1;
}

TessellationFactors DistanceBasedTess(float4 v0, float4 v1, float4 v2, float minDist, float maxDist, float tess)
{
    float3 f;
    f.x = CalcDistanceTessFactor(v0, minDist, maxDist, tess);
    f.y = CalcDistanceTessFactor(v1, minDist, maxDist, tess);
    f.z = CalcDistanceTessFactor(v2, minDist, maxDist, tess);
    
    return UnityCalcTriEdgeTessFactors(f);
}

TessellationFactors patchConstantFunction(InputPatch<ControlPoint, 3> patch)
{
    float minDist = 2.0;
    float maxDist = _MaxTessDistance;
    return DistanceBasedTess(patch[0].vertex, patch[1].vertex, patch[2].vertex, minDist, maxDist, _Tess);
}

float4 GetShadowPositionHClip2(Attributes2 input)
{
    float3 positionWS = TransformObjectToWorld(input.vertex.xyz);
    float3 normalWS = TransformObjectToWorldNormal(input.normal);

#if _CASTING_PUNCTUAL_LIGHT_SHADOW
    float3 lightDirectionWS = normalize(_LightPosition - positionWS);
#else
    float3 lightDirectionWS = _LightDirection;
#endif

    float4 positionCS = TransformWorldToHClip(ApplyShadowBias(positionWS, normalWS, lightDirectionWS));
    
#if UNITY_REVERSED_Z
    positionCS.z = min(positionCS.z, UNITY_NEAR_CLIP_VALUE);
#else
    positionCS.z = max(positionCS.z, UNITY_NEAR_CLIP_VALUE);
#endif
    
    return positionCS;
}

[UNITY_domain("tri")]
[UNITY_outputcontrolpoints(3)]
[UNITY_outputtopology("triangle_cw")]
[UNITY_partitioning("fractional_odd")]
[UNITY_patchconstantfunc("patchConstantFunction")]
ControlPoint hull(InputPatch<ControlPoint, 3> patch, uint id : SV_OutputControlPointID)
{
    return patch[id];
}

Varyings2 vert(Attributes2 input)
{
    Varyings2 output;
    
    float3 worldPosition = TransformObjectToWorld(input.vertex.xyz);
    
    // Create local uv
    float2 uv = worldPosition.xz - _Position.xz;
    uv = uv / (_OrthographicCamSize * 2);
    uv += 0.5;
    
    // Effects RenderTexture Reading
    float4 RTEffect = SAMPLE_TEXTURE2D_LOD(_GlobalEffectRT, sampler_GlobalEffectRT, uv, 0);
    
    // Smoothstep to prevent bleeding
    RTEffect *= smoothstep(0.99, 0.9, uv.x) * smoothstep(0.99, 0.9, 1 - uv.x);
    RTEffect *= smoothstep(0.99, 0.9, uv.y) * smoothstep(0.99, 0.9, 1 - uv.y);
    
    // Worldspace noise texture
    float SnowNoise = SAMPLE_TEXTURE2D_LOD(_Noise, sampler_Noise, worldPosition.xz * _NoiseScale, 0).r;

    // Move vertices up where snow is
    float3 normalizedNormal = normalize(TransformObjectToWorldNormal(input.normal));
    input.vertex.xyz += normalizedNormal * saturate((_SnowHeight) + (SnowNoise * _NoiseWeight)) * saturate(1 - (RTEffect.g * _SnowDepth));

    // Transform to clip space
    #ifdef SHADERPASS_SHADOWCASTER
        output.vertex = GetShadowPositionHClip2(input);
    #else
        output.vertex = TransformObjectToHClip(input.vertex.xyz);
    #endif

    // Outputs
    output.worldPos = TransformObjectToWorld(input.vertex.xyz);
    output.viewDir = normalize(GetCameraPositionWS() - output.worldPos);
    output.normal = TransformObjectToWorldNormal(input.normal);
    
    // Output the tangent and bitangent
    output.tangent = TransformObjectToWorldDir(input.tangent.xyz);
    output.bitangent = cross(output.tangent, output.normal) * input.tangent.w;
   
    output.uv = input.uv;
    output.fogFactor = ComputeFogFactor(output.vertex.z);
    
    return output;
}

[UNITY_domain("tri")]
Varyings2 domain(TessellationFactors factors, OutputPatch<ControlPoint, 3> patch, float3 barycentricCoordinates : SV_DomainLocation)
{
    Attributes2 v;
    
    #define Interpolate(fieldName) v.fieldName = \
        patch[0].fieldName * barycentricCoordinates.x + \
        patch[1].fieldName * barycentricCoordinates.y + \
        patch[2].fieldName * barycentricCoordinates.z;

    Interpolate(vertex)
    Interpolate(uv)
    Interpolate(normal)
    Interpolate(tangent)
    
    return vert(v);
}

#endif // TESSELLATION_HLSL_INCLUDED