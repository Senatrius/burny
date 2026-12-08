shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// Per-instance data written by BurnableVoxels every simulation tick:
//   INSTANCE_CUSTOM.r = heat (0..1.5)
//   INSTANCE_CUSTOM.g = char (0 = fresh, 1 = fully burnt)
//   INSTANCE_CUSTOM.b = burning (0 or 1)
//   INSTANCE_CUSTOM.a = authored emission (MagicaVoxel "Emit" material on that palette slot)
// COLOR carries the voxel's palette colour (MultiMesh instance colour).

uniform float emission_energy : hint_range(0.0, 20.0) = 4.0;
// Heat where glow starts, and where it reaches full brightness.
uniform float glow_start : hint_range(0.0, 1.5) = 0.5;
uniform float glow_full : hint_range(0.0, 1.5) = 1.5;
uniform vec3 char_color : source_color = vec3(0.05, 0.045, 0.04);
uniform float flicker_speed = 8.0;
uniform float flicker_amount : hint_range(0.0, 1.0) = 0.35;

varying vec4 v_burn;
varying float v_seed;

void vertex() {
	v_burn = INSTANCE_CUSTOM;
	v_seed = fract(sin(float(INSTANCE_ID) * 12.9898) * 43758.5453);
}

vec3 heat_color(float t) {
	vec3 c = mix(vec3(0.35, 0.02, 0.0), vec3(1.0, 0.25, 0.02), smoothstep(0.0, 0.5, t));
	c = mix(c, vec3(1.0, 0.7, 0.25), smoothstep(0.45, 0.85, t));
	c = mix(c, vec3(1.0, 0.95, 0.8), smoothstep(0.85, 1.0, t));
	return c;
}

void fragment() {
	float heat = v_burn.r;
	float charred = v_burn.g;
	float burning = v_burn.b;

	ALBEDO = mix(COLOR.rgb, char_color, charred);
	ROUGHNESS = 0.9;

	float t = clamp((heat - glow_start) / max(glow_full - glow_start, 0.001), 0.0, 1.0);
	float wave = 0.5 + 0.5 * sin(TIME * flicker_speed + v_seed * 6.2831);
	float flicker = 1.0 - flicker_amount * burning * wave;
	float glow_intensity = burning * pow(t, 2.0);

	vec3 hot = heat_color(t) * glow_intensity * flicker;
	vec3 authored = COLOR.rgb * v_burn.a;
	EMISSION = (hot + authored) * emission_energy;
}
