shader_type canvas_item;
// Shader shading karakter v3 (dipakai pada AnimatedSprite2D di player.tscn):
//   - gradasi atas diterangi / bawah lebih gelap (siang hangat, malam biru
//     bulan; dipilih lewat `night_strength`, 0 = preset siang lama)
//   - band cel-shading satu langkah di sepertiga bawah sprite
//   - rim light di tepi sprite yang menghadap arah bidikan
//     (uniform light_dir di-set player.gd dari sudut aim; saat idle
//     isinya arah hadap terakhir). Malam hari rim dikunci ke arah bulan
//     (atas-kiri, moon_light_dir) agar tepinya kena cahaya bulan seperti
//     referensi Moonlight God Rays + Rim Lighting. Rim dideteksi dari
//     sampling alpha tetangga di luar siluet sprite.
//
// UV.y di sini 0 di atas frame sampai 1 di bawah frame, jadi gradasinya
// mengikuti tiap frame animasi apa pun arahnya.

uniform float top_brightness : hint_range(0.0, 0.4) = 0.10;
uniform float bottom_shade : hint_range(0.0, 0.4) = 0.12;
uniform float rim_strength : hint_range(0.0, 1.0) = 0.35;
uniform vec2 light_dir = vec2(0.0, -1.0); // arah sumber cahaya dalam UV (y ke bawah)

uniform vec3 warm_top = vec3(1.09, 1.03, 0.89); // siang (night_strength = 0)
uniform vec3 cool_bottom = vec3(0.96, 0.99, 1.04); // siang
uniform vec3 rim_color = vec3(1.00, 0.88, 0.55); // rim siang hangat (dulu hardcoded)

uniform float night_strength : hint_range(0.0, 1.0) = 1.0; // master malam: 1 = malam, 0 = siang
uniform float night_top_brightness : hint_range(0.0, 0.4) = 0.0;
uniform float night_bottom_shade : hint_range(0.0, 0.4) = 0.12;
uniform vec3 night_top = vec3(0.92, 0.86, 0.72); // hangat & di bawah 1.0: output figur tidak menembus threshold bloom (tidak ada kilau bocor ke rambut/topi); pool di badan yang mengompensasi
uniform vec3 night_bottom = vec3(0.90, 0.88, 0.80);
uniform vec3 moon_rim_color = vec3(0.65, 0.78, 1.00); // rim biru bulan
uniform float night_rim_strength : hint_range(0.0, 1.0) = 0.40;
uniform vec2 moon_light_dir = vec2(-0.55, -0.835); // arah menuju bulan dalam UV (atas-kiri; satuan bebas, hanya arah yang dipakai)


void fragment() {
	float t = clamp(UV.y, 0.0, 1.0);
	float eff_top_brightness = mix(top_brightness, night_top_brightness, night_strength);
	float eff_bottom_shade = mix(bottom_shade, night_bottom_shade, night_strength);
	float shade = mix(1.0 + eff_top_brightness, 1.0 - eff_bottom_shade, t);

	// Langkah cel-shading halus di bagian bawah.
	float cel_band = smoothstep(0.45, 0.55, t);
	shade *= mix(1.0, 0.94, cel_band);

	vec3 day_tint = mix(warm_top, cool_bottom, t);
	vec3 night_tint = mix(night_top, night_bottom, t);
	vec3 tint = mix(day_tint, night_tint, night_strength);
	COLOR.rgb *= shade * tint;

	// Rim light: tepi sprite yang sisi luarnya berhadapan dengan cahaya.
	// Siang mengikuti arah bidikan (light_dir); malam dikunci ke bulan.
	vec2 eff_light_dir = mix(light_dir, moon_light_dir, night_strength);
	float alpha_out = texture(TEXTURE, UV + eff_light_dir * 0.012).a;
	float rim = clamp(COLOR.a - alpha_out, 0.0, 1.0);
	vec3 eff_rim_color = mix(rim_color, moon_rim_color, night_strength);
	float eff_rim_strength = mix(rim_strength, night_rim_strength, night_strength);
	COLOR.rgb += eff_rim_color * rim * eff_rim_strength * shade;
}
