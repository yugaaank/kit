#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 itemSize;
    vec2 glassSize;
    vec2 srcSize;
    vec2 srcOffset;
    float pad;
    float radius;
    float bezel;
    float thickness;
    float dispersion;
    float blurPx;
    float tintMix;
    float saturation;
    float dark;
    float debug;
    float rim;
    float grain;
    float magnify;
    float shadowAmt;
    float rimTint;
    float ringW;
    float flatMode;
    float splay;
};

layout(binding = 1) uniform sampler2D src;

const vec3  rimCol       = vec3(0.98, 0.99, 1.0);
const vec2  defaultLight = vec2(-0.70710678, -0.70710678);
const float glassEta     = 1.0 / 1.52;
const float opticalScale = 1.35;

float liquidHash(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

float roundBox(vec2 p, vec2 b, float r) {
    vec2 q = abs(p) - b + vec2(r);
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

float smax(float a, float b, float k) {
    float h = clamp(0.5 + 0.5 * (a - b) / k, 0.0, 1.0);
    return mix(b, a, h) + k * h * (1.0 - h);
}

vec4 sampleSrc(vec2 posPx, vec2 invSrc, float lod) {
    vec4 s = textureLod(src, clamp((posPx + srcOffset) * invSrc, 0.001, 0.999), lod);
    return vec4(s.a > 0.001 ? s.rgb / s.a : vec3(0.0), s.a);
}

void main() {
    vec2 px = qt_TexCoord0 * itemSize;
    vec2 center = vec2(pad) + glassSize * 0.5;
    vec2 q = px - center;
    vec2 hs = glassSize * 0.5;
    float r = min(radius, min(hs.x, hs.y));

    float sd = roundBox(q, hs, r);
    float sds = roundBox(q - vec2(0.0, 3.0), hs, r);
    float shadow = 0.30 * shadowAmt * (1.0 - smoothstep(-2.0, 9.0, sds));

    if (sd > 1.0) {
        fragColor = vec4(0.0, 0.0, 0.0, flatMode > 0.5 ? 0.0 : shadow) * qt_Opacity;
        return;
    }

    float cov = clamp(0.5 - sd, 0.0, 1.0);
    vec2 invSrc = 1.0 / max(srcSize, vec2(1.0));

    if (debug > 0.5) {
        vec4 s = sampleSrc(px, invSrc, 0.0);
        vec3 dbg = s.a < 0.01 ? vec3(1.0, 0.0, 1.0) : s.rgb;
        fragColor = vec4(dbg * cov, cov) * qt_Opacity;
        return;
    }

    // Smooth-max interior blending prevents a hard miter crease along straight-edge diagonals.
    vec2 sgn = vec2(q.x >= 0.0 ? 1.0 : -1.0, q.y >= 0.0 ? 1.0 : -1.0);
    vec2 d = abs(q) - hs + vec2(r);
    float k = clamp(bezel * 0.4, 4.0, 12.0);
    float sdSmooth = length(max(d, 0.0)) + min(smax(d.x, d.y, k), 0.0) - r;

    vec2 g;
    if (d.x > 0.0 && d.y > 0.0) {
        g = normalize(d) * sgn;
    } else {
        float h = clamp(0.5 + 0.5 * (d.x - d.y) / k, 0.0, 1.0);
        g = normalize(vec2(h, 1.0 - h)) * sgn;
    }

    float distSharp = max(-sd, 0.0);
    float distSmooth = max(-sdSmooth, 0.0);
    float bz = max(bezel, 1.0);
    float u = clamp(distSmooth / bz, 0.0, 1.0);
    float om = 1.0 - u;

    // C2-continuous circular lens dome slope + crown glass IOR 1.52.
    float slope = min((om * sqrt(om)) / sqrt(max(u * (2.0 - u), 1e-4)), 4.0);
    vec3 n = normalize(vec3(g * slope, 1.0));
    vec3 rd = refract(vec3(0.0, 0.0, -1.0), n, glassEta);
    vec2 refrOff = flatMode > 0.5 ? vec2(0.0) : (rd.xy / max(-rd.z, 0.30)) * thickness * opticalScale;
    vec2 magOff = flatMode > 0.5 ? vec2(0.0) : vec2(0.0, -q.y * clamp(magnify * 1.5, -0.5, 0.5));
    vec2 basePx = px + magOff;

    float lod = blurPx <= 0.01 ? 0.0 : clamp(log2(max(blurPx * 0.5 + 1.0, 1.0)), 0.0, 6.0);
    float disperse = flatMode > 0.5 ? 0.0 : clamp(dispersion, 0.0, 0.5);

    vec3 refracted;
    float aBase;
    if (disperse <= 1e-3 || dot(refrOff, refrOff) < 0.25) {
        vec4 s = sampleSrc(basePx + refrOff, invSrc, lod);
        refracted = s.rgb;
        aBase = s.a;
    } else {
        // 5-tap energy-conserving spectral dispersion (blue refracts more than red).
        vec3 s0 = sampleSrc(basePx + refrOff * (1.0 - disperse), invSrc, lod).rgb;
        vec3 s1 = sampleSrc(basePx + refrOff * (1.0 - 0.5 * disperse), invSrc, lod).rgb;
        vec4 s2 = sampleSrc(basePx + refrOff, invSrc, lod);
        vec3 s3 = sampleSrc(basePx + refrOff * (1.0 + 0.5 * disperse), invSrc, lod).rgb;
        vec3 s4 = sampleSrc(basePx + refrOff * (1.0 + disperse), invSrc, lod).rgb;
        refracted = vec3(
            0.50 * (s0.r + s1.r),
            0.25 * s1.g + 0.50 * s2.g + 0.25 * s3.g,
            0.50 * (s3.b + s4.b)
        );
        aBase = s2.a;
    }

    float darkAmt = clamp(dark, 0.0, 1.0);
    if (aBase < 0.01) {
        aBase = 0.90;
        refracted = mix(vec3(0.969, 0.969, 0.980), vec3(0.090, 0.090, 0.102), darkAmt);
    }
    if (flatMode > 0.5) {
        aBase = 1.0;
    }

    float luma = dot(refracted, vec3(0.2126, 0.7152, 0.0722));
    vec3 vivid = mix(vec3(luma), refracted, saturation);
    vec3 tintCol = mix(vec3(0.969, 0.969, 0.976), vec3(0.090, 0.090, 0.102), darkAmt);
    float contrast = mix(1.0 - luma, luma, darkAmt);
    float tintGate = smoothstep(0.0, 0.05, tintMix);
    float effTint = clamp(tintMix + 0.06 * contrast * tintGate, 0.0, 0.90);
    vec3 col = mix(vivid, tintCol, effTint);
    col += mix(0.025, 0.0, darkAmt) * tintGate;

    if (flatMode <= 0.5) {
        // Dual-lobe specular + 360-degree Fresnel rim.
        float sp = clamp(splay, 0.0, 1.0);
        float lDot = dot(g, defaultLight);
        float primary = pow(max(lDot, 0.0), mix(4.2, 1.3, sp));
        float opposed = pow(max(-lDot, 0.0), mix(4.8, 1.6, sp)) * mix(0.55, 0.78, sp);
        float dirSpec = primary + opposed;

        float outerEdge = 1.0 - smoothstep(0.0, 1.1, distSharp);
        float sideDark = outerEdge * (1.0 - clamp(dirSpec, 0.0, 1.0) * 0.75) * mix(0.22, 0.38, darkAmt);
        col *= 1.0 - sideDark;

        float fresnel = pow(1.0 - clamp(n.z, 0.0, 1.0), mix(2.6, 1.7, sp));
        float hairline = smoothstep(0.0, 0.55, distSharp) * (1.0 - smoothstep(0.85, 2.15, distSharp));
        float splayDecay = mix(2.2, max(bz * 0.42, 6.0), sp);
        float bevelSplay = exp(-max(distSharp - 0.5, 0.0) / splayDecay) * fresnel;
        float rimMask = hairline * (mix(0.10, 0.22, sp) + dirSpec * 0.68) + bevelSplay * (0.06 + dirSpec * mix(0.08, 0.55, sp));

        float rimHeadroom = mix(1.0, 0.65, smoothstep(0.72, 0.98, luma));
        vec3 spillRim = mix(rimCol, clamp(vivid * 1.45 + 0.22, 0.0, 1.0), 0.34 * mix(0.65, 1.0, clamp(rimTint, 0.0, 1.0)));
        float rimAmt = clamp(rimMask * clamp(rim, 0.0, 2.0) * rimHeadroom, 0.0, 0.90);
        col = mix(col, spillRim, rimAmt * 0.40) + spillRim * (rimAmt * 0.60) * (1.0 - col * 0.40);
    }

    float rw = abs(ringW);
    if (rw > 0.001) {
        float ringMask = 1.0 - smoothstep(max(rw - 0.8, 0.0), rw + 0.5, distSharp);
        float dirFade = ringW < 0.0 ? (1.0 - smoothstep(0.25, 0.95, abs(g.x - g.y) * 0.7071)) : 1.0;
        vec3 ringCol = mix(vec3(0.95), vec3(1.0), darkAmt);
        col += ringCol * ringMask * dirFade * 0.22;
    }

    col += (liquidHash(gl_FragCoord.xy) + liquidHash(gl_FragCoord.xy * 1.7 + 17.0) - 1.0) * grain;
    col = clamp(col, 0.0, 1.0);
    float aGlass = cov * aBase;
    float a = flatMode > 0.5 ? cov : aGlass + shadow * (1.0 - aGlass);
    fragColor = vec4(col * aGlass, a) * qt_Opacity;
}
