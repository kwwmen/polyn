shader_type sky;

uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform vec3 moon_dir = vec3(0.42, 0.62, -0.66);

uniform float night : hint_range(0.0, 1.0) = 0.0;
uniform float dusk : hint_range(0.0, 1.0) = 0.0;
uniform float sun_disc : hint_range(0.0, 1.0) = 1.0;
uniform float moon_disc : hint_range(0.0, 1.0) = 1.0;

uniform vec3 day_zenith : source_color = vec3(0.24, 0.44, 0.72);
uniform vec3 day_horizon : source_color = vec3(0.72, 0.80, 0.86);

uniform vec3 night_zenith : source_color = vec3(0.006, 0.010, 0.030);
uniform vec3 night_horizon : source_color = vec3(0.018, 0.028, 0.065);

uniform vec3 dusk_color : source_color = vec3(0.95, 0.40, 0.14);
uniform vec3 sun_color : source_color = vec3(1.0, 0.95, 0.85);
uniform vec3 moon_color : source_color = vec3(0.88, 0.92, 1.0);

uniform float star_amount : hint_range(0.0, 1.0) = 1.0;
uniform float star_scale = 110.0;
uniform float star_brightness = 2.8;

uniform vec3 nebula_a : source_color = vec3(0.18, 0.78, 0.56);
uniform vec3 nebula_b : source_color = vec3(0.62, 0.26, 0.90);
uniform vec3 nebula_c : source_color = vec3(0.20, 0.45, 0.98);
uniform float nebula_strength : hint_range(0.0, 2.0) = 0.8;


float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}


vec3 hash33(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}


float vnoise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);

	float n000 = hash13(i);
	float n100 = hash13(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash13(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash13(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash13(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash13(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash13(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash13(i + vec3(1.0, 1.0, 1.0));

	float nx00 = mix(n000, n100, f.x);
	float nx10 = mix(n010, n110, f.x);
	float nx01 = mix(n001, n101, f.x);
	float nx11 = mix(n011, n111, f.x);

	return mix(mix(nx00, nx10, f.y), mix(nx01, nx11, f.y), f.z);
}


float fbm(vec3 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += vnoise(p) * a;
		p *= 2.11;
		a *= 0.5;
	}
	return v;
}


void sky() {
	vec3 d = normalize(EYEDIR);
	float up = clamp(d.y, 0.0, 1.0);
	float t = pow(up, 0.42);

	vec3 day_c = mix(day_horizon, day_zenith, t);
	vec3 night_c = mix(night_horizon, night_zenith, t);
	vec3 col = mix(day_c, night_c, night);

	float sun_align = max(dot(d, normalize(sun_dir)), 0.0);
	float moon_align = max(dot(d, normalize(moon_dir)), 0.0);

	float horizon_band = pow(1.0 - up, 4.0);
	col += dusk_color * dusk * (pow(sun_align, 4.0) * 1.5 + 0.06) * horizon_band;

	float disc = smoothstep(0.99955, 0.99985, sun_align);
	col += sun_color * disc * sun_disc * 9.0;

	float moon_core = smoothstep(0.99935, 0.99978, moon_align);
	float moon_halo = pow(moon_align, 700.0) * 0.30 + pow(moon_align, 40.0) * 0.025;
	col += (moon_color * moon_core * 2.4 + moon_color * moon_halo) * moon_disc;

	float star_vis = night * star_amount * smoothstep(0.0, 0.14, d.y);
	if (star_vis > 0.001) {
		vec3 sp = d * star_scale;
		vec3 cell = floor(sp);
		vec3 r = hash33(cell);
		float s = 0.0;
		vec3 tint = vec3(1.0);

		if (r.z > 0.962) {
			vec3 center = cell + 0.5 + (r - 0.5) * 0.45;
			float dist = length(sp - center);
			float size = 0.18 + r.x * 0.28;
			s = 1.0 - smoothstep(size * 0.30, size, dist);
			s *= 0.30 + r.y * 0.70;
			tint = mix(vec3(0.72, 0.82, 1.0), vec3(1.0, 0.90, 0.74), r.x);
		}

		float tw = 0.80 + 0.20 * sin(TIME * 2.3 + r.x * 61.0);
		col += tint * s * star_brightness * tw * star_vis;
	}

	float neb_vis = night * nebula_strength * smoothstep(-0.05, 0.25, d.y);
	if (neb_vis > 0.001) {
		vec3 np = d * 2.2;
		float n1 = fbm(np);
		float n2 = fbm(np * 2.9 + vec3(13.0, 5.0, 7.0));
		float n3 = fbm(np * 0.5 + vec3(3.0, 9.0, 1.0));

		float band = smoothstep(0.40, 0.92, n3);
		float cloud = smoothstep(0.40, 0.78, n1 * 0.60 + n2 * 0.40);

		vec3 nc = mix(nebula_a, nebula_b, smoothstep(0.28, 0.80, n2));
		nc = mix(nc, nebula_c, smoothstep(0.52, 0.94, n1));

		col += nc * cloud * band * neb_vis * 1.15;
	}

	COLOR = col;
}