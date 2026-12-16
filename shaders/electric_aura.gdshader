shader_type canvas_item;
render_mode blend_add, unshaded;
// Aura listrik Static Field: cincin luar ganda bersegmen + sambaran petir
// bercabang dari pusat ke cincin + percikan listrik di lantai. Dipakai
// pada ColorRect di StaticFieldSkill (di kaki player); induk Node2D-nya
// berskala (1, 0.78) supaya lingkarannya oval mengikuti lantai top-down
// 3/4 (perspektif ditangani node, shader tetap lingkaran di UV).
// Output HDR (bolt sampai ~intensity 3.8) supaya bloom menyala; tepi UV
// di-fade agar batas kotak ColorRect tidak terlihat.

uniform float ring_radius : hint_range(0.1, 1.0) = 0.78; // radius cincin dalam satuan p (-1..1), di-set skill dari stat radius
uniform float intensity : hint_range(0.0, 8.0) = 3.8; // skala HDR utama (petir)
uniform vec3 bolt_color = vec3(0.1, 0.45, 1.0); // biru elektrik pendaran petir (dominan)
uniform vec3 ring_color = vec3(0.1, 0.45, 1.0); // biru elektrik cincin


float hash12(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}


// Noise nilai 1D untuk jalur petir; seed menggeser pola per sambaran.
float noise1(float x, float seed) {
	float i = floor(x);
	float f = fract(x);
	float u = f * f * (3.0 - 2.0 * f);
	float a = hash12(vec2(i, seed));
	float b = hash12(vec2(i + 1.0, seed));
	return mix(a, b, u);
}

float fbm1(float x, float seed) {
	float v = 0.0;
	float amp = 0.55;
	for (int o = 0; o < 3; o++) {
		v += amp * noise1(x + float(o) * 17.31, seed + float(o) * 3.7);
		x *= 2.13;
		amp *= 0.5;
	}
	return v; // rata-rata ~0.52
}


