// The body of the ghost pass; see figure_ghost.gdshader.
#include "res://game/looks/shaders/figure_common.gdshaderinc"

void vertex() {
	vec3 n = NORMAL;
	vec3 t = TANGENT;
	pose_figure(VERTEX, n, t, UV.x, TIME);
}

void fragment() {
	// The side's colour, lightened so it reads against dark walls; fainter once activated.
	ALBEDO = mix(team.rgb, vec3(1.0), 0.35);
	ALPHA = mix(0.55, 0.3, dim);
}
