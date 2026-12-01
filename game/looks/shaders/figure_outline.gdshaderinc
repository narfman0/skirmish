// The body of the outline pass; see figure_outline.gdshader.
#include "res://game/looks/shaders/figure_common.gdshaderinc"

instance uniform vec4 outline : source_color = vec4(0.04, 0.035, 0.035, 1.0);
// Width in pixels at 1080 lines (scaled with the viewport's height).
instance uniform float outline_px = 1.6;

void vertex() {
	vec3 n = NORMAL;
	vec3 t = TANGENT;
	pose_figure(VERTEX, n, t, UV.x, TIME);
#ifdef TEXTURED
	t = NORMAL;
#endif
	vec4 clip = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	vec3 dir_view = mat3(MODELVIEW_MATRIX) * normalize(t);
	vec2 dir = (PROJECTION_MATRIX * vec4(dir_view, 0.0)).xy;
	float len = length(dir);
	if (len > 1e-5) {
		dir /= len;
		// Pixels to clip space: 2 / height per pixel, times w to undo the divide.
		clip.xy += dir * outline_px * (VIEWPORT_SIZE.y / 1080.0) * 2.0 / VIEWPORT_SIZE * clip.w;
	}
	POSITION = clip;
}

void fragment() {
	vec3 c = outline.rgb;
	c = mix(c, vec3(0.06), dim * 0.5 * step(outline.r + outline.g + outline.b, 0.3));
	ALBEDO = c;
}
