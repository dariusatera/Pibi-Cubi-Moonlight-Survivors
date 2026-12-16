shader_type canvas_item;
render_mode unshaded;
// Focus dimming Sky Smite saat ledakan: pinggir layar diredupkan
// (vignette) sesaat agar ledakan & bloom jadi pusat kontras. amount
// dianimasikan SkySmiteStrike (naik cepat ke ~0.35, turun ke 0).

uniform float amount : hint_range(0.0, 1.0) = 0.0;
uniform float aspect_ratio = 1.7778;


void fragment() {
	vec2 p = (UV - vec2(0.5)) * vec2(aspect_ratio, 1.0);
	float d = length(p);
	float a = smoothstep(0.45, 1.05, d) * amount;
	COLOR = vec4(vec3(0.01, 0.01, 0.03), a);
}
