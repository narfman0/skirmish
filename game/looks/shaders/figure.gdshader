// Cel-shaded figures: two bands of light with a firm terminator, a toon highlight on metal,
// and a rim of the side's colour so whose a figure is reads against any ground. Activated
// figures go grey, a hit flashes white, Shaken figures cower (figure_common.gdshaderinc).
//
// What a vertex is made of (UV.y, from FigureKit): 0 cloth, 1 leather, 2 metal, 3 skin,
// 4 the side's colour (shaded by the vertex colour's brightness), 5 a lit lens or lamp,
// 6 the side's colour, dark (trim, armour edges).
shader_type spatial;
render_mode cull_back;

#include "res://game/looks/shaders/figure_body.gdshaderinc"
