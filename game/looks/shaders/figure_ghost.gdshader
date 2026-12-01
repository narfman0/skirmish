// A figure hidden behind something (a wall, a floor, a roof) shows through it as a flat
// silhouette in its side's colour: drawn only where something nearer already covers it
// (the inverted depth test), so a figure in plain sight is not tinted. Fighters inside a
// building read at the default camera without cutting the building away.
shader_type spatial;
render_mode unshaded, cull_back, depth_test_inverted, depth_draw_never, shadows_disabled, fog_disabled;

#include "res://game/looks/shaders/figure_ghost.gdshaderinc"
