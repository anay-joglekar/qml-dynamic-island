#version 440
// Liquid-glass digits for lock/Clock.qml: a flat clear top with a rounded bevel. The bevel bends what is behind it
// (strongest at the very edge, split a little by colour). A hairline runs round every edge, holes and inner corners
// included, brightest on the side facing the light and again on the far side; the body lifts and saturates the backdrop
// instead of painting it white.
// `mask` is the crisp digits, `bevel` the same blurred a little (the edge profile, from lock/blur.frag), `soft` blurred
// much more (the shadow), `fine` barely at all (the hairline's falloff) and `backdrop` the wallpaper under the clock box.
// A running shell keeps a compiled shader by its file name: after changing this one, restart the shell to see it.
// Compile: /usr/lib/qt6/bin/qsb --qt6 -o glassclock.frag.qsb glassclock.frag
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix; float qt_Opacity; vec2 texel;
    float bend; float dispersion; float tint; float lift; float saturation; float rim; float shadow; float sigma;
};
layout(binding = 1) uniform sampler2D mask;
layout(binding = 2) uniform sampler2D bevel;
layout(binding = 3) uniform sampler2D soft;
layout(binding = 4) uniform sampler2D backdrop;
layout(binding = 5) uniform sampler2D fine;
float hgt(vec2 p) { vec4 s = texture(bevel, p); return s.r + s.g / 255.0; }
// The hairline: 1 on the outermost px of the shape, falling off smoothly inward. The crisp part is the shape against
// itself shrunk by 0.9 px, so it has the same width on straight runs, curves, holes and sharp inner corners; the falloff
// comes from the barely blurred shape. Both are relative to `a`, so a half faded digit has no line across its middle
float hairline(vec2 uv, float a) {
    float least = a;
    for (int i = 0; i < 24; i++) {
        float w = float(i) * 0.261799;
        least = min(least, texture(mask, uv + vec2(cos(w), sin(w)) * texel * 0.9).a);
    }
    vec4 s = texture(fine, uv);
    float am = max(a, 0.001);
    float core = clamp((a - least) / am, 0.0, 1.0);
    float tail = clamp((a - (s.r + s.g / 255.0)) * 1.6 / am, 0.0, 1.0);
    return max(core * 0.9, tail);
}
void main() {
    vec2 uv = qt_TexCoord0;
    float a = texture(mask, uv).a;
    float v = hgt(uv);
    // 0 at the edge of the shape, 1 where the bevel has levelled off
    float t = clamp((v - 0.5) / 0.46, 0.0, 1.0);
    float edge = pow(1.0 - t, 2.0);
    vec2 g = vec2(hgt(uv + vec2(texel.x, 0.0)) - hgt(uv - vec2(texel.x, 0.0)), hgt(uv + vec2(0.0, texel.y)) - hgt(uv - vec2(0.0, texel.y)));
    vec2 nin = g / max(length(g), 1e-6);                // points into the shape
    // 1 on a straight edge, falling to 0 where the slopes from two edges meet: the bending fades there, with no crease
    float steep = clamp(length(g) * 0.5 * sigma * 2.5066, 0.0, 1.0);
    vec2 off = -nin * edge * smoothstep(0.03, 0.5, steep) * bend * texel;     // the bevel pulls in what lies just outside it
    vec3 sharp;
    sharp.r = texture(backdrop, uv + off * (1.0 + dispersion)).r;
    sharp.g = texture(backdrop, uv + off).g;
    sharp.b = texture(backdrop, uv + off * (1.0 - dispersion)).b;
    vec3 body = sharp;
    float l = dot(body, vec3(0.299, 0.587, 0.114));
    body = mix(vec3(l), body, saturation);
    body = body * (1.0 + lift) + lift * 0.35;
    body = mix(body, vec3(1.0), tint * (0.8 + 0.4 * (1.0 - uv.y)));
    // light from the top-left; the far side answers with a weaker reflection
    vec2 L = normalize(vec2(-0.55, -0.83));
    float facing = dot(-nin, L);
    float lit = pow(max(facing, 0.0), 1.5) + 0.65 * pow(max(-facing, 0.0), 2.0);
    body = mix(body, vec3(1.0), clamp(rim * hairline(uv, a) * (0.40 + 0.95 * lit), 0.0, 1.0));
    // a soft glow all round the bevel (so a digit over something dark still has volume), more on the lit side, and a
    // little depth just inside the far one
    body += vec3(1.0) * edge * (0.08 + 0.15 * max(facing, 0.0) + 0.05 * max(-facing, 0.0));
    body *= 1.0 - 0.16 * (1.0 - t) * t * 4.0 * max(-facing, 0.0);
    vec4 s = texture(soft, uv - vec2(0.0, 7.0) * texel);
    float sh = (s.r + s.g / 255.0) * shadow * (1.0 - a);
    fragColor = (vec4(clamp(body, 0.0, 1.0), 1.0) * a + vec4(0.0, 0.0, 0.0, sh)) * qt_Opacity;
}
