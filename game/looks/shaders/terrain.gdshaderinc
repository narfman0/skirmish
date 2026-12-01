// Terrain surfaces (terrain.gdshader; terrain_uv.gdshader defines UV_TEXTURE for fetched
// models, which bring their own UVs and texture).
//
// The open look's terrain is built from boxes and cylinders with no UVs, so its textures
// are laid on from world space, from the three axes, blended by the surface's facing
// (triplanar): walls show their texture upright and floors from above, at the same scale on
// every piece. Grime darkens the foot of every surface and comes and goes in patches.
//
// The cut-away: everything above `cut` (world height, set by TableView.set_cut on each
// piece's own copies of its materials) is discarded, with a light line where it is cut, so
// a floor or roof over a unit can be taken away. Every material that can sit above a unit
// uses this. (Not a per-instance value: those come from a small global buffer, about 256
// instances on WebGL, which the figures need.)

uniform float cut = 10000.0;

uniform vec4 tint : source_color = vec4(1.0);
uniform float roughness = 0.85;
uniform float metallic = 0.0;
uniform float emission = 0.0;
// 0..1: how much the foot of the surface and the grime patches darken it.
uniform float grime = 0.5;
// Detail: normal maps and anisotropic sampling. Off on the Compatibility renderer (phones):
// the textures carry their shading in their colour.
uniform bool detail = true;

#ifdef UV_TEXTURE
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
#else
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
// Texture repeats per world unit (2 inches).
uniform float tex_scale = 0.33;
uniform float normal_depth = 1.0;
#endif

varying vec3 wpos;
varying vec3 wnorm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float grime_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = fract(sin(dot(i, vec2(127.1, 311.7))) * 43758.5453);
	float b = fract(sin(dot(i + vec2(1.0, 0.0), vec2(127.1, 311.7))) * 43758.5453);
	float c = fract(sin(dot(i + vec2(0.0, 1.0), vec2(127.1, 311.7))) * 43758.5453);
	float d = fract(sin(dot(i + vec2(1.0, 1.0), vec2(127.1, 311.7))) * 43758.5453);
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

void fragment() {
	if (wpos.y > cut) {
		discard;
	}
	vec3 wn = normalize(wnorm) * (FRONT_FACING ? 1.0 : -1.0);
#ifdef UV_TEXTURE
	vec3 c = texture(albedo_tex, UV).rgb * tint.rgb;
#else
	vec3 bl = pow(abs(wn), vec3(4.0));
	bl /= dot(bl, vec3(1.0));
	vec2 ux = vec2(wpos.z, -wpos.y) * tex_scale;
	vec2 uy = wpos.xz * tex_scale;
	vec2 uz = vec2(wpos.x, -wpos.y) * tex_scale;
	vec3 c = vec3(0.0);
	vec3 tx = vec3(0.5, 0.5, 1.0);
	vec3 ty = tx;
	vec3 tz = tx;
	if (bl.x > 0.02) {
		c += texture(albedo_tex, ux).rgb * bl.x;
		if (detail) { tx = texture(normal_tex, ux).xyz; }
	}
	if (bl.y > 0.02) {
		c += texture(albedo_tex, uy).rgb * bl.y;
		if (detail) { ty = texture(normal_tex, uy).xyz; }
	}
	if (bl.z > 0.02) {
		c += texture(albedo_tex, uz).rgb * bl.z;
		if (detail) { tz = texture(normal_tex, uz).xyz; }
	}
	c *= tint.rgb;
	if (detail) {
		// Whiteout blend of the three projections' normals onto the surface's own.
		vec3 nx = tx * 2.0 - 1.0;
		vec3 ny = ty * 2.0 - 1.0;
		vec3 nz = tz * 2.0 - 1.0;
		nx.xy *= normal_depth;
		ny.xy *= normal_depth;
		nz.xy *= normal_depth;
		nx = vec3(nx.xy * vec2(1.0, -1.0) + wn.zy, abs(nx.z) * wn.x);
		ny = vec3(ny.xy + wn.xz, abs(ny.z) * wn.y);
		nz = vec3(nz.xy * vec2(1.0, -1.0) + wn.xy, abs(nz.z) * wn.z);
		vec3 n = normalize(nx.zyx * bl.x + ny.xzy * bl.y + nz.xyz * bl.z);
		NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	}
#endif
	// Grime: the foot of every surface, and patches.
	float foot = smoothstep(0.0, 0.7, wpos.y);
	float patches = grime_noise(wpos.xz * 0.9 + wpos.y * 0.7) * 0.6 + grime_noise(wpos.xz * 3.1 - wpos.y * 2.3) * 0.4;
	c *= mix(1.0, mix(0.62, 1.0, foot) * mix(0.82, 1.06, patches), grime);
	float edge = 1.0 - smoothstep(0.0, 0.06, cut - wpos.y);
	c = mix(c, vec3(0.95, 0.9, 0.7), edge * 0.85);
	if (!FRONT_FACING) {
		c *= 0.55;
	}
	ALBEDO = c;
	ROUGHNESS = roughness;
	METALLIC = metallic;
	EMISSION = c * emission;
}
