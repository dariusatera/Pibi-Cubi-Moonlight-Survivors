shader_type canvas_item;
// Shader layar penuh v3: grading malam biru cahaya bulan di atas gambar
// yang sudah digambar scene. Dipakai pada ColorRect full-screen di
// CanvasLayer "LightingFX" (main.tscn), di bawah HUD.
// `night_strength` = master A/B: 1.0 = preset malam (default),
// 0.0 = preset siang lama (warm_top/cool_bottom/sun_color dst. tetap
// disimpan sebagai sisi siang, bukan dihapus).
//
// Lapisan efek (semua bisa diatur lewat parameter ShaderMaterial):
//   - saturasi & soft contrast (versi malam: night_*)
//   - tint gradien atas->bawah + AO gradient halus di bawah
//   - bloom palsu: bright-pass dari layar yang di-blur 5-tap, ditambah
//     kembali ke gambar supaya cahaya beam menyebar di map
//   - kolam cahaya hangat di lantai mengelilingi karakter (malam saja:
//     pool_* dikali night_strength, posisi di-set player.gd)
//   - fake GI / light spill layar dari orb charge & segmen beam: gain
//     hangat di sekitar sumber cahaya (charge_light_*/beam_light_*
//     impact_light_*), di-set player.gd tiap frame, TIDAK dikunci
//     night_strength dan tanpa oklusi (berbasis posisi layar semata)
//   - cahaya titik post-grade lain dengan mekanisme sama:
//     meteor_light_*, boomerang_light_* (cakram), dash_light_* (ring),
//     gem_light_* (maks 8 Kristal EXP terdekat dari player),
//     prop_light_* (maks 6 props menyala GlowProp: api unggun selalu
//     dapat slot, sisanya yang terlihat di layar)
//   - chromatic aberration tipis di tepi layar
//   - grain halus (juga berfungsi dithering anti-banding pada gradasi)

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear_mipmap;

uniform float night_strength : hint_range(0.0, 1.0) = 1.0; // master malam: 1 = malam biru, 0 = siang lama

uniform float saturation : hint_range(0.0, 2.0) = 0.94;
uniform float vibrance_strength : hint_range(0.0, 1.5) = 0.18;
uniform float contrast_amount : hint_range(0.0, 1.0) = 0.14;
uniform float sun_ray_strength : hint_range(0.0, 0.3) = 0.05;
uniform float sun_brightness : hint_range(0.5, 1.5) = 1.03;
uniform float charge_darkness : hint_range(0.0, 1.0) = 0.0; // digerakkan player.gd saat charge/firing
uniform float bloom_strength : hint_range(0.0, 1.5) = 0.5;
uniform float bloom_threshold : hint_range(0.0, 1.0) = 0.90;
uniform vec2 focus_pos = vec2(0.5, 0.5); // posisi karakter di UV layar (di-set player.gd)
uniform float focus_radius : hint_range(0.05, 0.5) = 0.17; // radius area terlindungi dari penggelapan
uniform vec2 pool_pos = vec2(0.5, 0.5); // tengah sprite karakter di UV layar (di-set player.gd)
uniform float pool_radius : hint_range(0.05, 0.5) = 0.30; // radius kolam cahaya di lantai
uniform float pool_strength : hint_range(0.0, 2.0) = 1.0; // kekuatan kolam cahaya (x night_strength)
uniform vec3 pool_tint = vec3(1.75, 1.55, 1.20); // hangat: meniadakan tint malam tanpa clip putih
uniform vec2 cam_world_pos = vec2(0.0, 0.0); // posisi kamera di dunia (di-set player.gd tiap frame)
uniform vec2 viewport_world_size = vec2(1152.0, 648.0); // ukuran viewport dalam piksel dunia (di-set player.gd)
uniform float moonbreak_amount : hint_range(0.0, 1.0) = 0.55; // kekuatan kolam cahaya bulan dinamis; 0 = perilaku sebelum patch
uniform float moon_pool_radius_min : hint_range(10.0, 800.0) = 140.0; // radius kolam terkecil (px dunia); disetel dari inspector
uniform float moon_pool_radius_max : hint_range(10.0, 800.0) = 280.0; // radius kolam terbesar (px dunia); disetel dari inspector
uniform float moon_pool_falloff : hint_range(0.5, 3.0) = 1.6; // pangkat falloff tepi kolam; disetel dari inspector
uniform vec2 moon_pool_drift = vec2(26.0, 14.0); // kecepatan hanyut kolam px/dtk (kanan-bawah); disetel dari inspector

