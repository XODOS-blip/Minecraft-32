shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never;
uniform vec4 cloud_tint : source_color = vec4(0.96, 0.98, 1.0, 0.94);
uniform float cloud_speed = 0.02;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
    vec2 i = floor(p); vec2 f = fract(p); f = f*f*(3.0-2.0*f);
    return mix(mix(hash(i), hash(i+vec2(1,0)), f.x), mix(hash(i+vec2(0,1)), hash(i+vec2(1,1)), f.x), f.y);
}
void fragment() {
    vec2 uv = UV * 5.0 + vec2(TIME * cloud_speed, TIME * cloud_speed * 0.25);
    float n = noise(uv) * 0.62 + noise(uv * 2.0) * 0.25 + noise(uv * 4.0) * 0.13;
    float alpha = smoothstep(0.43, 0.72, n) * cloud_tint.a;
    ALBEDO = cloud_tint.rgb;
    ALPHA = alpha;
}
