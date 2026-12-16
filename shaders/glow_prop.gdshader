shader_type canvas_item;
render_mode unshaded;
// Props dekoratif menyala prosedural (Fase 2 bioluminescent): jamur,
// kristal, bunga, dan api unggun digambar dari mask SDF sederhana pada
// QuadMesh — tanpa aset gambar. Nilai warnanya HDR supaya memicu glow
// Environment; pendaran post-grade di layar (tahan tint malam) ditangani
// slot prop_light_* di screen_lighting.gdshader, di-feed player.gd dari
// registry GlowProp. Pola akumulasi warna/alpha meniru xp_gem.gdshader.
//
// kind: 0=jamur, 1=kristal, 2=bunga, 3=api unggun. Ukuran dalam piksel
// dunia (quad_size_px) sesuai quad saat spawn dari glow_prop.gd.

uniform int kind : hint_enum("Mushroom", "Crystal", "Flower", "Campfire") = 0;
uniform vec3 glow_color : source_color = vec3(0.35, 1.50, 1.90); // warna pendaran HDR per prop (di-set glow_prop.gd)
uniform vec2 quad_size_px = vec2(40.0, 40.0); // ukuran quad dunia saat spawn
uniform float pulse_phase = 0.0; // fase denyut acak per node (di-set glow_prop.gd)
uniform vec2 flame_offset = vec2(0.0, 0.0); // geser posisi lidah api dalam piksel dunia (kind api unggun saja; di-set dari Inspector GlowProp.flame_offset)
uniform float core_energy : hint_range(0.0, 6.0) = 2.4; // energi inti HDR (bagian dari bloom Environment)


// Tumpang tindih satu bentuk ke akumulator (rgb tidak premultiplied,
// alpha terpisah) — pola yang sama seperti xp_gem.gdshader.
vec4 over(vec4 dst, vec3 src_rgb, float mask) {
	float a = clamp(mask, 0.0, 1.0) * (1.0 - dst.a);
	return vec4(mix(dst.rgb, src_rgb, a), dst.a + a);
}


// Metrik berlian (0 pusat, 1 tepi) untuk bentuk kristal yang diputar.
float diamond_metric(vec2 p, vec2 center, float ang, vec2 half_extent) {
	float c = cos(ang);
	float s = sin(ang);
	vec2 rp = p - center;
	vec2 q = vec2(c * rp.x + s * rp.y, -s * rp.x + c * rp.y);
	return abs(q.x) / half_extent.x + abs(q.y) / half_extent.y;
}


