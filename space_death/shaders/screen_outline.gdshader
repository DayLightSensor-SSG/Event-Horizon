shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled;

uniform bool enabled = true;
uniform vec4 outline_color : source_color = vec4(0.02, 0.02, 0.03, 1.0);
uniform float thickness : hint_range(0.5, 5.0, 0.5) = 1.0;
uniform float depth_threshold : hint_range(0.01, 1.0) = 0.1;
uniform float normal_threshold : hint_range(0.05, 2.0) = 0.5;

uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

vec3 view_pos_from_uv(vec2 uv, mat4 inv_proj) {
	float raw = texture(depth_texture, uv).r;
	vec4 ndc = vec4(uv * 2.0 - 1.0, raw * 2.0 - 1.0, 1.0);
	vec4 view = inv_proj * ndc;
	return view.xyz / view.w;
}

vec3 view_normal_from_uv(vec2 uv, mat4 inv_proj) {
	vec3 p = view_pos_from_uv(uv, inv_proj);
	vec3 n = normalize(cross(dFdx(p), dFdy(p)));
	return n;
}

void fragment() {
	if (!enabled) {
		discard;
	}

	vec2 px = thickness / VIEWPORT_SIZE;
	vec2 offsets[4] = vec2[4](
		vec2(px.x, 0.0),
		vec2(-px.x, 0.0),
		vec2(0.0, px.y),
		vec2(0.0, -px.y)
	);

	float d = -view_pos_from_uv(SCREEN_UV, INV_PROJECTION_MATRIX).z;
	vec3 n = view_normal_from_uv(SCREEN_UV, INV_PROJECTION_MATRIX);

	float depth_edge = -4.0;
	float normal_edge = 0.0;
	for (int i = 0; i < 4; i++) {
		vec2 uv = SCREEN_UV + offsets[i];
		float d_sample = -view_pos_from_uv(uv, INV_PROJECTION_MATRIX).z;
		vec3 n_sample = view_normal_from_uv(uv, INV_PROJECTION_MATRIX);
		depth_edge += d / max(d_sample, 0.0001);
		normal_edge += 1.0 - max(dot(n, n_sample), -1.0);
	}

	float edge = max(step(depth_threshold, abs(depth_edge)), step(normal_threshold, normal_edge));
	ALBEDO = outline_color.rgb;
	ALPHA = edge * outline_color.a;
}