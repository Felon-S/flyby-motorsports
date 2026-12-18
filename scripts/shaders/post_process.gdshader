shader_type canvas_item;
render_mode unshaded;
// Flyby Motorsports cinematic post-process (GL Compatibility safe).
// One full-screen pass: speed radial blur + chromatic fringe + rain lens
// droplets + cheap bright-pass bloom (for night lamps / wet highlights) +
// teal-orange split tone / film contrast / saturation / vignette / grain.
// Heavy stages are switched off by the uniforms on low quality.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform vec2 screen_size = vec2(1600.0, 900.0);
uniform float time = 0.0;
uniform float speed_blur = 0.0;      // 0..1 already scaled by preset
uniform float chroma = 0.0;          // 0..1
uniform float vignette = 0.3;
uniform float grain = 0.025;
uniform float contrast = 1.1;
uniform float saturation = 1.1;
uniform float bloom = 0.0;
uniform float bloom_threshold = 0.72;
uniform float rain = 0.0;            // 0..1
uniform float rain_drops = 0.0;      // 0/1 droplet lens layer enabled
uniform float flash = 0.0;
uniform float film_curve = 0.25;
uniform float split = 1.0;
uniform float low_quality = 0.0;
uniform vec3 tint : source_color = vec3(1.0, 1.0, 1.0);
uniform vec3 shadow_tint : source_color = vec3(0.90, 1.0, 1.07);
uniform vec3 highlight_tint : source_color = vec3(1.07, 1.0, 0.91);

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

vec3 scene(vec2 uv) {
	return textureLod(screen_tex, clamp(uv, vec2(0.001), vec2(0.999)), 0.0).rgb;
}

