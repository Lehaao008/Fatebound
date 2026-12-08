class_name UIThemeTokens
extends RefCounted
## 《宿命决战 · 王庭之役》「暗金玄玉 × 像素石刻」设计令牌（唯一色源、开源双字体与像素栅格规范）

# === 开源双字体资源（Fusion Pixel 12px 像素汉字 + MaShanZheng 仙侠书法） ===
const PIXEL_FONT_RES: FontFile = preload("res://assets/fonts/fusion-pixel-12px-proportional-zh_hans.ttf")
const TITLE_FONT_RES: FontFile = preload("res://assets/fonts/MaShanZheng-Regular.ttf")

static var _body_font: Font = null
static var _mono_font: Font = null
static var _title_font: Font = null

# === 核心色板（暗金玄玉，禁止视图层散落裸 hex） ===
const BG_VOID := Color("#0B0D10")          # 玄渊墨底
const PIXEL_OUTLINE := Color("#0A0B12")    # 2px 硬边像素墨线（与 art/pixel/ 人物舞台完全统一）
const TEXT_SHADOW := Color("#07080D")      # 文字深墨硬投影
const BG_PANEL := Color("#12181B")         # 玄玉碑面
const BG_ELEVATED := Color("#1A2226")      # 抬升玉阶
const BG_ROW_ALT := Color("#161D21")       # 碑格交替行
const BG_SLOT := Color("#0E1316")          # 凹刻槽底
const BG_HUD_BAR := Color(0.0431, 0.0510, 0.0627, 0.92) # 战斗 HUD 顶底压条

const JADE_EDGE_LIGHT := Color("#2B3B42")  # 玄玉斜切顶左亮棱
const JADE_EDGE_DARK := Color("#070A0D")   # 玄玉斜切底右暗槽

const TEXT_PRIMARY := Color("#EDE3CE")     # 宣纸主字（对比度 13.6:1）
const TEXT_SECONDARY := Color("#ABA28F")   # 碑拓次字（对比度 7.1:1）
const TEXT_MUTED := Color("#7C7669")       # 幽墨淡字
const TEXT_ON_GOLD := Color("#0B0D10")     # 暗金底上墨字

const ACCENT_GOLD := Color("#D8A94B")      # 王庭暗金（主强调）
const ACCENT_GOLD_BRIGHT := Color("#F4D484")# 鎏金高光
const ACCENT_GOLD_DIM := Color("#8A6D33")  # 沉金发丝
const ACCENT_GOLD_SOFT := Color(0.8471, 0.6627, 0.2941, 0.18)

const BRONZE_DARK := Color("#3F3118")      # 古铜暗底
const BRONZE_MID := Color("#765B2A")       # 古铜中调
const BRONZE_LIGHT := Color("#C99E49")     # 古铜亮棱
const BRONZE_SPEC := Color("#F6DF9E")      # 古铜铆钉高光

const ACCENT_CINNABAR := Color("#C93B2B")      # 宿命朱砂印
const ACCENT_CINNABAR_BRIGHT := Color("#F05B48")# 朱砂警示亮红
const ACCENT_CINNABAR_DARK := Color("#6E1E16") # 深朱砂底
const ACCENT_JADE := Color("#3CA385")          # 逆流青玉
const ACCENT_JADE_BRIGHT := Color("#6ED6B7")   # 清玉高光
const ACCENT_JADE_DEEP := Color("#173B31")     # 深玉底槽
const ACCENT_AMETHYST := Color("#8F6FB8")      # 紫鬃龙威（克制中明度）
const ACCENT_AMETHYST_DARK := Color("#4A3466") # 深紫底

# === 像素刻线与边框 ===
const HAIRLINE := Color(0.9294, 0.8902, 0.8078, 0.16)
const HAIRLINE_DIM := Color(0.9294, 0.8902, 0.8078, 0.09)
const HAIRLINE_GOLD := Color(0.8471, 0.6627, 0.2941, 0.56)
const HAIRLINE_GOLD_ACTIVE := Color(0.9569, 0.8314, 0.5176, 0.96)

