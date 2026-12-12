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
uniform float flash_body_scale : hint_range(0.0, 1.0) = 1.0;
uniform vec4 flash_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float time_sec = 0.0;

const float ALPHA_CUT = 0.5;        // 像素实心判定
const float WAVE_STEPS = 3.0;       // 气浪亮度量化级数（像素色阶，不出现平滑渐变）
const float PULSE_STEPS = 4.0;      // 整体呼吸量化级数
const vec3 HOT_CORE = vec3(1.0, 0.96, 0.82);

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
	float f_amt = clamp(flash_amount, 0.0, 1.0);
	float body_flash = f_amt * flash_body_scale;
	if (body_flash > 0.001 && src.a >= ALPHA_CUT) {
		// 受击 2~3 帧硬朗白闪 / 格挡冰蓝闪（高值略微过曝增强打击瞬间辨识度）
		vec3 target_rgb = flash_color.rgb * (1.0 + 0.32 * step(0.75, body_flash));
		col.rgb = mix(col.rgb, target_rgb, body_flash);
	}

	if (src.a < ALPHA_CUT && (aura_strength > 0.001 || f_amt > 0.20)) {
		vec2 dx = vec2(ts.x, 0.0);
		vec2 dy = vec2(0.0, ts.y);
		// 4 邻域 alpha 边缘检测：1px 圈 / 2px 圈
		float l1 = SOLID(uv_c - dx);
		float r1 = SOLID(uv_c + dx);
		float u1 = SOLID(uv_c - dy);
		float d1 = SOLID(uv_c + dy);   // 下方是身体 → 本像素在头顶 / 肩上
		float ring1 = max(max(l1, r1), max(u1, d1));

		if (aura_strength > 0.001) {
			float l2 = SOLID(uv_c - dx * 2.0);
			float r2 = SOLID(uv_c + dx * 2.0);
			float u2 = SOLID(uv_c - dy * 2.0);
			float d2 = SOLID(uv_c + dy * 2.0);
			float ring2 = max(max(l2, r2), max(u2, d2)) * (1.0 - ring1);

			if (ring1 + ring2 > 0.0) {
				// 2px 像素块量化气浪：沿 y 向上滚动 + x 扰动，拒绝亚像素抖动
				vec2 qpx = floor(px * 0.5) * 2.0;
				float wave = sin(qpx.y * 0.55 + time_sec * 10.5 + sin(qpx.x * 0.42 + time_sec * 3.6) * 1.5);
				wave = floor((wave * 0.5 + 0.5) * WAVE_STEPS + 0.5) / WAVE_STEPS;
				// 2px 边缘呼吸脉冲（量化 4 阶）
				float pulse = 0.76 + 0.24 * sin(time_sec * 9.42478);
				pulse = floor(pulse * PULSE_STEPS + 0.5) / PULSE_STEPS;
				// 方向：上方（下邻为身体）火舌更旺；纯脚底（上邻为身体）减弱
				float up_bias = max(d1, d2 * ring2);
				float down_bias = max(u1, u2 * ring2) * (1.0 - up_bias);
				float dir_gain = 1.0 + 0.38 * up_bias - 0.35 * down_bias;
				// 第 1 圈实心热芯；第 2 圈按 2px 气浪量化火舌闪烁
				float tongue = step(0.32, wave) * (0.50 + 0.50 * wave);
				float ring_a = ring1 * (0.88 + 0.12 * wave) + ring2 * tongue * (0.60 + 0.28 * up_bias);
				float a = clamp(aura_strength * ring_a * pulse * dir_gain, 0.0, 1.0) * aura_color.a * v_modulate.a;
				vec3 c = mix(aura_color.rgb, HOT_CORE, ring1 * (0.28 + 0.35 * wave));
				c *= 1.0 + max(aura_strength - 0.85, 0.0) * 0.75;
				// 受击瞬间给外缘也叠一点硬边闪光，增强打击对比
				if (f_amt > 0.20) {
					c = mix(c, flash_color.rgb, ring1 * f_amt * 0.65);
					a = max(a, ring1 * f_amt * 0.85 * v_modulate.a);
				}
				col = vec4(c, a);
			}
		} else if (ring1 > 0.0 && f_amt > 0.20) {
			// 纯受击 / 格挡瞬间 1px 硬朗外缘闪边，让无气焰基础形态也一眼爆出打击/防御光感
			float rim_a = clamp(f_amt * 0.92, 0.0, 1.0) * flash_color.a * v_modulate.a;
			col = vec4(flash_color.rgb * 1.15, rim_a);
		}
	}
	COLOR = col;
}
