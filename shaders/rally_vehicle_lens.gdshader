shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha;

uniform sampler2D lens_prisms : filter_linear_mipmap_anisotropic, repeat_enable;
uniform int lens_type = 0; // 0: clear headlamps, 1: rear clusters, 2: indicators
uniform float emission_energy : hint_range(0.0, 4.0) = 0.0;
uniform vec4 red_lens : source_color = vec4(0.61, 0.035, 0.018, 1.0);
uniform vec4 amber_lens : source_color = vec4(0.85, 0.32, 0.035, 1.0);
uniform vec4 bulb_color : source_color = vec4(1.0, 0.89, 0.68, 1.0);

varying vec3 lens_position;
varying vec3 lens_normal;

void vertex() {
	lens_position = VERTEX;
	lens_normal = NORMAL;
}

void fragment() {
	vec3 p = lens_position;
	float optical = texture(lens_prisms, p.xy * vec2(2.6, 1.8)).r;
	// The side indicators also face outward along the X axis.
	float sideways = smoothstep(0.45, 0.90, abs(normalize(lens_normal).x));
	optical = mix(optical, texture(lens_prisms, p.zy * vec2(2.6, 1.8)).r, sideways);
	float fresnel = pow(1.0 - max(dot(normalize(NORMAL), normalize(VIEW)), 0.0), 4.0);
	float facets = mix(0.32, 1.0, optical);
	float relief = optical * 0.0007;
	METALLIC = 0.10;
	ROUGHNESS = mix(0.24, 0.12, optical);
	SPECULAR = 0.68;
	CLEARCOAT = 0.7;
	CLEARCOAT_ROUGHNESS = 0.13;
	ALPHA = 1.0;
	EMISSION = vec3(0.0);

	if (lens_type == 0) {
		// The actual silver reflectors and bulbs sit behind the clear molded glass.
		ALBEDO = mix(vec3(0.20), vec3(0.82), optical);
		ALPHA = mix(0.24, 0.72, optical) + fresnel * 0.18;
		float outer_lamp = smoothstep(0.525, 0.550, abs(p.x)) * smoothstep(0.58, 0.60, p.y);
		float center_distance = length(vec2(abs(p.x) - 0.5985, p.y - 0.6665));
		float hotspot = 1.0 - smoothstep(0.008, 0.056, center_distance);
		EMISSION = bulb_color.rgb * emission_energy * outer_lamp * (0.18 + facets * 0.24 + hotspot * 0.58);
		ALPHA = mix(ALPHA, 1.0, min(emission_energy * outer_lamp * hotspot, 1.0));
	} else if (lens_type == 1) {
		// Map the upper indicator, lower tail/brake light, and inner rear reflectors
		// to the original lamp housing in model coordinates.
		float outside = smoothstep(0.49, 0.55, abs(p.x));
		float amber = smoothstep(0.739, 0.752, p.y) * outside;
		float seam = mix(1.0, smoothstep(0.004, 0.012, abs(p.y - 0.746)), outside);
		vec3 color = mix(red_lens.rgb, amber_lens.rgb, amber);
		ALBEDO = color * facets * mix(0.19, 1.0, seam);
		float active = (1.0 - amber) * seam * outside;
		float brake = max(emission_energy - 0.32, 0.0);
		float light_level = 0.08 + brake * 1.25;
		EMISSION = red_lens.rgb * light_level * active * (0.18 + 0.82 * optical);
	} else {
		ALBEDO = amber_lens.rgb * facets;
	}

	vec3 ddx = dFdx(VERTEX);
	vec3 ddy = dFdy(VERTEX);
	vec3 r1 = cross(ddy, NORMAL);
	vec3 r2 = cross(NORMAL, ddx);
	float determinant = dot(ddx, r1);
	vec3 gradient = sign(determinant) * (dFdx(relief) * r1 + dFdy(relief) * r2);
	NORMAL = normalize(max(abs(determinant), 0.0000001) * NORMAL - gradient);
}