// Fake GI layar: orb charge & beam sebagai sumber cahaya (bukan GI
// sejati, tanpa SDF/raymarching/oklusi). Semua jarak dalam satuan tinggi
// layar di ruang terkoreksi aspek. Posisi di-set player.gd tiap frame
// (SCREEN_UV, boleh di luar 0..1 untuk endpoint beam bebas).
uniform vec2 charge_light_pos = vec2(0.5, 0.5); // posisi orb di UV layar
uniform float charge_light_amount : hint_range(0.0, 1.0) = 0.0; // 0..1 kekuatan orb
uniform vec3 charge_light_tint = vec3(1.45, 1.20, 0.82); // gain orb; di-set player.gd tiap frame mengikuti warna kartu beam
uniform float charge_light_radius_min : hint_range(0.01, 0.5) = 0.075; // radius orb saat charge ~0
uniform float charge_light_radius_max : hint_range(0.01, 0.6) = 0.26; // radius orb saat charge penuh (hasil tuning screenshot)
uniform vec2 beam_light_from = vec2(0.5, 0.5); // muzzle/orb beam utama di UV layar
uniform vec2 beam_light_to = vec2(0.5, 0.5); // ujung beam utama di UV layar (boleh off-screen)
uniform float beam_light_energy : hint_range(0.0, 1.0) = 0.0; // 0..1 energy segmen beam utama
// Lajur echo paralel (kartu Beam Paralel): titik tabrak tiap lajur berbeda
// dari beam utama, jadi spill-nya harus segmen sendiri-sendiri — satu
// segmen beam utama saja membuat cahaya berhenti/terus di titik yang
// tidak sama dengan beam visual echo yang menabrak lebih dulu/terlambat.
uniform vec2 beam_light_from_2 = vec2(0.5, 0.5); // orb echo pertama
uniform vec2 beam_light_to_2 = vec2(0.5, 0.5); // ujung echo pertama
uniform float beam_light_energy_2 : hint_range(0.0, 1.0) = 0.0; // 0..1 energy echo pertama
uniform vec2 beam_light_from_3 = vec2(0.5, 0.5); // orb echo kedua
uniform vec2 beam_light_to_3 = vec2(0.5, 0.5); // ujung echo kedua
uniform float beam_light_energy_3 : hint_range(0.0, 1.0) = 0.0; // 0..1 energy echo kedua
uniform vec2 beam_impact_pos = vec2(0.5, 0.5); // titik tabrak lajur dgn impact terkuat (di-set player.gd; fallback sama dgn beam_light_to)
uniform float beam_light_core_halfwidth : hint_range(0.0, 0.2) = 0.018; // setengah tebal core visual
uniform vec3 beam_light_tint = vec3(1.75, 1.50, 1.05); // gain spill beam & impact; di-set player.gd tiap frame mengikuti warna kartu beam
uniform float beam_light_tight_sigma : hint_range(0.005, 0.3) = 0.035; // lapis rapat spill
uniform float beam_light_wide_sigma : hint_range(0.01, 0.5) = 0.120; // lapis lebar spill
uniform float beam_light_tight_gain : hint_range(0.0, 2.0) = 1.05; // bobot lapis rapat (tuning screenshot)
uniform float beam_light_wide_gain : hint_range(0.0, 2.0) = 0.50; // bobot lapis lebar (tuning screenshot)
uniform float impact_light_amount : hint_range(0.0, 1.0) = 0.0; // >0 hanya saat beam menabrak
uniform float impact_light_radius : hint_range(0.01, 0.6) = 0.16; // radius glow titik tabrak
uniform vec2 meteor_light_pos = vec2(0.5, 0.5); // kepala meteor / titik impact di UV layar (di-set player.gd)
uniform float meteor_light_amount : hint_range(0.0, 1.0) = 0.0; // 0..1 kekuatan cahaya meteor (jatuh -> impact flash)
uniform vec3 meteor_light_tint = vec3(2.1, 1.30, 0.55); // gain oranye post-grade (mekanisme sama seperti beam: diterapkan setelah tint malam)
uniform vec2 boomerang_light_pos = vec2(0.5, 0.5); // posisi cakram Photon Boomerang di UV layar (di-set player.gd)
uniform float boomerang_light_amount : hint_range(0.0, 1.0) = 0.0; // 1 selama cakram terbang (pergi & pulang)
uniform vec3 boomerang_light_tint = vec3(0.85, 1.65, 2.05); // gain cyan post-grade: pendaran cakram tidak ikut tint malam
uniform float boomerang_light_radius : hint_range(0.01, 0.6) = 0.11; // radius halo dalam satuan tinggi layar
uniform vec2 dash_light_pos = vec2(0.5, 0.5); // titik Dash Shockwave di UV layar (di-set player.gd)
uniform float dash_light_amount : hint_range(0.0, 1.0) = 0.0; // 1-k umur ring (memudar mengikuti ring)
uniform vec3 dash_light_tint = vec3(1.9, 1.05, 0.45); // gain oranye post-grade: kilat ring tidak ikut tint malam
uniform float dash_light_radius : hint_range(0.01, 0.6) = 0.22; // radius halo dalam satuan tinggi layar
// Kristal EXP: maks 8 gem terdekat dari player (di-feed player.gd dari
// registry ExpGem tiap frame). Lajur tanpa gem amount-nya 0.
uniform vec2 gem_light_pos = vec2(-10.0, -10.0); // posisi gem 1 di UV layar
uniform float gem_light_amount : hint_range(0.0, 1.0) = 0.0; // kekuatan gem 1 (fade-in spawn x denyut)
uniform vec2 gem_light_pos_2 = vec2(-10.0, -10.0);
uniform float gem_light_amount_2 : hint_range(0.0, 1.0) = 0.0;
uniform vec2 gem_light_pos_3 = vec2(-10.0, -10.0);
uniform float gem_light_amount_3 : hint_range(0.0, 1.0) = 0.0;
uniform vec2 gem_light_pos_4 = vec2(-10.0, -10.0);
uniform float gem_light_amount_4 : hint_range(0.0, 1.0) = 0.0;
uniform vec2 gem_light_pos_5 = vec2(-10.0, -10.0);
uniform float gem_light_amount_5 : hint_range(0.0, 1.0) = 0.0;
uniform vec2 gem_light_pos_6 = vec2(-10.0, -10.0);
uniform float gem_light_amount_6 : hint_range(0.0, 1.0) = 0.0;
uniform vec2 gem_light_pos_7 = vec2(-10.0, -10.0);
uniform float gem_light_amount_7 : hint_range(0.0, 1.0) = 0.0;
uniform vec2 gem_light_pos_8 = vec2(-10.0, -10.0);
uniform float gem_light_amount_8 : hint_range(0.0, 1.0) = 0.0;
uniform vec3 gem_light_tint = vec3(0.85, 1.65, 2.05); // gain cyan post-grade: pendaran kristal tidak ikut tint malam
uniform float gem_light_radius : hint_range(0.01, 0.2) = 0.028; // radius halo gem dalam satuan tinggi layar (rapat, sedikit melewati badan berlian)
// Props menyala Fase 2 (GlowProp): maks 4 sumber terdekat dari player
// (di-feed player.gd dari registry GlowProp tiap frame). Tiap slot punya
// tint & radius sendiri karena jenisnya beda (api unggun hangat besar,
// jamur/kristal kecil).
uniform vec2 prop_light_pos = vec2(-10.0, -10.0);
uniform float prop_light_amount : hint_range(0.0, 1.2) = 0.0;
uniform vec3 prop_light_tint = vec3(0.85, 1.65, 2.05);
uniform float prop_light_radius : hint_range(0.01, 0.3) = 0.035;
uniform vec2 prop_light_pos_2 = vec2(-10.0, -10.0);
uniform float prop_light_amount_2 : hint_range(0.0, 1.2) = 0.0;
uniform vec3 prop_light_tint_2 = vec3(0.85, 1.65, 2.05);
uniform float prop_light_radius_2 : hint_range(0.01, 0.3) = 0.035;
uniform vec2 prop_light_pos_3 = vec2(-10.0, -10.0);
uniform float prop_light_amount_3 : hint_range(0.0, 1.2) = 0.0;
uniform vec3 prop_light_tint_3 = vec3(0.85, 1.65, 2.05);
uniform float prop_light_radius_3 : hint_range(0.01, 0.3) = 0.035;
uniform vec2 prop_light_pos_4 = vec2(-10.0, -10.0);
uniform float prop_light_amount_4 : hint_range(0.0, 1.2) = 0.0;
uniform vec3 prop_light_tint_4 = vec3(0.85, 1.65, 2.05);
uniform float prop_light_radius_4 : hint_range(0.01, 0.3) = 0.035;
uniform vec2 prop_light_pos_5 = vec2(-10.0, -10.0);
uniform float prop_light_amount_5 : hint_range(0.0, 1.2) = 0.0;
uniform vec3 prop_light_tint_5 = vec3(0.85, 1.65, 2.05);
uniform float prop_light_radius_5 : hint_range(0.01, 0.3) = 0.035;
uniform vec2 prop_light_pos_6 = vec2(-10.0, -10.0);
uniform float prop_light_amount_6 : hint_range(0.0, 1.2) = 0.0;
uniform vec3 prop_light_tint_6 = vec3(0.85, 1.65, 2.05);
uniform float prop_light_radius_6 : hint_range(0.01, 0.3) = 0.035;
// Oklusi karakter untuk gain gem/prop: shader layar tidak punya info
// kedalaman, jadi halo sumber di belakang player akan menembus sprite
// player. Faktor dihitung dari jarak pixel ke player_light_pos
// (posisi sprite dalam SCREEN_UV, di-feed player.gd dari pool_pos).
uniform vec2 player_light_pos = vec2(-10.0, -10.0);
uniform float player_occlusion_radius : hint_range(0.0, 0.3) = 0.09; // radius area badan player dalam satuan tinggi layar
uniform float campfire_player_floor : hint_range(0.0, 1.0) = 0.85; // lantai oklusi khusus slot 1 (api unggun): cahaya api tetap masuk ke sprite player
uniform float chroma_strength : hint_range(0.0, 0.02) = 0.0010;
uniform float grain_strength : hint_range(0.0, 0.1) = 0.008;
uniform float ao_strength : hint_range(0.0, 0.5) = 0.12;
uniform float aspect_ratio = 1.7778; // 1152x648
uniform vec2 bloom_texel = vec2(0.000868, 0.001543); // default 1/1152,1/648; di-set player.gd tiap frame = 1/ukuran window efektif
uniform vec2 viewport_px = vec2(1152.0, 648.0); // ukuran render efektif (di-set player.gd); dipakai grain supaya 1 sel = 1 piksel di semua ukuran window

