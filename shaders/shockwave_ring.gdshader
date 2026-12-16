shader_type canvas_item;
render_mode unshaded;
// Gelombang kejut tanah Sky Smite: cincin debu/energi putih-krem
// berpinggiran luar runcing bergerigi (spiky anime shockwave) mengembang
// cepat (ring_progress 0..1 dalam 0.3 dtk) + garis percikan oranye
// radial + bekas gosong gelap (scorch_alpha) di tengah yang memudar
// perlahan. Dipakai pada ColorRect di bawah induk berskala (1, 0.78).

uniform float ring_progress : hint_range(0.0, 1.0) = 0.0; // 0..1 animasi cincin
uniform float scorch_alpha : hint_range(0.0, 1.0) = 0.0; // 0..1 kepekatan gosong
uniform float target_radius_p : hint_range(0.05, 1.0) = 0.53; // radius skill dalam satuan p
uniform vec3 ring_color = vec3(1.0, 0.95, 0.85);
uniform vec3 ray_color = vec3(1.0, 0.55, 0.18);


float hash12(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash12(i);
	float b = hash12(i + vec2(1.0, 0.0));
	float c = hash12(i + vec2(0.0, 1.0));
	float d = hash12(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm2(vec2 p) {
	return vnoise(p) * 0.55 + vnoise(p * 2.13) * 0.30 + vnoise(p * 4.41) * 0.15;
}


void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.0; // -1..1 melintasi rect
	float r = length(p);
	float ang = atan(p.y, p.x);
	vec2 circ = vec2(cos(ang), sin(ang)); // titik lingkar: noise mulus tanpa seam

	// Radius cincin mengembang keluar dengan ease-out, pinggiran luar
	// bergerigi oleh noise sudut (spike).
	float eased = 1.0 - pow(1.0 - ring_progress, 2.0);
	float ring_r = target_radius_p * mix(0.25, 2.1, eased);
	float spike = (fbm2(circ * 2.6 + vec2(7.3)) - 0.5) * 0.38 * ring_r;
	float d_edge = r - (ring_r + spike);
	float ring_band = (1.0 - smoothstep(0.0, 0.16, abs(d_edge)))
		* pow(1.0 - ring_progress, 1.5);
	// Garis percikan oranye radial mengikuti pita (pola sudut tajam).
	float rays = pow(0.5 + 0.5 * sin(ang * 22.0 + fbm2(circ * 3.1) * 6.0), 6.0)
		* (1.0 - smoothstep(0.0, 0.30, abs(d_edge + 0.05)))
		* pow(1.0 - ring_progress, 1.2);

	// Gosong di tengah: disc gelap berbatas noise, memudar lewat scorch_alpha.
	float scorch_edge = fbm2(p * 5.0 + vec2(3.1));
	float sr = r / max(target_radius_p, 0.001);
	float scorch = scorch_alpha
		* (1.0 - smoothstep(0.72, 1.05, sr + (scorch_edge - 0.5) * 0.55));

	// Krim hangat dengan biru rendah: nilai biru tinggi terlihat biru
	// pucat setelah grade malam di screen shader.
	vec3 cream = vec3(2.3, 1.55, 0.60);
	vec3 rgb = mix(vec3(0.04, 0.03, 0.03), cream, clamp(ring_band * 1.6, 0.0, 1.0));
	rgb += ray_color * rays * 1.6;
	float alpha = clamp(max(scorch, ring_band) + rays * 0.8, 0.0, 1.0);
	// Fade di batas rect.
	float edge = 1.0 - smoothstep(0.97, 1.05, r);
	COLOR = vec4(rgb, alpha * edge);
}
