shader_type canvas_item;

// fate-v5 · BVN 像素角色外缘气焰 + 受击闪白（lg3 三气归来 / fy2 魔尊 等）
// 挂载：角色 Sprite2D / AnimatedSprite2D 的 material（texture_filter = Nearest）。
// 要求：每帧图四周至少留 2px 透明边，否则外缘光会被帧边裁掉；图集请保证帧间 ≥2px 间隔。
// 驱动：time_sec 由战斗逻辑按 tick 写入（tick / 60.0），保证回放 / 顿帧时确定性（顿帧时不推进即"冻焰"）。
//   aura_strength = 0 → 纯本体（零额外开销分支）；> 0 → 2px 像素外缘：
//     第 1 圈（贴身 1px）实心热芯，第 2 圈（外 1px）随气浪 / 火舌量化闪烁；身体下方（脚底）外缘减弱，头顶上方加强 → 向上燃烧。
//   flash_amount：本体像素与纯白线性混合（受击闪白 1~2 帧给 1.0，随后归 0），alpha 不变、外缘光不变白。

uniform float aura_strength : hint_range(0.0, 1.5) = 0.0;
uniform vec4 aura_color : source_color = vec4(1.0, 0.35, 0.1, 1.0);
uniform float flash_amount : hint_range(0.0, 1.0) = 0.0;
uniform float time_sec = 0.0;

const float ALPHA_CUT = 0.5;        // 像素实心判定
const float WAVE_STEPS = 3.0;       // 气浪亮度量化级数（像素色阶，不出现平滑渐变）
const float PULSE_STEPS = 4.0;      // 整体呼吸量化级数
const vec3 HOT_CORE = vec3(1.0, 0.95, 0.78);

varying vec4 v_modulate;

void vertex() {
	v_modulate = COLOR;
}

// 越界遮罩（越界 = 透明）；内置 TEXTURE 不能作为函数参数传递，故采样在 fragment 内联
float in_bounds(vec2 uv) {
	return step(0.0, uv.x) * step(0.0, uv.y) * step(uv.x, 1.0) * step(uv.y, 1.0);
}

#define SOLID(uv) (step(ALPHA_CUT, texture(TEXTURE, uv).a) * in_bounds(uv))

void fragment() {
	vec2 ts = TEXTURE_PIXEL_SIZE;
	vec2 px = floor(UV / ts);
	vec2 uv_c = (px + 0.5) * ts;
	vec4 src = texture(TEXTURE, uv_c) * in_bounds(uv_c);

	vec4 col = src * v_modulate;
	col.rgb = mix(col.rgb, vec3(1.0), flash_amount);

	if (aura_strength > 0.0 && src.a < ALPHA_CUT) {
		vec2 dx = vec2(ts.x, 0.0);
		vec2 dy = vec2(0.0, ts.y);
		// 4 邻域 alpha 边缘检测：1px 圈 / 2px 圈
		float l1 = SOLID(uv_c - dx);
		float r1 = SOLID(uv_c + dx);
		float u1 = SOLID(uv_c - dy);
		float d1 = SOLID(uv_c + dy);   // 下方是身体 → 本像素在头顶 / 肩上
		float l2 = SOLID(uv_c - dx * 2.0);
		float r2 = SOLID(uv_c + dx * 2.0);
		float u2 = SOLID(uv_c - dy * 2.0);
		float d2 = SOLID(uv_c + dy * 2.0);
		float ring1 = max(max(l1, r1), max(u1, d1));
		float ring2 = max(max(l2, r2), max(u2, d2)) * (1.0 - ring1);

		if (ring1 + ring2 > 0.0) {
			// 气浪：沿 y 向上滚动的像素带 + x 方向扰动，量化成 WAVE_STEPS 级
			float wave = sin(px.y * 0.9 + time_sec * 9.0 + sin(px.x * 0.55 + time_sec * 3.1) * 1.6);
			wave = floor((wave * 0.5 + 0.5) * WAVE_STEPS + 0.5) / WAVE_STEPS;
			// 呼吸脉冲（1.5Hz），量化
			float pulse = 0.78 + 0.22 * sin(time_sec * 9.42478);
			pulse = floor(pulse * PULSE_STEPS + 0.5) / PULSE_STEPS;
			// 方向：上方（下邻为身体）火舌更旺；纯脚底（上邻为身体）减弱
			float up_bias = max(d1, d2 * ring2);
			float down_bias = max(u1, u2 * ring2) * (1.0 - up_bias);
			float dir_gain = 1.0 + 0.35 * up_bias - 0.35 * down_bias;
			// 第 1 圈实心；第 2 圈只在气浪 ≥ 1/3 时出现 → 像素火舌闪烁
			float tongue = step(0.34, wave) * (0.45 + 0.55 * wave);
			float ring_a = ring1 * (0.85 + 0.15 * wave) + ring2 * tongue * (0.55 + 0.25 * up_bias);
			float a = clamp(aura_strength * ring_a * pulse * dir_gain, 0.0, 1.0) * aura_color.a * v_modulate.a;
			// 颜色：贴身圈向热白芯偏，外圈纯 aura_color；aura_strength > 1 时整体过曝
			vec3 c = mix(aura_color.rgb, HOT_CORE, ring1 * wave * 0.4);
			c *= 1.0 + max(aura_strength - 1.0, 0.0);
			col = vec4(c, a);
		}
	}
	COLOR = col;
}
