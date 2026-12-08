shader_type canvas_item;

// 《宿命决战 · 王庭之役》暗金玄玉斜切金属气血条着色器
// 100% 兼容 gl_compatibility (OpenGL ES 3.0)，零 screen_texture / textureLod 依赖。

uniform vec2 rect_size = vec2(284.0, 16.0);
uniform float fill_ratio : hint_range(0.0, 1.0) = 1.0;
uniform float trail_ratio : hint_range(0.0, 1.0) = 1.0;
uniform float mirror = 0.0; // 0.0 = 1P (左向右削减或填充), 1.0 = 2P (镜像)
uniform float slant_px = 12.0;
uniform float time_sec = 0.0;
uniform float low_hp : hint_range(0.0, 1.0) = 0.0;

uniform vec4 bg_color : source_color = vec4(0.0431, 0.0510, 0.0627, 0.96);      // #0B0D10 玄渊墨底
uniform vec4 fill_color : source_color = vec4(0.7882, 0.2314, 0.1686, 1.0);     // #C93B2B 宿命朱砂
uniform vec4 fill_dark_color : source_color = vec4(0.4510, 0.1176, 0.0941, 1.0);// 暗朱砂底
uniform vec4 trail_color : source_color = vec4(0.8980, 0.7216, 0.5294, 0.95);   // #E5B887 残血消融
uniform vec4 sheen_color : source_color = vec4(0.8471, 0.6627, 0.2941, 1.0);    // #D8A94B 王庭暗金
uniform vec4 border_color : source_color = vec4(0.5412, 0.4275, 0.2000, 0.92);  // #8A6D33 沉金发丝

void fragment() {
	vec2 px = UV * max(rect_size, vec2(1.0));
	float w = max(rect_size.x, 1.0);
	float h = max(rect_size.y, 1.0);

	// 镜像归一化横向坐标（0 为靠外侧起点，w 为靠中间终点）
	float x_dir = mix(px.x, w - px.x, step(0.5, mirror));
	float y_norm = clamp(px.y / h, 0.0, 1.0);

	// 45° 斜切平行四边形包络：顶部右偏 slant_px，底部平齐
	float slant_shift = (1.0 - y_norm) * slant_px;
	float inner_left = slant_px * 0.25 + slant_shift * 0.25;
	float inner_right = w - slant_px + slant_shift;

	// 外框裁剪
	if (x_dir < inner_left || x_dir > inner_right) {
		discard;
	}

	float span = max(inner_right - inner_left, 1.0);
	float local_t = clamp((x_dir - inner_left) / span, 0.0, 1.0);

	// 1px 发丝边框判定
	bool on_border = (px.y <= 1.15) || (px.y >= h - 1.15)
		|| (x_dir <= inner_left + 1.35) || (x_dir >= inner_right - 1.35);

	vec4 out_col = bg_color;

	// 内腔微弱斜纹刻度（沉稳金石刻痕）
	float tick_line = step(0.965, fract(local_t * 10.0));
	out_col.rgb = mix(out_col.rgb, border_color.rgb * 0.45, tick_line * 0.35);

	// 残血消融尾迹层
	float trail_clamped = clamp(trail_ratio, 0.0, 1.0);
	float fill_clamped = clamp(fill_ratio, 0.0, 1.0);
	if (local_t <= trail_clamped && trail_clamped > fill_clamped + 0.002) {
		float fade_edge = smoothstep(fill_clamped, trail_clamped, local_t);
		vec3 melt = mix(trail_color.rgb, fill_color.rgb * 1.25, fade_edge * 0.35);
		out_col = vec4(melt, 1.0);
	}

	// 主气血金属拉丝层
	if (local_t <= fill_clamped && fill_clamped > 0.001) {
		// 纵向金属明暗（顶亮底沉，克制无霓虹）
		float vert_grad = smoothstep(0.0, 0.32, y_norm) * (1.0 - smoothstep(0.68, 1.0, y_norm) * 0.55);
		vec3 metal = mix(fill_dark_color.rgb, fill_color.rgb, 0.45 + 0.55 * vert_grad);

		// 顶部 1.5px 细金属高光线
		float top_bevel = 1.0 - smoothstep(1.2, 2.8, px.y);
		metal = mix(metal, mix(fill_color.rgb, sheen_color.rgb, 0.52), top_bevel * 0.48);

		// 极克制的缓慢斜向鎏金流光（每 4.5 秒轻掠一次）
		float phase = fract(time_sec * 0.22);
		float sheen_pos = phase * 1.5 - 0.25;
		float diag = local_t - (1.0 - y_norm) * 0.08;
		float sheen_band = smoothstep(0.08, 0.0, abs(diag - sheen_pos));
		metal = mix(metal, sheen_color.rgb, sheen_band * 0.22);

		// 低血量警示（<25% 时轻微朱砂呼吸，不刺眼）
		if (low_hp > 0.5) {
			float pulse = 0.5 + 0.5 * sin(time_sec * 6.5);
			metal = mix(metal, vec3(0.95, 0.30, 0.22), pulse * 0.28);
		}

		// 气血前端切口亮线
		float tip_dist = abs(local_t - fill_clamped);
		float tip_edge = 1.0 - smoothstep(0.0, 0.012, tip_dist);
		metal = mix(metal, sheen_color.rgb * 1.15, tip_edge * 0.55);

		out_col = vec4(metal, 1.0);
	}

	if (on_border) {
		float gold_top = 1.0 - smoothstep(0.0, 2.0, px.y);
		out_col = vec4(mix(border_color.rgb, sheen_color.rgb, gold_top * 0.45), border_color.a);
	}

	COLOR = out_col * COLOR;
}
