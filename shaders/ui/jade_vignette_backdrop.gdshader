shader_type canvas_item;

// 《宿命决战 · 王庭之役》2px 像素网格量化玄玉墨韵遮罩与有序抖动晕影着色器
// 100% 兼容 gl_compatibility (OpenGL ES 3.0)，零 screen_texture / textureLod 依赖。

uniform vec2 rect_size = vec2(800.0, 600.0);
uniform vec4 ink_color : source_color = vec4(0.0392, 0.0431, 0.0706, 1.0);       // #0A0B12 玄渊墨底
uniform vec4 jade_tint : source_color = vec4(0.0706, 0.0941, 0.1059, 1.0);       // #12181B 玄玉碑面
uniform vec4 gold_line : source_color = vec4(0.8471, 0.6627, 0.2941, 1.0);       // #D8A94B 王庭暗金
uniform float dim_alpha : hint_range(0.0, 1.0) = 0.84;
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.55;
uniform float left_scrim : hint_range(0.0, 1.0) = 0.0; // >0 用于主标题左侧 42% 沉墨托底
uniform float time_sec = 0.0;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

// 4x4 有序 Bayer 像素抖动矩阵（让玄墨过渡呈现东方像素水墨质感）
float bayer4(vec2 cell) {
	int x = int(mod(cell.x, 4.0));
	int y = int(mod(cell.y, 4.0));
	int idx = y * 4 + x;
	if (idx == 0) return 0.0 / 16.0;
	if (idx == 1) return 8.0 / 16.0;
	if (idx == 2) return 2.0 / 16.0;
	if (idx == 3) return 10.0 / 16.0;
	if (idx == 4) return 12.0 / 16.0;
	if (idx == 5) return 4.0 / 16.0;
	if (idx == 6) return 14.0 / 16.0;
	if (idx == 7) return 6.0 / 16.0;
	if (idx == 8) return 3.0 / 16.0;
	if (idx == 9) return 11.0 / 16.0;
	if (idx == 10) return 1.0 / 16.0;
	if (idx == 11) return 9.0 / 16.0;
	if (idx == 12) return 15.0 / 16.0;
	if (idx == 13) return 7.0 / 16.0;
	if (idx == 14) return 13.0 / 16.0;
	return 5.0 / 16.0;
}

void fragment() {
	vec2 size_safe = max(rect_size, vec2(1.0));
	vec2 raw_px = UV * size_safe;
	// 2px 像素网格量化
	vec2 cell = floor(raw_px * 0.5);
	vec2 qpx = cell * 2.0 + vec2(1.0);
	vec2 quv = qpx / size_safe;

	vec2 centered = (quv - vec2(0.5)) * vec2(1.15, 1.0);
	float dist = length(centered);

	// 像素台阶化玄渊墨晕（配合轻度 4x4 Bayer 抖动）
	float dither = (bayer4(cell) - 0.5) * 0.075;
	float vig_raw = smoothstep(0.24, 0.88, dist) * vignette_strength;
	float vig_q = floor(clamp(vig_raw + dither, 0.0, 1.0) * 8.0) / 8.0;
	vec3 col = mix(jade_tint.rgb, ink_color.rgb, clamp(0.38 + vig_q, 0.0, 1.0));

	// 2px 宣纸/玄玉石刻颗粒微粒
	float grain = (hash12(cell) - 0.5) * 0.022;
	col += vec3(grain);

	float alpha = dim_alpha;
	if (left_scrim > 0.01) {
		// 主标题页模式：左 42% 深玄墨像素水墨托底，右 58% 通透显露王庭主视觉
		float left_raw = 1.0 - smoothstep(0.34, 0.62, quv.x);
		float left_q = floor(clamp(left_raw + dither * 0.9, 0.0, 1.0) * 10.0) / 10.0;
		float bottom_mask = smoothstep(0.88, 0.98, quv.y) * 0.76;
		float edge_vig = smoothstep(0.45, 0.94, dist) * 0.34;
		alpha = clamp(max(left_q * left_scrim, max(bottom_mask, edge_vig)), 0.0, 0.96);
	} else {
		alpha = clamp(dim_alpha + vig_q * 0.12, 0.0, 0.96);
	}

	// 弹窗模式上下 2px 暗金像素天际线 + 间歇像素金砂点
	if (left_scrim <= 0.01 && (qpx.y < 2.0 || qpx.y > size_safe.y - 2.0)) {
		float dot_pat = step(0.5, mod(cell.x, 4.0));
		col = mix(col, gold_line.rgb, mix(0.22, 0.45, dot_pat));
	}

	COLOR = vec4(col, alpha) * COLOR;
}
