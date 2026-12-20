shader_type spatial;
render_mode depth_prepass_alpha, cull_disabled;

uniform sampler2D paint_map : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D material_map : filter_linear_mipmap_anisotropic;

void fragment() {
	vec3 mask = texture(material_map, UV).rgb;
	float trim = min(mask.r, min(mask.g, mask.b));
	float glass = clamp(mask.r - trim, 0.0, 1.0);
	float fresnel = pow(1.0 - max(dot(normalize(NORMAL), normalize(VIEW)), 0.0), 3.0);
	vec3 paint = texture(paint_map, UV).rgb;
	ALBEDO = mix(paint, vec3(0.075, 0.115, 0.145), glass);
	METALLIC = mix(0.13, 0.04, glass);
	ROUGHNESS = mix(mix(0.36, 0.72, trim), 0.13, glass);
	SPECULAR = 0.64;
	CLEARCOAT = mix(0.5, 0.75, glass);
	CLEARCOAT_ROUGHNESS = 0.14;
	ALPHA = mix(1.0, 0.28 + fresnel * 0.56, glass);
}
