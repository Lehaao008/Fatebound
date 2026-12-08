shader_type canvas_item;

// 《宿命决战 · 王庭之役》暗金玄玉 2px 像素量化斜切金属气血条着色器
// 100% 兼容 gl_compatibility (OpenGL ES 3.0)，零 screen_texture / textureLod 依赖。

uniform vec2 rect_size = vec2(278.0, 18.0);
uniform float fill_ratio : hint_range(0.0, 1.0) = 1.0;
uniform float trail_ratio : hint_range(0.0, 1.0) = 1.0;
uniform float mirror = 0.0; // 0.0 = 1P, 1.0 = 2P (镜像)
uniform float slant_px = 12.0;
uniform float time_sec = 0.0;
uniform float low_hp : hint_range(0.0, 1.0) = 0.0;

uniform vec4 outline_color : source_color = vec4(0.0392, 0.0431, 0.0706, 1.0);   // #0A0B12 像素墨边
uniform vec4 bg_color : source_color = vec4(0.0431, 0.0510, 0.0627, 0.96);       // #0B0D10 玄渊墨底
uniform vec4 fill_color : source_color = vec4(0.7882, 0.2314, 0.1686, 1.0);      // #C93B2B 宿命朱砂
uniform vec4 fill_dark_color : source_color = vec4(0.4314, 0.1176, 0.0863, 1.0); // #6E1E16 暗朱砂底
uniform vec4 trail_color : source_color = vec4(0.8980, 0.7216, 0.5294, 1.0);     // #E5B887 残血消融
uniform vec4 sheen_color : source_color = vec4(0.9569, 0.8314, 0.5176, 1.0);     // #F4D484 鎏金流光
uniform vec4 border_color : source_color = vec4(0.8471, 0.6627, 0.2941, 1.0);    // #D8A94B 王庭暗金

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void fragment() {
	vec2 raw_px = UV * max(rect_size, vec2(1.0));
	float w = max(rect_size.x, 1.0);
	float h = max(rect_size.y, 1.0);

	// 2px 像素网格量化（彻底消除亚像素模糊斜边与平滑渐变）
	vec2 cell = floor(raw_px * 0.5);
	vec2 qpx = cell * 2.0 + vec2(1.0);

	// 镜像归一化横向坐标（0 为外侧起点，w 为中线终点）
	float x_dir = mix(qpx.x, w - qpx.x, step(0.5, mirror));
	float y_norm = clamp(qpx.y / h, 0.0, 1.0);

	// 2px 阶梯 45° 斜切平行四边形包络
	float slant_shift = floor(((1.0 - y_norm) * slant_px) * 0.5) * 2.0;
	float inner_left = floor((slant_px * 0.25 + slant_shift * 0.25) * 0.5) * 2.0;
	float inner_right = w - slant_px + slant_shift;

	if (x_dir < inner_left || x_dir > inner_right) {
		discard;
	}

	float span = max(inner_right - inner_left, 2.0);
	float local_t = clamp((x_dir - inner_left) / span, 0.0, 1.0);

	// 2px 外层 #0A0B12 硬墨轮廓 + 2px 暗金金属内框判定
	bool on_outer_ink = (qpx.y < 2.0) || (qpx.y > h - 2.0)
		|| (x_dir < inner_left + 2.0) || (x_dir > inner_right - 2.0);
	bool on_gold_rim = (!on_outer_ink) && (
		(qpx.y < 4.0) || (qpx.y > h - 4.0)
		|| (x_dir < inner_left + 4.0) || (x_dir > inner_right - 4.0)
	);

	vec4 out_col = bg_color;

	// 内腔 10 段 2px 像素石刻刻度线
	float seg_idx = floor(local_t * 10.0);
	float prev_seg = floor(clamp((x_dir - 2.0 - inner_left) / span, 0.0, 1.0) * 10.0);
	bool on_tick = (seg_idx > prev_seg) && (local_t > 0.05) && (local_t < 0.95);
	if (on_tick) {
		out_col.rgb = mix(out_col.rgb, border_color.rgb * 0.42, 0.45);
	}

	// 像素量化后的血量与尾迹位置
	float fill_clamped = clamp(fill_ratio, 0.0, 1.0);
	float trail_clamped = clamp(trail_ratio, 0.0, 1.0);

	// 残血像素消融墨迹尾迹层（内段实心余烬金 + 末端确定性 2px 像素点阵崩解）
	if (local_t <= trail_clamped && trail_clamped > fill_clamped + 0.002) {
		float edge_t = clamp((local_t - fill_clamped) / max(trail_clamped - fill_clamped, 0.01), 0.0, 1.0);
		float n = hash12(cell + vec2(floor(time_sec * 8.0), 0.0));
		float dissolve_thresh = smoothstep(0.55, 1.0, edge_t) * 0.72;
		if (n > dissolve_thresh) {
			vec3 melt = mix(trail_color.rgb, fill_color.rgb * 1.15, step(0.65, edge_t) * 0.42);
			if (qpx.y < 6.0) {
				melt = mix(melt, sheen_color.rgb, 0.34);
			} else if (qpx.y > h - 6.0) {
				melt = mix(melt, fill_dark_color.rgb, 0.42);
			}
			out_col = vec4(melt, 1.0);
		} else {
			out_col = vec4(mix(bg_color.rgb, fill_dark_color.rgb, 0.38), 1.0);
		}
	}

	// 主气血像素分阶金属层（3 阶离散像素色带：顶亮棱 / 中主体 / 底暗槽）
	if (local_t <= fill_clamped && fill_clamped > 0.001) {
		vec3 metal = fill_color.rgb;
		if (qpx.y < 6.0) {
			// 顶部 2px 像素金属亮带
			metal = mix(fill_color.rgb, sheen_color.rgb, 0.36);
		} else if (qpx.y > h - 6.0) {
			// 底部 2px 像素沉暗带
			metal = fill_dark_color.rgb;
		} else {
			// 中部微细 2px 横向拉丝明暗
			float mid_band = step(0.5, mod(cell.y, 2.0));
			metal = mix(fill_color.rgb, fill_dark_color.rgb, mid_band * 0.14);
		}

		// 刻度线在实血条上保留微弱像素刻痕
		if (on_tick) {
			metal = mix(metal, outline_color.rgb, 0.24);
		}

		// 2px 像素阶梯鎏金斜向流光（每 ~4.2 秒按像素格轻掠一次）
		float step_time = floor(time_sec * 16.0) / 16.0;
		float phase = fract(step_time * 0.24);
		float sheen_pos = phase * 1.6 - 0.3;
		float diag = local_t - (1.0 - y_norm) * 0.07;
		float d_sheen = abs(diag - sheen_pos);
		if (d_sheen < 0.022) {
			metal = mix(metal, sheen_color.rgb, 0.42);
		} else if (d_sheen < 0.045) {
			metal = mix(metal, border_color.rgb, 0.18);
		}

		// 低血量警示（<25% 量化高频朱砂脉冲）
		if (low_hp > 0.5) {
			float pulse = step(0.5, fract(time_sec * 3.5));
			metal = mix(metal, vec3(0.98, 0.36, 0.26), pulse * 0.32);
		}

		// 前端 2px 像素鎏金切口亮锋
		if (abs(local_t - fill_clamped) * span <= 2.5) {
			metal = mix(metal, sheen_color.rgb, 0.78);
		}

		out_col = vec4(metal, 1.0);
	}

	if (on_gold_rim) {
		vec3 rim = (qpx.y < 4.0) ? sheen_color.rgb : ((qpx.y > h - 4.0) ? border_color.rgb * 0.58 : border_color.rgb);
		out_col = vec4(rim, 1.0);
	}
	if (on_outer_ink) {
		out_col = outline_color;
	}

	COLOR = out_col * COLOR;
}