# === 战斗气血、护体格挡与资源色 ===
const HP_P1 := Color("#C93B2B")
const HP_P1_DARK := Color("#6E1E16")
const HP_P2 := Color("#9A6EC2")
const HP_P2_DARK := Color("#4B3166")
const HP_TRAIL := Color("#E5B887")
const STAMINA_BG := Color("#1E1A15")
const GUARD_BG := Color("#0D1715")
const GUARD_JADE := Color("#3CA385")
const GUARD_JADE_BRIGHT := Color("#74DFC0")
const GUARD_AMBER := Color("#D8A94B")
const GUARD_AMBER_BRIGHT := Color("#F6D68B")
const GUARD_DANGER := Color("#C93B2B")
const GUARD_DANGER_BRIGHT := Color("#FF6A57")
const QI_BG := Color("#0E1417")
const QI_CELL_ACTIVE := Color("#D8A94B")
const QI_CELL_FULL := Color("#F4D484")

# === 4px 栅格与 2px 整像素阶梯切角 ===
const VIEWPORT := Vector2(800.0, 600.0)
const UNIT := 4.0
const GAP_XS := 4.0
const GAP_SM := 8.0
const GAP_MD := 12.0
const GAP_LG := 16.0
const GAP_XL := 24.0

const CHAMFER_XS := 4.0
const CHAMFER_SM := 6.0
const CHAMFER_MD := 8.0
const CHAMFER_LG := 12.0

# === 战斗 HUD 净空保护（中央 y=94..550 严格留白 456px） ===
const HUD_TOP_H := 94.0
const HUD_BOTTOM_Y := 550.0
const HUD_BOTTOM_H := 50.0

# === 像素对齐字号基准（12 / 14 / 16 / 24 / 36 / 52） ===
const FONT_DISPLAY := 52
const FONT_H1 := 36
const FONT_H2 := 24
const FONT_H3 := 16
const FONT_BODY := 14
const FONT_SMALL := 12
const FONT_MICRO := 12

# === 动效时序 ===
const HOVER_LERP_SPEED := 14.0
const VIEW_ENTER_DURATION := 0.16

static func _make_crisp_pixel_font() -> FontFile:
	var f: FontFile = PIXEL_FONT_RES.duplicate() as FontFile
	f.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	f.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	f.hinting = TextServer.HINTING_NONE
	f.generate_mipmaps = false
	f.allow_system_fallback = true
	return f

## 正文像素汉字字体（Fusion Pixel 12px，关闭抗锯齿与亚像素定位，800x600 / 1600x1200 2x 下刀锋锐利）
static func get_body_font() -> Font:
	if _body_font == null:
		_body_font = _make_crisp_pixel_font()
	return _body_font

## 数值 / 键帽 / 等宽像素字体（同源 Fusion Pixel 12px，数字等宽且锐利无虚边）
static func get_mono_font() -> Font:
	if _mono_font == null:
		_mono_font = _make_crisp_pixel_font()
	return _mono_font

## 主标题 / 篆印 / 胜负碑文东方书法字体（MaShanZheng，以像素正文为兜底实现零缺字）
static func get_title_font() -> Font:
	if _title_font == null:
		var f: FontFile = TITLE_FONT_RES.duplicate() as FontFile
		f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		f.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
		f.generate_mipmaps = false
		f.allow_system_fallback = true
		f.fallbacks = [get_body_font()]
		_title_font = f
	return _title_font

## 向后兼容旧调用方（返回缓存的原生像素字体，不再生成 SystemFont）
static func create_mono_font() -> Font:
	return get_mono_font()

static func ease_out_cubic(t: float) -> float:
	var x := clampf(t, 0.0, 1.0)
	var inv := 1.0 - x
	return 1.0 - inv * inv * inv

static func with_alpha(col: Color, alpha: float) -> Color:
	return Color(col.r, col.g, col.b, clampf(alpha, 0.0, 1.0))

static func accent_for_hex(hex_str: String, fallback: Color = ACCENT_GOLD) -> Color:
	if hex_str.is_empty():
		return fallback
	return Color(hex_str)
