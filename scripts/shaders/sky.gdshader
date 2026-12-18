shader_type sky;
// Flyby Motorsports cinematic sky (GL Compatibility safe: no cubemap reads,
// pure procedural gradient + sun/moon disc + stars + fbm clouds).

uniform vec3 top_color : source_color = vec3(0.08, 0.28, 0.66);
uniform vec3 horizon_color : source_color = vec3(0.62, 0.80, 0.94);
uniform vec3 ground_color : source_color = vec3(0.20, 0.25, 0.28);
uniform vec3 horizon_glow_color : source_color = vec3(1.0, 0.80, 0.55);
uniform float horizon_glow = 0.35;
uniform float gradient_power = 0.48;

uniform vec3 sun_dir = vec3(0.3, 0.6, 0.5);
uniform vec3 sun_color : source_color = vec3(1.0, 0.94, 0.80);
uniform float sun_size = 0.025;
uniform float sun_glow = 1.0;

uniform float star_intensity = 0.0;
uniform float star_density = 0.070;
uniform float moon_amount = 0.0;
uniform vec3 moon_dir = vec3(-0.4, 0.6, -0.5);
uniform float moon_size = 0.04;

uniform float cloud_amount = 0.45;
uniform float cloud_opacity = 0.85;
uniform vec3 cloud_color : source_color = vec3(1.0, 0.98, 0.94);
uniform vec3 cloud_shadow_color : source_color = vec3(0.55, 0.63, 0.78);
uniform float cloud_speed = 0.012;
uniform float exposure = 1.0;

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash12(i);
	float b = hash12(i + vec2(1.0, 0.0));
	float c = hash12(i + vec2(0.0, 1.0));
	float d = hash12(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm4(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	mat2 rot = mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80));
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p = rot * p * 2.03 + vec2(13.7, 7.1);
		a *= 0.5;
	}
	return v;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float h = dir.y;
	float up = clamp(h, 0.0, 1.0);

	// --- base gradient -----------------------------------------------------
	float g = pow(up, gradient_power);
	vec3 col = mix(horizon_color, top_color, g);
	// Low horizon haze band bridges sky and fog.
	float haze = exp(-up * 9.0);
	col = mix(col, horizon_color * 1.08, haze * 0.35);

	// --- warm/cool glow on the sun side of the horizon ----------------------
	float sd = dot(dir, normalize(sun_dir));
	float sd_pos = max(sd, 0.0);
	col += horizon_glow_color * (exp(-up * 6.0) * pow(sd_pos, 2.2) * horizon_glow);
	col += horizon_glow_color * (pow(sd_pos, 10.0) * 0.30 * horizon_glow);

	// --- stars (night) -------------------------------------------------------
	if (star_intensity > 0.001 && h > 0.0) {
		vec3 p = dir * 150.0;
		vec3 p2 = dir * 290.0;
		for (int layer = 0; layer < 2; layer++) {
			vec3 pp = (layer == 0) ? p : p2;
			vec3 cell = floor(pp);
			float rnd = hash13(cell + float(layer) * 17.0);
			if (rnd > 0.985) {
				vec3 f = fract(pp) - 0.5;
				float d = length(f);
				float tw = 0.62 + 0.38 * sin(TIME * (1.8 + rnd * 3.0) + rnd * 93.0);
				float core = smoothstep(0.34, 0.03, d);
				vec3 sc = mix(vec3(0.72, 0.84, 1.0), vec3(1.0, 0.88, 0.72), fract(rnd * 31.7));
				col += sc * core * tw * star_intensity * (layer == 0 ? 1.15 : 0.75) * smoothstep(0.0, 0.22, up);
			}
		}
		// faint milky band
		float band = exp(-pow(dot(dir, normalize(vec3(0.35, 0.42, -0.84))) * 3.4, 2.0));
		float dust = 0.55 + 0.45 * vnoise(dir.xz * 9.0 + dir.y * 4.0);
		col += vec3(0.10, 0.15, 0.30) * band * dust * star_intensity * 0.30 * smoothstep(0.02, 0.35, up);
	}

	// --- moon ---------------------------------------------------------------
	if (moon_amount > 0.001) {
		vec3 md3 = normalize(moon_dir);
		float md = dot(dir, md3);
		float mdisc = smoothstep(1.0 - moon_size, 1.0 - moon_size * 0.72, md);
		// subtle maria/crater mottling in the disc
		float mott = 0.74 + 0.26 * vnoise(dir.xy * 190.0 + dir.z * 40.0);
		float halo = pow(max(md, 0.0), 42.0) * 0.45 + pow(max(md, 0.0), 8.0) * 0.10;
		col += vec3(0.82, 0.89, 1.0) * mdisc * mott * 1.55 * moon_amount;
		col += vec3(0.28, 0.42, 0.78) * halo * moon_amount;
	}

	// --- sun disc + halo -----------------------------------------------------
	if (sun_glow > 0.001) {
		float disc = smoothstep(1.0 - sun_size, 1.0 - sun_size * 0.55, sd);
		float halo = pow(sd_pos, 48.0) * 0.42 + pow(sd_pos, 420.0) * 1.2;
		col += sun_color * (disc * 2.6 + halo) * sun_glow;
		// warm bloom smeared along the horizon near the sun
		col += sun_color * horizon_glow_color * pow(sd_pos, 5.0) * exp(-up * 4.5) * 0.28 * sun_glow;
	}

	// --- clouds -------------------------------------------------------------
	if (cloud_amount > 0.001) {
		float denom = max(h + 0.16, 0.04);
		vec2 cuv = dir.xz / denom;
		vec2 wind = vec2(TIME * cloud_speed, TIME * cloud_speed * 0.35);
		float n = fbm4(cuv * 0.85 + wind);
		float n2 = fbm4(cuv * 2.15 - wind * 1.7 + vec2(5.2, 1.3));
		float shape = n * 0.78 + n2 * 0.22;
		float cov = 1.0 - cloud_amount;
		float cl = smoothstep(cov - 0.07, cov + 0.24, shape);
		cl *= smoothstep(-0.015, 0.14, h);
		// fade clouds toward the zenith so the gradient stays deep
		cl *= mix(1.0, 0.55, smoothstep(0.25, 0.95, up));
		float lit = smoothstep(0.28, 0.78, n2 * 0.55 + n * 0.45 + 0.18 * (1.0 - up));
		vec3 ccol = mix(cloud_shadow_color, cloud_color, lit);
		ccol += sun_color * pow(sd_pos, 5.0) * 0.35 * sun_glow;
		ccol += horizon_glow_color * exp(-up * 5.0) * pow(sd_pos, 1.5) * 0.35 * horizon_glow;
		col = mix(col, ccol, clamp(cl * cloud_opacity, 0.0, 1.0));
	}

	// --- below horizon -------------------------------------------------------
	vec3 ground = mix(ground_color, horizon_color * 0.55, exp(-abs(h) * 6.0) * 0.4);
	col = mix(ground, col, smoothstep(-0.045, 0.015, h));

	COLOR = col * exposure;
}
