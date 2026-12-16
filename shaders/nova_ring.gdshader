shader_type canvas_item;
render_mode blend_add;
// Nova shockwave: cincin energi anime melingkar-melingkar berbasis piksel dunia.
// Semua jarak dihitung dalam piksel dunia (dist_px dari UV * quad_size_px),
// sehingga ketebalan garis selalu tetap berapa pun radius Nova membesar.
// Script mengirim front_radius_px yang sudah di-ease-out tiap frame;
// muka gelombang terakhir tepat di radius damage (tanpa padding ikut terlukis).
// Lapisan: inti putih solid di muka gelombang, halo biru elektrik berekor
// pendek ke dalam, duri energi runcing (cel-shaded) yang mencuat ke muka
// gelombang, dan 2 cincin konsentris tipis di belakangnya.

uniform float intensity : hint_range(0.0, 1.5) = 0.0;
uniform float quad_size_px = 446.0; // ukuran quad dunia saat spawn (sisi)
uniform float front_radius_px = 0.0; // posisi muka gelombang saat ini (piksel dunia)
uniform float seed = 0.0; // variasi pola duri per dentuman
uniform vec3 ring_color : source_color = vec3(0.231, 0.510, 0.961); // #3B82F6 biru elektrik
uniform vec3 glow_color : source_color = vec3(0.490, 0.827, 0.988); // #7DD3FC cyan terang
uniform float core_white_strength : hint_range(0.0, 1.5) = 1.0; // skala inti putih; diturunkan skill berwarna hangat (Dash) agar warna ring tidak tercuci putih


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
	vec2 px = (UV - 0.5) * quad_size_px; // posisi piksel dunia relatif pusat
	float dist = length(px);
	float theta = atan(px.y, px.x);
	vec2 dir = vec2(cos(theta), sin(theta)); // koordinat lingkaran mulus (tanpa seam sudut)

	float aa = clamp(fwidth(dist), 0.75, 3.0); // lebar anti-alias tepi dalam piksel

	// Duri energi: noise disampel pada lingkaran berjari-jari sebanding front,
	// sehingga ukuran fitur duri tetap dalam piksel dunia pada radius berapa pun.
	float arc_r = max(front_radius_px, 1.0) * 0.055;
	vec2 seed_off = vec2(seed * 17.13, seed * 9.71);
	float n1 = noise(dir * arc_r + seed_off);
	float n2 = noise(dir * arc_r * 2.7 + vec2(seed * 5.31, seed * 23.77));
	float spike = clamp(pow(n1, 3.5) * 0.9 + pow(n2, 5.0) * 0.6, 0.0, 1.0);
	float spike_cut = smoothstep(0.42, 0.58, spike); // potongan cel-shaded yang tajam

	// Tepi muka gelombang bergerigi: puncak duri menyentuh front_radius_px,
	// lembah antar-duri mundur 14px ke dalam.
	float front_jagged = front_radius_px - (1.0 - spike_cut) * 14.0;
	float d_front = dist - front_jagged; // negatif = di dalam gelombang

	// Cincin utama: inti putih solid selebar ~3.5px, tepi depan tajam selebar aa.
	float core = 1.0 - smoothstep(1.7, 1.7 + aa * 1.2, abs(d_front));
	// Halo biru elektrik berekor pendek (~20px) ke dalam muka gelombang.
	float inside_mask = 1.0 - smoothstep(0.0, aa, d_front);
	float halo = pow(clamp(1.0 - clamp(-d_front, 0.0, 20.0) / 20.0, 0.0, 1.0), 2.0) * inside_mask;
	// Kilau tipis tepat di luar muka (tidak lebih jauh dari ujung duri).
	float out_glow = pow(clamp(1.0 - clamp(d_front, 0.0, 7.0) / 7.0, 0.0, 1.0), 2.0) * 0.30;
	// Lidah duri: daerah antara tepi bergerigi dan front halus, hanya di puncak duri.
	float tongue = smoothstep(front_jagged, front_radius_px, dist)
		* (1.0 - smoothstep(front_radius_px - 1.5, front_radius_px + aa, dist))
		* spike_cut * (0.35 + 0.65 * spike);

	// Dua cincin konsentris di belakang muka utama (offset piksel tetap).
	float ring2 = (1.0 - smoothstep(0.9, 0.9 + aa, abs(dist - (front_radius_px - 14.0))))
		* smoothstep(16.0, 24.0, front_radius_px);
	float ring3 = (1.0 - smoothstep(0.9, 0.9 + aa, abs(dist - (front_radius_px - 28.0))))
		* smoothstep(30.0, 38.0, front_radius_px);

	// Isian samar tepat di belakang muka gelombang, bergaris radial ala
	// referensi (pola hanya berubah menurut sudut, jadi garisnya memancar
	// lurus dari pusat ke muka gelombang).
	float rays = noise(dir * arc_r * 1.6 + seed_off * 1.7);
	float fill = pow(clamp(1.0 - clamp(front_jagged - dist, 0.0, 70.0) / 70.0, 0.0, 1.0), 2.0)
		* inside_mask * (0.14 + 0.30 * rays);

	vec3 pale = mix(glow_color, vec3(1.0), 0.55); // cyan pucat untuk lapisan sekunder
	vec3 col = vec3(1.00, 0.99, 0.96) * core * 2.2 * core_white_strength
		+ mix(ring_color, vec3(1.0), 0.35) * core * 0.5
		+ ring_color * (halo * 1.7 + out_glow * 1.1)
		+ glow_color * (tongue * 2.1 + fill * 1.1)
		+ pale * (ring2 * 0.85 + ring3 * 0.58);
	float energy = clamp(
		core + halo * 0.9 + tongue * 1.0 + ring2 * 0.65 + ring3 * 0.5
			+ out_glow * 0.5 + fill * 0.55,
		0.0, 1.0);
	// blend_add mengalikan rgb dengan alpha: alpha dipakai sekali sebagai
	// coverage (energy), intensitas hanya diterapkan ke rgb.
	COLOR = vec4(col * intensity, energy);
}
