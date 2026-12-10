shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform float melt_radius = 3.0;
uniform float snow_height = 2.2;
uniform float edge_width = 2.5;
uniform float step_height = 0.2;
uniform float height_variation = 0.25;
uniform float clump_size = 1.5;
uniform float wet_band = 0.8;
uniform vec3 snow_color : source_color = vec3(0.78, 0.84, 0.95);
uniform vec3 wet_color : source_color = vec3(0.12, 0.11, 0.11);
uniform float color_variation : hint_range(0.0, 0.5) = 0.06;

varying float v_wet;
varying float v_shade;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	vec2 cell = INSTANCE_CUSTOM.xy;
	float noise = hash(floor(cell / clump_size));
	float edge = length(cell) - melt_radius;
	float ramp = clamp(edge / edge_width, 0.0, 1.0);
	float height = snow_height * sqrt(ramp) + height_variation * noise * ramp;
	height = edge > 0.0 ? (floor(height / step_height) + 1.0) * step_height : -0.05;

	VERTEX.y = (VERTEX.y + 0.5) * height;
	v_wet = 1.0 - smoothstep(0.0, wet_band, edge);
	v_shade = 1.0 + (noise - 0.5) * 2.0 * color_variation;
}

void fragment() {
	ALBEDO = mix(snow_color * v_shade, wet_color, v_wet);
	ROUGHNESS = mix(0.85, 0.3, v_wet);
}
