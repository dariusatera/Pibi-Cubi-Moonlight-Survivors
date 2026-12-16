shader_type canvas_item;
render_mode blend_add;
// Cincin energi yang mengelilingi orb saat charging (referensi: orb
// plasma dikelilingi ring berputar dengan percikan beterbangan).
// Ring memakai segmen-segmen sudut yang berputar (sinusoidal terhadap
// sudut, jadi tidak ada garis putus di seam), ditambah lonjakan energi
// radial dan semburan balik ke kiri (arah datangnya beam, -X lokal).

uniform float intensity : hint_range(0.0, 1.5) = 0.0;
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


void fragment() {
	vec2 c = (UV - vec2(0.5)) * 2.0; // -1..1, tengah = pusat orb
	float d = length(c);
	float theta = atan(c.y, c.x);

	// Segmen ring berputar: 6 ruas cahaya yang mengalir mengelilingi orb.
	float seg = 0.5 + 0.5 * sin(theta * 6.0 - TIME * 7.0);
	seg = smoothstep(0.25, 0.75, seg);
	float ring = smoothstep(0.10, 0.0, abs(d - 0.62)) * (0.45 + 0.55 * seg);

	// Lonjakan energi radial keluar dari ring.
	float spikes = pow(noise(vec2(theta * 5.0 - TIME * 4.0, d * 3.0 - TIME * 3.0)), 3.0)
		* smoothstep(0.55, 0.95, d) * smoothstep(1.05, 0.70, d);

	// Tetesan cahaya beterbangan di luar ring.
	float drops = smoothstep(0.80, 0.95, noise(c * 6.0 + vec2(-TIME * 2.0, TIME * 1.5)))
		* smoothstep(0.65, 0.95, d) * smoothstep(1.05, 0.80, d);

	// Semburan balik ke kiri orb (ke arah tangan/player).
	float back = pow(noise(vec2(c.x * 2.0 + TIME * 5.0, c.y * 8.0)), 3.0)
		* smoothstep(0.15, -0.85, c.x) * smoothstep(1.0, 0.35, d);

	vec3 col = mix(vec3(1.00, 0.97, 0.90), beam_tint, 0.2) * ring * 1.15
		+ beam_tint * (spikes * 1.4 + drops * 1.6 + back * 1.4);
	float energy = clamp(ring + spikes * 0.7 + drops + back * 0.8, 0.0, 1.0);
	COLOR = vec4(col * intensity, energy * intensity);
}
