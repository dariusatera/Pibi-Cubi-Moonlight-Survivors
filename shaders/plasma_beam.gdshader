shader_type canvas_item;
render_mode blend_add;
// Beam plasma kuning ala anime, digambar prosedural pada MeshInstance2D quad.
// UV.x: 0 di sumber (tangan/player) -> 1 di ujung beam.
// UV.y: 0 di tepi atas quad -> 1 di tepi bawah (ny = jarak dari garis tengah).
//
// Lapisan: inti putih-panas, badan kuning, glow oranye luar, percikan
// listrik (arc) acak, flare di sumber dan di ujung. Plasma mengalir
// ke arah ujung dan berkedip memakai TIME, jadi beam selalu bergerak
// walau karakternya diam. Parameter intensity digerakkan script
// (beam.gd) untuk fade-in/out saat tombol ditahan/dilepas.

uniform float intensity : hint_range(0.0, 1.5) = 0.0;
uniform float core_width : hint_range(0.02, 0.4) = 0.102;
uniform float glow_strength : hint_range(0.0, 2.0) = 0.85;
uniform float impact : hint_range(0.0, 1.0) = 0.0; // 1 saat ujung beam menabrak objek (di-set beam.gd)
uniform vec3 beam_tint : source_color = vec3(1.0, 0.82, 0.25); // warna badan beam (kartu warna beam)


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
	vec2 uv = UV;
	float ax = uv.x;
	float ny = (uv.y - 0.5) * 2.0;

	// Pola plasma mengalir ke ujung (fase berkurang seiring TIME naik).
	float n = fbm(vec2(ax * 6.0 - TIME * 6.0, ny * 1.5 + ax * 2.0));
	float n2 = noise(vec2(ax * 14.0 - TIME * 11.0, ny * 4.0));

	// Garis tengah beam bergoyang halus (sedikit saja supaya tidak burik).
	float center = (n - 0.5) * 0.14 * smoothstep(0.0, 0.3, ax);
	float d = abs(ny - center);

	// Lebar berkedip + menirus ke ujung.
	float flicker = 0.85 + 0.30 * sin(TIME * 43.0 + ax * 20.0) * sin(TIME * 29.0);
	float width = mix(core_width * 1.4, core_width * 0.45, ax) * flicker * (0.9 + 0.2 * n2);
	// Mengerucut tajam hanya di 18% terakhir: badan beam tetap penuh
	// panjang, lalu ujungnya lancip seperti tombak (bukan hilang di tengah).
	width *= mix(1.0, 0.15, smoothstep(0.82, 1.0, ax));

	// Lapisan-lapisan beam.
	float core = smoothstep(width, width * 0.25, d);
	float mid = smoothstep(width * 2.6, 0.0, d) * (0.85 + 0.15 * n);
	float glow = smoothstep(width * 5.5, 0.0, d) * 0.35 * glow_strength;

	// Streak energi memanjang searah beam (halus, bukan blob).
	float streak = noise(vec2(ax * 26.0 - TIME * 18.0, ny * 1.2));
	mid *= 0.9 + 0.2 * streak;

	// Filament inti kedua yang berliku melawan arah garis tengah.
	float filament_center = -center * 0.55
		+ (noise(vec2(ax * 18.0 - TIME * 13.0, 3.7)) - 0.5) * 0.16;
	float filament = smoothstep(width * 0.55, 0.0, abs(ny - filament_center))
		* smoothstep(0.12, 0.4, ax);

	// Pulse energi berjalan menuju ujung.
	float pulses = pow(0.5 + 0.5 * sin(ax * 46.0 - TIME * 34.0), 3.0) * 0.18;
	mid *= 1.0 + pulses;

	// Tepi glow bergelombang seperti lidah api, makin liar ke ujung.
	float tongue = noise(vec2(ax * 9.0 - TIME * 7.0, ny * 3.5));
	glow *= mix(1.0, 0.9 + 0.2 * tongue, smoothstep(0.35, 0.9, ax));

	// Percikan listrik di sekitar inti.
	float arc_noise = noise(vec2(ax * 22.0 - TIME * 17.0, ny * 7.0));
	float arc = pow(arc_noise, 3.0) * glow * 2.0 * smoothstep(0.95, 0.45, ax);

	// Flare di sumber dan ujung (jarak dinormalisasi aspek quad 900:160).
	// Flare ujung kecil & memanjang hanya menyala saat menabrak objek;
	// ledakan splat gambarnya ada di node ImpactSplat (impact_splat.gdshader).
	float muzzle = smoothstep(1.2, 0.0, length(vec2(ax * 5.6, ny)));
	float tip = smoothstep(0.7, 0.0, length(vec2((ax - 1.0) * 5.6, ny * 1.6))) * impact;

	// Anti-kotak: semua cahaya difade ke nol jauh sebelum tepi quad
	//(|ny| = 1), supaya batas persegi quad tidak pernah terlihat.
	float borderfade = smoothstep(1.0, 0.70, abs(ny - center));

	// Ujung beam menirus hilang saat bebas; saat menabrak, badan beam
	// penuh sampai titik impact dan flare ujung yang menyala.
	float sourcefade = smoothstep(0.0, 0.06, ax);
	float tipfade = mix(1.0 - smoothstep(0.88, 1.0, ax), 1.0, impact);
	float bodyfade = sourcefade * tipfade;

	vec3 col = mix(vec3(1.00, 0.98, 0.92), beam_tint, 0.25) * core * 2.2
		+ beam_tint * mid * 1.25
		+ beam_tint * glow * 0.8
		+ beam_tint * arc * 0.7
		+ mix(vec3(1.00, 0.95, 0.80), beam_tint, 0.3) * filament * 0.9;
	col = col * bodyfade
		+ beam_tint * (muzzle * 0.35 + tip * 0.5) * sourcefade;
	col *= borderfade;

	float energy = clamp(
		(core + mid * 0.8 + glow + arc + filament * 0.7) * bodyfade
			+ (muzzle * 0.35 + tip * 0.5) * sourcefade,
		0.0, 1.0) * borderfade;
	COLOR = vec4(col * intensity, energy * intensity);
}
