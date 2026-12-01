// The sky at dusk: deep blue overhead, a warm haze at the horizon round the sun, smoky
// grey on the far side. Cheap (no clouds): the camera mostly looks down at the table, so
// the sky is seen at the top of the view and in reflections and ambient light.
shader_type sky;

uniform vec4 zenith : source_color = vec4(0.11, 0.14, 0.24, 1.0);
uniform vec4 horizon : source_color = vec4(0.62, 0.5, 0.44, 1.0);
uniform vec4 glow : source_color = vec4(1.0, 0.62, 0.32, 1.0);
uniform vec4 ground_col : source_color = vec4(0.16, 0.15, 0.15, 1.0);

void sky() {
	vec3 d = EYEDIR;
	float up = clamp(d.y, 0.0, 1.0);
	vec3 c = mix(horizon.rgb, zenith.rgb, pow(up, 0.45));
	// The sun's warmth spreads along the horizon on its side.
	float sun_side = max(dot(normalize(vec2(d.x, d.z)), normalize(LIGHT0_DIRECTION.xz)), 0.0);
	c += glow.rgb * pow(sun_side, 3.0) * (1.0 - pow(up, 0.35)) * 0.55;
	float disc = smoothstep(0.9993, 0.9997, dot(d, LIGHT0_DIRECTION));
	c += glow.rgb * (disc * 4.0 + pow(max(dot(d, LIGHT0_DIRECTION), 0.0), 60.0) * 0.6);
	if (d.y < 0.0) {
		c = mix(horizon.rgb * 0.6, ground_col.rgb, clamp(-d.y * 4.0, 0.0, 1.0));
	}
	COLOR = c;
}
