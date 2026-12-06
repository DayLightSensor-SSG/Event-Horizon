shader_type spatial;

group_uniforms Pattern;
uniform int pattern_type : hint_enum("Panels", "Checker", "Stripes") = 0;
uniform float pattern_size : hint_range(0.05, 10.0, 0.05) = 1.0;
uniform vec4 primary_color : source_color = vec4(0.55, 0.57, 0.6, 1.0);
uniform vec4 secondary_color : source_color = vec4(0.12, 0.13, 0.15, 1.0);
uniform float seam_width : hint_range(0.0, 0.5, 0.005) = 0.04;
uniform float panel_variation : hint_range(0.0, 0.5, 0.01) = 0.08;
uniform bool follow_object = false;
group_uniforms;

group_uniforms Surface;
uniform float roughness : hint_range(0.0, 1.0) = 0.7;
uniform float metallic : hint_range(0.0, 1.0) = 0.3;
group_uniforms;

group_uniforms Glow;
uniform bool glow_enabled = false;
uniform bool glow_whole_surface = false;
uniform vec4 glow_color : source_color = vec4(0.3, 1.0, 0.4, 1.0);
uniform float glow_strength : hint_range(0.0, 16.0) = 3.0;
uniform float glow_pulse_speed : hint_range(0.0, 10.0) = 0.0;
group_uniforms;

group_uniforms Wear;
uniform bool wear_enabled = false;
uniform vec4 wear_color : source_color = vec4(0.22, 0.18, 0.13, 1.0);
uniform float wear_amount : hint_range(0.0, 1.0) = 0.35;
uniform float wear_scale : hint_range(0.1, 10.0) = 2.0;
group_uniforms;

group_uniforms Pixelate;
uniform bool pixelate_enabled = false;
uniform float pixels_per_meter : hint_range(2.0, 128.0, 1.0) = 16.0;
group_uniforms;

varying vec3 pattern_pos;
varying vec3 pattern_normal;

float rand2(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = rand2(i);
	float b = rand2(i + vec2(1.0, 0.0));
	float c = rand2(i + vec2(0.0, 1.0));
	float d = rand2(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	return value_noise(p) * 0.5 + value_noise(p * 2.0) * 0.3 + value_noise(p * 4.0) * 0.2;
}

// Box projection: use the two axes lying on the face, no blending.
vec2 face_coords(vec3 p, vec3 n) {
	vec3 a = abs(n);
	if (a.x >= a.y && a.x >= a.z) {
		return p.zy;
	}
	if (a.y >= a.z) {
		return p.xz;
	}
	return p.xy;
}

void vertex() {
	if (follow_object) {
		// local space, but scaled so stretched nodes keep square tiles
		vec3 node_scale = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
		pattern_pos = VERTEX * node_scale;
		pattern_normal = NORMAL;
	} else {
		pattern_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		pattern_normal = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	}
}

void fragment() {
	vec2 m = face_coords(pattern_pos, pattern_normal);
	if (pixelate_enabled) {
		m = (floor(m * pixels_per_meter) + 0.5) / pixels_per_meter;
	}
	vec2 uv = m / pattern_size;

	// accent = panel seams / second checker square / second stripe
	float accent = 0.0;
	float shade = 1.0;
	if (pattern_type == 0) {
		vec2 d = abs(fract(uv) - 0.5);
		accent = step(0.5 - seam_width * 0.5, max(d.x, d.y));
		shade = 1.0 - rand2(floor(uv)) * panel_variation;
	} else if (pattern_type == 1) {
		accent = mod(floor(uv.x) + floor(uv.y), 2.0);
	} else {
		accent = step(0.5, fract(uv.x + uv.y));
	}

	vec3 color = mix(primary_color.rgb * shade, secondary_color.rgb, accent);
	float rough = roughness;
	float wear = 0.0;

	if (wear_enabled) {
		wear = smoothstep(1.0 - wear_amount, 1.15 - wear_amount, fbm(m * wear_scale));
		color = mix(color, wear_color.rgb, wear);
		rough = mix(rough, 1.0, wear);
	}

	ALBEDO = color;
	ROUGHNESS = rough;
	METALLIC = metallic;

	if (glow_enabled) {
		float pulse = glow_pulse_speed > 0.0 ? 0.6 + 0.4 * sin(TIME * glow_pulse_speed) : 1.0;
		float mask = glow_whole_surface ? 1.0 : accent;
		EMISSION = glow_color.rgb * glow_strength * mask * pulse * (1.0 - wear);
	}
}
