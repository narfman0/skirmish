// The ghost pass for fetched figures (figure_ghost.gdshader, with TEXTURED).
shader_type spatial;
render_mode unshaded, cull_back, depth_test_inverted, depth_draw_never, shadows_disabled, fog_disabled;
#define TEXTURED
#include "res://game/looks/shaders/figure_ghost.gdshaderinc"