uniform vec3 warm_top = vec3(1.11, 1.02, 0.84); // siang (night_strength = 0)
uniform vec3 cool_bottom = vec3(1.03, 1.00, 0.98); // siang
uniform vec3 sun_color = vec3(1.00, 0.95, 0.80); // siang

// Preset malam biru (night_strength = 1). night_top/night_bottom adalah
// gradien relatif di atas night_global_tint, jadi hasil akhirnya:
// atas ~ (0.48, 0.58, 0.94), bawah ~ (0.36, 0.48, 0.85) — biru dingin
// yang tetap terbaca, bukan hitam.
uniform vec3 night_global_tint = vec3(0.45, 0.55, 0.85);
uniform vec3 night_top = vec3(1.06, 1.06, 1.10); // atas: biru pucat dari bulan
uniform vec3 night_bottom = vec3(0.80, 0.87, 1.00); // bawah: lebih gelap & jenuh
uniform vec3 moon_color = vec3(0.62, 0.74, 1.05); // cahaya bulan pucat kebiruan
uniform float night_saturation : hint_range(0.0, 2.0) = 0.80;
uniform float night_vibrance_strength : hint_range(0.0, 1.5) = 0.06;
uniform float night_contrast : hint_range(0.0, 1.0) = 0.22;
uniform float night_ray_strength : hint_range(0.0, 0.3) = 0.10;
uniform float night_ao_strength : hint_range(0.0, 0.5) = 0.18;


float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}