void fragment() {
	// p: -1..1 melintasi rect (0 di pusat karakter, 1 di tepi rect).
	vec2 p = (UV - vec2(0.5)) * 2.0;
	float r = length(p);
	float ang = atan(p.y, p.x);
	float t = clamp(r / max(ring_radius, 0.001), 0.0, 1.2); // 0 pusat -> 1 di cincin

	// Fade tepi UV: tidak ada batas kotak ColorRect yang terlihat.
	float edge = 1.0 - smoothstep(0.88, 1.02, r);

	// --- Cincin luar ganda bersegmen berputar ---
	float seg1 = 0.45 + 0.55 * pow(0.5 + 0.5 * sin(ang * 9.0 - TIME * 2.4), 2.0);
	float seg2 = 0.45 + 0.55 * pow(0.5 + 0.5 * sin(ang * 13.0 + TIME * 3.1), 2.0);
	float ring1 = 1.0 - smoothstep(0.001, 0.007, abs(r - ring_radius));
	float ring2 = 1.0 - smoothstep(0.0008, 0.0045, abs(r - ring_radius * 0.93));
	// Halo cincin lebar: bloom shader-side di kedua sisi garis cincin
	// (biru elektrik luminansinya rendah sehingga lolos dari threshold
	// bloom layar/env; halo digambar eksplisit di sini).
	float ring_halo = exp(-pow((r - ring_radius) / 0.07, 2.0));

	// --- Sambaran petir bercabang: 5 petir dari pusat ke cincin luar ---
	// Tiap petir berganti arah & aktif/tidak pada langkah waktu sendiri
	// (~9 Hz), jalur bergerigi dari FBM 1D, menipis ke ujung. Cabang
	// menyimpang mulai t=0.45 menyertai tiap petir utama.
	float bolt_core_sum = 0.0;
	float bolt_glow_sum = 0.0;
	for (int i = 0; i < 5; i++) {
		float fi = float(i);
		float step_id = floor(TIME * 9.0 + fi * 19.73);
		float h_dir = hash12(vec2(step_id * 0.371, fi * 7.13 + 1.0));
		float h_on = hash12(vec2(step_id * 0.913, fi * 3.71 + 2.0));
		float on = smoothstep(0.35, 0.75, h_on)
			* (0.75 + 0.25 * sin(TIME * 47.0 + fi * 13.0));
		float wob_seed = h_dir * 37.0 + fi * 11.0;
		float base_ang = h_dir * 6.28318;
		float wob = (fbm1(t * 6.5 + wob_seed, wob_seed) - 0.52) * 1.25 * t;
		float ang_c = base_ang + wob;
		float dth = abs(atan(sin(ang - ang_c), cos(ang - ang_c)));
		float lat = dth * max(r, 0.06);
		float env = smoothstep(0.02, 0.18, t) * (1.0 - smoothstep(0.82, 1.0, t));
		float core_w = mix(0.0045, 0.0022, clamp(t, 0.0, 1.0));
		bolt_core_sum += exp(-pow(lat / core_w, 2.0)) * env * on;
		bolt_glow_sum += exp(-pow(lat / 0.024, 2.0)) * env * on;
		// Cabang utama: menyimpang dari t=0.45
		float br_ang = base_ang + 0.55
			+ (fbm1(t * 7.0 + wob_seed * 1.7, wob_seed + 5.0) - 0.52) * 0.9 * t;
		float dth2 = abs(atan(sin(ang - br_ang), cos(ang - br_ang)));
		float lat2 = dth2 * max(r, 0.06);
		float benv = smoothstep(0.45, 0.62, t) * (1.0 - smoothstep(0.8, 1.0, t));
		bolt_core_sum += exp(-pow(lat2 / 0.003, 2.0)) * benv * on * 0.8;
		bolt_glow_sum += exp(-pow(lat2 / 0.018, 2.0)) * benv * on * 0.8;
		// Cabang kedua: sisi berlawanan, mulai lebih jauh (t=0.55)
		float br2_ang = base_ang - 0.48
			+ (fbm1(t * 8.0 + wob_seed * 2.3, wob_seed + 9.0) - 0.52) * 0.9 * t;
		float dth3 = abs(atan(sin(ang - br2_ang), cos(ang - br2_ang)));
		float lat3 = dth3 * max(r, 0.06);
		float benv2 = smoothstep(0.55, 0.70, t) * (1.0 - smoothstep(0.85, 1.0, t));
		bolt_core_sum += exp(-pow(lat3 / 0.0025, 2.0)) * benv2 * on * 0.65;
		bolt_glow_sum += exp(-pow(lat3 / 0.015, 2.0)) * benv2 * on * 0.65;
	}

	// --- Percikan listrik di lantai (dalam lingkaran) ---
	vec2 pg = p * 15.0;
	vec2 cell = floor(pg);
	vec2 cf = fract(pg);
	float cell_h = hash12(cell);
	float twinkle = 0.5 + 0.5 * sin(TIME * (6.0 + cell_h * 10.0) + cell_h * 61.0);
	float spark_on = smoothstep(0.90, 0.99, cell_h) * twinkle;
	vec2 spark_off = (vec2(hash12(cell + 11.3), hash12(cell + 5.7)) - 0.5) * 0.7;
	float spark_d = length(cf - 0.5 - spark_off);
	float spark = (1.0 - smoothstep(0.0, 0.10, spark_d)) * spark_on;
	spark *= 1.0 - smoothstep(ring_radius * 0.90, ring_radius, r);

	// --- Inti cahaya lembut di tengah ---
	float core_glow = exp(-pow(r / 0.22, 2.0)) * 0.35
		+ exp(-pow(r / 0.07, 2.0)) * 0.8;
	core_glow *= 0.88 + 0.12 * sin(TIME * 23.0) * sin(TIME * 7.7);

	// --- Gabung (additive HDR; inti petir putih panas di atas biru) ---
	// Koefisien diturunkan dari hasil screenshot pertama: 5 petir yang
	// bertemu di pusat × intensity penuh membuat blob putih raksasa.
	// Akumulasi petir di-clamp, lalu hasil akhir soft-cap supaya puncak
	// HDR tetap di atas threshold glow tanpa meledak ke putih semua.
	bolt_core_sum = clamp(bolt_core_sum, 0.0, 1.5);
	bolt_glow_sum = clamp(bolt_glow_sum, 0.0, 2.0);
	vec3 col = vec3(0.0);
	col += ring_color * (ring1 * seg1 * 1.3 + ring2 * seg2 * 1.0 + ring_halo * 0.22)
		* (intensity * 0.38);
	// Pendaran petir murni biru elektrik; inti putih tipis hanya di jalur
	// core (sudah ditipiskan), bukan mewarnai glow di sekitarnya.
	vec3 bolt_core_col = mix(bolt_color, vec3(1.0), 0.8);
	col += bolt_color * bolt_glow_sum * intensity * 0.20;
	col += bolt_core_col * bolt_core_sum * intensity * 0.42;
	col += mix(bolt_color, vec3(1.0), 0.35) * spark * intensity * 0.35;
	col += vec3(0.45, 0.70, 1.10) * core_glow * intensity * 0.10;
	col = col / (1.0 + col * 0.35) * 1.35;

	COLOR = vec4(col * edge, 1.0);
}
