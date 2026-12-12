#version 440

// Raster style (Lilith session): a full-colour app icon redrawn in the one-hue palette, as on the
// reference, where every glyph and picture is ink of a single hue. Luminance picks a place on
// the deep -> secondary -> accent ramp (the ASCII wallpaper's), quantised to a few steps for the
// raster look; alpha is kept, so the silhouette and antialiasing stay the icon's own.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 deep;
    vec4 mid;
    vec4 accent;
    float levels;      // luminance steps; 0 = continuous
};

layout(binding = 1) uniform sampler2D source;

void main() {
    vec4 c = texture(source, qt_TexCoord0);
    if (c.a <= 0.0) {
        fragColor = vec4(0.0);
        return;
    }
    // The layer is premultiplied; luminance is of the colour, not of its coverage.
    float l = dot(c.rgb / c.a, vec3(0.2126, 0.7152, 0.0722));
    if (levels > 0.0)
        l = floor(l * levels + 0.5) / levels;
    vec3 ink = l < 0.5 ? mix(deep.rgb, mid.rgb, l * 2.0) : mix(mid.rgb, accent.rgb, l * 2.0 - 1.0);
    fragColor = vec4(ink * c.a, c.a) * qt_Opacity;
}
