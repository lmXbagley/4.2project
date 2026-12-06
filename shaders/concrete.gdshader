shader_type spatial;
render_mode cull_back;

// Procedural brutalist concrete: formwork ties, panel seams, cracks,
// weathering stains, moisture streaks. Triplanar in world space.

uniform vec3 base_color : source_color = vec3(0.56, 0.55, 0.53);
uniform float seam_scale = 0.08;
uniform float detail_scale = 0.35;
uniform float weathering : hint_range(0.0, 1.0) = 0.5;
uniform float moisture : hint_range(0.0, 1.0) = 0.4;
uniform float crack_amount : hint_range(0.0, 1.0) = 0.5;
uniform float tie_spacing = 3.0;

varying vec3 wpos;
varying vec3 wnormal;

float hash13(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float vnoise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(hash13(i), hash13(i + vec3(1, 0, 0)), f.x),
			mix(hash13(i + vec3(0, 1, 0)), hash13(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash13(i + vec3(0, 0, 1)), hash13(i + vec3(1, 0, 1)), f.x),
			mix(hash13(i + vec3(0, 1, 1)), hash13(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float fbm(vec3 p) {
	float a = 0.5;
	float s = 0.0;
	for (int i = 0; i < 4; i++) {
		s += a * vnoise(p);
		p *= 2.17;
		a *= 0.5;
	}
	return s;
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnormal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 wn = normalize(wnormal);
	vec3 bw = abs(wn);
	vec3 w = pow(bw, vec3(4.0));
	w /= (w.x + w.y + w.z);

	vec3 tp = wpos * detail_scale;
	float n1 = fbm(tp);
	float n2 = vnoise(tp * 4.0);

	// Albedo: porous base + fine grain.
	vec3 col = base_color * (0.82 + n1 * 0.34 + (n2 - 0.5) * 0.10);

	// Panel seams (formwork joints).
	vec3 gp = wpos * seam_scale;
	vec3 g = abs(fract(gp) - 0.5);
	float seam = smoothstep(0.40, 0.5, max(g.x, max(g.y, g.z)));
	col *= 1.0 - seam * 0.28;

	// Formwork tie discs on vertical surfaces.
	float vert = 1.0 - smoothstep(0.6, 0.8, bw.y);
	vec2 fc = fract(vec2(wpos.x + wpos.z, wpos.y) / tie_spacing) - 0.5;
	float tie = smoothstep(0.055, 0.03, length(fc)) * vert;
	col = mix(col, col * 0.62, tie);
	col += vec3(0.02) * tie; // slight rust ring highlight

	// Cracks: ridged noise thin lines.
	float r = 1.0 - abs(2.0 * fbm(tp * 0.7 + 11.0) - 1.0);
	float crack = smoothstep(0.94 - crack_amount * 0.06, 0.995, r);
	col *= 1.0 - crack * 0.55;

	// Weathering: large dirty patches.
	float stain = fbm(tp * 0.12 + 31.0);
	col *= 1.0 - stain * weathering * 0.5;

	// Moisture: vertical streaks, darker + glossier.
	float ms = fbm(vec3(wpos.x * 0.25, wpos.y * 0.045, wpos.z * 0.25) + 7.0);
	float wet = smoothstep(0.55, 0.8, ms) * moisture * vert;
	col = mix(col, col * 0.72 + vec3(0.0, 0.004, 0.008), wet);

	// Grime collects at horizontal up-facing edges: subtle.
	float up_grime = smoothstep(0.7, 0.95, bw.y) * n2 * 0.15;
	col *= 1.0 - up_grime;

	ALBEDO = col;
	ROUGHNESS = clamp(0.82 - wet * 0.45 + (n2 - 0.5) * 0.15, 0.25, 1.0);
	SPECULAR = 0.3;
}
