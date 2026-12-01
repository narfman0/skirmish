// The outline pass for fetched figures (figure_outline.gdshader, with TEXTURED).
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_opaque, shadows_disabled, fog_disabled;
#define TEXTURED
#include "res://game/looks/shaders/figure_outline.gdshaderinc"
