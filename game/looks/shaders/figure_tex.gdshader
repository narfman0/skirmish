// Cel shading for fetched (skinned, textured) figures: the same light, rim, outline and
// per-figure state as the open look's figures (figure.gdshader), with the model's own
// texture and its own animation instead of the posed parts.
shader_type spatial;
render_mode cull_back;
#define TEXTURED
#include "res://game/looks/shaders/figure_body.gdshaderinc"
