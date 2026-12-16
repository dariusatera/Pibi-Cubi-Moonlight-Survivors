shader_type canvas_item;
render_mode blend_add, unshaded;
// Bolt plasma peluru EnergyProjectile (Spark Volley & Chibi Drone):
// inti putih HDR tipis memanjang searah gerak (+X lokal, node sudah
// dirotasi ke arah velocity), sheath berwarna per skill yang rapat di
// sekeliling inti, kepala terang di depan, dan ekor lidah api yang
// menjilat ke belakang + memudar. Semua ukuran dalam piksel dunia
// (quad_size_px), jadi ketebalan inti tetap berapa pun radius peluru.
// Tanpa PointLight2D per peluru: silau berasal dari inti HDR ini yang
// melewati threshold glow env & bright-pass layar; halo tinggal rapat
// di inti sehingga tidak berkabut.

uniform vec3 sheath_color : source_color = vec3(1.0, 0.72, 0.30); // per skill, di-set dari kode
uniform vec2 quad_size_px = vec2(56.0, 24.0); // ukuran quad dunia saat spawn
uniform float core_energy : hint_range(0.0, 8.0) = 3.6; // inti putih HDR (bloom)
uniform float sheath_energy : hint_range(0.0, 4.0) = 2.6; // pendaran warna di sekitar inti
uniform float tail_energy : hint_range(0.0, 4.0) = 1.6; // lidah api ekor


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
	vec2 px = (UV - 0.5) * quad_size_px; // piksel dunia relatif pusat, +x = depan
	float len_px = quad_size_px.x;
	float wid_px = quad_size_px.y;

	float head_x = len_px * 0.42; // ujung depan bolt
	float tail_x = -len_px * 0.30; // pangkal ekor di belakang badan
	float t = clamp((px.x - tail_x) / (head_x - tail_x), 0.0, 1.0); // 0 ekor -> 1 kepala

	// Profil teardrop: runcing di kedua ujung, terlebar agak ke depan.
	float profile = pow(max(sin(PI * pow(t, 1.35)), 0.0), 0.65);
	float in_body = step(tail_x, px.x) * step(px.x, head_x);

	float core_hw = wid_px * 0.06; // inti tipis (~2-3px)
	float sheath_hw = wid_px * 0.30; // halo rapat di sekeliling inti

	float lat_core = abs(px.y) / max(profile * core_hw, 0.001);
	float core = pow(clamp(1.0 - lat_core, 0.0, 1.0), 1.5) * in_body;
	float lat_sheath = abs(px.y) / max(profile * sheath_hw, 0.001);
	float sheath = pow(clamp(1.0 - lat_sheath, 0.0, 1.0), 2.0) * in_body;

	// Goresan energi memanjang di sheath (noise diregangkan searah gerak).
	float streak = noise(vec2(px.x * 0.10 - TIME * 3.5, px.y * 0.65));
	sheath *= 0.75 + 0.45 * streak;

	// Ekor lidah api: menyempit & memudar ke belakang, berkedip noise
	// yang mengalir ke belakang (meninggalkan kepala).
	float tail_t = clamp((tail_x - px.x) / (len_px * 0.20), 0.0, 1.0); // 0 pangkal -> 1 ujung ekor
	float tail_hw = sheath_hw * (1.0 - tail_t * 0.72);
	float lat_tail = abs(px.y) / max(tail_hw, 0.001);
	float flame_n = noise(vec2(px.x * 0.32 - TIME * 6.5, px.y * 0.55 + 4.7));
	float flame = pow(clamp(1.0 - lat_tail, 0.0, 1.0), 2.0)
		* pow(1.0 - tail_t, 1.5)
		* clamp(0.45 + 0.85 * flame_n, 0.0, 1.3)
		* step(0.0, tail_t) * (1.0 - in_body);

	// Kepala terang: bola api kecil tepat di ujung depan.
	vec2 head_center = vec2(head_x - core_hw * 1.2, 0.0);
	float head_glow = exp(-pow(length(px - head_center) / max(core_hw * 2.3, 0.001), 2.0));

	vec3 core_col = mix(sheath_color, vec3(1.0), 0.5);
	vec3 col = sheath_color * (sheath * sheath_energy + flame * tail_energy)
		+ core_col * core * core_energy
		+ mix(sheath_color, vec3(1.0), 0.35) * head_glow * 1.8;

	float coverage = clamp(core + sheath * 0.85 + flame + head_glow * 0.7, 0.0, 1.0);
	// Fade tepi quad supaya ekor yang mencapai tepi tidak terpotong kotak.
	float edge = smoothstep(0.0, 0.07, UV.x) * smoothstep(1.0, 0.93, UV.x)
		* smoothstep(0.0, 0.10, UV.y) * smoothstep(1.0, 0.90, UV.y);
	COLOR = vec4(col, coverage * edge);
}
