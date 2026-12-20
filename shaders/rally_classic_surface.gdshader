shader_type spatial;

uniform sampler2D paint_map : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D material_map : filter_linear_mipmap_anisotropic;
uniform sampler2D gravel_dust : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D lens_prisms : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 livery_color : source_color = vec4(0.176, 0.332, 0.619, 1.0);
uniform vec4 secondary_color : source_color = vec4(0.143, 0.240, 0.418, 1.0);
uniform vec4 accent_color : source_color = vec4(0.854, 0.680, 0.171, 1.0);
uniform float emission_energy : hint_range(0.0, 4.0) = 0.0;

varying vec3 panel_position;
varying vec3 panel_normal;

void vertex() {
	panel_position = VERTEX;
	panel_normal = NORMAL;
}

float dust_at(vec3 p, vec3 weights) {
	return dot(vec3(texture(gravel_dust, p.zy).r, texture(gravel_dust, p.xz).r,
		texture(gravel_dust, p.xy).r), weights);
}

void fragment() {
	vec3 material_mask = texture(material_map, UV).rgb;
	float trim = min(material_mask.r, min(material_mask.g, material_mask.b));
	float glass = max(material_mask.r - trim, 0.0);
	float headlamp = max(material_mask.g - trim, 0.0);
	float taillamp = max(material_mask.b - trim, 0.0);
	float lamp = max(headlamp, taillamp);
	vec3 n = normalize(panel_normal);
	vec3 weights = pow(abs(n), vec3(5.0));
	weights /= max(dot(weights, vec3(1.0)), 0.0001);
	vec3 p = panel_position;
	float fine = dust_at(p * 5.3, weights);
	float coarse = dust_at(p * 1.55, weights);
	float exposure = (1.0 - smoothstep(0.26, 0.88, p.y));
	float arch = (1.0 - smoothstep(0.38, 0.68, length(vec2(abs(p.z) - 1.275, p.y - 0.314))))
		* smoothstep(0.50, 0.80, abs(p.x));
	float dirt = max(exposure * 0.88, arch) * smoothstep(0.03, 0.66, coarse + fine * 0.45) * 0.54;
	dirt *= 1.0 - max(glass, lamp) * 0.86;
	vec3 color = texture(paint_map, UV).rgb;
	// Lay the swept racing stripe across the actual shell in three dimensions.
	// This keeps it continuous across the front, fenders and rear bumper.
	float edge = 0.29 + 0.43 * smoothstep(-0.20, 1.55, p.z);
	float aa = max(fwidth(p.y - edge), 0.003);
	float blue = 1.0 - smoothstep(edge - aa, edge + aa, p.y);
	float gold = 1.0 - smoothstep(0.008 - aa, 0.008 + aa, abs(p.y - edge));
	float sill = 1.0 - smoothstep(0.18, 0.21, p.y);
	vec3 navy = secondary_color.rgb;
	vec3 livery = mix(vec3(0.58, 0.61, 0.64), livery_color.rgb, blue);
	livery = mix(livery, navy, sill);
	livery = mix(livery, accent_color.rgb, gold);
	float roof = smoothstep(1.16, 1.25, p.y);
	float hood = (1.0 - smoothstep(-1.08, -0.92, p.z)) * smoothstep(0.57, 0.67, p.y);
	float stripe = (1.0 - smoothstep(0.11, 0.125, abs(p.x))) * max(roof, hood) * smoothstep(0.2, 0.55, n.y);
	livery = mix(livery, navy, stripe);
	float unpainted = max(trim, max(glass, lamp));
	float wing = step(0.93, UV.x) * (1.0 - step(0.1, UV.y));
	color = mix(livery, color, max(unpainted, wing));
	float prism = texture(lens_prisms, p.xy * 2.9).r;
	color = mix(color, color * mix(0.3, 0.83, prism), headlamp);
	ALBEDO = mix(color, vec3(0.27, 0.19, 0.116), dirt);
	METALLIC = mix(0.16, 0.05, max(glass, trim)) * (1.0 - dirt);
	ROUGHNESS = mix(0.31, 0.11, max(glass, lamp));
	ROUGHNESS = mix(ROUGHNESS, 0.77, trim);
	ROUGHNESS = mix(ROUGHNESS, 0.92, dirt);
	SPECULAR = mix(0.58, 0.28, max(trim, dirt));
	CLEARCOAT = (1.0 - max(trim, dirt)) * 0.76;
	CLEARCOAT_ROUGHNESS = 0.14 + dirt * 0.4;
	AO = 1.0 - dirt * 0.18;
	EMISSION = headlamp * vec3(1.0, 0.91, 0.72) * emission_energy * (0.46 + 0.54 * prism)
		+ taillamp * vec3(0.85, 0.018, 0.009) * (0.13 + max(emission_energy - 0.32, 0.0)) * (0.45 + 0.55 * prism);
}
