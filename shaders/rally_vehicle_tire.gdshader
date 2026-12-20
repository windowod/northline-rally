shader_type spatial;

uniform sampler2D gravel_dust : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 rubber_color : source_color = vec4(0.075, 0.078, 0.075, 1.0);
uniform vec4 dust_color : source_color = vec4(0.34, 0.29, 0.23, 1.0);

varying vec3 tire_position;
varying vec3 tire_normal;

void vertex() {
	tire_position = VERTEX;
	tire_normal = NORMAL;
}

void fragment() {
	vec3 p = tire_position;
	float radius = length(p.yz);
	float angle = atan(p.z, p.y) / TAU;
	float across = p.x / 0.25 + 0.5;
	float tread_face = (1.0 - smoothstep(0.60, 0.92, abs(normalize(tire_normal).x))) * smoothstep(0.25, 0.286, radius);
	float blocks = abs(fract(angle * 39.0 + abs(across - 0.5) * 2.8) - 0.5);
	float cross_groove = smoothstep(0.39, 0.48, blocks);
	float longitudinal = 1.0 - smoothstep(0.024, 0.055, abs(fract(across * 3.0 + 0.5) - 0.5));
	float groove = max(cross_groove, longitudinal) * tread_face;
	float ring = 1.0 - smoothstep(0.001, 0.003, abs(radius - 0.258));
	float lettering_band = smoothstep(0.232, 0.239, radius) * (1.0 - smoothstep(0.265, 0.272, radius));
	float side_detail = (ring + lettering_band * 0.17) * (1.0 - tread_face);
	float dust = texture(gravel_dust, vec2(angle * 2.0, across)).r;
	float dirt = (0.12 + smoothstep(0.05, 0.54, dust) * 0.66) * (0.6 + tread_face * 0.4);
	ALBEDO = mix(rubber_color.rgb * (1.0 - groove * 0.63 + side_detail * 0.32), dust_color.rgb, dirt);
	ROUGHNESS = 0.88 + groove * 0.10;
	AO = 1.0 - groove * 0.52;
	SPECULAR = 0.19;

	float height = -groove * 0.0015 + dust * 0.00035 + side_detail * 0.0006;
	vec3 ddx = dFdx(VERTEX);
	vec3 ddy = dFdy(VERTEX);
	vec3 r1 = cross(ddy, NORMAL);
	vec3 r2 = cross(NORMAL, ddx);
	float determinant = dot(ddx, r1);
	vec3 gradient = sign(determinant) * (dFdx(height) * r1 + dFdy(height) * r2);
	NORMAL = normalize(max(abs(determinant), 0.0000001) * NORMAL - gradient);
}
