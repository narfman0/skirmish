// The body of the figure shader (figure.gdshader, and figure_tex.gdshader for fetched
// models, which defines TEXTURED). See figure.gdshader.
#include "res://game/looks/shaders/figure_common.gdshaderinc"

#ifdef TEXTURED
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
#endif

uniform float rim = 0.8;
uniform float shade_floor = 0.32;

varying float cls;

void vertex() {
	vec3 t = TANGENT;
	pose_figure(VERTEX, NORMAL, t, UV.x, TIME);
#ifndef TEXTURED
	cls = UV.y;
#endif
}

void fragment() {
#ifdef TEXTURED
	vec3 c = texture(albedo_tex, UV).rgb * tint.rgb;
	int k = 0;
#else
	// FigureKit's colours are written as sRGB: into linear for lighting.
	vec3 c = pow(COLOR.rgb, vec3(2.2));
	int k = int(cls + 0.5);
#endif
	float rough = 0.85;
	float spec = 0.2;
	if (k == 4 || k == 6) {
		float lum = dot(pow(COLOR.rgb, vec3(2.2)), vec3(0.333)) * 1.9;
		c = team.rgb * (k == 4 ? lum * 1.6 : lum * 0.9);
		rough = 0.7;
	} else if (k == 2) {
		rough = 0.3;
		spec = 0.75;
	} else if (k == 1) {
		rough = 0.55;
		spec = 0.35;
	} else if (k == 3) {
		rough = 0.7;
	}
	// Activated this round: the colour drains out (still told apart by the rim's hue).
	float l = dot(c, vec3(0.3, 0.59, 0.11));
	c = mix(c, vec3(l) * 0.62 + vec3(0.02, 0.025, 0.04), dim * 0.78);
	ALBEDO = c;
	ROUGHNESS = rough;
	SPECULAR = spec;
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	vec3 glow = k == 5 ? c * 2.5 * (1.0 - dim * 0.8) : vec3(0.0);
	EMISSION = team.rgb * smoothstep(0.25, 0.6, fres) * rim * (1.0 - dim * 0.6) + glow + vec3(1.0, 0.95, 0.85) * flash;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	// Two bands: lit, a half-tone, and shade (never fully dark: the ambient fills it).
	float lit = smoothstep(0.0, 0.05, ndl) * 0.5 + smoothstep(0.4, 0.46, ndl) * 0.5;
	float shadow = LIGHT_IS_DIRECTIONAL ? smoothstep(0.2, 0.55, ATTENUATION) : 1.0;
	float fall = LIGHT_IS_DIRECTIONAL ? 1.0 : ATTENUATION;
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * fall * mix(shade_floor * 0.25, 1.0, lit * shadow);
	vec3 h = normalize(LIGHT + VIEW);
	float gloss = mix(160.0, 12.0, ROUGHNESS);
	float s = smoothstep(0.5, 0.56, pow(max(dot(NORMAL, h), 0.0), gloss)) * shadow * fall * SPECULAR_AMOUNT;
	SPECULAR_LIGHT += LIGHT_COLOR / PI * s * 0.6;
}
