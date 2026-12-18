shader_type spatial;
render_mode cull_disabled, unshaded, depth_draw_opaque, shadows_disabled;
// Animated trackside flags (MultiMesh + per-instance colour/pattern data).

uniform float wave_amp = 0.24;
uniform float wave_speed = 4.4;
uniform float light_level = 1.0;

varying vec4 inst;
varying float fold;

void vertex() {
	inst = INSTANCE_CUSTOM;
	float phase = MODEL_MATRIX[3].x * 0.41 + MODEL_MATRIX[3].z * 0.17;
	float w = UV.x;
	float a = sin(UV.x * 7.5 - TIME * wave_speed + phase);
	float b = sin(UV.x * 4.0 - TIME * wave_speed * 0.72 + phase * 1.3);
	VERTEX.z += (a * 0.75 + b * 0.25) * wave_amp * w;
	VERTEX.y += b * wave_amp * 0.22 * w;
	fold = 0.80 + 0.20 * a;
}

void fragment() {
	vec3 base = inst.rgb;
	float pat = inst.a;
	float c = 0.0;
	if (pat < 0.25) {
		// vertical bicolour / tricolour style bands
		c = step(0.5, fract(UV.x * 2.0 + 0.25));
	} else if (pat < 0.75) {
		// horizontal belt
		c = step(0.30, UV.y) * step(UV.y, 0.66);
	} else {
		// diagonal chevron
		c = step(0.5, fract(UV.x * 1.15 + UV.y * 1.55));
	}
	vec3 col = mix(base, vec3(0.95, 0.96, 0.94), clamp(c, 0.0, 1.0));
	col *= 0.92 + 0.08 * sin(UV.y * 64.0);
	ALBEDO = col * fold * light_level;
}
