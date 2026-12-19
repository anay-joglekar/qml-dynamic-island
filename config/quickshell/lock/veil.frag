#version 440
// Unlock veil reveal for lock/Lock.qml: the veil (the lock's blurred, dimmed wallpaper) is
// removed in a soft-edged circle that grows from the top centre (the notch) out to the farthest
// corner, so the desktop opens up from the island instead of fading in everywhere at once.
// progress 0 = fully veiled, 1 = fully revealed.
// Compile: /usr/lib/qt6/bin/qsb --qt6 -o veil.frag.qsb veil.frag
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 origin;     // reveal centre, in 0..1 window coordinates
    float aspect;    // window width / height
    float progress;  // 0..1
    float soft;      // edge softness, as a fraction of the farthest distance
    float curve;     // 1 = radius linear in progress; < 1 front-loads the small radii (an even sweep in area)
};

layout(binding = 1) uniform sampler2D src;

void main() {
    vec2 p = qt_TexCoord0;
    vec2 d2 = (p - origin) * vec2(aspect, 1.0);
    vec2 far = vec2(max(origin.x, 1.0 - origin.x) * aspect, max(origin.y, 1.0 - origin.y));
    float d = length(d2) / length(far);
    float t = pow(progress, curve) * (1.0 + soft);
    float veiled = smoothstep(t - soft, t, d);
    fragColor = texture(src, p) * veiled * qt_Opacity;
}
