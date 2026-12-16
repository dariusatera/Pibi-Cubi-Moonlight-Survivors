shader_type canvas_item;
render_mode blend_add, unshaded;
// Mata bercahaya Chibi Drone: dua titik HDR mengikuti arah pandang
// (look_dir, di-set skill dari arah tembak terakhir). Quad kecil
// terpisah di atas badan supaya inti mata bisa > 1 untuk bloom tanpa
// mencuci warna badan. Inti tipis + halo rapat di sekelilingnya.

uniform vec2 quad_size_px = vec2(26.0, 16.0); // ukuran quad dunia saat spawn
uniform vec2 look_dir = vec2(0.0, 1.0); // arah pandang dalam ruang piksel dunia
uniform vec3 eye_color : source_color = vec3(0.65, 1.0, 1.2); // cyan kebiruan terang
uniform float eye_energy : hint_range(0.0, 6.0) = 1.9; // inti HDR mata
uniform float halo_strength : hint_range(0.0, 2.0) = 0.18; // pendaran rapat di sekitar mata


void fragment() {
	vec2 px = (UV - 0.5) * quad_size_px; // piksel dunia relatif pusat quad mata
	vec2 offset = look_dir * 3.5; // mata bergeser mengikuti arah pandang
	float d = min(
		length(px - (vec2(-6.0, 0.0) + offset)),
		length(px - (vec2(6.0, 0.0) + offset)));

	float core = exp(-pow(d / 2.0, 2.0));
	float halo = exp(-pow(d / 5.5, 2.0)) * halo_strength;
	vec3 col = eye_color * (core * eye_energy + halo * 1.2);
	float coverage = clamp(core + halo, 0.0, 1.0);
	COLOR = vec4(col, coverage);
}
