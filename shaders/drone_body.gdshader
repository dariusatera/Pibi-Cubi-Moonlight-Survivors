shader_type canvas_item;
render_mode unshaded;
// Badan Chibi Drone: siluet membulat dengan gradasi biru baja, panel
// perut, highlight kaca, disc rotor berputar samar di atas badan,
// mast, dan beacon hangat kecil. Mata bercahaya digambar quad terpisah
// (drone_eyes.gdshader, blend_add) supaya bisa HDR untuk bloom tanpa
// mencuci badan. Semua ukuran dalam piksel dunia (quad_size_px).
// Layer digabung manual ala "over" karena blend normal hanya punya
// satu output RGBA.

uniform vec2 quad_size_px = vec2(48.0, 42.0); // ukuran quad dunia saat spawn
uniform vec3 top_color : source_color = vec3(0.62, 0.82, 1.0); // atap badan terang
uniform vec3 bottom_color : source_color = vec3(0.22, 0.38, 0.66); // bawah badan baja
uniform vec3 rim_color : source_color = vec3(0.10, 0.16, 0.30); // outline gelap tepi badan


// Membentuk elips ternormalisasi: 0 di pusat c, 1 di tepi, dari radii.
float ellipse_d(vec2 p, vec2 c, vec2 radii) {
	vec2 q = (p - c) / radii;
	return length(q);
}


void fragment() {
	vec2 px = (UV - 0.5) * quad_size_px; // piksel dunia relatif pusat badan

	vec3 col = vec3(0.0);
	float alpha = 0.0;

	// 1) Bayangan jatuh lembut di bawah badan.
	float shadow_d = ellipse_d(px, vec2(0.0, 10.0), vec2(15.0, 5.0));
	float shadow_a = (1.0 - smoothstep(0.75, 1.05, shadow_d)) * 0.28;
	col = mix(col, vec3(0.02, 0.03, 0.06), shadow_a * (1.0 - alpha));
	alpha += shadow_a * (1.0 - alpha);

	// 3) Badan utama: elips membulat + kubah atas, gradasi vertikal.
	float body_d = ellipse_d(px, vec2(0.0, 2.0), vec2(17.0, 13.0));
	float dome_d = ellipse_d(px, vec2(0.0, -6.0), vec2(13.0, 9.0));
	float body_cov = 1.0 - smoothstep(0.92, 1.06, min(body_d, dome_d));
	vec3 body_col = mix(top_color, bottom_color, smoothstep(-12.0, 14.0, px.y));
	col = mix(col, body_col, body_cov * (1.0 - alpha));
	alpha += body_cov * (1.0 - alpha);

	// 4) Panel perut lebih terang di sepertiga bawah.
	float belly_d = ellipse_d(px, vec2(0.0, 6.0), vec2(10.0, 7.0));
	float belly_a = (1.0 - smoothstep(0.85, 1.05, belly_d)) * 0.55 * body_cov;
	vec3 belly_col = mix(bottom_color, top_color, 0.45);
	col = mix(col, belly_col, belly_a * (1.0 - alpha));
	alpha += belly_a * (1.0 - alpha);

	// 5) Highlight kaca kecil di kiri atas kubah.
	float hi_d = ellipse_d(px, vec2(-6.0, -8.0), vec2(5.0, 3.0));
	float hi_a = (1.0 - smoothstep(0.6, 1.0, hi_d)) * 0.65 * body_cov;
	col = mix(col, vec3(1.0), hi_a * (1.0 - alpha));
	alpha += hi_a * (1.0 - alpha);

	// 5b) Disc rotor berputar: elips pipih di atas badan digambar
	// SETELAH badan supaya piringannya terbaca utuh dari atas (top-down).
	vec2 rotor_c = vec2(0.0, -13.0);
	float rotor_d = ellipse_d(px, rotor_c, vec2(23.0, 8.0));
	float rotor_ang = atan(px.y - rotor_c.y, px.x - rotor_c.x);
	float spokes = 0.5 + 0.5 * sin(rotor_ang * 2.0 - TIME * 28.0);
	float rotor_band = step(0.30, rotor_d) * (1.0 - smoothstep(0.85, 1.05, rotor_d));
	// Disc gelap dengan streak terang berputar: kontras terhadap kolam
	// cahaya terang di tanah maupun badan biru di bawahnya.
	vec3 rotor_col = mix(vec3(0.13, 0.18, 0.28), vec3(0.90, 0.95, 1.0), spokes * 0.65);
	float rotor_a = rotor_band * (0.38 + 0.30 * spokes);
	col = mix(col, rotor_col, rotor_a * (1.0 - alpha));
	alpha += rotor_a * (1.0 - alpha);

	// 6) Outline gelap tipis mengikuti siluet penuh (badan + kubah)
	// supaya bentuknya terbaca di malam.
	float sil_d = min(body_d, dome_d);
	float rim_band = (1.0 - smoothstep(0.0, 0.10, abs(sil_d - 0.97))) * body_cov;
	col = mix(col, rim_color, rim_band * 0.85 * (1.0 - alpha));
	alpha += rim_band * 0.85 * (1.0 - alpha);

	// 7) Mast rotor + beacon hangat di ujungnya.
	float mast = step(abs(px.x), 1.6) * step(-13.0, px.y) * step(px.y, -4.0);
	float mast_a = mast * 0.9;
	col = mix(col, vec3(0.16, 0.20, 0.30), mast_a * (1.0 - alpha));
	alpha += mast_a * (1.0 - alpha);
	float beacon_d = length(px - vec2(0.0, -13.0));
	float beacon = (1.0 - smoothstep(1.2, 2.2, beacon_d)) * (0.75 + 0.25 * sin(TIME * 5.0));
	col = mix(col, vec3(2.2, 1.5, 0.5), beacon * (1.0 - alpha));
	alpha += beacon * (1.0 - alpha);

	COLOR = vec4(col, alpha);
}
