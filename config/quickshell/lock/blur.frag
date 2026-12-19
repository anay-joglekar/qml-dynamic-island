#version 440
// One direction of a gaussian blur of the digit shape, 49 taps over three sigma either side; run across, then down
// (lock/GlassBlur.qml). The result is stored in two channels (red + green / 255): in one 8 bit channel the slopes
// lock/glassclock.frag takes from it came out in steps. Compile: /usr/lib/qt6/bin/qsb --qt6 -o blur.frag.qsb blur.frag
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf { mat4 qt_Matrix; float qt_Opacity; vec2 dir; float sigma; float stored; };
layout(binding = 1) uniform sampler2D src;
void main() {
    float sum = 0.0, norm = 0.0;
    for (int i = -24; i <= 24; i++) {
        float k = float(i) / 8.0;                       // in sigmas
        float w = exp(-0.5 * k * k);
        vec4 s = texture(src, qt_TexCoord0 + dir * k * sigma);
        sum += (stored > 0.5 ? s.r + s.g / 255.0 : s.a) * w;
        norm += w;
    }
    float v = clamp(sum / norm, 0.0, 1.0) * 255.0;
    fragColor = vec4(floor(v) / 255.0, fract(v), 0.0, 1.0);
}