float drop_layer(vec2 uv, float aspect, float t, float cells, float seed) {
	vec2 g = vec2(uv.x * aspect, uv.y) * cells;
	vec2 id = floor(g);
	vec2 f = fract(g) - 0.5;
	float rnd = hash12(id + seed);
	if (rnd < 0.36) {
		return 0.0;
	}
	float rnd2 = hash12(id * 1.73 + seed + 3.1);
	float fall = fract(t * (0.025 + 0.055 * rnd2) + rnd * 3.7);
	vec2 c = vec2((rnd2 - 0.5) * 0.55, mix(-0.62, 0.62, fall));
	vec2 d = f - c;
	float r = 0.050 + 0.085 * rnd2;
	// teardrop: pointed toward the top (sliding down)
	float shape = length(d * vec2(1.0, 1.0 + max(-d.y, 0.0) * 4.0));
	float m = smoothstep(r, r * 0.45, shape);
	// thin wet trail above the head
	float tail = smoothstep(r * 0.34, 0.0, abs(d.x)) * smoothstep(-r * 0.3, r * 0.2, -d.y) * smoothstep(0.62, 0.0, -d.y) * 0.45;
	return clamp(m + tail * (1.0 - m), 0.0, 1.0);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 c = uv - 0.5;
	float aspect = screen_size.x / max(screen_size.y, 1.0);
	float dist = length(c * vec2(1.0, 1.0 / aspect) * 2.0);
	vec2 dir = c * vec2(1.0, 1.0);

	// --- 1. speed radial blur (edge smear, sharp centre) ---------------------
	vec3 col;
	if (speed_blur > 0.002) {
		vec3 acc = vec3(0.0);
		float wsum = 0.0;
		float max_stretch = 0.085 * speed_blur * (0.35 + dist * dist * 1.5);
		for (int i = 0; i <= 6; i++) {
			float f = float(i) / 6.0;
			float w = 1.0 - f * 0.72;
			acc += scene(uv - dir * max_stretch * f) * w;
			wsum += w;
		}
		col = acc / wsum;
	} else {
		col = scene(uv);
	}

	// --- 2. chromatic aberration (radial fringe, grows to the edges) ---------
	if (chroma > 0.002) {
		vec2 off = c * (0.0025 + dist * 0.0065) * chroma * (1.0 + speed_blur * 0.8);
		float r = scene(uv + off).r;
		float b = scene(uv - off).b;
		col.r = mix(col.r, r, 0.75);
		col.b = mix(col.b, b, 0.75);
	}

	// --- 3. rain droplets on the lens ---------------------------------------
	if (rain > 0.01 && rain_drops > 0.5) {
		float m1 = drop_layer(uv, aspect, time, 5.0, 11.0);
		float m2 = drop_layer(uv + vec2(0.37, 0.11), aspect, time * 1.2, 8.5, 47.0);
		if (m1 > 0.001) {
			// simple refraction: sample the scene slightly toward the drop rim
			vec2 g = vec2(uv.x * aspect, uv.y) * 5.0;
			vec2 f = fract(g) - 0.5;
			vec3 refr = scene(uv - (f - floor(f + 0.5)) * 0.040 * m1);
			vec3 drop_col = refr * 1.14 + vec3(0.055, 0.07, 0.085);
			float rim = smoothstep(0.30, 0.62, m1) * (1.0 - smoothstep(0.62, 0.95, m1));
			drop_col += vec3(0.22, 0.27, 0.36) * rim;
			col = mix(col, drop_col, m1 * 0.85 * rain);
		}
		if (m2 > 0.001) {
			vec2 g = vec2((uv.x + 0.37) * aspect, (uv.y + 0.11)) * 8.5;
			vec2 f = fract(g) - 0.5;
			vec3 refr = scene(uv - (f - floor(f + 0.5)) * 0.028 * m2);
			vec3 drop_col2 = refr * 1.10 + vec3(0.045, 0.055, 0.07);
			float rim2 = smoothstep(0.35, 0.65, m2) * (1.0 - smoothstep(0.65, 0.95, m2));
			drop_col2 += vec3(0.18, 0.23, 0.32) * rim2;
			col = mix(col, drop_col2, m2 * 0.68 * rain);
		}
	}

	// --- 4. bright-pass bloom (lamps, sun glints, wet specular) --------------
	if (bloom > 0.002) {
		vec3 bl = vec3(0.0);
		float wsum = 0.0;
		for (int i = 0; i < 8; i++) {
			float a = float(i) * 0.785398 + 0.3;
			float rad = (i < 4) ? 0.0075 : 0.021;
			vec2 ofs = vec2(cos(a) / aspect, sin(a)) * rad * 2.0;
			// Clamp HDR taps so stacked additive sprites (flames, brake
			// discs, lamps) can never avalanche the bloom into a whiteout.
			vec3 s = min(scene(uv + ofs), vec3(2.0));
			float br = max(max(s.r, s.g), s.b);
			float w = smoothstep(bloom_threshold, bloom_threshold + 0.38, br);
			bl += s * w;
			wsum += w;
		}
		// also include a tight centre bright pass
		vec3 sc = min(scene(uv), vec3(2.0));
		float cbr = max(max(sc.r, sc.g), sc.b);
		bl += sc * smoothstep(bloom_threshold, bloom_threshold + 0.38, cbr) * 2.0;
		col += (bl / 10.0) * bloom;
	}

	// --- 5. cinematic grade ---------------------------------------------------
	col *= tint;
	// filmic contrast around 0.5
	col = (col - 0.5) * contrast + 0.5;
	col = max(col, vec3(0.0));
	// slight filmic S-curve
	vec3 s_curve = col * col * (3.0 - 2.0 * clamp(col, 0.0, 1.0));
	col = mix(col, s_curve, film_curve);
	// teal / orange split tone
	float lum = dot(col, vec3(0.2126, 0.7152, 0.0722));
	float sh = (1.0 - smoothstep(0.0, 0.52, lum)) * split;
	float hi = smoothstep(0.42, 0.98, lum) * split;
	col *= mix(vec3(1.0), shadow_tint, sh * 0.62);
	col *= mix(vec3(1.0), highlight_tint, hi * 0.55);
	// saturation
	lum = dot(col, vec3(0.2126, 0.7152, 0.0722));
	col = mix(vec3(lum), col, saturation);
	// vignette
	float vig = smoothstep(0.42, 1.25, dist);
	col *= 1.0 - vig * vignette;
	// rain cold cast / lifted blue-black
	col = mix(col, col * vec3(0.93, 0.97, 1.04), rain * 0.5);
	// fine animated grain
	if (grain > 0.0005) {
		vec2 gp = floor(uv * screen_size * 0.85) + floor(fract(time) * 113.0) * vec2(17.0, 31.0);
		float n = hash12(gp) - 0.5;
		col += n * grain * (1.0 - 0.45 * lum);
	}
	col += flash * vec3(1.0, 0.94, 0.82);
	COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
}
