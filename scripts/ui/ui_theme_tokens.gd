class_name UIThemeTokens
extends RefCounted
## 《宿命决战 · 王庭之役》「暗金玄玉」设计令牌（唯一色源与 4px 栅格规范）

# === 核心色板（暗金玄玉，禁止视图层散落裸 hex） ===
const BG_VOID := Color("#0B0D10")          # 玄渊墨底
const BG_PANEL := Color("#12181B")         # 玄玉碑面
const BG_ELEVATED := Color("#1A2226")      # 抬升玉阶
const BG_ROW_ALT := Color("#161D21")       # 碑格交替行
const BG_SLOT := Color("#0E1316")          # 凹刻槽底
const BG_HUD_BAR := Color(0.0431, 0.0510, 0.0627, 0.90) # 战斗 HUD 顶底压条

const TEXT_PRIMARY := Color("#EDE3CE")     # 宣纸主字（对比度 13.6:1）
const TEXT_SECONDARY := Color("#A89F8D")   # 碑拓次字（对比度 6.9:1）
const TEXT_MUTED := Color("#746E62")       # 幽墨淡字
const TEXT_ON_GOLD := Color("#0B0D10")     # 暗金底上墨字

const ACCENT_GOLD := Color("#D8A94B")      # 王庭暗金（主强调）
const ACCENT_GOLD_BRIGHT := Color("#F0CE7E")# 鎏金高光
const ACCENT_GOLD_DIM := Color("#8A6D33")  # 沉金发丝
const ACCENT_GOLD_SOFT := Color(0.8471, 0.6627, 0.2941, 0.18)

const ACCENT_CINNABAR := Color("#C93B2B")      # 宿命朱砂印
const ACCENT_CINNABAR_DARK := Color("#6E1E16") # 深朱砂底
const ACCENT_JADE := Color("#3CA385")          # 逆流青玉
const ACCENT_JADE_BRIGHT := Color("#67C9AC")   # 清玉高光
const ACCENT_JADE_DEEP := Color("#1B473B")     # 深玉底槽
const ACCENT_AMETHYST := Color("#8F6FB8")      # 紫鬃龙威（克制中明度）
const ACCENT_AMETHYST_DARK := Color("#4A3466") # 深紫底

# === 发丝分割线 ===
const HAIRLINE := Color(0.9294, 0.8902, 0.8078, 0.12)
const HAIRLINE_DIM := Color(0.9294, 0.8902, 0.8078, 0.07)
const HAIRLINE_GOLD := Color(0.8471, 0.6627, 0.2941, 0.42)
const HAIRLINE_GOLD_ACTIVE := Color(0.8471, 0.6627, 0.2941, 0.88)

# === 战斗气血与资源色 ===
const HP_P1 := Color("#C93B2B")
const HP_P1_DARK := Color("#6E1E16")
const HP_P2 := Color("#9A6EC2")
const HP_P2_DARK := Color("#4B3166")
const HP_TRAIL := Color("#E5B887")
const STAMINA_BG := Color("#1E1A15")
const GUARD_BG := Color("#142622")
const QI_BG := Color("#11171A")
const QI_CELL_ACTIVE := Color("#D8A94B")
const QI_CELL_FULL := Color("#F0CE7E")

# === 4px 栅格与几何切角 ===
const VIEWPORT := Vector2(800.0, 600.0)
const UNIT := 4.0
const GAP_XS := 4.0
const GAP_SM := 8.0
const GAP_MD := 12.0
const GAP_LG := 16.0
const GAP_XL := 24.0

const CHAMFER_XS := 4.0
const CHAMFER_SM := 6.0
const CHAMFER_MD := 10.0
const CHAMFER_LG := 14.0

# === 战斗 HUD 净空保护（中央 y=94..550 严格留白 456px） ===
const HUD_TOP_H := 94.0
const HUD_BOTTOM_Y := 550.0
const HUD_BOTTOM_H := 50.0

# === 排版层级 ===
const FONT_DISPLAY := 52
const FONT_H1 := 30
const FONT_H2 := 20
const FONT_H3 := 16
const FONT_BODY := 14
const FONT_SMALL := 12
const FONT_MICRO := 10

# === 动效时序 ===
const HOVER_LERP_SPEED := 14.0
const VIEW_ENTER_DURATION := 0.16

static func create_mono_font() -> SystemFont:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Cascadia Mono", "Consolas", "Microsoft YaHei UI", "Noto Sans Mono"])
	return f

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
