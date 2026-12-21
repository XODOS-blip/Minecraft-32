shader_type spatial;
render_mode cull_back, diffuse_burley;
uniform sampler2D albedo_tex : source_color, filter_nearest;
uniform float wind_strength = 0.012;
uniform float wind_speed = 1.1;
void vertex() {
    float sway = sin(TIME * wind_speed + VERTEX.x * 2.0 + VERTEX.z) * wind_strength;
    VERTEX.x += sway * max(VERTEX.y + 0.5, 0.0);
}
void fragment() {
    vec4 tex = texture(albedo_tex, UV);
    ALBEDO = tex.rgb;
    ALPHA = tex.a;
    ROUGHNESS = 0.9;
}
