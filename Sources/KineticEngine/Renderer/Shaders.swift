import Foundation

enum Shaders {
    static let lineSource: String = """
    #include <metal_stdlib>
    using namespace metal;

    struct LineVertexIn {
        float3 position [[attribute(0)]];
        float3 color    [[attribute(1)]];
    };

    struct LineVertexOut {
        float4 position [[position]];
        float3 color;
    };

    struct LineUniforms {
        float4x4 viewProjection;
    };

    vertex LineVertexOut line_vertex(LineVertexIn in [[stage_in]],
                                     constant LineUniforms& u [[buffer(1)]]) {
        LineVertexOut out;
        out.position = u.viewProjection * float4(in.position, 1.0);
        out.color = in.color;
        return out;
    }

    fragment float4 line_fragment(LineVertexOut in [[stage_in]]) {
        return float4(in.color, 1.0);
    }
    """

    static let source: String = """
    #include <metal_stdlib>
    using namespace metal;

    struct VertexIn {
        float3 position [[attribute(0)]];
        float3 normal   [[attribute(1)]];
    };

    struct VertexOut {
        float4 position [[position]];
        float3 worldNormal;
        float3 worldPos;
    };

    struct Uniforms {
        float4x4 model;
        float4x4 view;
        float4x4 projection;
        float3x3 normalMatrix;
        float3   baseColor;
        float    opacity;
        float3   cameraPos;
        float    isLight;
        float    metallic;
        float    roughness;
        float    _pad2;
        float    _pad3;
    };

    struct ShaderLight {
        int type;
        float intensity;
        float2 _pad0;
        float4 color;
        float4 position; // or direction
    };

    vertex VertexOut vertex_main(VertexIn in [[stage_in]],
                                 constant Uniforms& u [[buffer(1)]]) {
        VertexOut out;
        float4 worldPos = u.model * float4(in.position, 1.0);
        out.worldPos = worldPos.xyz;
        out.position = u.projection * u.view * worldPos;
        out.worldNormal = normalize(u.normalMatrix * in.normal);
        return out;
    }

    fragment float4 fragment_main(VertexOut in [[stage_in]],
                                  constant Uniforms& u [[buffer(1)]],
                                  constant ShaderLight* lights [[buffer(2)]],
                                  constant int& lightCount [[buffer(3)]]) {
        if (u.isLight > 0.5) {
            return float4(u.baseColor, u.opacity);
        }

        float3 N = normalize(in.worldNormal);
        float3 V = normalize(u.cameraPos - in.worldPos);
        float NdotV = max(dot(N, V), 0.001);

        float3 ambient = u.baseColor * 0.08;
        float3 accumulatedLight = ambient;

        int numLights = lightCount;
        ShaderLight localLights[8];
        if (numLights == 0) {
            ShaderLight headlight;
            headlight.type = 0; // directional
            headlight.intensity = 0.8; // gentle headlight
            headlight.color = float4(1.0, 1.0, 1.0, 1.0);
            headlight.position = float4(-V.x, -V.y, -V.z, 0.0);
            localLights[0] = headlight;
            numLights = 1;
        } else {
            for (int i = 0; i < numLights && i < 8; ++i) {
                localLights[i] = lights[i];
            }
        }

        for (int i = 0; i < numLights; ++i) {
            ShaderLight light = localLights[i];
            if (light.intensity <= 0.0) continue;

            float3 L;
            float attenuation = 1.0;

            if (light.type == 0) {
                // Directional Light: light.position contains direction vector (forward axis of the light)
                L = normalize(-light.position.xyz);
            } else {
                // Point Light
                float3 lightToPos = light.position.xyz - in.worldPos;
                float dist = length(lightToPos);
                L = normalize(lightToPos);
                attenuation = 1.0 / (dist * dist + 0.1);
            }

            float3 H = normalize(L + V);
            float NdotL = max(dot(N, L), 0.0);
            
            if (NdotL > 0.0) {
                // GGX Microfacet specular model
                float roughness = max(u.roughness, 0.05);
                float alpha = roughness * roughness;
                float alphaSq = alpha * alpha;
                
                float NdotH = max(dot(N, H), 0.0);
                
                // D Term: GGX Distribution
                float denom = (NdotH * NdotH) * (alphaSq - 1.0) + 1.0;
                float D = alphaSq / (3.14159265 * denom * denom);
                
                // F Term: Schlick
                float3 F0 = mix(float3(0.04), u.baseColor, u.metallic);
                float3 F = F0 + (float3(1.0) - F0) * pow(1.0 - max(dot(H, V), 0.0), 5.0);
                
                // G Term: Schlick-GGX
                float k = (roughness + 1.0) * (roughness + 1.0) / 8.0;
                float g1 = NdotL / (NdotL * (1.0 - k) + k);
                float g2 = NdotV / (NdotV * (1.0 - k) + k);
                float G = g1 * g2;
                
                float3 specNumerator = D * F * G;
                float specDenominator = 4.0 * NdotL * NdotV + 0.001;
                float3 specular = specNumerator / specDenominator;
                
                float3 kS = F;
                float3 kD = (float3(1.0) - kS) * (1.0 - u.metallic);
                
                float3 diffuse = kD * u.baseColor / 3.14159265;
                
                accumulatedLight += (diffuse + specular) * light.color.xyz * light.intensity * NdotL * attenuation;
            }
        }

        // Return raw linear HDR color
        return float4(accumulatedLight, u.opacity);
    }

    struct PostVertexOut {
        float4 position [[position]];
        float2 uv;
    };

    vertex PostVertexOut post_vertex(uint vertexID [[vertex_id]]) {
        PostVertexOut out;
        out.uv = float2((vertexID << 1) & 2, vertexID & 2);
        out.position = float4(out.uv * 2.0 - 1.0, 0.0, 1.0);
        out.uv.y = 1.0 - out.uv.y;
        return out;
    }

    struct PostUniforms {
        float vignetteIntensity;
        float bloomIntensity;
        float bloomThreshold;
        float postProcessEnabled;
        float saturation;
        float contrast;
        float brightness;
        float hasLut;
        float4 lift;
        float4 gamma;
        float4 gain;
        int   overlayMode; // 0: Off, 1: 2.39:1, 2: 1.85:1, 3: 1:1
        float showSafeFrame;
        float viewportWidth;
        float viewportHeight;
    };

    // ACES Filmic Tonemapping approximation
    float3 ACESFilm(float3 x) {
        float a = 2.51f;
        float b = 0.03f;
        float c = 2.43f;
        float d = 0.59f;
        float e = 0.14f;
        return saturate((x * (a * x + b)) / (x * (c * x + d) + e));
    }

    fragment float4 post_fragment(PostVertexOut in [[stage_in]],
                                  constant PostUniforms& u [[buffer(1)]],
                                  texture2d<float> sceneTexture [[texture(0)]],
                                  texture2d<float> bloomTexture [[texture(1)]],
                                  texture3d<float> lutTexture [[texture(2)]]) {
        constexpr sampler textureSampler(filter::linear, address::clamp_to_edge);
        constexpr sampler lutSampler(filter::linear, address::clamp_to_edge);

        float4 rawColor = sceneTexture.sample(textureSampler, in.uv);
        float3 color = rawColor.rgb;

        if (u.postProcessEnabled < 0.5) {
            // Apply simple fallback gamma correction if post FX is disabled
            return float4(pow(saturate(color), float3(1.0/2.2)), rawColor.a);
        }

        // 1) Composite Bloom
        if (u.bloomIntensity > 0.0) {
            float3 bloom = bloomTexture.sample(textureSampler, in.uv).rgb;
            color += bloom * u.bloomIntensity;
        }

        // 2) Color Grading (Lift, Gamma, Gain CDL style)
        color = max(color * u.gain.rgb + u.lift.rgb, 0.0);
        color = pow(color, float3(1.0 / max(u.gamma.rgb, float3(0.01))));

        // Saturation / Contrast / Brightness
        float luma = dot(color, float3(0.2126, 0.7152, 0.0722));
        color = mix(float3(luma), color, u.saturation);
        color = (color - 0.5) * u.contrast + 0.5;
        color += u.brightness - 1.0;
        color = max(color, 0.0);

        // 3) 3D LUT Lookup
        if (u.hasLut > 0.5) {
            color = lutTexture.sample(lutSampler, saturate(color)).rgb;
        }

        // 4) Vignette
        float2 distUV = in.uv * 2.0 - 1.0;
        float vignette = saturate(1.0 - dot(distUV, distUV) * u.vignetteIntensity);
        color *= vignette;

        // 5) Tonemapping & Gamma Correction
        color = ACESFilm(color);
        color = pow(color, float3(1.0 / 2.2));

        // 6) Safe-frame & Aspect ratio overlay guides
        float aspectRatio = u.viewportWidth / max(u.viewportHeight, 1.0);
        
        // Aspect Ratio Crop overlays (0: None, 1: 2.39:1, 2: 1.85:1, 3: 1:1)
        if (u.overlayMode == 1) { // 2.39:1 CinemaScope
            float targetAspect = 2.39;
            if (aspectRatio < targetAspect) {
                float border = (1.0 - (aspectRatio / targetAspect)) * 0.5;
                if (in.uv.y < border || in.uv.y > 1.0 - border) {
                    color = float3(0.0);
                }
            } else {
                float border = (1.0 - (targetAspect / aspectRatio)) * 0.5;
                if (in.uv.x < border || in.uv.x > 1.0 - border) {
                    color = float3(0.0);
                }
            }
        } else if (u.overlayMode == 2) { // 1.85:1 Flat Widescreen
            float targetAspect = 1.85;
            if (aspectRatio < targetAspect) {
                float border = (1.0 - (aspectRatio / targetAspect)) * 0.5;
                if (in.uv.y < border || in.uv.y > 1.0 - border) {
                    color = float3(0.0);
                }
            } else {
                float border = (1.0 - (targetAspect / aspectRatio)) * 0.5;
                if (in.uv.x < border || in.uv.x > 1.0 - border) {
                    color = float3(0.0);
                }
            }
        } else if (u.overlayMode == 3) { // 1:1 Square
            float targetAspect = 1.0;
            if (aspectRatio < targetAspect) {
                float border = (1.0 - (aspectRatio / targetAspect)) * 0.5;
                if (in.uv.y < border || in.uv.y > 1.0 - border) {
                    color = float3(0.0);
                }
            } else {
                float border = (1.0 - (targetAspect / aspectRatio)) * 0.5;
                if (in.uv.x < border || in.uv.x > 1.0 - border) {
                    color = float3(0.0);
                }
            }
        }

        // Safe frame guides (90% safe action, 80% safe title)
        if (u.showSafeFrame > 0.5) {
            float pxX = 1.0 / u.viewportWidth;
            float pxY = 1.0 / u.viewportHeight;

            // 95% Border (Action Safe)
            bool actionX = (abs(in.uv.x - 0.05) < pxX || abs(in.uv.x - 0.95) < pxX) && (in.uv.y >= 0.05 && in.uv.y <= 0.95);
            bool actionY = (abs(in.uv.y - 0.05) < pxY || abs(in.uv.y - 0.95) < pxY) && (in.uv.x >= 0.05 && in.uv.x <= 0.95);
            if (actionX || actionY) {
                color = float3(0.5, 0.5, 0.5); // gray Action Safe line
            }

            // 90% Border (Title Safe)
            bool titleX = (abs(in.uv.x - 0.10) < pxX || abs(in.uv.x - 0.90) < pxX) && (in.uv.y >= 0.10 && in.uv.y <= 0.90);
            bool titleY = (abs(in.uv.y - 0.10) < pxY || abs(in.uv.y - 0.90) < pxY) && (in.uv.x >= 0.10 && in.uv.x <= 0.90);
            if (titleX || titleY) {
                color = float3(0.7, 0.5, 0.1); // orange/amber Title Safe line
            }
        }

        return float4(color, rawColor.a);
    }

    fragment float4 bloom_threshold(PostVertexOut in [[stage_in]],
                                    constant PostUniforms& u [[buffer(1)]],
                                    texture2d<float> sceneTexture [[texture(0)]]) {
        constexpr sampler textureSampler(filter::linear, address::clamp_to_edge);
        float4 color = sceneTexture.sample(textureSampler, in.uv);
        float brightness = dot(color.rgb, float3(0.2126, 0.7152, 0.0722));
        if (brightness > u.bloomThreshold) {
            return float4(color.rgb, 1.0);
        }
        return float4(0.0, 0.0, 0.0, 1.0);
    }

    fragment float4 bloom_blur_h(PostVertexOut in [[stage_in]],
                                 constant PostUniforms& u [[buffer(1)]],
                                 texture2d<float> blurTexture [[texture(0)]]) {
        constexpr sampler textureSampler(filter::linear, address::clamp_to_edge);
        float weights[5] = { 0.227027, 0.1945946, 0.1216216, 0.054054, 0.016216 };
        float2 texOffset = float2(1.5 / max(u.viewportWidth * 0.25, 1.0), 0.0); // 1/4 res step
        
        float3 color = blurTexture.sample(textureSampler, in.uv).rgb * weights[0];
        for (int i = 1; i < 5; ++i) {
            color += blurTexture.sample(textureSampler, in.uv + float2(i, 0.0) * texOffset).rgb * weights[i];
            color += blurTexture.sample(textureSampler, in.uv - float2(i, 0.0) * texOffset).rgb * weights[i];
        }
        return float4(color, 1.0);
    }

    fragment float4 bloom_blur_v(PostVertexOut in [[stage_in]],
                                 constant PostUniforms& u [[buffer(1)]],
                                 texture2d<float> blurTexture [[texture(0)]]) {
        constexpr sampler textureSampler(filter::linear, address::clamp_to_edge);
        float weights[5] = { 0.227027, 0.1945946, 0.1216216, 0.054054, 0.016216 };
        float2 texOffset = float2(0.0, 1.5 / max(u.viewportHeight * 0.25, 1.0)); // 1/4 res step
        
        float3 color = blurTexture.sample(textureSampler, in.uv).rgb * weights[0];
        for (int i = 1; i < 5; ++i) {
            color += blurTexture.sample(textureSampler, in.uv + float2(0.0, i) * texOffset).rgb * weights[i];
            color += blurTexture.sample(textureSampler, in.uv - float2(0.0, i) * texOffset).rgb * weights[i];
        }
        return float4(color, 1.0);
    }
    """
}
