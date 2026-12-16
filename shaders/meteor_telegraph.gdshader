shader_type canvas_item;
render_mode unshaded;
// Telegraph Sky Smite di tanah: cincin luar oranye bersegmen menyala di
// tepi area ledakan + lingkaran dalam yang mengecil/mengisi seiring
// progress (0..1 selama telegraph+jatuh meteor) sampai impact.
// Dipakai pada ColorRect di bawah induk berskala (1, 0.78) (oval lantai).

uniform float progress : hint_range(0.0, 1.0) = 0.0; // 0 = mulai, 1 = impact
uniform vec3 ring_color = vec3(1.0, 0.55, 0.20); // oranye menyala
uniform vec3 fill_color = vec3(1.0, 0.62, 0.25); // oranye isian yang menutup


void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.0; // -1..1 melintasi rect
	float r = length(p);
	float ang = atan(p.y, p.x);

	// Cincin luar di tepi area (r ~0.92), segmen berputar + halo lembut.
	float seg = 0.55 + 0.45 * sin(ang * 12.0 - TIME * 4.0);
	float outer = 1.0 - smoothstep(0.012, 0.045, abs(r - 0.92));
	float outer_halo = exp(-pow((r - 0.92) / 0.07, 2.0)) * 0.35;
	float pulse = 0.85 + 0.15 * sin(TIME * 10.0);

	// Lingkaran dalam yang mengecil seiring progress + isiannya.
	float inner_r = mix(0.85, 0.16, progress);
	float inner_ring = 1.0 - smoothstep(0.008, 0.03, abs(r - inner_r));
	float fill = (1.0 - smoothstep(inner_r - 0.02, inner_r + 0.02, r))
		* (0.08 + 0.20 * progress);

	vec3 col = ring_color * (outer * seg * 1.6 + outer_halo) * pulse;
	col += vec3(1.9, 1.25, 0.45) * inner_ring;
	float alpha = clamp(outer * seg + outer_halo * 0.6 * pulse
		+ inner_ring + fill, 0.0, 1.0);
	vec3 rgb = col + fill_color * fill;
	// Fade di batas rect agar tidak ada kotak terlihat.
	float edge = 1.0 - smoothstep(0.96, 1.04, r);
	COLOR = vec4(rgb, alpha * edge);
}