// Mask kolam cahaya bulan dinamis di koordinat piksel dunia: 9 kolam
// elips yang mengambang pelan ke kanan-bawah (awan lewat membuka bulan)
// di atas ubin torus 1800px, jadi polanya menempel di tanah saat kamera
// bergerak. Digabung dengan max() antar-kolam agar tumpang tindih tidak
// meledak. Di luar kolam = 0 (bayangan awan), di dalam = 1 (bulan penuh).
float moon_pool_mask(vec2 world_px) {
	float mask = 0.0;
	float ca = cos(-0.49);
	float sa = sin(-0.49);
	for (int i = 0; i < 9; i++) {
		float fi = float(i);
		float h1 = hash(vec2(fi * 12.9898, 7.233));
		float h2 = hash(vec2(fi * 78.233, 3.719));
		float h3 = hash(vec2(fi * 37.719, 9.431));
		vec2 offset = (vec2(h1, h2) - 0.5) * 1800.0; // +-900 di kedua sumbu
		float radius = mix(moon_pool_radius_min,
			max(moon_pool_radius_max, moon_pool_radius_min), h3);
		float intensity = 0.75 + 0.25 * sin(TIME * 0.07 + fi * 2.1);
		vec2 center = offset + moon_pool_drift * TIME;
		vec2 delta = mod(world_px - center + 900.0, 1800.0) - 900.0;
		vec2 rotated = vec2(ca * delta.x - sa * delta.y, sa * delta.x + ca * delta.y);
		float d = length(rotated * vec2(1.0, 1.45));
		float contrib = intensity * pow(1.0 - smoothstep(0.0, radius, d), moon_pool_falloff);
		mask = max(mask, contrib);
	}
	return clamp(mask, 0.0, 1.0);
}


// Jarak point-to-segment yang benar (1 tap, tanpa loop): proyeksikan p ke
// segmen a->b, clamp parameter 0..1, jarak ke titik terdekat. Aman untuk
// segmen degenerate (a == b) dan endpoint di luar layar.
float point_segment_distance(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	float len2 = dot(ba, ba);
	float h = len2 > 1e-8 ? clamp(dot(pa, ba) / len2, 0.0, 1.0) : 0.0;
	return length(pa - ba * h);
}


// Spill satu lajur beam (utama/echo): titik a,b sudah di ruang aspek.
// Mengembalikan vec2: x = bobot spill untuk gain (sudah termasuk
// core_factor & energy), y = bobot additive dua lapis. core_factor
// memberi spill juga ke dalam pita beam supaya tidak ada groove gelap
// tepat di tepi core (pixel core putih murni tetap jenuh di clamp akhir).
vec2 beam_segment_light(vec2 p, vec2 a, vec2 b, float energy) {
	if (energy <= 0.001) {
		return vec2(0.0);
	}
	float d = point_segment_distance(p, a, b);
	float tight = exp(-pow(d / max(beam_light_tight_sigma, 1e-4), 2.0));
	float wide = exp(-pow(d / max(beam_light_wide_sigma, 1e-4), 2.0));
	float spill = tight * beam_light_tight_gain + wide * beam_light_wide_gain;
	float core_factor = mix(0.85, 1.0, smoothstep(
		0.0, beam_light_core_halfwidth * 1.05, d));
	float add = (wide * 0.065 + tight * 0.05) * core_factor;
	return vec2(spill * core_factor * energy, add * energy);
}


// Bobot halo satu gem di ruang aspek (p dan pos sudah dikali aspect_scale
// oleh pemanggil). Amount 0 melewati fungsi; 8 lajur digabung max() di
// fragment supaya tumpukan gem tidak saling menumpuk brightness.
float gem_light_weight(vec2 p, vec2 pos, float amount) {
	if (amount <= 0.001) {
		return 0.0;
	}
	float d = length(p - pos);
	float halo = pow(1.0 - smoothstep(0.0, gem_light_radius, d), 1.6);
	return halo * amount;
}


// Bobot halo satu prop Fase 2 di ruang aspek, radius per sumber.
// Dipakai lewat apply_prop_light di bawah (tiap slot tint-nya sendiri).
float prop_light_weight(vec2 p, vec2 pos, float amount, float radius) {
	if (amount <= 0.001 || radius <= 0.001) {
		return 0.0;
	}
	float d = length(p - pos);
	float halo = pow(1.0 - smoothstep(0.0, radius, d), 1.6);
	return halo * amount;
}


