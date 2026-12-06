shader_type canvas_item;
render_mode blend_premul_alpha;

// fate-v5 · Stage5C BVN BlackBackView 暗屏定格前景层：高对比斜切光刃 + 平行速度线 + 单色→猩红戏剧晕影
// 挂载：CombatTheater.draw_front() 自动创建（覆盖 800×600 的单个矩形，z 置顶）；也可挂在全屏 ColorRect 上。
// 坐标：顶点阶段记录本地像素坐标，片元按 pixel_snap 量化 → 斜切与速度线都是硬边像素块，不发虚。
// 输出：预乘 alpha（dst = rgb + dst × (1 − a)），各层自下而上 over 合成：
//   1. use_screen = true 时：采样底下画面 → 去色（单色）→ 按 crimson 推向猩红色调（不透明，grade_amount 控制混合）
//   2. 猩红 / 墨色径向晕影（4 级量化）
//   3. 与斜切平行的速度线（逐线哈希长度、随 time_sec 沿切线疾走）
//   4. 斜切光刃：猩红外缘 → 金白内刃 → 纯白芯，从 side 一侧扫过（progress 0→1），刃头锥形收尖
// intensity 为整体淡入淡出（CombatTheater 的 4t 入 / 6t 出包络）。

uniform vec2 rect_size = vec2(800.0, 600.0);
uniform float progress : hint_range(0.0, 1.0) = 1.0;
uniform float intensity : hint_range(0.0, 1.0) = 1.0;
uniform float crimson : hint_range(0.0, 1.0) = 1.0;
uniform float side = 1.0;                  // 1 = 自左向右扫，-1 = 自右向左
uniform float tier = 2.0;                  // 1 = 100 气战术定格（细刃），2 = 300 气影院定格（粗刃 + 更重晕影）
uniform float angle = -0.42;               // 斜切角（弧度），约 24°
uniform float band_width = 0.045;          // 光刃半宽（以画面高度为 1）
uniform float width_scale : hint_range(0.0, 1.0) = 1.0;   // 扫过后收细（CombatTheater：1.0 → 0.35）
uniform float center_clear = 0.30;         // 中心净空半径：速度线与晕影不压角色
uniform float line_density = 52.0;         // 速度线密度（条 / 画面高度）
uniform float line_speed = 2.6;
uniform float vignette = 0.9;
uniform float time_sec = 0.0;
uniform float pixel_snap : hint_range(1.0, 4.0) = 2.0;
uniform bool use_screen = false;
uniform float grade_amount : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform vec4 ink_color : source_color = vec4(0.0392, 0.0431, 0.0706, 1.0);      // #0A0B12
uniform vec4 crimson_color : source_color = vec4(0.702, 0.0706, 0.1176, 1.0);   // #B3121E
uniform vec4 edge_color : source_color = vec4(1.0, 0.851, 0.541, 1.0);          // #FFD98A
uniform vec4 core_color : source_color = vec4(1.0, 0.965, 0.91, 1.0);           // #FFF6E8

const vec3 LUMA = vec3(0.299, 0.587, 0.114);

varying vec2 v_local;
varying vec4 v_modulate;

void vertex() {
	v_local = VERTEX;
	v_modulate = COLOR;
}

float hash11(float n) {
	return fract(sin(n * 127.1 + 311.7) * 43758.5453);
}

vec4 over(vec4 dst, vec3 rgb, float a) {
	return vec4(rgb * a + dst.rgb * (1.0 - a), a + dst.a * (1.0 - a));
}

void fragment() {
	float snap = max(floor(pixel_snap + 0.5), 1.0);
	vec2 p = (floor(v_local / snap) + 0.5) * snap;
	vec2 uv = p / max(rect_size, vec2(1.0));
	vec2 c = (p - rect_size * 0.5) / max(rect_size.y, 1.0);
	float ca = cos(angle);
	float sa = sin(angle);
	vec2 r = vec2(ca * c.x + sa * c.y, -sa * c.x + ca * c.y);   // r.x 沿刃方向，r.y 垂直刃
	float along = r.x * sign(side + 0.0001);
	float k = clamp(intensity, 0.0, 1.0);
	float heavy = clamp(tier - 1.0, 0.0, 1.0);

	vec4 acc = vec4(0.0);

	// 1. 单色 → 猩红调色（可选，需要底图）
	if (use_screen && grade_amount > 0.0) {
		vec3 under = texture(screen_tex, SCREEN_UV).rgb;
		float l = dot(under, LUMA);
		vec3 mono = vec3(l);
		vec3 red = mix(mono, mono * crimson_color.rgb * 2.2 + ink_color.rgb * (1.0 - l), crimson);
		acc = vec4(mix(under, red, grade_amount * k), 1.0);
	}

	// 2. 径向晕影（4 级量化）：中心透明，边缘墨色 → 猩红
	float rad = length(c * vec2(0.82, 1.0));
	float vig = smoothstep(center_clear + 0.05, 0.82, rad);
	vig = floor(vig * 4.0 + 0.5) / 4.0;
	vec3 vig_rgb = mix(ink_color.rgb, crimson_color.rgb * 0.75, crimson * (0.55 + 0.45 * vig));
	acc = over(acc, vig_rgb, vig * vignette * mix(0.45, 0.72, heavy) * k);

	// 3. 速度线：平行于刃，逐条哈希（仅 ~22% 的线点亮），沿刃疾走，线身 1 量化像素宽
	float lid = floor(r.y * line_density);
	float h = hash11(lid);
	float lit_line = step(0.78, h);
	float thin = step(fract(r.y * line_density), 0.22 + 0.12 * heavy);
	float run = fract(along * (0.55 + h) + h * 9.0 - time_sec * line_speed * (0.6 + h));
	float dash = step(run, 0.28 + 0.25 * h);
	float near_band = 1.0 - smoothstep(0.08, 0.55, abs(r.y));
	float outside = step(center_clear, rad);
	float line_a = lit_line * thin * dash * outside * mix(0.30, 0.70, near_band) * k;
	acc = over(acc, mix(core_color.rgb, edge_color.rgb, h), line_a);

	// 4. 斜切光刃：刃头从 -1.1 扫到 +1.1，刃头 0.38 内锥形收尖，三层硬边
	float sweep = clamp(progress, 0.0, 1.0);
	float head = mix(-1.1, 1.1, sweep);
	float behind = step(along, head);
	float taper = clamp((head - along) / 0.38, 0.0, 1.0);
	float hw = band_width * mix(0.7, 1.0, heavy) * clamp(width_scale, 0.0, 1.0) * mix(0.12, 1.0, taper) * behind;
	float d = abs(r.y);
	float rim = step(d, hw);
	float edge = step(d, hw * 0.58);
	float core = step(d, hw * 0.24);
	acc = over(acc, mix(ink_color.rgb, crimson_color.rgb, 0.35 + 0.65 * crimson), rim * k);
	acc = over(acc, edge_color.rgb, edge * k);
	acc = over(acc, core_color.rgb, core * k);

	// 刃后余辉：已扫过区域沿刃两侧 1 层淡猩红
	float wake = step(d, hw * 1.9) * (1.0 - rim) * behind * 0.42;
	acc = over(acc, crimson_color.rgb, wake * crimson * k);

	COLOR = vec4(acc.rgb * v_modulate.rgb * v_modulate.a, acc.a * v_modulate.a);
}
