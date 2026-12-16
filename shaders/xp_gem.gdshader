shader_type canvas_item;
render_mode unshaded;
// Kristal EXP menyala: berlian cyan dengan inti putih-cyan HDR (memicu
// glow Environment), halo cyan di luar berlian, dan glint berkedip.
// Blend normal (bukan additive) supaya outline navy tetap bisa digambar.
// CATATAN: nilai HDR di sini TIDAK lolos ke bloom palsu screen_lighting —
// shader layar men-clamp warnanya ke 0..1 sebelum bright-pass, jadi inti
// sekecil ini encer di blur dan bloom palsunya mati. Pendaran kristal di
// layar datang dari jalur post-grade gem_light_* di screen_lighting
// (setelah tint malam, di-feed player.gd dari registry ExpGem).
// Ukuran dalam piksel dunia (quad_size_px); rotasi & denyut dari node.

uniform vec2 quad_size_px = vec2(44.0, 44.0); // ukuran quad dunia saat spawn
uniform vec3 body_color : source_color = vec3(0.30, 1.35, 1.75); // cyan HDR badan berlian
uniform vec3 core_color : source_color = vec3(0.85, 1.0, 1.0); // inti putih-cyan
uniform vec3 outline_color : source_color = vec3(0.05, 0.20, 0.50); // tepian berlian
uniform float core_energy : hint_range(0.0, 8.0) = 4.2; // inti HDR (bloom)
uniform float halo_strength : hint_range(0.0, 1.5) = 0.65; // pendaran rapat di luar berlian


void fragment() {
	vec2 px = (UV - 0.5) * quad_size_px; // piksel dunia relatif pusat kristal
	// Metrik berlian: 0 di pusat, 1 di tepi (lonjong vertikal).
	float v = abs(px.x) / 9.5 + abs(px.y) / 13.5;
	float body_mask = 1.0 - smoothstep(0.92, 1.04, v);

	vec3 col = vec3(0.0);
	float alpha = 0.0;

	// 1) Halo luar rapat (di belakang berlian).
	float halo = exp(-pow(max(length(px) - 10.0, 0.0) / 9.0, 1.6)) * halo_strength;
	// Fade paksa ke 0 di tepi quad supaya halo yang terpotong kotak tidak
	// meninggalkan garis tepi quad yang terlihat di tanah.
	halo *= 1.0 - smoothstep(16.0, 22.0, max(abs(px.x), abs(px.y)));
	float halo_a = halo * 0.45;
	col = mix(col, body_color * 1.15, halo_a * (1.0 - alpha));
	alpha += halo_a * (1.0 - alpha);

	// 2) Badan berlian: gradasi vertikal (atas lebih terang) + faset kiri-atas.
	float grad = smoothstep(13.5, -13.5, px.y);
	float facet = 1.0
		+ 0.25 * clamp(-px.x / 9.5, 0.0, 1.0)
		+ 0.20 * clamp(-px.y / 13.5, 0.0, 1.0)
		- 0.12 * clamp(px.x / 9.5, 0.0, 1.0);
	vec3 body_col = mix(body_color * 0.55, body_color, grad) * facet;
	// Tepian outline navy di dekat tepi berlian.
	float edge_band = smoothstep(0.78, 0.97, v) * body_mask;
	body_col = mix(body_col, outline_color, edge_band * 0.85);
	col = mix(col, body_col, body_mask * (1.0 - alpha));
	alpha += body_mask * (1.0 - alpha);

	// 3) Berlian dalam pucat + inti HDR putih-cyan di tengah.
	float inner = (1.0 - smoothstep(0.45, 0.65, v)) * body_mask;
	col += mix(body_color, vec3(1.0), 0.6) * inner * 0.55;
	float core = exp(-pow(length(px) / 5.5, 2.0)) * body_mask;
	col += core_color * core * core_energy;

	// 4) Glint berkedip kecil yang mengalir melintasi faset.
	float glint = pow(max(
		sin(TIME * 2.7 + px.x * 0.35) * sin(TIME * 2.1 - px.y * 0.45), 0.0), 6.0)
		* body_mask;
	col += vec3(1.2, 1.3, 1.3) * glint * 1.5;

	COLOR = vec4(col, alpha);
}
