shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_nearest, repeat_disable;
uniform vec3 tint : source_color = vec3(0.95, 1.0, 0.92);
uniform float cutout : hint_range(0.0, 1.0) = 0.45;

uniform float sway_strength : hint_range(0.0, 1.5) = 0.34;
uniform float sway_speed : hint_range(0.0, 4.0) = 1.10;
uniform float sway_height = 16.0;

uniform float leaf_roughness : hint_range(0.0, 1.0) = 0.92;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float ph = origin.x * 0.43 + origin.z * 0.61;

	float hh = clamp(VERTEX.y / sway_height, 0.0, 1.0);
	float k = hh * hh;

	float sx = sin(TIME * sway_speed + ph) * 0.60
	         + sin(TIME * sway_speed * 2.13 + ph * 1.7) * 0.28
	         + sin(TIME * sway_speed * 3.71 + ph * 2.9) * 0.12;
	float sz = cos(TIME * sway_speed * 0.83 + ph * 1.3) * 0.70;

	VERTEX.x += sx * sway_strength * k;
	VERTEX.z += sz * sway_strength * k * 0.60;
}

void fragment() {
	vec4 c = texture(albedo_tex, UV);
	ALBEDO = c.rgb * tint;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = cutout;
	ROUGHNESS = leaf_roughness;
	SPECULAR = 0.10;
	METALLIC = 0.0;
	BACKLIGHT = vec3(0.16, 0.22, 0.10);
}