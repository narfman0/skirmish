// Fetched terrain models: their own UVs and texture, with the same grime and cut-away as the
// open look's terrain (terrain.gdshaderinc).
shader_type spatial;
render_mode cull_disabled;
#define UV_TEXTURE
#include "res://game/looks/shaders/terrain.gdshaderinc"
