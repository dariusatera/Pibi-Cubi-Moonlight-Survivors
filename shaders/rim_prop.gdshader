shader_type canvas_item;
render_mode unshaded;
// Rim cahaya bulan untuk sprite props statis (pohon, semak, banner,
// barel, dll; referensi Moonlight God Rays + Rim Lighting). Prinsipnya
// sama dengan rim di character_lighting.gdshader: tepi sprite yang sisi
// luarnya menghadap bulan (atas-kiri) diterangi dari sampling alpha
// tetangga di luar siluet. Sengaja TANPA tint/grading sendiri — grade
// malam tetap diterapkan screen_lighting setelahnya, jadi rim ikut
// kebiruan dan menyatu dengan suasana malam.
// Dipakai bersama sebagai satu ShaderMaterial untuk banyak Sprite2D.

uniform vec3 moon_rim_color : source_color = vec3(0.65, 0.78, 1.00); // biru bulan pucat (seperti moon_rim_color karakter)
uniform vec2 moon_light_dir = vec2(-0.55, -0.835); // arah menuju bulan dalam UV (atas-kiri; satuan bebas, hanya arah yang dipakai)
uniform float rim_strength : hint_range(0.0, 1.5) = 0.45; // kekuatan rim bulan pada tepi sprite
uniform float rim_width_px : hint_range(0.5, 4.0) = 1.5; // lebar sampel tepi dalam piksel tekstur


void fragment() {
	float alpha_out = texture(TEXTURE,
		UV + moon_light_dir * TEXTURE_PIXEL_SIZE * rim_width_px).a;
	float rim = clamp(COLOR.a - alpha_out, 0.0, 1.0);
	COLOR.rgb += moon_rim_color * rim * rim_strength;
}
