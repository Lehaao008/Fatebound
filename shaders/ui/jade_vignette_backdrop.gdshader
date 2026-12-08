shader_type canvas_item;

// 《宿命决战 · 王庭之役》玄玉墨韵遮罩与边缘晕影着色器
// 100% 兼容 gl_compatibility (OpenGL ES 3.0)，零 screen_texture / textureLod 依赖。

uniform vec2 rect_size = vec2(800.0, 600.0);
uniform vec4 ink_color : source_color = vec4(0.0431, 0.0510, 0.0627, 1.0);      // #0B0D10 玄渊墨底
uniform vec4 jade_tint : source_color = vec4(0.0706, 0.0941, 0.1059, 1.0);      // #12181B 玄玉碑面
uniform vec4 gold_line : source_color = vec4(0.8471, 0.6627, 0.2941, 1.0);      // #D8A94B 王庭暗金
uniform float dim_alpha : hint_range(0.0, 1.0) = 0.84;
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.55;
uniform float left_scrim : hint_range(0.0, 1.0) = 0.0; // >0 用于主标题左侧 40% 沉墨过渡
uniform float time_sec = 0.0;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void fragment() {
	vec2 uv = UV;
	vec2 centered = (uv - vec2(0.5)) * vec2(1.15, 1.0);
	float dist = length(centered);

	// 温和的径向玄渊墨晕
	float vig = smoothstep(0.24, 0.88, dist) * vignette_strength;
	vec3 col = mix(jade_tint.rgb, ink_color.rgb, clamp(0.35 + vig, 0.0, 1.0));

	// 极细宣纸/石刻微粒质感（无噪点廉价感）
	float grain = (hash12(floor(uv * rect_size * 0.5)) - 0.5) * 0.018;
	col += vec3(grain);

	float alpha = dim_alpha;
	if (left_scrim > 0.01) {
		// 主标题页模式：左 42% 深玄墨托底，右 58% 通透显露王庭主视觉，底栏微压暗
		float left_mask = 1.0 - smoothstep(0.34, 0.64, uv.x);
		float bottom_mask = smoothstep(0.86, 0.98, uv.y) * 0.72;
		float edge_vig = smoothstep(0.42, 0.92, dist) * 0.35;
		alpha = clamp(max(left_mask * left_scrim, max(bottom_mask, edge_vig)), 0.0, 0.96);
	} else {
		alpha = clamp(dim_alpha + vig * 0.14, 0.0, 0.96);
	}

	// 上下 1px 极淡暗金天际发丝线（非标题遮罩模式）
	vec2 px = uv * max(rect_size, vec2(1.0));
	if (left_scrim <= 0.01 && (px.y <= 1.0 || px.y >= rect_size.y - 1.0)) {
		col = mix(col, gold_line.rgb, 0.26);
	}

	COLOR = vec4(col, alpha) * COLOR;
}