void fragment() {
	// QuadMesh UV terbalik di Y (px.y positif = ke atas di layar), jadi
	// dibalik di sini supaya koordinat bentuk di bawah memakai konvensi
	// layar biasa: px.y positif = ke bawah (tudung di negatif, batang +
	// lidah api di positif untuk pangkalnya).
	vec2 px = vec2((UV.x - 0.5) * quad_size_px.x, (0.5 - UV.y) * quad_size_px.y);
	float pulse = 0.86 + 0.14 * sin(TIME * 1.6 + pulse_phase);
	vec4 acc = vec4(0.0);

	if (kind == 0) {
		// --- Jamur: tudung setengah elips lebar + batang + bintik terang ---
		// (tudung lebih lebar dari inti pendaran supaya siluetnya terbaca
		// sebagai jamur, bukan blob api — inti diredam di bawah)
		float cap_d = length(vec2(px.x / 15.0, (px.y + 4.0) / 8.5));
		float cap_mask = (1.0 - smoothstep(0.92, 1.05, cap_d))
			* smoothstep(3.0, -1.0, px.y);
		vec3 cap_col = mix(glow_color * 0.45, glow_color * 0.85,
			smoothstep(6.0, -12.0, px.y));
		float cap_edge = smoothstep(0.78, 0.97, cap_d) * cap_mask;
		acc = over(acc, mix(cap_col, glow_color * 0.20, cap_edge * 0.85), cap_mask);
		// Bintik-bintik terang di tudung
		float spots = exp(-pow(length(px - vec2(-5.0, -7.0)) / 1.8, 2.0))
			+ exp(-pow(length(px - vec2(4.0, -9.0)) / 1.5, 2.0))
			+ exp(-pow(length(px - vec2(0.5, -4.5)) / 1.3, 2.0));
		acc.rgb += (glow_color * 0.5 + vec3(0.85)) * spots * 0.55 * pulse;
		// Batang pucat di bawah tudung
		float stem_mask = (1.0 - smoothstep(2.6, 4.2, abs(px.x)))
			* smoothstep(15.0, 10.0, px.y) * smoothstep(-7.0, -2.0, px.y);
		vec3 stem_col = mix(glow_color * 0.35, vec3(0.82, 0.86, 0.92), 0.55);
		acc = over(acc, stem_col, stem_mask);
		// Pendaran hangat di balik tudung (diredam supaya tudung yang
		// membentuk siluet utama)
		float core = exp(-pow(length(px - vec2(0.0, -5.0)) / 7.0, 2.0));
		acc.rgb += glow_color * core * 0.55 * pulse;
		acc = over(acc, glow_color * 1.1,
			exp(-pow(max(length(px) - 10.0, 0.0) / 7.0, 1.6)) * 0.22 * pulse * 0.45);
	} else if (kind == 1) {
		// --- Kristal: 3 belah ketupat miring, inti HDR di pecahan utama ---
		// Halo dulu (di belakang kristal)
		acc = over(acc, glow_color * 1.1,
			exp(-pow(max(length(px - vec2(0.0, -2.0)) - 8.0, 0.0) / 8.0, 1.6)) * 0.32 * pulse * 0.45);
		// Pecahan samping (digambar sebelum utama supaya utama menimpa)
		float v_left = diamond_metric(px, vec2(-8.0, 5.0), -0.5, vec2(4.0, 8.0));
		float m_left = 1.0 - smoothstep(0.92, 1.04, v_left);
		float v_right = diamond_metric(px, vec2(8.0, 6.0), 0.55, vec2(3.5, 7.0));
		float m_right = 1.0 - smoothstep(0.92, 1.04, v_right);
		vec3 side_col = glow_color * 0.62;
		acc = over(acc, mix(side_col, glow_color * 0.20, smoothstep(0.78, 0.97, v_left) * 0.85), m_left);
		acc = over(acc, mix(side_col, glow_color * 0.20, smoothstep(0.78, 0.97, v_right) * 0.85), m_right);
		// Pecahan utama: gradasi vertikal + faset, tepian lebih gelap
		float v = diamond_metric(px, vec2(0.0, -3.0), 0.15, vec2(6.5, 12.0));
		float body_mask = 1.0 - smoothstep(0.92, 1.04, v);
		float grad = smoothstep(9.0, -15.0, px.y);
		float facet = 1.0 + 0.22 * clamp(-px.x / 6.5, 0.0, 1.0)
			- 0.10 * clamp(px.x / 6.5, 0.0, 1.0);
		vec3 body_col = mix(glow_color * 0.50, glow_color, grad) * facet;
		float edge_band = smoothstep(0.78, 0.97, v) * body_mask;
		body_col = mix(body_col, glow_color * 0.20, edge_band * 0.85);
		acc = over(acc, body_col, body_mask);
		// Inti HDR putih-warna di tengah pecahan utama
		float core = exp(-pow(length(px - vec2(0.0, -3.0)) / 4.5, 2.0)) * body_mask;
		acc.rgb += (glow_color * 0.4 + vec3(0.9)) * core * core_energy * pulse;
	} else if (kind == 2) {
		// --- Bunga: 5 kelopak lingkaran + inti terang + batang kecil ---
		float petal_mask = 0.0;
		for (int i = 0; i < 5; i++) {
			float ang = 6.28318 * float(i) / 5.0 + 0.5;
			vec2 pc = vec2(cos(ang), sin(ang)) * 5.0 + vec2(0.0, -2.0);
			float pd = length(px - pc);
			petal_mask = max(petal_mask, 1.0 - smoothstep(3.2, 4.6, pd));
		}
		acc = over(acc, glow_color * 0.80, petal_mask);
		float stem_mask = (1.0 - smoothstep(0.8, 1.8, abs(px.x)))
			* smoothstep(11.0, 8.0, px.y) * smoothstep(-1.0, 2.0, px.y);
		acc = over(acc, mix(glow_color * 0.35, vec3(0.35, 0.55, 0.38), 0.6), stem_mask);
		float core = exp(-pow(length(px - vec2(0.0, -2.0)) / 3.2, 2.0));
		acc.rgb += (glow_color * 0.5 + vec3(1.0)) * core * core_energy * 0.8 * pulse;
		acc = over(acc, glow_color * 1.1,
			exp(-pow(max(length(px) - 7.0, 0.0) / 6.0, 1.6)) * 0.30 * pulse * 0.45);
	} else {
		// --- Api unggun: HANYA lidah api + bara + pendaran ---
		// Cincin batu dan kayu bakar TIDAK digambar di sini: scene sudah
		// punya sprite campfire existing (prop_11 di titik yang sama)
		// yang jauh lebih detail. Batu prosedural lama terbaca dobel dan
		// offset-nya terlihat seperti bayangan di bawah ring sprite.
		// Pendaran hangat di belakang api (menimpa batu sprite dengan
		// lembut sehingga terlihat diterangi api dari dalam)
		acc = over(acc, glow_color * 1.05,
			exp(-pow(max(length(px - vec2(0.0, -2.0)) - 16.0, 0.0) / 26.0, 1.6)) * 0.50 * pulse * 0.45);
		// Lidah api: satu teardrop melebar di pangkal, menyempit ke puncak,
		// bergoyang mengikuti TIME; inti kuning-putih lebih sempit di dalam.
		// Posisi seluruh lidah digeser flame_offset (piksel dunia, +x kanan
		// +y bawah di layar) yang di-set manual dari Inspector
		// (GlowProp.flame_offset) — default di scene dihitung dari titik
		// tengah kayu bakar pada tekstur sprite campfire existing.
		// Fade bawah memakai h mentah: di bawah pangkal api hilang total
		// (tidak ada kolom tembus ke bawah melewati batu).
		vec2 fpx = px - flame_offset;
		float sway = sin(TIME * 7.0 + fpx.y * 0.35 + pulse_phase) * 1.0
			+ sin(TIME * 13.0 + fpx.x * 0.5) * 0.5;
		float h_raw = (9.0 - fpx.y) / 46.0; // tidak di-clamp: negatif di bawah pangkal
		float h = clamp(h_raw, 0.0, 1.2); // 0 pangkal -> 1 puncak
		float half_w = 16.0 * (1.0 - h * 0.78) * (0.88 + 0.12 * sin(TIME * 9.0 + pulse_phase));
		float flame_mask = (1.0 - smoothstep(half_w * 0.75, half_w, abs(fpx.x - sway * h)))
			* smoothstep(-0.14, 0.0, h_raw) * smoothstep(1.08, 0.82, h);
		vec3 flame_col = mix(glow_color * 0.75, glow_color * 1.25, 1.0 - h);
		acc = over(acc, flame_col, flame_mask);
		float core_w = half_w * 0.45;
		float core_mask = (1.0 - smoothstep(core_w * 0.7, core_w, abs(fpx.x - sway * h * 0.7)))
			* smoothstep(0.02, 0.18, h) * smoothstep(0.85, 0.45, h) * flame_mask;
		acc.rgb += vec3(1.45, 1.20, 0.65) * core_mask * core_energy * 0.85 * pulse;
		// Bara api kecil berkedip di pangkal
		float ember = exp(-pow(length(fpx - vec2(-8.0, 9.0)) / 2.6, 2.0))
			* (0.5 + 0.5 * sin(TIME * 5.0 + pulse_phase * 3.0));
		acc.rgb += vec3(1.3, 0.55, 0.15) * ember * 1.2;
	}

	// Fade paksa ke alpha 0 di tepi quad supaya tidak ada garis kotak.
	vec2 half_size = quad_size_px * 0.5;
	float edge_m = max(abs(px.x) / half_size.x, abs(px.y) / half_size.y);
	float edge_fade = 1.0 - smoothstep(0.70, 1.0, edge_m);
	COLOR = vec4(acc.rgb * edge_fade, acc.a * edge_fade);
}
