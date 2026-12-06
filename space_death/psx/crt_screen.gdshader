shader_type canvas_item;

group_uniforms Resolution;
uniform bool pixelate_enabled = true;
uniform float virtual_height : hint_range(90.0, 1080.0, 1.0) = 240.0;
group_uniforms;

group_uniforms Color;
uniform bool color_reduction_enabled = true;
uniform int color_levels : hint_range(2, 64) = 16;
uniform bool dither_enabled = true;
uniform float dither_strength : hint_range(0.0, 2.0) = 1.0;
group_uniforms;

group_uniforms Grade;
uniform bool grade_enabled = true;
uniform vec4 tint : source_color = vec4(0.9, 1.0, 0.85, 1.0);
uniform float brightness : hint_range(-0.5, 0.5) = -0.02;
uniform float contrast : hint_range(0.5, 2.0) = 1.1;
uniform float saturation : hint_range(0.0, 2.0) = 0.8;
group_uniforms;

group_uniforms CRT;
uniform bool scanlines_enabled = true;
uniform float scanline_strength : hint_range(0.0, 1.0) = 0.25;
uniform float scanline_count : hint_range(50.0, 1080.0, 1.0) = 240.0;
uniform bool curvature_enabled = true;
uniform float curvature : hint_range(0.0, 0.3) = 0.06;
uniform bool vignette_enabled = true;
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.5;
uniform bool aberration_enabled = true;
uniform float aberration_amount : hint_range(0.0, 4.0) = 1.0;
group_uniforms;

group_uniforms Noise;
uniform bool noise_enabled = true;
uniform float noise_strength : hint_range(0.0, 0.3) = 0.04;
uniform bool flicker_enabled = true;
uniform float flicker_strength : hint_range(0.0, 0.3) = 0.03;
group_uniforms;

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_nearest;

float rand2(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float bayer4(vec2 p) {
	float m[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	ivec2 i = ivec2(mod(p, 4.0));
	return m[i.x + i.y * 4] / 16.0;
}

void fragment() {
	vec2 crt_uv = SCREEN_UV;
	float inside = 1.0;

	if (curvature_enabled) {
		vec2 c = crt_uv * 2.0 - 1.0;
		c += c * (c.yx * c.yx) * curvature;
		crt_uv = c * 0.5 + 0.5;
		inside = step(0.0, crt_uv.x) * step(crt_uv.x, 1.0) * step(0.0, crt_uv.y) * step(crt_uv.y, 1.0);
	}

	vec2 screen_size = 1.0 / SCREEN_PIXEL_SIZE;
	vec2 res = screen_size;
	vec2 uv = crt_uv;
	if (pixelate_enabled) {
		res = floor(screen_size * (virtual_height / screen_size.y));
		uv = (floor(uv * res) + 0.5) / res;
	}
	vec2 pixel = floor(uv * res);

	vec3 col = texture(screen_texture, uv).rgb;
	if (aberration_enabled) {
		// red/blue pushed apart, stronger toward the edges
		vec2 off = (uv - 0.5) * 2.0 * aberration_amount / res;
		col.r = texture(screen_texture, uv + off).r;
		col.b = texture(screen_texture, uv - off).b;
	}

	if (grade_enabled) {
		col *= tint.rgb;
		col = (col - 0.5) * contrast + 0.5 + brightness;
		float luma = dot(col, vec3(0.299, 0.587, 0.114));
		col = mix(vec3(luma), col, saturation);
	}

	if (color_reduction_enabled) {
		float levels = float(color_levels - 1);
		if (dither_enabled) {
			col += (bayer4(pixel) - 0.5) * dither_strength / levels;
		}
		col = floor(clamp(col, 0.0, 1.0) * levels + 0.5) / levels;
	}

	if (scanlines_enabled) {
		col *= mix(1.0, 0.5 + 0.5 * sin(crt_uv.y * scanline_count * 6.28318), scanline_strength);
	}

	if (vignette_enabled) {
		col *= mix(1.0, smoothstep(0.75, 0.25, length(crt_uv - 0.5)), vignette_strength);
	}

	if (noise_enabled) {
		col += (rand2(uv * 123.4 + fract(TIME * 13.7)) - 0.5) * noise_strength;
	}

	if (flicker_enabled) {
		col *= 1.0 - flicker_strength * rand2(vec2(mod(floor(TIME * 15.0), 997.0), 1.0));
	}

	COLOR = vec4(col * inside, 1.0);
}
