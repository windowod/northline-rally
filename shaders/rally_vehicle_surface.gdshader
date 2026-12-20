shader_type spatial;

uniform sampler2D paint_map : source_color, hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D gravel_dust : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 base_color : source_color = vec4(1.0);
uniform vec4 dust_color : source_color = vec4(0.43, 0.32, 0.21, 1.0);
uniform bool textured_paint = false;
uniform bool wheel_surface = false;
uniform float surface_metallic : hint_range(0.0, 1.0) = 0.15;
uniform float surface_roughness : hint_range(0.0, 1.0) = 0.35;
uniform float varnish : hint_range(0.0, 1.0) = 0.0;
uniform float dust_amount : hint_range(0.0, 1.0) = 0.7;

varying vec3 panel_position;
varying vec3 panel_normal;

void vertex() {
	panel_position = VERTEX;
	panel_normal = NORMAL;
}

// Local-space projection keeps the gravel deposits continuous across UV islands.
float gravel(vec3 position, vec3 weights) {
	return texture(gravel_dust, position.zy).r * weights.x
		+ texture(gravel_dust, position.xz).r * weights.y
		+ texture(gravel_dust, position.xy).r * weights.z;
}

void fragment() {
	vec3 p = panel_position;
	vec3 n = normalize(panel_normal);
	vec3 weights = pow(abs(n), vec3(5.0));
	weights /= max(dot(weights, vec3(1.0)), 0.0001);
	vec3 color = base_color.rgb;
	if (textured_paint) {
		color *= texture(paint_map, UV).rgb;
	}

	float coarse = gravel(p * 1.55, weights);
	float fine = gravel(p * 5.3, weights);
	float deposit = smoothstep(0.045, 0.56, coarse + fine * 0.42);
	float low_panels = 1.0 - smoothstep(0.30, 0.91, p.y);
	float wheel_distance = length(vec2(abs(p.z) - 1.26, p.y - 0.30));
	float arch = (1.0 - smoothstep(0.40, 0.69, wheel_distance)) * smoothstep(0.52, 0.80, abs(p.x));
	float rear = smoothstep(1.28, 1.88, p.z) * (1.0 - smoothstep(0.55, 0.95, p.y));
	float exposure = max(low_panels * 0.88, max(arch, rear));
	if (wheel_surface) {
		exposure = 0.86;
	}
	float dirt = dust_amount * exposure * (0.20 + deposit * 0.80);
	ALBEDO = mix(color, dust_color.rgb, dirt) * (0.97 + fine * 0.07);
	METALLIC = surface_metallic * (1.0 - dirt);
	ROUGHNESS = mix(surface_roughness, 0.92, dirt);
	SPECULAR = mix(0.55, 0.25, dirt);
	CLEARCOAT = varnish * (1.0 - dirt);
	CLEARCOAT_ROUGHNESS = 0.17 + dirt * 0.46;
	AO = 1.0 - dirt * 0.22;

	// A very shallow relief adds tactile dust without distorting the panel silhouette.
	float height = coarse * dirt * 0.00045 + fine * 0.000055;
	vec3 ddx = dFdx(VERTEX);
	vec3 ddy = dFdy(VERTEX);
	vec3 r1 = cross(ddy, NORMAL);
	vec3 r2 = cross(NORMAL, ddx);
	float determinant = dot(ddx, r1);
	vec3 gradient = sign(determinant) * (dFdx(height) * r1 + dFdy(height) * r2);
	NORMAL = normalize(max(abs(determinant), 0.0000001) * NORMAL - gradient);
}