void fragment() {
	vec3 c0 = texture(screen_texture, SCREEN_UV).rgb;
	// HDR 2D: hasil additive (beam plasma) bisa > 1.0 di sini, sedangkan
	// shader ini dituning untuk rentang 0..1 — kurva kontras di bawah
	// runtuh ke 0/negatif untuk nilai > 1 (inti beam jadi hitam).
	// Jepit ke 0..1 supaya tampilan identik dengan pipeline LDR lama.
	c0 = clamp(c0, 0.0, 1.0);

	// Bloom: blur 9-tap dua ring (radius ~3px dan ~13px) dari layar asli,
	// diambil bagian terangnya saja -> cahaya plasma menyebar jauh
	// menerangi tanah dari muzzle sampai ujung beam.
	vec2 br1 = bloom_texel * 3.0;
	vec2 br2 = bloom_texel * 8.0;
	vec3 blur = c0 * 0.30
		+ (texture(screen_texture, SCREEN_UV + vec2(br1.x, 0.0)).rgb
			+ texture(screen_texture, SCREEN_UV - vec2(br1.x, 0.0)).rgb
			+ texture(screen_texture, SCREEN_UV + vec2(0.0, br1.y)).rgb
			+ texture(screen_texture, SCREEN_UV - vec2(0.0, br1.y)).rgb) * 0.09
		+ (texture(screen_texture, SCREEN_UV + vec2(br2.x, 0.0)).rgb
			+ texture(screen_texture, SCREEN_UV - vec2(br2.x, 0.0)).rgb
			+ texture(screen_texture, SCREEN_UV + vec2(0.0, br2.y)).rgb
			+ texture(screen_texture, SCREEN_UV - vec2(0.0, br2.y)).rgb) * 0.085;
	float blur_lum = dot(blur, vec3(0.2126, 0.7152, 0.0722));
	vec3 bright = blur * smoothstep(bloom_threshold, bloom_threshold + 0.28, blur_lum);

	// Chromatic aberration tipis: channel R/B bergeser keluar di tepi.
	vec2 centered = (SCREEN_UV - vec2(0.5)) * vec2(aspect_ratio, 1.0);
	float dist2 = dot(centered, centered);
	vec2 ca_offset = centered * chroma_strength * dist2 * 4.0;
	vec3 col = c0;
	col.r = clamp(texture(screen_texture, SCREEN_UV + ca_offset).r, 0.0, 1.0);
	col.b = clamp(texture(screen_texture, SCREEN_UV - ca_offset).b, 0.0, 1.0);

	// Vibrance + saturasi: warna pucat/pastel didorong lebih kuat,
	// warna yang sudah jenuh tidak didorong (tidak neon berlebihan).
	float lum = dot(col, vec3(0.2126, 0.7152, 0.0722));
	float cmax = max(col.r, max(col.g, col.b));
	float cmin = min(col.r, min(col.g, col.b));
	float pixel_sat = cmax > 0.001 ? (cmax - cmin) / cmax : 0.0;
	float eff_saturation = mix(saturation, night_saturation, night_strength);
	float eff_vibrance = mix(vibrance_strength, night_vibrance_strength, night_strength);
	float sat_amount = eff_saturation * (1.0 + (1.0 - pixel_sat) * eff_vibrance);
	col = mix(vec3(lum), col, sat_amount);

	// Soft contrast (kurva-S halus); malam sedikit lebih kontras.
	float eff_contrast = mix(contrast_amount, night_contrast, night_strength);
	col = mix(col, col * col * (3.0 - 2.0 * col), eff_contrast);

	// Grading "cahaya": siang hangat di atas, malam biru bulan (pucat di
	// atas, lebih gelap/jenuh di bawah lewat night_global_tint x gradien).
	vec3 day_tint = mix(warm_top, cool_bottom, SCREEN_UV.y);
	vec3 night_gradient = mix(night_top, night_bottom, SCREEN_UV.y) * night_global_tint;
	vec3 tint = mix(day_tint, night_gradient, night_strength);
	col *= tint * sun_brightness;

	// Bloom ditambah ke gambar: cahaya beam menyebar di map.
	col += bright * bloom_strength;

	// Kolam cahaya bulan dinamis: gain kebiruan di dalam kolam, bayangan
	// awan (sedikit lebih gelap) di luarnya. Diterapkan sesudah tint
	// malam + bloom, sebelum pool player & fake GI, dan hanya malam.
	vec2 world_px = cam_world_pos + (SCREEN_UV - 0.5) * viewport_world_size;
	float patch = moon_pool_mask(world_px);
	col *= mix(vec3(1.0), mix(vec3(0.82, 0.85, 0.95),
		vec3(1.12, 1.16, 1.26), patch), moonbreak_amount * night_strength);


	// Berkas cahaya: siang diagonal lama; malam cahaya bulan dari atas
	// layar (pita lebih vertikal, memudar ke bawah), bergerak sangat pelan.
	float day_rays_phase = SCREEN_UV.x + SCREEN_UV.y * 0.6;
	float day_rays = sin((day_rays_phase * 2.0 + TIME * 0.05) * 6.28318) * 0.5 + 0.5;
	day_rays = smoothstep(0.72, 1.0, day_rays);
	// Shaft diagonal dua lapis dari atas-kiri (referensi Moonlight God Rays):
	// koordinat melintasi shaft u = x - 0.5y membuat pita-pita miring
	// turun ke kanan; lapis sempit dipertajam dengan pow menjadi berkas
	// diskrit berinti terang dengan jeda gelap di antaranya, lapis lebar
	// menjadi wash lembut. Envelope terklaster di kiri-atas (kanan layar
	// diredam ke 25%) dan memudar ke bawah, seperti cahaya yang menembus
	// celah kanopi di satu sisi.
	float moon_u = SCREEN_UV.x - SCREEN_UV.y * 0.5;
	// Drift shaft dinaikkan saat moonbreak aktif; saat amount 0 fase
	// lama dipakai persis supaya tampilan identik sebelum patch.
	float moon_drift_n = moonbreak_amount > 0.001 ? 0.035 : 0.012;
	float moon_drift_w = moonbreak_amount > 0.001 ? 0.018 : 0.006;
	float moon_narrow = sin((moon_u * 2.2 - TIME * moon_drift_n) * 6.28318) * 0.5 + 0.5;
	float moon_wide = sin((moon_u * 1.1 - TIME * moon_drift_w) * 6.28318) * 0.5 + 0.5;
	float moon_shaft = pow(smoothstep(0.72, 1.0, moon_narrow), 1.5);
	float moon_rays = clamp(
		moon_shaft * 0.95
		+ smoothstep(0.35, 1.0, moon_wide) * 0.35,
		0.0, 1.0);
	moon_rays *= (1.0 - SCREEN_UV.y * 0.5)
		* mix(1.0, 0.25, smoothstep(0.45, 0.95, SCREEN_UV.x));
	// Shaft hanya kuat di dalam kolam yang lewat (di luarnya redup ke
	// 30%); dust di bawah ikut terbawa karena memakai moon_rays ini.
	// Digate moonbreak_amount supaya amount 0 identik sebelum patch.
	moon_rays *= moonbreak_amount > 0.001 ? mix(0.30, 1.15, patch) : 1.0;
	float rays = mix(day_rays, moon_rays, night_strength);
	vec3 ray_color = mix(sun_color, moon_color, night_strength);
	float ray_strength = mix(sun_ray_strength, night_ray_strength, night_strength);
	col += ray_color * rays * ray_strength * (1.0 - charge_darkness * 0.85);
	// Debu melayang di dalam berkas bulan: grid hash halus yang hanya
	// muncul di mana moon_rays kuat, berkedip pelan mengikuti TIME.
	if (night_strength > 0.001 && moon_rays > 0.05) {
		vec2 dust_uv = SCREEN_UV * vec2(14.0, 8.0) + vec2(TIME * 0.05, TIME * 0.10);
		vec2 dust_cell = floor(dust_uv);
		vec2 dust_pt = vec2(hash(dust_cell + 11.0), hash(dust_cell + 23.0));
		float dust_d = length(fract(dust_uv) - dust_pt);
		float dust_h = hash(dust_cell + 37.0);
		float twinkle = 0.6 + 0.4 * sin(TIME * 2.0 + dust_h * 43.0);
		float dust = (1.0 - smoothstep(0.0, 0.06, dust_d)) * step(0.72, dust_h) * twinkle;
		col += ray_color * dust * moon_rays * ray_strength * 3.5
			* (1.0 - charge_darkness * 0.85);
	}

	// AO gradient halus di dasar layar (malam sedikit lebih kuat).
	float eff_ao_strength = mix(ao_strength, night_ao_strength, night_strength);
	col *= 1.0 - eff_ao_strength * smoothstep(0.60, 1.0, SCREEN_UV.y);

	// Kolam cahaya di lantai mengelilingi karakter (malam saja).
	// Sesudah bloom & AO, sebelum grain: lantai terang di sekitar
	// karakter tidak ikut di-bloom, grain tetap di atasnya.
	// Lingkaran sempurna dalam pixel space di aspect ratio berapa pun
	// (aspect_ratio di-update player.gd tiap frame dari ukuran viewport).
	float pool_d = length((SCREEN_UV - pool_pos) * vec2(aspect_ratio, 1.0));
	// Falloff kolam dilembutkan (referensi Smooth Point Light): plateau
	// dalam lebih lebar (0.15x radius) dan pangkat lebih landai (1.3)
	// supaya tepi kolam melebur ke ambient tanpa cincin terlihat.
	float pool = pow(1.0 - smoothstep(pool_radius * 0.15, pool_radius, pool_d), 1.3);
	col *= mix(vec3(1.0), pool_tint, pool * pool_strength * night_strength);

	// Fake GI / light spill layar: SETELAH pool & grading malam, SEBELUM
	// grain. Cahaya beam/orb tidak ikut digelapkan tint malam atau terpotong
	// AO dasar layar, dan tidak dikunci night_strength (siang tetap terang).
	// Hanya 1 jarak titik (orb) + 1 jarak segmen (beam) + 1 jarak titik
	// (impact) per pixel. Semua koordinat dikoreksi aspek supaya radius &
	// lebar beam konsisten di aspect ratio berapa pun (satuan tinggi layar).
	vec2 aspect_scale = vec2(aspect_ratio, 1.0);
	vec2 p_aspect = SCREEN_UV * aspect_scale;

	// Orb charge: halo hangat mengelilingi orb, radius tumbuh mengikuti
	// amount. Diterapkan sebagai gain terhadap pixel yang sudah digrading
	// (bukan putih additive), ditambah additive sangat kecil.
	if (charge_light_amount > 0.001) {
		vec2 charge_p = charge_light_pos * aspect_scale;
		float charge_radius = mix(
			charge_light_radius_min, charge_light_radius_max,
			clamp(charge_light_amount, 0.0, 1.0));
		float d_charge = length(p_aspect - charge_p);
		// Pangkat 1.6 (bukan 2.2): hasil tuning screenshot — pow 2.2 membuat
		// halo nyaris tak terlihat melewati ~60px dari orb.
		float halo = pow(1.0 - smoothstep(0.0, charge_radius, d_charge), 1.6);
		// Halo DIBERIKAN juga ke dalam (feedback user, sama seperti beam):
		// mask lama yang menahan halo sampai 0.45x radius menyisakan cincin
		// gelap tepat di luar orb. Inti diredam sangat ringan saja (lantai
		// 0.85 di pusat, penuh di 0.45x radius); pixel orb yang sudah putih
		// jenuh tidak berubah oleh gain/additive (clamp akhir).
		float charge_core_factor = mix(0.85, 1.0, smoothstep(
			0.0, charge_radius * 0.45, d_charge));
		halo *= charge_core_factor;
		float charge_mix = clamp(halo * charge_light_amount, 0.0, 1.0);
		col *= mix(vec3(1.0), charge_light_tint, charge_mix);
		col += charge_light_tint * halo * charge_light_amount * 0.04;
	}

	// Beam: dua lapis Gaussian (rapat + lebar) dari jarak ke segmen
	// orb->ujung beam — pita terang melekat di sepanjang beam lalu melebar
	// & memudar, bukan glow bulat. Beam paralel punya sampai 3 lajur
	// (utama + 2 echo) dengan titik tabrak masing-masing, jadi spill
	// dihitung per lajur dan digabung dengan max() (bukan dijumlah:
	// lajur yang tumpang tindih di muzzle tidak boleh triple-bright).
	// Dengan begitu cahaya berhenti/terus tepat di titik tabrak beam
	// visual lajur itu juga.
	if (beam_light_energy > 0.001 || beam_light_energy_2 > 0.001
			|| beam_light_energy_3 > 0.001) {
		vec2 lane_main = beam_segment_light(p_aspect,
			beam_light_from * aspect_scale, beam_light_to * aspect_scale,
			beam_light_energy);
		vec2 lane_echo1 = beam_segment_light(p_aspect,
			beam_light_from_2 * aspect_scale, beam_light_to_2 * aspect_scale,
			beam_light_energy_2);
		vec2 lane_echo2 = beam_segment_light(p_aspect,
			beam_light_from_3 * aspect_scale, beam_light_to_3 * aspect_scale,
			beam_light_energy_3);
		vec2 beam_light = max(lane_main, max(lane_echo1, lane_echo2));
		float beam_mix = clamp(beam_light.x, 0.0, 1.0);
		col *= mix(vec3(1.0), beam_light_tint, beam_mix);
		// Additive dua lapis: gain saja tidak mengangkat pixel gelap,
		// lapis rapat mengisi groove di dalam/tepi core.
		col += beam_light_tint * beam_light.y;
	}

	// Meteor: cahaya titik post-grade mengikuti kepala meteor saat jatuh
	// dan kilatan impact — mekanisme sama seperti beam di atas (gain
	// diterapkan SETELAH tint malam, jadi tidak ikut digelapkan malam
	// dan tetap silau seperti beam). Radius tumbuh mengikuti amount.
	if (meteor_light_amount > 0.001) {
		vec2 meteor_p = meteor_light_pos * aspect_scale;
		float meteor_radius = mix(0.12, 0.24,
			clamp(meteor_light_amount, 0.0, 1.0));
		float d_meteor = length(p_aspect - meteor_p);
		float meteor_halo = pow(
			1.0 - smoothstep(0.0, meteor_radius, d_meteor), 1.7);
		float meteor_core = mix(0.85, 1.0, smoothstep(
			0.0, meteor_radius * 0.45, d_meteor));
		meteor_halo *= meteor_core;
		float meteor_mix = clamp(meteor_halo * meteor_light_amount, 0.0, 1.0);
		col *= mix(vec3(1.0), meteor_light_tint, meteor_mix);
		col += meteor_light_tint * meteor_halo * meteor_light_amount * 0.06;
	}

	// Boomerang: cahaya titik post-grade mengikuti cakram selama
	// terbang pergi & pulang — mekanisme sama seperti meteor di atas
	// (gain SETELAH tint malam, jadi pendaran cyan cakram tetap silau
	// dan tidak teredam grade biru). Radius tetap mengikuti ukuran
	// cakram aktual, bukan melebar jauh keluar disc.
	if (boomerang_light_amount > 0.001) {
		vec2 boomerang_p = boomerang_light_pos * aspect_scale;
		float d_boomerang = length(p_aspect - boomerang_p);
		float boomerang_halo = pow(
			1.0 - smoothstep(0.0, boomerang_light_radius, d_boomerang), 1.7);
		float boomerang_core = mix(0.85, 1.0, smoothstep(
			0.0, boomerang_light_radius * 0.45, d_boomerang));
		boomerang_halo *= boomerang_core;
		float boomerang_mix = clamp(boomerang_halo * boomerang_light_amount, 0.0, 1.0);
		col *= mix(vec3(1.0), boomerang_light_tint, boomerang_mix);
		col += boomerang_light_tint * boomerang_halo * boomerang_light_amount * 0.08;
	}

	// Dash Shockwave: kilat titik post-grade di titik akhir dash,
	// memudar mengikuti umur ring (amount di-set skill). Gain oranye
	// diterapkan SETELAH tint malam supaya ledakan ring tetap hangat
	// terbaca, tidak pucat kebiruan seperti objek dunia biasa.
	if (dash_light_amount > 0.001) {
		vec2 dash_p = dash_light_pos * aspect_scale;
		float d_dash = length(p_aspect - dash_p);
		float dash_halo = pow(
			1.0 - smoothstep(0.0, dash_light_radius, d_dash), 1.5);
		float dash_core = mix(0.85, 1.0, smoothstep(
			0.0, dash_light_radius * 0.45, d_dash));
		dash_halo *= dash_core;
		float dash_mix = clamp(dash_halo * dash_light_amount, 0.0, 1.0);
		col *= mix(vec3(1.0), dash_light_tint, dash_mix);
		col += dash_light_tint * dash_halo * dash_light_amount * 0.10;
	}

	// Faktor oklusi badan player untuk gain gem/prop di bawah: pixel di
	// dalam radius badan diredam ke lantai 0.25 (transisi lembut), supaya
	// halo sumber di belakang player tidak menembus sprite karakter.
	float player_occ_d = length(p_aspect - player_light_pos * aspect_scale);
	float player_occ = mix(0.25, 1.0, smoothstep(
		player_occlusion_radius * 0.65, player_occlusion_radius * 1.1, player_occ_d));
	// Api unggun (slot 1) sengaja lebih tembus ke sprite: lantai
	// oklusi khususnya jauh lebih tinggi supaya badan Pibi ikut
	// hangat disinari api, bukan hanya tanah di sekitarnya.
	float player_occ_campfire = mix(campfire_player_floor, 1.0, smoothstep(
		player_occlusion_radius * 0.65, player_occlusion_radius * 1.1, player_occ_d));

	// Kristal EXP: maks 8 gem terdekat (di-feed player.gd). Mekanisme sama
	// seperti boomerang di atas: gain cyan diterapkan SETELAH tint malam
	// sehingga pendaran kristal tidak ikut teredam grade biru — inti HDR
	// kristal sendiri sudah ter-clamp 0..1 di awal shader ini, jadi tanpa
	// jalur post-grade ini bloom-nya mati. Antar-gem digabung max() di
	// contoh gem_light_weight supaya tumpukan gem tidak blow-out.
	float gem_halo = 0.0;
	gem_halo = max(gem_halo,
		gem_light_weight(p_aspect, gem_light_pos * aspect_scale, gem_light_amount));
	gem_halo = max(gem_halo,
		gem_light_weight(p_aspect, gem_light_pos_2 * aspect_scale, gem_light_amount_2));
	gem_halo = max(gem_halo,
		gem_light_weight(p_aspect, gem_light_pos_3 * aspect_scale, gem_light_amount_3));
	gem_halo = max(gem_halo,
		gem_light_weight(p_aspect, gem_light_pos_4 * aspect_scale, gem_light_amount_4));
	gem_halo = max(gem_halo,
		gem_light_weight(p_aspect, gem_light_pos_5 * aspect_scale, gem_light_amount_5));
	gem_halo = max(gem_halo,
		gem_light_weight(p_aspect, gem_light_pos_6 * aspect_scale, gem_light_amount_6));
	gem_halo = max(gem_halo,
		gem_light_weight(p_aspect, gem_light_pos_7 * aspect_scale, gem_light_amount_7));
	gem_halo = max(gem_halo,
		gem_light_weight(p_aspect, gem_light_pos_8 * aspect_scale, gem_light_amount_8));
	gem_halo *= player_occ;
	if (gem_halo > 0.001) {
		float gem_mix = clamp(gem_halo, 0.0, 1.0);
		col *= mix(vec3(1.0), gem_light_tint, gem_mix);
		col += gem_light_tint * gem_halo * 0.05;
	}

	// Props menyala Fase 2 (GlowProp): maks 6 sumber (api unggun selalu
	// dapat slot + yang terlihat di layar), tiap slot
	// diterapkan sendiri karena tint/radius-nya beda per jenis prop.
	// Jumlahnya sedikit dan tersebar, jadi penumpukan gain antar-slot
	// yang berdekatan masih aman di clamp akhir.
	if (prop_light_amount > 0.001) {
		float h = prop_light_weight(p_aspect,
			prop_light_pos * aspect_scale, prop_light_amount, prop_light_radius) * player_occ_campfire;
		col *= mix(vec3(1.0), prop_light_tint, clamp(h, 0.0, 1.0));
		col += prop_light_tint * h * 0.05;
	}
	if (prop_light_amount_2 > 0.001) {
		float h = prop_light_weight(p_aspect,
			prop_light_pos_2 * aspect_scale, prop_light_amount_2, prop_light_radius_2) * player_occ;
		col *= mix(vec3(1.0), prop_light_tint_2, clamp(h, 0.0, 1.0));
		col += prop_light_tint_2 * h * 0.05;
	}
	if (prop_light_amount_3 > 0.001) {
		float h = prop_light_weight(p_aspect,
			prop_light_pos_3 * aspect_scale, prop_light_amount_3, prop_light_radius_3) * player_occ;
		col *= mix(vec3(1.0), prop_light_tint_3, clamp(h, 0.0, 1.0));
		col += prop_light_tint_3 * h * 0.05;
	}
	if (prop_light_amount_4 > 0.001) {
		float h = prop_light_weight(p_aspect,
			prop_light_pos_4 * aspect_scale, prop_light_amount_4, prop_light_radius_4) * player_occ;
		col *= mix(vec3(1.0), prop_light_tint_4, clamp(h, 0.0, 1.0));
		col += prop_light_tint_4 * h * 0.05;
	}
	if (prop_light_amount_5 > 0.001) {
		float h = prop_light_weight(p_aspect,
			prop_light_pos_5 * aspect_scale, prop_light_amount_5, prop_light_radius_5) * player_occ;
		col *= mix(vec3(1.0), prop_light_tint_5, clamp(h, 0.0, 1.0));
		col += prop_light_tint_5 * h * 0.05;
	}
	if (prop_light_amount_6 > 0.001) {
		float h = prop_light_weight(p_aspect,
			prop_light_pos_6 * aspect_scale, prop_light_amount_6, prop_light_radius_6) * player_occ;
		col *= mix(vec3(1.0), prop_light_tint_6, clamp(h, 0.0, 1.0));
		col += prop_light_tint_6 * h * 0.05;
	}

	// Impact: falloff titik di ujung beam, hanya bila GDScript melaporkan
	// tabrakan nyata (impact_light_amount > 0). Beam bebas/off-screen
	// selalu 0 di sini, jadi tidak ada blob endpoint yatim. Memakai
	// beam_light_tint yang sama.
	if (impact_light_amount > 0.001) {
		vec2 impact_p = beam_impact_pos * aspect_scale;
		float d_impact = length(p_aspect - impact_p);
		float impact_halo = pow(
			1.0 - smoothstep(0.0, impact_light_radius, d_impact), 2.0);
		float impact_mix = clamp(impact_halo * impact_light_amount, 0.0, 1.0);
		col *= mix(vec3(1.0), beam_light_tint, impact_mix);
		col += beam_light_tint * impact_halo * impact_light_amount * 0.03;
	}

	// Grain halus anti-banding.
	vec2 cell = floor(SCREEN_UV * viewport_px);
	float grain = hash(cell + vec2(fract(TIME * 7.13) * 371.0, fract(TIME * 3.71) * 269.0)) - 0.5;
	col += grain * grain_strength * (1.0 - lum * 0.5);

	COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
}
