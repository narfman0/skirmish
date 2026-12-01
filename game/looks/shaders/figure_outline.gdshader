// The figure's ink line: the back faces pushed out a constant number of pixels along each
// vertex's outline direction (FigureKit stores a smoothed one in TANGENT, so box corners
// don't split). Dark by default; selection and targeting recolour and thicken it
// (UnitView.set_ring), so the figure itself says what the rings say.
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_opaque, shadows_disabled, fog_disabled;

#include "res://game/looks/shaders/figure_outline.gdshaderinc"
