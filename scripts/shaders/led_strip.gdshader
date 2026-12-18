shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// Broadcast-style animated LED ribbon (pit wall, east barrier, start gantry).

uniform vec3 col_a : source_color = vec3(1.0, 0.42, 0.06);
uniform vec3 col_b : source_color = vec3(0.08, 0.78, 1.0);
uniform vec3 col_c : source_color = vec3(1.0, 1.0, 1.0);
uniform float speed = 0.55;
uniform float brightness = 1.25;
uniform float night_boost = 0.0;
uniform float dash_density = 6.0;
uniform float led_pitch = 150.0;

void fragment() {
	vec2 uv = UV;
	float t = TIME * speed;
	// moving chevron pulse
	float seg = fract(uv.x * dash_density - t);
	float chase = smoothstep(0.0, 0.14, seg) * smoothstep(0.62, 0.34, seg);
	// slow colour wave between brand orange and broadcast cyan
	float wave = 0.5 + 0.5 * sin((uv.x * 2.0 - t * 1.4) * 6.28318);
	vec3 c = mix(col_a, col_b, smoothstep(0.15, 0.85, wave));
	c = mix(c, col_c, chase * 0.70);
	// LED pixel grid: tiny gaps between diodes
	float dots = step(0.30, fract(uv.x * led_pitch)) * step(0.18, fract(uv.y * 4.0));
	c *= 0.70 + 0.30 * dots;
	c *= brightness * (1.0 + night_boost * 0.55);
	// dark bezel at the long edges
	float edge = smoothstep(0.0, 0.12, uv.y) * smoothstep(1.0, 0.88, uv.y);
	c *= 0.72 + 0.28 * edge;
	ALBEDO = c;
}
