shader_type spatial;

// 1 m grid with a stronger line every 5 m, as in test_feel.tscn.
uniform vec3 ground_color = vec3(0.3, 0.4, 0.32);
varying vec2 ground;

float grid(vec2 p) {
	vec2 distance_to_line = abs(fract(p - 0.5) - 0.5) / fwidth(p);
	return 1.0 - min(min(distance_to_line.x, distance_to_line.y), 1.0);
}

void vertex() {
	ground = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec3 color = mix(ground_color, ground_color * 0.75, grid(ground));
	ALBEDO = mix(color, ground_color * 1.6, grid(ground / 5.0));
	ROUGHNESS = 1.0;
}
