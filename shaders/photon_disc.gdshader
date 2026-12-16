shader_type canvas_item;
render_mode blend_add, unshaded;
// Cakram cahaya Photon Boomerang: inti putih HDR tipis di tengah,
// dua cincin cyan elektrik, tiga bilah melengkung (node yang dirotasi
// skill tiap frame), dan halo luar rapat yang padam cepat di luar
// cakram. Semua ukuran dalam piksel dunia (quad_size_px, disc_radius).
// Silau pekat di cakramnya, bukan kabut lebar di sekitarnya.

uniform vec2 quad_size_px = vec2(72.0, 72.0); // ukuran quad dunia saat spawn
uniform float disc_radius : hint_range(4.0, 64.0) = 19.0; // jari-jari cakram aktual (px)
uniform vec3 disc_color : source_color = vec3(0.40, 1.05, 1.35); // cyan elektrik HDR
uniform float core_energy : hint_range(0.0, 8.0) = 4.5; // inti putih di tengah
uniform float halo_strength : hint_range(0.0, 2.0) = 0.38; // pendaran rapat di luar tepi cakram


void fragment() {
	vec2 px = (UV - 0.5) * quad_size_px; // piksel dunia relatif pusat cakram
	float r = length(px);
	float ang = atan(px.y, px.x);

	// Bilah melengkung: pola 3-fold yang terpilin terhadap radius.
	float blade_wave = 0.5 + 0.5 * cos(ang * 3.0 - r * 0.16);
	float blades = pow(blade_wave, 5.0)
		* smoothstep(disc_radius, disc_radius * 0.30, r)
		* smoothstep(3.0, 8.0, r);

	// Dua cincin konsentris tipis di dalam cakram.
	float ring1 = exp(-pow((r - disc_radius * 0.82) / 2.0, 2.0));
	float ring2 = exp(-pow((r - disc_radius * 0.45) / 1.6, 2.0));

	// Isian samar di dalam cakram supaya tidak kosong di antara bilah.
	float fill = (1.0 - smoothstep(disc_radius * 0.55, disc_radius, r)) * 0.08;

	// Inti putih panas tipis di tengah.
	float core = exp(-pow(r / 5.5, 2.0));

	// Halo luar rapat: padam eksponensial di luar tepi cakram.
	float halo = exp(-max(r - disc_radius, 0.0) / 9.0) * halo_strength
		* step(disc_radius, r);

	vec3 core_col = mix(disc_color, vec3(1.0), 0.65);
	vec3 col = disc_color * (blades * 1.9 + ring1 * 1.8 + ring2 * 1.4 + fill + halo)
		+ core_col * core * core_energy;

	float coverage = clamp(
		max(blades, max(ring1, ring2)) + fill + core + halo * 0.8, 0.0, 1.0);
	COLOR = vec4(col, coverage);
}
