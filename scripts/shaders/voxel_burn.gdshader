shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// Per-instance data written by BurnableVoxels every simulation tick:
//   INSTANCE_CUSTOM.r = heat (0..1.5)
//   INSTANCE_CUSTOM.g = char (0 = fresh, 1 = fully burnt)
//   INSTANCE_CUSTOM.b = burning (0 or 1)
//   INSTANCE_CUSTOM.a = authored emission
// COLOR carries the voxel's palette colour.

uniform float emission_energy : hint_range(0.0, 20.0) = 1.0;
uniform float glow_start : hint_range(0.0, 1.5) = .8;
uniform float glow_full : hint_range(0.0, 1.5) = 1.1;
uniform vec3 char_color : source_color = vec3(0.035, 0.032, 0.03);
uniform float flicker_speed = 6.0;
uniform float flicker_amount : hint_range(0.0, 1.0) = 0.35;

varying vec4 v_burn;
varying float v_seed;
varying vec3 v_local_pos;

void vertex() {
	v_burn = INSTANCE_CUSTOM;
	v_seed = fract(sin(float(INSTANCE_ID) * 12.9898) * 43758.5453);
	// Grab the instance's local voxel position from MODEL_MATRIX for stable 3D noise
	v_local_pos = MODEL_MATRIX[3].xyz;
}

// Wood ember ramp: deep cherry red -> rich orange-red (no white-hot metal look)
vec3 ember_color(float t) {
	vec3 c = mix(vec3(0.28, 0.01, 0.0), vec3(0.85, 0.14, 0.01), smoothstep(0.0, 0.65, t));
	c = mix(c, vec3(1.0, 0.36, 0.04), smoothstep(0.65, 1.0, t));
	return c;
}

void fragment() {
	float heat = v_burn.r;
	float charred = v_burn.g;
	float burning = v_burn.b;

	float scorch = smoothstep(glow_start * 0.45, glow_start * 1.15, heat);
	float total_char = clamp(max(charred, scorch), 0.0, 1.0);

	float grain = fract(sin(dot(floor(v_local_pos * 40.0 + vec3(UV * 3.0, 0.0)), vec3(12.9898, 78.233, 37.719))) * 43758.5453);
	float ember_mask = smoothstep(0.20, 0.85, v_seed);


	vec3 base_albedo = mix(COLOR.rgb, char_color, total_char);
	ALBEDO = mix(base_albedo, char_color * 1.6, charred * step(0.75, v_seed) * 0.5);
	ROUGHNESS = mix(0.88, 0.98, total_char);

	float t = clamp((heat - glow_start) / max(glow_full - glow_start, 0.001), 0.0, 1.0);
	float wave = 0.5 + 0.5 * sin(TIME * flicker_speed + v_seed * 6.2831);
	float flicker = 1.0 - flicker_amount * wave * (0.4 + 0.6 * burning);

	float crust_factor = mix(0.12, 1.0, ember_mask);
	float glow_intensity = pow(t, 1.8) * crust_factor;

	vec3 hot = ember_color(t * ember_mask) * glow_intensity * flicker;
	vec3 authored = COLOR.rgb * v_burn.a;
	EMISSION = (hot + authored) * emission_energy;
}
