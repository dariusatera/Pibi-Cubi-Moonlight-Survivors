shader_type canvas_item;
render_mode unshaded;
// Bola api Sky Smite: bola api terbakar prosedural tanpa tekstur.
// Inti putih-kuning HDR di depan, gradasi ke oranye dan merah gelap di
// tepi, permukaan bergolak oleh noise FBM yang mengalir ke belakang
// (ekor lidah api di sisi -x lokal; rect diputar mengikuti arah jatuh).

uniform float intensity : hint_range(0.0, 10.0) = 5.2; // skala HDR inti (silau + bloom seperti beam)
uniform vec3 hot_color = vec3(1.0, 0.74, 0.08); // inti panas (biru sangat rendah supaya tetap hangat di grade malam)
uniform vec3 mid_color = vec3(1.0, 0.42, 0.10); // lidah api oranye
uniform vec3 rim_color = vec3(0.45, 0.10, 0.03); // tepi merah gelap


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
	vec2 p = (UV - vec2(0.5)) * 2.0; // -1..1, +x lokal = arah jatuh (leading edge)

	// Golakan permukaan: noise mengalir ke belakang (-x) seiring waktu.
	float n1 = fbm2(p * 3.0 + vec2(-TIME * 2.6, TIME * 0.6));
	float n2 = fbm2(p * 6.5 + vec2(-TIME * 4.2, 3.7));
	vec2 pp = p + vec2((n1 - 0.5) * 0.34, (n2 - 0.5) * 0.22);
	// Lidah api ekor: titik di belakang (+-x) ditarik lebih jauh keluar.
	float tail = smoothstep(0.1, -0.9, pp.x) * 0.22;
	float r = length(pp * vec2(0.82, 1.08)) + tail * smoothstep(0.3, 1.0, length(pp));

	// Panas: inti di depan (+x) dan pusat, dingin ke tepi & ekor.
	float heat = clamp(1.0 - smoothstep(0.05, 0.95, r), 0.0, 1.0);
	heat += smoothstep(0.1, 0.9, p.x) * (1.0 - clamp(r, 0.0, 1.0)) * 0.35;
	float flicker = 0.9 + 0.1 * sin(TIME * 31.0) * sin(TIME * 13.7);

	vec3 col = rim_color;
	col = mix(col, mid_color * 2.1, smoothstep(0.12, 0.50, heat));
	col = mix(col, hot_color * intensity * flicker, smoothstep(0.38, 0.85, heat));
	// Bercak pijar kecil di permukaan.
	float sparkle = pow(vnoise(p * 11.0 + vec2(-TIME * 5.0, TIME * 2.0)), 3.0);
	col += vec3(1.0, 0.75, 0.35) * sparkle * heat * 1.6;
	// Halo silau di sekitar bola (bloom shader-side, seperti sheath beam):
	// pendaran oranye HDR rapat di bola, bukan kabut lebar ke tanah.
	col += vec3(1.0, 0.55, 0.18) * exp(-pow(r / 0.50, 2.0)) * 0.55;

	float alpha = 1.0 - smoothstep(0.90, 1.15, r);
	COLOR = vec4(col, alpha);
}
