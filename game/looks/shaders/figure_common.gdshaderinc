// Shared by the figure shader and its outline pass: the per-figure state and the poses.
//
// The open look's figures are one mesh each, built in code (FigureKit). Every vertex says
// which part of the body it belongs to in UV.x (0 torso, 1 left leg, 2 right leg, 3 a free
// left arm, 4 the weapon arm and anything held in both hands, 5 the head, 6 the base) and what it is made
// of in UV.y (see figure.gdshader). The vertex stage poses the parts, so a figure walks,
// aims, strikes and cowers without a skeleton. Fetched (skinned) figures define TEXTURED and
// skip the posing: their own animation does that.
//
// Per-figure state is per instance, so every figure shares one material.

instance uniform vec4 team : source_color = vec4(0.22, 0.55, 0.95, 1.0);
// 1 when the figure's unit has activated this round: greyed and still.
instance uniform float dim = 0.0;
// A white flash when hit, fading from 1.
instance uniform float flash = 0.0;
// 1 while walking: legs and the free arm swing, the body bobs.
instance uniform float walk = 0.0;
// x: cower (Shaken), y: aim (the weapon arm raised to the eye), z: strike (0..1 through a
// blow), w: a phase offset so a crowd doesn't step in time.
instance uniform vec4 pose = vec4(0.0);

// Body joints in the mesh's own units (world units of an unscaled figure; FigureKit).
const float HIP_Y = 0.26;
const float SHOULDER_Y = 0.445;
const float NECK_Y = 0.49;

mat3 rot_x(float a) {
	float c = cos(a);
	float s = sin(a);
	return mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, c, s), vec3(0.0, -s, c));
}

void pivot(inout vec3 v, inout vec3 n, vec3 at, mat3 r) {
	v = r * (v - at) + at;
	n = r * n;
}

void pose_figure(inout vec3 v, inout vec3 n, inout vec3 t, float part_f, float time) {
#ifndef TEXTURED
	int part = int(part_f + 0.5);
	if (part >= 6) {
		return;  // the base: never moves
	}
	float ph = time * 10.0 + pose.w * 6.2831;
	float swing = sin(ph) * walk;
	float cower = pose.x * (1.0 - dim * 0.5);
	if (part == 1 || part == 2) {
		float side = part == 1 ? 1.0 : -1.0;
		mat3 r = rot_x(side * swing * 0.5);
		pivot(v, n, vec3(0.0, HIP_Y, 0.0), r);
		t = r * t;
		// Cowering: knees bent, which squashes the legs a little.
		v.y *= 1.0 - cower * 0.22;
		return;
	}
	// Everything above the hips.
	if (part == 3) {
		mat3 r = rot_x(-swing * 0.4);
		pivot(v, n, vec3(0.0, SHOULDER_Y, 0.0), r);
		t = r * t;
	}
	if (part == 4) {
		// Aim lifts what is held to the eye; a strike brings it over and down.
		float strike = pose.z;
		float s = strike < 0.35 ? -strike / 0.35 * 1.3 : -1.3 + (strike - 0.35) / 0.65 * 2.4;
		s *= step(0.001, strike);
		mat3 r = rot_x(-pose.y * 0.35 + s);
		pivot(v, n, vec3(0.0, SHOULDER_Y, 0.0), r);
		t = r * t;
	}
	if (part == 5) {
		mat3 r = rot_x(cower * 0.45);
		pivot(v, n, vec3(0.0, NECK_Y, 0.0), r);
		t = r * t;
	}
	// Lean forward when cowering or putting weight into a blow; bob when walking.
	float lean = cower * 0.42 + sin(pose.z * 3.14159) * 0.25;
	mat3 rl = rot_x(lean);
	pivot(v, n, vec3(0.0, HIP_Y, 0.0), rl);
	t = rl * t;
	v.y += abs(cos(ph)) * 0.012 * walk - cower * HIP_Y * 0.22;
#endif
}
