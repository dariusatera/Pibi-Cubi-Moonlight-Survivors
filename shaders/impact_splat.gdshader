shader_type canvas_item;
render_mode blend_add;
// Ledakan impact saat ujung beam menabrak objek, seperti splat plasma
// di referensi: blob inti putih panas dengan tepi tidak beraturan
// (noise mendidih), percikan/cairan energi beterbangan di sekitarnya,
// dan semburan balik ke arah datangnya beam (kiri, -X lokal).
// UV.x: 0 di kiri quad -> 1 di kanan; titik tabrak di tengah quad.

uniform float intensity : hint_range(0.0, 1.5) = 0.0;
uniform float seed = 0.37;
uniform vec3 beam_tint : source_color = vec3(1.0, 0.82, 0.25); // warna kartu beam


float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x),
		f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float amp = 0.55;
	for (int i = 0; i < 3; i++) {
		v += amp * noise(p);
		p *= 2.13;
		amp *= 0.5;
	}
	return v;
}


void fragment() {
	vec2 c = (UV - vec2(0.5)) * 2.0; // -1..1, tengah = titik tabrak
	float d = length(c);

	// Tepi blob digelapkan noise yang mendidih -> siluet splat acak.
	float n = fbm(c * 3.0 + vec2(seed * 17.0 - TIME * 1.4, seed * 9.0 + TIME * 1.1));
	float distorted = d + (n - 0.5) * 0.32;

	float core = smoothstep(0.55, 0.08, distorted);
	float mid = smoothstep(0.90, 0.20, distorted);
	float halo = smoothstep(1.05, 0.35, distorted) * 0.5;

	// Tetesan energi terlepas di sekitar blob utama.
	float drop_noise = noise(c * 7.0 + vec2(seed * 31.0 + TIME * 2.0, -TIME * 1.5));
	float droplets = smoothstep(0.86, 0.97, drop_noise)
		* smoothstep(1.05, 0.70, d) * smoothstep(0.45, 0.75, d);

	// Semburan balik: streak memanjang ke kiri (arah datang beam).
	float streak = noise(vec2(c.x * 2.0 - TIME * 6.0 + seed * 13.0, c.y * 9.0));
	float backspray = pow(streak, 3.0)
		* smoothstep(0.25, -0.85, c.x) * smoothstep(1.0, 0.35, d);

	vec3 col = mix(vec3(1.00, 0.99, 0.95), beam_tint, 0.2) * core * 2.0
		+ beam_tint * mid * 1.35
		+ beam_tint * halo * 0.8
		+ beam_tint * (droplets * 1.1 + backspray * 0.9);

	float energy = clamp(core + mid * 0.7 + halo * 0.6 + droplets + backspray, 0.0, 1.0);
	COLOR = vec4(col * intensity, energy * intensity);
}
