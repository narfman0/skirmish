// The table's ground (and, with `outside`, the land round it): the ground texture laid one
// tile per foot, broken up by a second, larger sample and slow tonal patches so it doesn't
// visibly repeat; a faint line every foot and a fainter one every 3 inches to judge
// distances by eye; each side's deployment zone tinted, with a firm line at its depth.
shader_type spatial;
render_mode cull_back;

uniform sampler2D ground_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ground_n : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec2 size = vec2(48.0, 48.0);
uniform float zone = 12.0;
uniform vec4 zone_a : source_color = vec4(0.2, 0.45, 0.9, 1.0);
uniform vec4 zone_b : source_color = vec4(0.9, 0.35, 0.2, 1.0);
uniform float outside = 0.0;
uniform bool detail = true;
// World units per table inch (TableView.INCH).
uniform float inch = 0.5;

varying vec3 wpos;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wpos.xz / inch;  // table inches
	vec2 uv = p / 12.0;
	vec3 c = texture(ground_tex, uv).rgb;
	// A second sample, larger and turned, faded in and out in patches.
	mat2 r = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	vec2 uv2 = r * p / 31.0 + vec2(0.37, 0.11);
	vec3 c2 = texture(ground_tex, uv2).rgb;
	float m = noise(p * 0.07) * 0.65 + noise(p * 0.21) * 0.35;
	c = mix(c, c2, smoothstep(0.35, 0.7, m) * 0.7);
	c *= 0.82 + noise(p * 0.045) * 0.3;
	vec3 nm = detail ? mix(texture(ground_n, uv).rgb, texture(ground_n, uv2).rgb, smoothstep(0.35, 0.7, m) * 0.7) : vec3(0.5, 0.5, 1.0);
	if (outside > 0.5) {
		// Off the table: darker and duller, so the eye stays on the play area.
		float l = dot(c, vec3(0.33));
		c = mix(c, vec3(l), 0.4) * 0.5;
	} else {
		vec2 g = abs(fract(p / 12.0 + 0.5) - 0.5) * 12.0;
		float foot = 1.0 - smoothstep(0.03, 0.09, min(g.x, g.y));
		vec2 g3 = abs(fract(p / 3.0 + 0.5) - 0.5) * 3.0;
		float three = 1.0 - smoothstep(0.015, 0.05, min(g3.x, g3.y));
		c = mix(c, c * 1.35 + 0.05, foot * 0.4 + three * 0.08);
		float in_a = 1.0 - step(zone, p.y);
		float in_b = step(size.y - zone, p.y);
		c = mix(c, zone_a.rgb, in_a * 0.06);
		c = mix(c, zone_b.rgb, in_b * 0.06);
		float edge_a = 1.0 - smoothstep(0.04, 0.12, abs(p.y - zone));
		float edge_b = 1.0 - smoothstep(0.04, 0.12, abs(p.y - (size.y - zone)));
		c = mix(c, zone_a.rgb, edge_a * 0.8);
		c = mix(c, zone_b.rgb, edge_b * 0.8);
	}
	ALBEDO = c;
	ROUGHNESS = 0.92;
	NORMAL_MAP = nm;
	NORMAL_MAP_DEPTH = 0.8;
}
