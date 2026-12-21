shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
uniform vec4 water_tint : source_color = vec4(0.10, 0.42, 0.76, 0.78);
uniform float wave_scale = 5.0;
uniform float wave_speed = 0.7;
void fragment() {
    vec2 uv = UV * wave_scale;
    float wave_a = sin(uv.x * 2.1 + TIME * wave_speed) * 0.035;
    float wave_b = cos(uv.y * 1.7 - TIME * wave_speed * 0.8) * 0.03;
    float ripple = sin((uv.x + uv.y) * 4.0 + TIME * 1.5) * 0.018;
    ALBEDO = water_tint.rgb + vec3(0.025, 0.055, 0.075) * (wave_a + wave_b + ripple + 0.12);
    ALPHA = water_tint.a;
    ROUGHNESS = 0.12;
    METALLIC = 0.08;
    SPECULAR = 0.9;
}
