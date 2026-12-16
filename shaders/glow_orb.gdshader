shader_type canvas_item;
render_mode blend_add;
// Orb energi di tangan saat charging (dan flare muzzle saat firing):
// inti putih-kuning dengan halo oranye, berkedip memakai TIME.
// UV adalah koordinat quad 0..1, jadi pola ini bulat dari tengah.

uniform float intensity : hint_range(0.0, 1.5) = 0.0;
uniform vec3 glow_color : source_color = vec3(1.0, 0.80, 0.25);


void fragment() {
	vec2 centered = (UV - vec2(0.5)) * 2.0;
	float d = length(centered);
	float core = smoothstep(0.55, 0.0, d);
	float halo = smoothstep(1.0, 0.0, d);
	float flicker = 0.85 + 0.30 * sin(TIME * 31.0) * sin(TIME * 23.0);
	vec3 col = mix(glow_color, vec3(1.0, 0.98, 0.90), core)
		* (core * 1.8 + halo * 0.7) * flicker;
	float energy = clamp(core + halo * 0.5, 0.0, 1.0);
	COLOR = vec4(col * intensity, energy * intensity);
}
