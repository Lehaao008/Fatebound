shader_type canvas_item;
render_mode blend_premul_alpha;

// fate-v5 · BVN 3.6 EffectView 加色发光层（大招特效：fy.si 万我大手印 / lg.i 撼世龙锤 / lg.si 气盖山河 / lg3.si 三气归来）
// 挂载：特效 Sprite2D / AnimatedSprite2D / GPUParticles2D 的 material（建议 texture_filter = Nearest）。
// Stage5C：改用预乘 alpha 混合（dst = src.rgb + dst × (1 − src.a)），一次绘制同时得到两种结果：
//   发光像素：输出 a = 0 → 严格等价于旧 blend_add（dst.rgb += rgb），透明 / 纯黑像素贡献为 0。
//   2px #0A0B12 墨线：输出不透明墨色（a = 描边覆盖率 × ink_preserve）→ 叠加后描边保持纯黑剪影，不被晕光冲灰。
//   ink_preserve = 0 时完全回到旧行为（墨线零贡献）。
//   淡入淡出请改 modulate / self_modulate（已乘入 rgb 与墨线 alpha）。
// pixel_snap：采样永远钉在 texel 中心（核心像素 1:1 硬边）；晕光按 pixel_snap×pixel_snap 像素块量化，形成块状像素 bloom。

uniform float intensity : hint_range(0.0, 3.0) = 1.45;
uniform float flash_boost : hint_range(0.0, 1.5) = 0.0;
uniform vec4 tint_core : source_color = vec4(1.0);
uniform float pixel_snap : hint_range(1.0, 4.0) = 2.0;
uniform float ink_preserve : hint_range(0.0, 1.0) = 1.0;
uniform vec4 ink_color : source_color = vec4(0.0392, 0.0431, 0.0706, 1.0); // #0A0B12

const vec3 LUMA = vec3(0.299, 0.587, 0.114);
const float OUTLINE_LUMA = 0.16;   // 暗描边阈值：以下零发光贡献
const float OUTLINE_SOFT = 0.10;   // 描边→本色过渡宽度
const float INK_MATCH = 0.10;      // 与 #0A0B12 的 RGB 距离阈值：以内视为墨线
const float INK_LUMA = 0.10;       // 近黑像素（亮度低于此值）同样视为墨线
const float CORE_LO = 0.55;        // 高光核起点
const float CORE_HI = 0.92;        // 高光核满值
const float CORE_STEPS = 4.0;      // 高光核亮度量化级数（保持像素色阶）
const float HALO_GAIN = 0.55;      // 块状晕光强度
const float MAX_ADD = 4.0;         // HDR 上限，防止叠层爆白

varying vec4 v_modulate;

void vertex() {
	v_modulate = COLOR;
}

// 越界遮罩（越界 = 透明）；内置 TEXTURE 不能作为函数参数传递，故采样在 fragment 内联
float in_bounds(vec2 uv) {
	return step(0.0, uv.x) * step(0.0, uv.y) * step(uv.x, 1.0) * step(uv.y, 1.0);
}

float core_of(vec4 c) {
	float l = dot(c.rgb, LUMA) * c.a;
	float k = smoothstep(CORE_LO, CORE_HI, l);
	return floor(k * CORE_STEPS + 0.5) / CORE_STEPS;
}

void fragment() {
	vec2 ts = TEXTURE_PIXEL_SIZE;
	vec2 px = floor(UV / ts);
	vec2 uv_c = (px + 0.5) * ts;
	vec4 src = texture(TEXTURE, uv_c) * in_bounds(uv_c);

	float lum = dot(src.rgb, LUMA);
	float outline_keep = smoothstep(OUTLINE_LUMA, OUTLINE_LUMA + OUTLINE_SOFT, lum);
	float core = core_of(src);

	// 本体：暗描边归零；亮核按 intensity + flash_boost 提亮并向 tint_core 偏色（核心越亮越接近 tint 白芯）
	float eff_intensity = clamp(intensity + flash_boost, 0.0, 3.5);
	vec3 base = src.rgb * outline_keep;
	vec3 lit = base * (1.0 + core * eff_intensity);
	lit = mix(lit, lit * tint_core.rgb + tint_core.rgb * core * 0.25 * eff_intensity, core);
	vec3 body = lit * src.a * eff_intensity;

	// 块状晕光：以 pixel_snap 块为单位取 4 邻域亮核（只认亮核，暗描边不会长晕）
	float snap = max(floor(pixel_snap + 0.5), 1.0);
	vec2 blk_px = floor(px / snap) * snap + floor(snap * 0.5);
	vec2 blk = (blk_px + 0.5) * ts;
	vec2 o = snap * ts;
	vec4 n0 = texture(TEXTURE, blk + vec2(o.x, 0.0)) * in_bounds(blk + vec2(o.x, 0.0));
	vec4 n1 = texture(TEXTURE, blk - vec2(o.x, 0.0)) * in_bounds(blk - vec2(o.x, 0.0));
	vec4 n2 = texture(TEXTURE, blk + vec2(0.0, o.y)) * in_bounds(blk + vec2(0.0, o.y));
	vec4 n3 = texture(TEXTURE, blk - vec2(0.0, o.y)) * in_bounds(blk - vec2(0.0, o.y));
	float c0 = core_of(n0);
	float c1 = core_of(n1);
	float c2 = core_of(n2);
	float c3 = core_of(n3);
	float halo = (c0 + c1 + c2 + c3) * 0.25;
	vec3 halo_rgb = (n0.rgb * c0 + n1.rgb * c1 + n2.rgb * c2 + n3.rgb * c3) * 0.25;
	halo = floor(halo * CORE_STEPS + 0.5) / CORE_STEPS;

	// 墨线判定：不透明 + （贴近 #0A0B12 或亮度低于描边阈值）→ 硬边二值，不做半透明糊边
	float opaque = step(0.5, src.a);
	float ink_hit = max(step(distance(src.rgb, ink_color.rgb), INK_MATCH), step(lum, INK_LUMA));
	float ink = opaque * step(0.5, ink_hit);

	// 暗描边像素上不叠晕光（保持 2px 描边干净）；透明区 / 亮区允许晕光
	float is_outline = max(ink, opaque * (1.0 - outline_keep));
	vec3 glow = halo_rgb * tint_core.rgb * halo * HALO_GAIN * eff_intensity * (1.0 - is_outline);

	vec3 rgb = (body + glow) * v_modulate.rgb * v_modulate.a * tint_core.a;
	rgb = clamp(rgb, vec3(0.0), vec3(MAX_ADD)) * (1.0 - ink);
	float ink_a = ink * ink_preserve * v_modulate.a;
	COLOR = vec4(rgb + ink_color.rgb * ink_a, ink_a);
}
