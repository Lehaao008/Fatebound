extends RefCounted
## fate-v5 · Stage5C BVN `EffectView` 3-Stage Slow Readable VFX Renderer (`vfx_renderer.gd`)
##   1. Slow Readable 3-Stage `KIND_TIMING` (`4..5` ticks per `512x512` cell = `64..112` post-freeze ticks):
##      - `"palm"`: `[28, 36, 28]` (`92t` post-freeze! Manifestation -> Colossal Crush Hold -> Crater Embers)
##      - `"five_swords"`: `[20, 56, 28]` (`104t`! 5 distinct sword impacts spaced `14` ticks apart!)
##      - `"hammer"`: `[18, 34, 24]` (`76t`)
##      - `"roar"`: `[16, 36, 22]` (`74t`)
##      - `"pillar"`: `[24, 42, 28]` (`94t` for `lg.si`, `[24, 44, 28]` = `96t` for `lg2.si` Dragon Gate)
##      - `"tri_union"`: `[24, 60, 28]` (`112t`! 9 rhythmic impacts!)
##      - `"wanjiao"`, `"wave_cast"`, `"ward"`, `"vortex"`: `>= [16, 28, 20]` (`64..76t`).
##   2. Cast Anticipation Sigil:
##      - Renders `E-vfx-fy-cast-sigil` / `E-vfx-lg-cast-draconic-aura` beneath caster during windup before `impact_tick`.
##   3. HQ `BlackBackView` Cut-In (`28t` 100-Qi & `46t` 300-Qi Super Freezes):
##      - Renders `E-cutin-fy-hq` / `E-cutin-lg-hq` paired with `bvn_cutin_slash.gdshader` (`65%` / `84%` dim).
##   4. Complete 36-Sheet Routing (All 24 Stage 5B + All 12 Stage 5C `512x512` sheets) + 6 New Event Hooks:
##      - `on_clash`, `on_guard_crush`, `on_teleport_afterimage`, `on_dash_dust`, `on_wall_bounce`, `on_parry_counter`,
##        readable `E-vfx-fy-u-trail` projectile wake, and `E-vfx-stage-corner-totems` wide-stage pillars.
##   5. Pre-Baked Quantized Pixel-Art Stamp Fallback (`_init`):
##      - Strict 2px `#0A0B12` outlines and 4x4 Bayer-dithered cores; ZERO raw vector polygons!

const DefenseFX = preload("res://scripts/battle/pixel_defense_vfx.gd")
const FighterRegistryScript = preload("res://scripts/fighter_manifest/fighter_registry.gd")

const GROUND_OFFSET := 22.0
const SCREEN := Vector2(800.0, 600.0)
const MAX_PARTICLES := 560
const MAX_CASTS := 6
const MAX_SWINGS := 16
const MAX_BURSTS := 22
const MAX_CRATERS := 14
const MAX_EVENTS := 32
const MAX_SIGILS := 8
const MAX_GUARD_IMPACTS := 12
const MAX_GUARD_SHATTERS := 56
const MAX_MOTION_GHOSTS := 14

const NORMAL_SLOT_INDEX := {"砍1": 1, "砍2": 2, "砍3": 3, "砍4": 4, "砍5": 5, "砍6": 6, "跳砍": 2}
const DEFAULT_REACH_SCALES := {
	"fy": Vector2(1.0, 1.0),
	"fy2": Vector2(1.12, 1.0),
	"lg": Vector2(1.0, 1.0),
	"lg2": Vector2(1.25, 1.12),
	"lg3": Vector2(1.48, 1.28),
}

const OUTLINE_INK := Color(0.0392, 0.0431, 0.0706, 1.0) # #0A0B12

const MELEE_SLOTS := ["砍技1", "砍技2", "背身", "派生3", "派生4"]
const SKIP_CAST_SLOTS := ["瞬步", "走", "起跳", "跳", "跳中", "落", "落地", "砍1", "砍2", "砍3", "砍4", "砍5", "砍6", "跳砍"]
const TIER2_CUTIN_KINDS := ["palm", "five_swords", "pillar", "tri_union"]
const TIER1_CUTIN_KINDS := ["hammer", "roar", "wanjiao", "wave_cast", "vortex"]
const SUPER_CUTIN_KINDS := ["palm", "five_swords", "pillar", "tri_union", "hammer", "roar", "wanjiao", "wave_cast", "vortex"]
const SHOT_U_KINDS := ["anqisha", "boomerang_fang", "profile_bolt"]
const MAJOR_CAST_STYLES := [
	"palm_press", "palm", "giant_palm", "myriad_palm",
	"five_swords", "sword", "swords", "fist_sword",
	"hammer", "hammer_slam", "quake", "ground_slam",
	"dragon_roar_wave", "dragon_roar", "dragon_beam", "breath", "roar_wave",
	"pillar", "qi_pillar", "pillar_super", "dragon_gate", "mountain_crush",
	"tri_union", "tri_qi_barrage", "sanqi",
	"wanjiao_zone", "jiao_sky", "wanjiao",
	"sword_waves", "sword_wave", "triple_wave",
	"vortex", "spiral", "awakening", "cicada",
]

const SLOT_KEY := {
	"砍1": "j1", "砍2": "j2", "砍3": "j3", "砍4": "j4", "砍5": "j5", "砍6": "j6", "跳砍": "kj",
	"背身": "sj", "砍技1": "sfj", "砍技2": "wj", "招1": "u", "招2": "su", "招3": "wu",
	"必杀": "i", "上必杀": "wi", "超必杀": "si", "跳招": "ku", "空中必杀": "ki",
	"派生3": "a", "派生4": "b",
}

## Slow Readable 3-Stage KIND_TIMING: [anticipation_st, active_hold_ac, aftermath_rc] (4..5 ticks per 512x512 cell)
const KIND_TIMING := {
	"palm": [28, 36, 28],        # 92t post-freeze! Manifestation -> Colossal Crush Hold -> Crater Embers
	"five_swords": [20, 56, 28], # 104t! 5 distinct sword impacts spaced 14 ticks apart!
	"hammer": [18, 34, 24],      # 76t
	"roar": [16, 36, 22],        # 74t
	"pillar": [24, 42, 28],      # 94t (lg2.si Dragon Gate -> [24, 44, 28] = 96t)
	"tri_union": [24, 60, 28],   # 112t! 9 rhythmic impacts!
	"wanjiao": [18, 36, 20],     # 74t (>= [16, 28, 20])
	"wave_cast": [16, 30, 20],   # 66t (>= [16, 28, 20])
	"ward": [16, 28, 20],        # 64t (>= [16, 28, 20])
	"vortex": [18, 36, 22],      # 76t (>= [16, 28, 20])
	"aura": [16, 20, 16],        # 52t (>= 48t)
}

const KIND_DIM := {
	"tri_union": 0.64,
	"pillar": 0.56,
	"palm": 0.54,
	"five_swords": 0.52,
	"hammer": 0.34,
	"roar": 0.38,
	"wanjiao": 0.36,
	"wave_cast": 0.30,
	"vortex": 0.50,
}

const FREEZE_TICKS_TIER1 := 28
const FREEZE_TICKS_TIER2 := 46
const FREEZE_DIM_TIER1 := 0.65
const FREEZE_DIM_TIER2 := 0.84
const FIVE_SWORDS_SPACING := 14
const TRI_HITS := [24, 31, 38, 46, 53, 60, 68, 76, 84]
const TIER_THRESHOLDS := [3, 5, 8, 12, 18, 24]
const TIER_NAMES := ["light", "mid", "heavy", "launch", "break", "super"]

const K_DEBRIS := 0
const K_DUST := 1
const K_SPARK := 2
const K_EMBER := 3

# ── 24 Stage 5B Mega 512x512 VFX Sheet IDs (Preserved 100%) ──
const VFX_FY_PALM := "E-vfx-fy-myriad-palm"
const VFX_FY2_SWORDS := "E-vfx-fy2-five-swords"
const VFX_FY_WANJIAO := "E-vfx-fy-wanjiao"
const VFX_FY_TSUNAMI := "E-vfx-fy-sword-tsunami"
const VFX_FY_RIVER := "E-vfx-fy-reverse-river"
const VFX_FY_BLOOD_ARC := "E-vfx-fy-blood-moon-arcs"
const VFX_FY_SCISSOR_FAN := "E-vfx-fy-scissors-fan"
const VFX_FY_GHOST_HAND := "E-vfx-fy-ghost-hand"
const VFX_FY_DINGXIAN := "E-vfx-fy-dingxianyou"
const VFX_FY2_SOUL := "E-vfx-fy2-soul-seal"
const VFX_FY_DARKSWORD := "E-vfx-fy-u-darksword"
const VFX_FY_AWAKEN := "E-vfx-fy-awakening"

const VFX_LG_HAMMER := "E-vfx-lg-hammer-smash"
const VFX_LG_ROAR := "E-vfx-lg-roar-beam"
const VFX_LG_QIGAI := "E-vfx-lg-qigaishanhe"
const VFX_LG2_GATE := "E-vfx-lg2-dragon-gate"
const VFX_LG3_SANQI := "E-vfx-lg3-sanqi-storm"
const VFX_LG_CLAWS := "E-vfx-lg-claw-combos"
const VFX_LG_FISTS := "E-vfx-lg-frenzy-fists"
const VFX_LG_RISING := "E-vfx-lg-rising-claw"
const VFX_LG_NINE_DRAG := "E-vfx-lg-nine-dragons"
const VFX_LG_SONIC := "E-vfx-lg-sonic-flash"
const VFX_HITSPARKS := "E-vfx-common-hitsparks"
const VFX_CRATERS := "E-vfx-common-craters"

const CUTIN_FY := "E-cutin-fy"
const CUTIN_LG := "E-cutin-lg"

# ── 12 New Stage 5C 512x512 Polish VFX Sheet IDs ──
const VFX_FY_CAST_SIGIL := "E-vfx-fy-cast-sigil"
const VFX_LG_CAST_SIGIL := "E-vfx-lg-cast-draconic-aura"
const CUTIN_FY_HQ := "E-cutin-fy-hq"
const CUTIN_FY2_HQ := "E-cutin-fy2-hq"
const PORTRAIT_Z := 91
const SHUNPO_GHOST_ALPHA := [0.55, 0.32, 0.15]
const SHUNPO_GHOST_TICKS := 10
const CUTIN_LG_HQ := "E-cutin-lg-hq"
const VFX_CLASH := "E-vfx-clash-shockwave"
const VFX_GUARD_CRUSH := "E-vfx-guard-crush"
const VFX_TELEPORT := "E-vfx-teleport-afterimage"
const VFX_DASH_DUST := "E-vfx-ground-dash-dust"
const VFX_WALL_BOUNCE := "E-vfx-wall-bounce-crack"
const VFX_PARRY_FLASH := "E-vfx-parry-counter-flash"
const VFX_FY_U_TRAIL := "E-vfx-fy-u-trail"
# Imported RGBA fingerprints of the three stock Stage 5C art placeholders.
const STAGE5C_VFX_PLACEHOLDERS := {
	VFX_TELEPORT: "30d5ff18f560ecde9f3da985a8b85e7485b66e826e969ec84f1447f981e53469",
	VFX_PARRY_FLASH: "8b88e29fc9c91cb17657d4fbb9ba1347f4c8cbb9da67aa9cb7f354d09ad49715",
	"E-vfx-stage-corner-totems": "cae35975209140fd45ddd03600e91122b797e83c37aed8004399f0d9aa2b3a02",
}

const BAYER4 := [
	0, 8, 2, 10,
	12, 4, 14, 6,
	3, 11, 1, 9,
	15, 7, 13, 5,
]

const PALETTES := {
	"fy": {
		"dark": Color("#0A0B12"), "mid": Color("#E8C468"), "glow": Color("#2EE6FF"),
		"core": Color("#FFF8DC"), "accent": Color("#6A38E8"), "smoke": Color("#626C78"), "spark": Color("#FFEEB8"),
	},
	"fy2": {
		"dark": Color("#08161A"), "mid": Color("#46E0B8"), "glow": Color("#7CF5DA"),
		"core": Color("#FFFDF0"), "accent": Color("#8A5CF6"), "smoke": Color("#566874"), "spark": Color("#FFFDF0"),
	},
	"lg": {
		"dark": Color("#1A0408"), "mid": Color("#FFAE19"), "glow": Color("#FF4D0A"),
		"core": Color("#FFF6D6"), "accent": Color("#6B21A8"), "smoke": Color("#766258"), "spark": Color("#FFE27A"),
	},
	"lg2": {
		"dark": Color("#1A0408"), "mid": Color("#FFC83B"), "glow": Color("#D91E2A"),
		"core": Color("#FFF9E6"), "accent": Color("#7E22CE"), "smoke": Color("#725B52"), "spark": Color("#FFE888"),
	},
	"lg3": {
		"dark": Color("#140610"), "mid": Color("#D98218"), "glow": Color("#E61938"),
		"core": Color("#FFFDF0"), "accent": Color("#38C4FF"), "smoke": Color("#6E5E5A"), "spark": Color("#ACE8FF"),
	},
	"neutral": {
		"dark": Color("#0A0B12"), "mid": Color("#FFC857"), "glow": Color("#FF7A2F"),
		"core": Color("#FFFDF5"), "accent": Color("#FF5238"), "smoke": Color("#706A66"), "spark": Color("#FFF2A6"),
	},
}

## Melee Swing Bitmap Table: [sheet_id, start_cell, frame_count, base_size_x, base_size_y, angle_rad, offset_x, offset_y, glow_hex, ground_dust]
const SWING_SPECS := {
	"fy.j1": [VFX_FY_BLOOD_ARC, 0, 6, 210.0, 196.0, -0.25, 42.0, -64.0, "#FF6B6B", false],
	"fy.kj": [VFX_FY_BLOOD_ARC, 0, 6, 196.0, 184.0, 0.15, 38.0, -54.0, "#FF6B6B", false],
	"fy.j2": [VFX_FY_BLOOD_ARC, 6, 6, 232.0, 168.0, 0.0, 56.0, -64.0, "#8CE0FF", false],
	"fy.a":  [VFX_FY_BLOOD_ARC, 6, 6, 256.0, 180.0, 0.0, 62.0, -64.0, "#8CE0FF", false],
	"fy.j3": [VFX_FY_SCISSOR_FAN, 0, 6, 224.0, 208.0, 0.0, 48.0, -64.0, "#4EF28A", false],
	"fy.j4": [VFX_FY_SCISSOR_FAN, 6, 6, 244.0, 224.0, 0.0, 46.0, -64.0, "#38D97A", false],
	"fy.b":  [VFX_FY_SCISSOR_FAN, 6, 6, 258.0, 232.0, 0.0, 50.0, -64.0, "#38D97A", false],
	"fy.j5": [VFX_FY_GHOST_HAND, 0, 6, 268.0, 240.0, 0.0, 62.0, -70.0, "#F5BC38", true],
	"fy.j6": [VFX_FY_GHOST_HAND, 6, 6, 304.0, 272.0, 0.0, 74.0, -74.0, "#FF6B6B", true],
	"fy.sfj": [VFX_FY_GHOST_HAND, 6, 6, 276.0, 252.0, 0.0, 74.0, -48.0, "#F5BC38", true],
	"fy.sj": [VFX_FY_DINGXIAN, 0, 12, 236.0, 248.0, 0.0, 12.0, -68.0, "#5AF2D6", false],
	"fy.wj": [VFX_FY_WANJIAO, 0, 6, 248.0, 286.0, 0.0, 46.0, -98.0, "#5AF2D6", true],
	"fy.wu": [VFX_FY_WANJIAO, 4, 8, 286.0, 310.0, 0.0, 68.0, -104.0, "#5AF2D6", true],

	"fy2.j1": [VFX_FY2_SOUL, 0, 6, 226.0, 168.0, -0.06, 54.0, -66.0, "#FFFDF0", false],
	"fy2.j2": [VFX_FY2_SOUL, 0, 6, 232.0, 188.0, 0.28, 50.0, -64.0, "#46E0B8", false],
	"fy2.j3": [VFX_FY2_SOUL, 0, 6, 246.0, 196.0, -0.18, 56.0, -64.0, "#46E0B8", false],
	"fy2.j4": [VFX_FY2_SOUL, 0, 6, 256.0, 212.0, 0.35, 52.0, -68.0, "#FFFDF0", false],
	"fy2.kj": [VFX_FY2_SOUL, 0, 6, 214.0, 184.0, 0.20, 42.0, -56.0, "#FFFDF0", false],
	"fy2.a":  [VFX_FY2_SOUL, 0, 6, 260.0, 190.0, 0.0, 60.0, -64.0, "#FFFDF0", false],
	"fy2.b":  [VFX_FY2_SOUL, 6, 6, 268.0, 236.0, 0.0, 58.0, -68.0, "#B89CFF", false],
	"fy2.j5": [VFX_FY2_SOUL, 6, 6, 276.0, 248.0, 0.0, 64.0, -68.0, "#C6B0FF", true],
	"fy2.j6": [VFX_FY2_SWORDS, 0, 6, 308.0, 268.0, 0.0, 74.0, -74.0, "#7CF5DA", true],
	"fy2.sj": [VFX_FY_DINGXIAN, 0, 12, 236.0, 248.0, 0.0, 12.0, -68.0, "#46E0B8", false],
	"fy2.sfj": [VFX_FY_GHOST_HAND, 6, 6, 276.0, 252.0, 0.0, 74.0, -48.0, "#F5BC38", true],
	"fy2.wj": [VFX_FY_WANJIAO, 0, 6, 248.0, 286.0, 0.0, 46.0, -98.0, "#46E0B8", true],
	"fy2.wu": [VFX_FY_WANJIAO, 4, 8, 286.0, 310.0, 0.0, 68.0, -104.0, "#46E0B8", true],

	"lg.j1": [VFX_LG_CLAWS, 0, 4, 214.0, 196.0, 0.0, 46.0, -66.0, "#FFB838", false],
	"lg.j2": [VFX_LG_CLAWS, 4, 4, 228.0, 204.0, 0.0, 50.0, -66.0, "#FFB838", false],
	"lg.j3": [VFX_LG_CLAWS, 8, 4, 238.0, 214.0, 0.0, 52.0, -66.0, "#FF6A28", false],
	"lg.kj": [VFX_LG_CLAWS, 0, 4, 210.0, 196.0, 0.25, 42.0, -56.0, "#FFB838", false],
	"lg.sfj": [VFX_LG_CLAWS, 8, 4, 232.0, 196.0, 0.18, 54.0, -42.0, "#FFB838", true],
	"lg.a":  [VFX_LG_CLAWS, 4, 4, 246.0, 216.0, -0.15, 54.0, -66.0, "#FFB838", false],
	"lg.j4": [VFX_LG_FISTS, 0, 6, 248.0, 220.0, 0.0, 56.0, -66.0, "#FFAE19", false],
	"lg.j5": [VFX_LG_FISTS, 6, 6, 288.0, 252.0, 0.0, 66.0, -68.0, "#FFD84D", true],
	"lg.j6": [VFX_LG_HAMMER, 4, 6, 326.0, 304.0, 0.0, 74.0, -82.0, "#FFD84D", true],
	"lg.wu": [VFX_LG_FISTS, 6, 6, 278.0, 244.0, 0.0, 62.0, -68.0, "#FFAE19", true],
	"lg.wj": [VFX_LG_RISING, 0, 12, 248.0, 312.0, 0.0, 46.0, -112.0, "#C06CFF", true],
	"lg.b":  [VFX_LG_RISING, 0, 12, 260.0, 320.0, 0.0, 50.0, -116.0, "#C06CFF", true],
	"lg.sj": [VFX_LG_SONIC, 0, 6, 232.0, 216.0, 0.0, 28.0, -64.0, "#FFD84D", false],
	"lg.i":  [VFX_LG_HAMMER, 4, 6, 356.0, 340.0, 0.0, 72.0, -96.0, "#FFAE19", true],

	"lg2.j1": [VFX_LG_CLAWS, 0, 4, 222.0, 202.0, 0.0, 48.0, -66.0, "#FFC83B", false],
	"lg2.j2": [VFX_LG_CLAWS, 4, 4, 236.0, 210.0, 0.0, 52.0, -66.0, "#D91E2A", false],
	"lg2.j3": [VFX_LG_RISING, 0, 6, 244.0, 288.0, 0.0, 48.0, -96.0, "#FFC83B", false],
	"lg2.j4": [VFX_LG_CLAWS, 8, 4, 256.0, 226.0, 0.0, 56.0, -68.0, "#D91E2A", false],
	"lg2.j5": [VFX_LG_FISTS, 6, 6, 294.0, 258.0, 0.0, 68.0, -70.0, "#FFC83B", true],
	"lg2.j6": [VFX_LG2_GATE, 4, 6, 336.0, 316.0, 0.0, 76.0, -88.0, "#FFC83B", true],
	"lg2.wu": [VFX_LG_FISTS, 6, 6, 286.0, 250.0, 0.0, 64.0, -68.0, "#FFC83B", true],

	"lg3.j1": [VFX_LG_CLAWS, 0, 4, 260.0, 236.0, 0.0, 54.0, -68.0, "#38C4FF", false],
	"lg3.j2": [VFX_LG_FISTS, 0, 6, 280.0, 248.0, 0.0, 58.0, -68.0, "#FFD84D", false],
	"lg3.j3": [VFX_LG_RISING, 0, 6, 296.0, 340.0, 0.0, 54.0, -104.0, "#C06CFF", false],
	"lg3.j4": [VFX_LG_SONIC, 6, 6, 308.0, 280.0, 0.0, 60.0, -70.0, "#E61938", false],
	"lg3.j5": [VFX_LG_FISTS, 6, 6, 352.0, 308.0, 0.0, 74.0, -74.0, "#38C4FF", true],
	"lg3.j6": [VFX_LG3_SANQI, 4, 5, 408.0, 384.0, 0.0, 82.0, -94.0, "#FFFDF0", true],
	"lg3.wu": [VFX_LG_RISING, 0, 12, 272.0, 332.0, 0.0, 52.0, -118.0, "#38C4FF", true],
	"lg3.sj": [VFX_LG_SONIC, 0, 6, 244.0, 224.0, 0.0, 30.0, -64.0, "#E61938", false],
}

## Stage 8 Awakening Tri-Qi Normal Rift Presets (`lg3.j1..j6`): BLEND_MODE_ADD + tri-qi palette + storm rings
const ARC_PRESETS := {
	"lg3.j1": {
		"additive": true, "primary": "#38C4FF", "secondary": "#FFD84D", "tertiary": "#FFFDF0",
		"scale": 1.14, "offset_px": 18.0, "storm_tier": 0, "storm_size": Vector2.ZERO, "sparks": 6,
	},
	"lg3.j2": {
		"additive": true, "primary": "#FFD84D", "secondary": "#E61938", "tertiary": "#38C4FF",
		"scale": 1.16, "offset_px": 20.0, "storm_tier": 0, "storm_size": Vector2.ZERO, "sparks": 8,
	},
	"lg3.j3": {
		"additive": true, "primary": "#C06CFF", "secondary": "#38C4FF", "tertiary": "#FFD84D",
		"scale": 1.20, "offset_px": 22.0, "storm_tier": 1, "storm_size": Vector2(220.0, 186.0), "sparks": 10,
	},
	"lg3.j4": {
		"additive": true, "primary": "#E61938", "secondary": "#C06CFF", "tertiary": "#FFD84D",
		"scale": 1.24, "offset_px": 24.0, "storm_tier": 2, "storm_size": Vector2(268.0, 228.0), "sparks": 12,
	},
	"lg3.j5": {
		"additive": true, "primary": "#38C4FF", "secondary": "#FFD84D", "tertiary": "#E61938",
		"scale": 1.28, "offset_px": 28.0, "storm_tier": 3, "storm_size": Vector2(324.0, 276.0), "sparks": 15,
	},
	"lg3.j6": {
		"additive": true, "primary": "#FFFDF0", "secondary": "#38C4FF", "tertiary": "#E61938", "quaternary": "#FFD84D",
		"scale": 1.36, "offset_px": 32.0, "storm_tier": 4, "storm_size": Vector2(396.0, 344.0), "sparks": 20,
	},
}

const ARC_KEYWORDS := [
	["hammer", VFX_LG_HAMMER, 4, 6, 356.0, 340.0, "#FFAE19", true],
	["龙锤", VFX_LG_HAMMER, 4, 6, 356.0, 340.0, "#FFAE19", true],
	["grab", VFX_FY_GHOST_HAND, 6, 6, 276.0, 252.0, "#F5BC38", true],
	["大盗", VFX_FY_GHOST_HAND, 6, 6, 276.0, 252.0, "#F5BC38", true],
	["ghost_palm", VFX_FY_GHOST_HAND, 0, 6, 268.0, 240.0, "#F5BC38", true],
	["鬼手", VFX_FY_GHOST_HAND, 0, 6, 268.0, 240.0, "#F5BC38", true],
	["scissor", VFX_FY_SCISSOR_FAN, 0, 6, 224.0, 208.0, "#4EF28A", false],
	["春剪", VFX_FY_SCISSOR_FAN, 0, 6, 224.0, 208.0, "#4EF28A", false],
	["fan", VFX_FY_SCISSOR_FAN, 6, 6, 244.0, 224.0, "#38D97A", false],
	["夏扇", VFX_FY_SCISSOR_FAN, 6, 6, 244.0, 224.0, "#38D97A", false],
	["blink", VFX_FY_DINGXIAN, 0, 12, 236.0, 248.0, "#5AF2D6", false],
	["rift", VFX_FY_DINGXIAN, 0, 12, 236.0, 248.0, "#5AF2D6", false],
	["定仙游", VFX_FY_DINGXIAN, 0, 12, 236.0, 248.0, "#5AF2D6", false],
	["jiao", VFX_FY_WANJIAO, 0, 8, 268.0, 296.0, "#5AF2D6", true],
	["蛟", VFX_FY_WANJIAO, 0, 8, 268.0, 296.0, "#5AF2D6", true],
	["seal", VFX_FY2_SOUL, 6, 6, 276.0, 248.0, "#C6B0FF", true],
	["soul", VFX_FY2_SOUL, 6, 6, 276.0, 248.0, "#C6B0FF", true],
	["落魄", VFX_FY2_SOUL, 6, 6, 276.0, 248.0, "#C6B0FF", true],
	["finger_sword", VFX_FY2_SOUL, 0, 6, 232.0, 180.0, "#FFFDF0", false],
	["sword_scar", VFX_FY2_SOUL, 0, 6, 240.0, 192.0, "#46E0B8", false],
	["sleeve", VFX_FY_BLOOD_ARC, 6, 6, 232.0, 168.0, "#8CE0FF", false],
	["needle", VFX_FY_DARKSWORD, 0, 6, 240.0, 168.0, "#5AF2D6", false],
	["claw_rake", VFX_FY_BLOOD_ARC, 0, 6, 210.0, 196.0, "#FF6B6B", false],
	["blood", VFX_FY_BLOOD_ARC, 0, 6, 210.0, 196.0, "#FF6B6B", false],
	["dragon_claw_heavy", VFX_LG_FISTS, 0, 6, 256.0, 228.0, "#FFAE19", true],
	["dragon_claw", VFX_LG_CLAWS, 0, 6, 224.0, 204.0, "#FFB838", false],
	["claw", VFX_LG_CLAWS, 0, 6, 224.0, 204.0, "#FFB838", false],
	["barrage", VFX_LG_FISTS, 6, 6, 278.0, 244.0, "#FFAE19", true],
	["fist", VFX_LG_FISTS, 0, 6, 256.0, 228.0, "#FFAE19", false],
	["uppercut", VFX_LG_RISING, 0, 12, 248.0, 312.0, "#C06CFF", true],
	["rise", VFX_LG_RISING, 0, 12, 248.0, 312.0, "#C06CFF", true],
	["dash_slip", VFX_LG_SONIC, 0, 6, 232.0, 216.0, "#FFD84D", false],
	["spin_fang", VFX_LG_SONIC, 6, 6, 228.0, 212.0, "#FFF6D6", false],
]

static var _STAMP_CACHE: Dictionary = {}
static var _DISK_CACHE: Dictionary = {}
static var _SLICE_CACHE: Dictionary = {}
static var _SPARK_STAMP: ImageTexture
static var _EMBER_STAMP: ImageTexture
static var _VFX_PLACEHOLDER_CACHE: Dictionary = {}

var _casts: Array = []
var _sigils: Array = []
var _swings: Array = []
var _bursts: Array = []
var stage12_bursts: Array[Dictionary] = []
var frost_prisons: Dictionary = {}
var _craters: Array = []
var _events: Array = []
var _cutins: Array = []
var _shunpo_ghosts: Array[Dictionary] = []
var _shunpo_flashes: Array[Dictionary] = []
var _motion_ghosts: Array = []
var _guard_impacts: Array = []
var _guard_shatters: Array = []
var _guard_pulse: Dictionary = {}
var _shot_emit_tick: Dictionary = {}
var _parts: Array = []
var _shine_alpha := 0.0
var _shine_behind_fighters := false
var _shine_color := Color.WHITE
var _serial := 0
var _clock := 0
var _last_tick := -2147483648
var _render_fraction := 1.0
var _current_tick := 0
var _last_ghost_tick := -2147483648
var _last_guard_impact_tick := -2147483648
var _last_guard_crush_tick := -2147483648
var _glow_sig_cache: Dictionary = {}
var _manifest_vfx_cache: Dictionary = {}
var _defense_cache: Dictionary = {}
var _manifest_reach_cache: Dictionary = {}
var _add_swing_open := false
var _fighters: Array = []
var _actor_pose_fn: Callable
var _has_actor_pose_fn := false

var _portrait_item := RID()
var _portrait_parent := RID()
var _add_swing_item := RID()
var _add_swing_parent := RID()
var _add_swing_mat: CanvasItemMaterial

var _scr: Callable
var _glow_fn: Callable
var _has_glow_fn := false
var _s := 1.0
var _zoom := 1.0
var _atlases: Dictionary = {}
var _pics: Dictionary = {}
var _no_dim := false
var _mask_mode := false
var _viewport := Rect2(0.0, 0.0, 800.0, 600.0)
var _stage_bounds := Vector2(0.0, 2047.0)
var _pix := 2.0

func _init() -> void:
	_ensure_baked_stamps()

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		if _portrait_item.is_valid():
			RenderingServer.free_rid(_portrait_item)
		if _add_swing_item.is_valid():
			RenderingServer.free_rid(_add_swing_item)

# ───────────────────────────── Public API ─────────────────────────────
func reset() -> void:
	_casts.clear()
	_sigils.clear()
	_swings.clear()
	_bursts.clear()
	stage12_bursts.clear()
	frost_prisons.clear()
	_craters.clear()
	_events.clear()
	_cutins.clear()
	_shunpo_ghosts.clear()
	_shunpo_flashes.clear()
	_motion_ghosts.clear()
	_guard_impacts.clear()
	_guard_shatters.clear()
	_guard_pulse.clear()
	_shot_emit_tick.clear()
	_parts.clear()
	_shine_alpha = 0.0
	_shine_behind_fighters = false
	_clock = 0
	_last_tick = -2147483648
	_current_tick = 0
	_last_ghost_tick = -2147483648
	_last_guard_impact_tick = -2147483648
	_last_guard_crush_tick = -2147483648
	_add_swing_open = false
	_fighters = []
	_has_actor_pose_fn = false
	clear_portrait()
	if _add_swing_item.is_valid():
		RenderingServer.canvas_item_clear(_add_swing_item)

func owns_major_cast(style: String) -> bool:
	return style.to_lower() in MAJOR_CAST_STYLES

func on_cast_start(payload: Dictionary) -> void:
	var slot := str(payload.get("slot", ""))
	if slot in SKIP_CAST_SLOTS:
		return
	var move_id := str(_mv(payload, "move_id", ""))
	var profile := _profile_of(payload, move_id)
	var key := _move_key(slot, move_id)
	var style := str(_mv(payload, "style", ""))
	var behavior := str(_mv(payload, "behavior", ""))
	var face := 1 if float(payload.get("face", 1.0)) >= 0.0 else -1
	var side := int(payload.get("side", 0))
	var feet := Vector2(float(payload.get("x", 0.0)), float(payload.get("y", 0.0)))

	if slot in MELEE_SLOTS:
		var m_windup := clampi(int(_mv(payload, "impact_tick", _mv(payload, "startup", 16))), 14, 24)
		_spawn_cast_sigil(feet, face, profile, side, m_windup, false)
		on_melee_swing(payload)
		return

	var kind := _route(profile, key, style, behavior, slot)
	if kind == "melee":
		var wu_windup := clampi(int(_mv(payload, "impact_tick", _mv(payload, "startup", 16))), 14, 24)
		_spawn_cast_sigil(feet, face, profile, side, wu_windup, false)
		on_melee_swing(payload)
		return

	var palm := _vec(payload, "palm", _vec(payload, "origin", feet + Vector2(float(face) * 34.0, -70.0)))
	var target := _vec(payload, "target", Vector2(float(payload.get("target_x", feet.x + float(face) * 220.0)), float(payload.get("target_y", 0.0))))
	var cast_id := int(payload.get("cast", -1))

	# Deduplicate multi-segment cast notifications (e.g. lg3.si 9-hit tracking updates)
	for o in _casts:
		if int(o["side"]) != side or str(o["mid"]) != move_id or move_id == "":
			continue
		if (cast_id >= 0 and int(o["cast"]) == cast_id) or (cast_id < 0 and str(o["kind"]) == "tri_union" and int(o["age"]) < int(o["end"]) - 8):
			o["target"] = target
			return

	var is_gate := (profile == "lg2" and key == "si") or style == "dragon_gate" or behavior == "gate_crush" or move_id == "lg2.si"
	var tm: Array = KIND_TIMING.get(kind, KIND_TIMING["aura"])
	var min_st := int(tm[0])
	var min_ac := int(tm[1]) + (2 if is_gate and kind == "pillar" else 0)
	var min_rc := int(tm[2])
	var st := maxi(min_st, int(_mv(payload, "startup", min_st)))
	var ac := maxi(min_ac, int(_mv(payload, "active", min_ac)))
	var rc := maxi(min_rc, int(_mv(payload, "recovery", min_rc)))

	var hits: Array = []
	var hf = _mv(payload, "hit_frames", [])
	if hf is Array:
		for v in hf:
			hits.append(int(v))

	var impact_tick := st
	if payload.has("impact_tick"):
		impact_tick = maxi(12, int(payload["impact_tick"]))
	elif not hits.is_empty():
		impact_tick = maxi(st, int(hits[0]))

	var cut_tier := _resolve_super_tier(kind, key, slot, payload)
	var default_freeze := FREEZE_TICKS_TIER2 if cut_tier == 2 else (FREEZE_TICKS_TIER1 if cut_tier == 1 else 0)
	var freeze_dur := clampi(int(payload.get("freeze_ticks", default_freeze)), 0, 90)
	if _flag(payload.get("skip_freeze", false), false):
		freeze_dur = 0
		cut_tier = 0

	_serial += 1
	var impact_x := feet.x + float(face) * 78.0
	if payload.has("hammer_impact"):
		impact_x = _vec(payload, "hammer_impact", Vector2(impact_x, 0.0)).x
	elif absf(target.x - feet.x) <= 155.0 and signf(target.x - feet.x) == float(face):
		impact_x = lerpf(feet.x + float(face) * 72.0, target.x, 0.55)

	var c := {
		"serial": _serial,
		"cast": cast_id,
		"mid": move_id,
		"profile": profile,
		"kind": kind,
		"key": key,
		"var": "gate" if is_gate else profile,
		"side": side,
		"face": face,
		"feet": feet,
		"palm": palm,
		"target": target,
		"impact_x": impact_x,
		"impact_tick": impact_tick,
		"st": st,
		"ac": ac,
		"rc": rc,
		"end": st + ac + rc,
		"dim_end": st + ac,
		"cut_tier": cut_tier,
		"cut_dur": FREEZE_TICKS_TIER2 if cut_tier == 2 else (FREEZE_TICKS_TIER1 if cut_tier == 1 else 0),
		"freeze_dur": freeze_dur,
		"freeze_age": 0,
		"power": float(payload.get("power", 1.0)),
		"age": 0,
		"seed": (_serial * 7919 + side * 104729 + int(absf(feet.x)) * 31) & 0x7fffffff,
		"pal": _palette(profile),
		"hits": hits,
		"flags": {},
		"erupt": [],
		"dome": [],
	}

	match kind:
		"hammer":
			if hits.is_empty() or int(hits[0]) < st:
				c["hits"] = [st]
			c["end"] = maxi(int(c["end"]), st + ac + rc)
		"palm":
			if hits.size() < 3 or int(hits[-1]) - int(hits[0]) < 18:
				c["hits"] = [st, st + 12, st + 24]
			c["end"] = maxi(int(c["end"]), st + ac + rc)
		"tri_union":
			if hits.size() != 9 or int(hits[8]) < st + 40:
				c["hits"] = TRI_HITS.duplicate()
			c["end"] = maxi(int(c["end"]), int((c["hits"] as Array)[8]) + rc)
			c["dim_end"] = int((c["hits"] as Array)[8]) + 10
		"pillar":
			c["specs"] = _pillar_specs(c)
			c["end"] = maxi(int(c["end"]), st + ac + rc)
		"wanjiao":
			c["gap"] = clampi(int(ac / 8.0), 4, 5)
			c["end"] = maxi(int(c["end"]), st + ac + rc)
		"five_swords":
			var sw_hits: Array = []
			if hits.size() >= 5 and int(hits[4]) - int(hits[0]) >= 44:
				for i in 5:
					sw_hits.append(int(hits[i]))
			else:
				for i in 5:
					sw_hits.append(st + i * FIVE_SWORDS_SPACING)
			c["sword_ticks"] = sw_hits
			c["end"] = maxi(int(c["end"]), int(sw_hits[4]) + rc)
			c["dim_end"] = int(sw_hits[4]) + 8
		"wave_cast":
			if hits.size() < 3 or int(hits[-1]) - int(hits[0]) < 16:
				c["hits"] = [st, st + 10, st + 20]
			c["end"] = maxi(int(c["end"]), st + ac + rc)

	# Cancel older charging casts on the same side; wind down older active casts cleanly
	_casts = _casts.filter(func(o): return not (int(o["side"]) == side and int(o["age"]) < int(o["st"]) and int(o["freeze_age"]) >= int(o["freeze_dur"])))
	for o in _casts:
		if int(o["side"]) == side:
			o["end"] = mini(int(o["end"]), int(o["age"]) + 10)
	if _casts.size() >= MAX_CASTS:
		_casts.pop_front()
	_casts.append(c)

	if cut_tier > 0:
		_trigger_shine(c["pal"]["core"], 0.24 if cut_tier == 2 else 0.18)
	if kind != "ward":
		_spawn_dust(feet, int(c["seed"]), 6, 1.0, c["pal"]["smoke"])

func on_cast_sigil(x, y = 0.0, face: int = 1, profile_id: String = "fy", duration: int = 20) -> void:
	var p := _extract_xy(x, y, 0.0)
	_spawn_cast_sigil(p, 1 if face >= 0 else -1, profile_id, -1, maxi(12, duration), false)

func on_super_cutin(profile_id: String, tier: int = 2, face: int = 1, duration: int = -1) -> void:
	var t := clampi(tier, 1, 2)
	var dur := duration if duration > 0 else (FREEZE_TICKS_TIER2 if t == 2 else FREEZE_TICKS_TIER1)
	_serial += 1
	_cutins.append({
		"profile": profile_id,
		"tier": t,
		"face": 1 if face >= 0 else -1,
		"age": 0,
		"dur": dur,
		"seed": (_serial * 131071 + t * 8191) & 0x7fffffff,
		"pal": _palette(profile_id),
	})
	_trigger_shine(_palette(profile_id)["core"], 0.24 if t == 2 else 0.18)

# ───────────────────────────── Stage 5C New Event Hooks ─────────────────────────────

func on_clash(x, y = -68.0) -> void:
	var p := _extract_xy(x, y, -68.0)
	var is_proj := false
	if x is Dictionary:
		is_proj = _flag((x as Dictionary).get("projectile", false), false)
	_serial += 1
	var seed := (_serial * 92821 + int(absf(p.x)) * 53) & 0x7fffffff
	_push_event({
		"kind": "clash",
		"sheet": VFX_CLASH,
		"p": p,
		"face": 1 if (_serial % 2 == 0) else -1,
		"layer": 1,
		"age": 0,
		"life": 44,
		"ft": 4,
		"size": Vector2(360.0, 360.0) if not is_proj else Vector2(320.0, 320.0),
		"ang": 0.0,
		"tint": Color.WHITE,
		"glow": Color("#FFF8DC"),
		"glow_pw": 0.96,
	})
	if p.y >= -135.0:
		_add_crater(Vector2(p.x, 0.0), 1, 6, 6, Vector2(280.0, 108.0), 26, Color("#FFD84D"), 0.55)
	_spray(p, 14, 0.0, TAU, 13.5, 16, 4.2, [Color("#FFFDF0"), Color("#FFD84D"), Color("#2EE6FF"), Color("#FF5238")], K_SPARK, 0.08, seed)
	_trigger_shine(Color("#FFFDF0"), 0.22)

func on_guard_impact(point: Vector2, face: int, profile_id: String = "", guard_ratio: float = 1.0, is_projectile: bool = false) -> void:
	var f := -1 if face < 0 else 1
	var ratio := clampf(guard_ratio, 0.0, 1.0)
	_serial += 1
	var seed := (_serial * 73856093 + int(absf(point.x)) * 37 + int(absf(point.y)) * 19) & 0x7fffffff
	var defense := defense_style(profile_id)
	var colors := DefenseFX.colors(defense, str(defense.get("guard_style", "")) == "dragon_qi_barrier")
	var tier_cols := {"outer": colors[1], "rim": colors[2], "core": colors[3]}
	var proj_pal := _resolve_palette_for(profile_id, {}) if profile_id != "" else PALETTES["neutral"]
	if _guard_impacts.size() >= MAX_GUARD_IMPACTS:
		_guard_impacts.pop_front()
	_guard_impacts.append({
		"p": point,
		"face": f,
		"ratio": ratio,
		"is_projectile": is_projectile,
		"outer": tier_cols["outer"],
		"rim": tier_cols["rim"],
		"core": tier_cols["core"],
		"proj_col": proj_pal["glow"],
		"age": 0,
		"life": 20 if is_projectile else 16,
		"seed": seed,
	})
	_last_guard_impact_tick = _clock
	# Trigger shield recoil pulse on nearest guarding fighter
	for idx in _fighters.size():
		var fighter = _fighters[idx]
		if fighter != null and absf(float(fighter.x) - point.x) <= 96.0:
			_guard_pulse[idx] = 1.0
	# Deflection sparks fanning along the shield tangent plane
	var base_ang := 0.0 if f > 0 else PI
	var spark_cols := [colors[3], colors[2], colors[1], colors[0]]
	_spray(point, 14 if is_projectile else 9, base_ang - 1.38, base_ang + 1.38, 12.5 if is_projectile else 9.8, 13, 3.8, spark_cols, K_SPARK, 0.06, seed)
	_spray(point, 6 if is_projectile else 4, base_ang - 1.05, base_ang + 1.05, 8.2, 14, 3.2, [tier_cols["outer"], Color("#FFFDF0")], K_EMBER, 0.14, seed + 173)
	# Projectile shatter fragments exploding off the shield surface
	if is_projectile:
		var shard_count := 10
		for i in shard_count:
			if _guard_shatters.size() >= MAX_GUARD_SHATTERS:
				_guard_shatters.pop_front()
			var ang := lerpf(base_ang - 1.25, base_ang + 1.25, _h(seed, i + 400))
			var spd := 6.5 + _h(seed, i + 440) * 9.0
			var scol: Color = proj_pal["glow"] if i % 2 == 0 else colors[3]
			_guard_shatters.append({
				"p": point + Vector2(float(f) * 6.0, (_h(seed, i + 480) - 0.5) * 38.0),
				"v": Vector2.from_angle(ang) * spd + Vector2(0.0, -2.5 - _h(seed, i + 520) * 3.5),
				"rot": _h(seed, i + 560) * TAU,
				"vrot": (_h(seed, i + 600) - 0.5) * 0.55,
				"size": 7.5 + _h(seed, i + 640) * 7.5,
				"col": scol,
				"rim": Color("#FFFDF0"),
				"age": 0,
				"life": 18 + int(_h(seed, i + 680) * 10.0),
				"sides": 3 if i % 2 == 0 else 4,
			})
		_trigger_shine(colors[2], 0.08)

func on_guard_crush(x, y = -68.0, face = 1, profile_id: String = "") -> void:
	if _last_guard_crush_tick == _clock:
		return
	_last_guard_crush_tick = _clock
	var p := _extract_xy(x, y, -68.0)
	var f := 1
	if x is Vector2 and (y is int or y is float):
		f = int(y)
	elif face is int or face is float:
		f = int(face)
	if x is Dictionary and (x as Dictionary).has("face"):
		f = int((x as Dictionary)["face"])
	f = -1 if f < 0 else 1
	_serial += 1
	var seed := (_serial * 65537 + int(absf(p.x)) * 71) & 0x7fffffff
	var defense := defense_style(profile_id)
	if not str(defense.get("guard_style", "")).is_empty():
		var dragon := str(defense["guard_style"]) == "dragon_qi_barrier"
		var cols := DefenseFX.colors(defense, dragon)
		_guard_impacts.append({"p":p, "face":f, "outer":cols[1], "rim":cols[2], "core":cols[3], "age":0, "life":28, "is_projectile":true})
		if _guard_impacts.size() > MAX_GUARD_IMPACTS:
			_guard_impacts.pop_front()
		_spray(p, 18, -PI, PI, 10.0, 25, 5.0, [cols[0], cols[1], cols[2], Color("#873527") if dragon else cols[3]], K_DEBRIS, 0.4, seed)
		return
	_push_event({
		"kind": "guard_crush",
		"sheet": VFX_GUARD_CRUSH,
		"p": p,
		"face": f,
		"layer": 1,
		"age": 0,
		"life": 44,
		"ft": 4,
		"size": Vector2(368.0, 368.0),
		"ang": 0.0,
		"tint": Color.WHITE,
		"glow": Color("#FF4655"),
		"glow_pw": 0.98,
	})
	if _guard_impacts.size() >= MAX_GUARD_IMPACTS:
		_guard_impacts.pop_front()
	_guard_impacts.append({
		"p": p,
		"face": f,
		"ratio": 0.0,
		"is_projectile": true,
		"is_crush": true,
		"outer": Color("#FF3448"),
		"rim": Color("#FFD84D"),
		"core": Color("#FFFDF0"),
		"proj_col": Color("#FF5A42"),
		"age": 0,
		"life": 28,
		"seed": seed + 77,
	})
	# Exploding jade/glass hexagonal shield fragments
	for i in 18:
		if _guard_shatters.size() >= MAX_GUARD_SHATTERS:
			_guard_shatters.pop_front()
		var ang := float(i) * TAU / 18.0 + (_h(seed, i + 10) - 0.5) * 0.28
		var spd := 6.8 + _h(seed, i + 60) * 10.5
		var cols := [Color("#5AF2D6"), Color("#FFC83B"), Color("#FF4252"), Color("#FFFDF0")]
		_guard_shatters.append({
			"p": p + Vector2.from_angle(ang) * (10.0 + _h(seed, i + 110) * 18.0),
			"v": Vector2.from_angle(ang) * spd + Vector2(float(f) * 2.5, -4.0 - _h(seed, i + 150) * 4.5),
			"rot": _h(seed, i + 200) * TAU,
			"vrot": (_h(seed, i + 250) - 0.5) * 0.48,
			"size": 10.5 + _h(seed, i + 300) * 10.5,
			"col": cols[i % cols.size()],
			"rim": Color("#FFFDF0"),
			"age": 0,
			"life": 24 + int(_h(seed, i + 350) * 12.0),
			"sides": 5 if i % 3 == 0 else (4 if i % 2 == 0 else 3),
		})
	_add_crater(Vector2(p.x, 0.0), f, 6, 6, Vector2(288.0, 110.0), 26, Color("#5AF2D6"), 0.54)
	_spray(p, 20, -2.8, 0.6, 13.5, 22, 5.2, [Color("#5AF2D6"), Color("#FFC83B"), Color("#FF4252"), Color("#FFFDF0")], K_DEBRIS, 0.36, seed)
	_spray(p, 16, 0.0, TAU, 13.0, 14, 4.2, [Color("#FFFDF0"), Color("#FFD84D"), Color("#FF5248")], K_SPARK, 0.05, seed + 901)
	_trigger_shine(Color("#FFE888"), 0.24)

func on_shunpo(profile: String, origin: Vector2, travel: Vector2, face: int, sample: Dictionary) -> void:
	if sample.get("texture") is Texture2D:
		for index in SHUNPO_GHOST_ALPHA.size():
			_shunpo_ghosts.append({
				"sample": sample, "face": face, "p": origin + travel * (float(index + 1) / 4.0),
				"alpha": SHUNPO_GHOST_ALPHA[index], "age": -1,
			})
	_add_shunpo_flash(profile, origin, face, false)
	var center := origin + travel * 0.5
	on_teleport_afterimage(center.x, center.y, face, profile)

func on_shunpo_arrival(profile: String, position: Vector2, face: int) -> void:
	_add_shunpo_flash(profile, position, face, true)

func _add_shunpo_flash(profile: String, position: Vector2, face: int, arrival: bool) -> void:
	_shunpo_flashes.append({
		"point": position, "face": face, "arrival": arrival, "age": -1,
		"life": 6 if arrival else 5,
		"color": Color("#FFD84D") if profile.begins_with("lg") else Color("#9DF5EA"),
	})

func on_teleport_afterimage(x, y = 0.0, face: int = 1, style: String = "shunpo") -> void:
	var p := _extract_xy(x, y, 0.0)
	var f := -1 if face < 0 else 1
	var st := style.to_lower()
	if x is Dictionary:
		f = -1 if float(x.get("face", f)) < 0.0 else 1
		st = str(x.get("style", st)).to_lower()
	var is_lg := st.begins_with("lg") or st.contains("dragon") or st.contains("thunder")
	_push_event({
		"kind": "shunpo_rift", "sheet": VFX_TELEPORT, "p": p + Vector2(0, -70),
		"face": f, "layer": 0, "age": 0, "life": 24, "ft": 2,
		"size": Vector2(405, 168), "ang": 0.0, "tint": Color(1, 1, 1, 0.58),
		"glow": Color("#FFD84D") if is_lg else Color("#BB8EFF"), "glow_pw": 0.40,
	})
	on_dash_dust(p.x, p.y, f, "shunpo")

func on_dash_dust(x, y = 0.0, face: int = 1, dust_kind: String = "sprint") -> void:
	var p := _extract_xy(x, y, 0.0)
	var f := -1 if face < 0 else 1
	var dk := dust_kind.to_lower()
	if x is Dictionary:
		var d: Dictionary = x
		if d.has("face"):
			f = -1 if float(d["face"]) < 0.0 else 1
		if d.has("kind"):
			dk = str(d["kind"]).to_lower()
	var start_c := 0
	var sz := Vector2(216.0, 148.0)
	if dk in ["brake", "skid", "stop"]:
		start_c = 4
		sz = Vector2(204.0, 138.0)
	elif dk in ["land", "landing", "jump"]:
		start_c = 8
		sz = Vector2(236.0, 126.0)
	_push_event({
		"kind": "dash_dust",
		"sheet": VFX_DASH_DUST,
		"p": p + Vector2(-float(f) * (24.0 if start_c == 0 else 0.0), -26.0),
		"face": f,
		"layer": 0,
		"age": 0,
		"life": 24,
		"start_cell": start_c,
		"cell_count": 4,
		"ft": 4,
		"size": sz,
		"ang": 0.0,
		"tint": Color(1.0, 0.98, 0.92, 0.92),
		"glow": Color("#FFF2C8"),
		"glow_pw": 0.28,
	})

func on_wall_bounce(x, y = -72.0, wall_side = -1) -> void:
	var p := _extract_xy(x, y, -72.0)
	var inward := 1
	if wall_side is String:
		var ws := (wall_side as String).to_lower()
		inward = 1 if ws in ["left", "l", "-1", "west"] else -1
	elif wall_side is int or wall_side is float:
		var wi := int(wall_side)
		if wi < 0:
			inward = 1
		elif wi > 0:
			inward = -1
		else:
			inward = 1 if p.x < (_stage_bounds.x + _stage_bounds.y) * 0.5 else -1
	elif x is Dictionary and (x as Dictionary).has("wall"):
		inward = 1 if str((x as Dictionary)["wall"]).to_lower() == "left" else -1

	_serial += 1
	var seed := (_serial * 49157 + int(absf(p.x)) * 29) & 0x7fffffff
	_push_event({
		"kind": "wall_bounce",
		"sheet": VFX_WALL_BOUNCE,
		"p": p,
		"face": inward,
		"layer": 0,
		"age": 0,
		"life": 42,
		"ft": 4,
		"size": Vector2(310.0, 356.0),
		"ang": 0.0,
		"tint": Color.WHITE,
		"glow": Color("#FFD84D"),
		"glow_pw": 0.82,
	})
	on_dash_dust(p.x + float(inward) * 26.0, 0.0, inward, "land")
	var base_ang := 0.0 if inward > 0 else PI
	_spray(p, 12, base_ang - 0.85, base_ang + 0.85, 11.5, 18, 4.8, [Color("#FFE29A"), Color("#A68F7E"), OUTLINE_INK], K_DEBRIS, 0.42, seed)
	_trigger_shine(Color("#FFF6D6"), 0.16)

func on_parry_counter(x, y = -72.0, face: int = 1, profile_id: String = "") -> void:
	var p := _extract_xy(x, y, -72.0)
	var f := -1 if face < 0 else 1
	var prof := profile_id
	if x is Dictionary:
		var d: Dictionary = x
		if d.has("face"):
			f = -1 if float(d["face"]) < 0.0 else 1
		if prof == "":
			prof = str(d.get("profile_id", d.get("target_profile_id", "")))
	var defense := defense_style(prof)
	if not str(defense.get("parry_style", "")).is_empty():
		var dragon := str(defense["parry_style"]) == "dragon_scale_qi_wall"
		var cols := DefenseFX.colors(defense, dragon)
		_serial += 1
		var event_seed := (_serial * 114689 + int(absf(p.x)) * 41) & 0x7fffffff
		_push_event({"kind": "canon_parry", "defense": defense, "p": p, "face": f, "layer": 1, "age": 0, "life": 28})
		var angle := 0.0 if f > 0 else PI
		_spray(p, 16, angle - 0.85, angle + 0.7, 11.0, 18, 4.0, [cols[1], cols[2], cols[3]], K_EMBER, 0.15, event_seed)
		if dragon:
			_spray(Vector2(p.x, 0.0), 10, -2.92, -0.22, 9.0, 23, 5.0, [cols[0], cols[1], cols[2]], K_DEBRIS, 0.42, event_seed + 123)
		return
	var is_lg := prof.begins_with("lg")
	var glow_col := Color("#FFD84D") if is_lg else Color("#46E0B8")
	_serial += 1
	var seed := (_serial * 114689 + int(absf(p.x)) * 41) & 0x7fffffff
	_push_event({
		"kind": "parry_counter",
		"sheet": VFX_PARRY_FLASH,
		"p": p,
		"face": f,
		"layer": 1,
		"age": 0,
		"life": 38,
		"ft": 4,
		"size": Vector2(332.0, 332.0),
		"ang": 0.0,
		"tint": Color.WHITE,
		"glow": glow_col,
		"glow_pw": 0.96,
	})
	_spray(p, 10, 0.0, TAU, 10.5, 14, 3.8, [Color("#FFFDF0"), glow_col], K_SPARK, 0.05, seed)
	_trigger_shine(Color("#FFE888") if is_lg else Color("#A3F5E5"), 0.20)

func on_motion(profile_id: String, motion_kind: String, pos: Vector2, face: int = 1) -> void:
	var mk := motion_kind.to_lower()
	if motion_kind == "瞬步" or mk in ["dash", "shunpo", "teleport", "ghost_step"]:
		var style := "dragon_trail" if profile_id.begins_with("lg") else "shunpo"
		on_teleport_afterimage(pos.x, pos.y, face, style)
	elif motion_kind in ["走", "疾跑"] or mk in ["run", "sprint"]:
		on_dash_dust(pos.x, pos.y, face, "sprint")
	elif mk in ["brake", "skid", "stop"]:
		on_dash_dust(pos.x, pos.y, face, "brake")
	elif motion_kind in ["起跳", "落地"] or mk in ["jump", "land"]:
		on_dash_dust(pos.x, pos.y, face, "land")

func on_awakening(pos: Vector2, face: int = 1, profile_id: String = "fy2") -> void:
	on_cast_start({
		"slot": "万解",
		"move_id": profile_id + ".awaken",
		"profile_id": profile_id,
		"style": "awakening",
		"x": pos.x,
		"y": pos.y,
		"face": face,
		"target": pos,
	})

func on_ground_impact(side: int, _cast_id: int, ground_pos: Vector2) -> void:
	var face := 1 if side == 0 else -1
	_add_crater(Vector2(ground_pos.x, 0.0), face, 6, 6, Vector2(320.0, 122.0), 30, Color("#FFC857"), 0.58)
	_spray(Vector2(ground_pos.x, 0.0), 10, -2.7, -0.44, 11.5, 18, 4.5, [Color("#FFE29A"), Color("#FFFDF0"), OUTLINE_INK], K_DEBRIS, 0.48, (_clock * 7919 + side * 31) & 0x7fffffff)

# ───────────────────────────── Melee & Hit Confirm ─────────────────────────────

const NORMAL_SPARK_SIZES := {"砍1":84.0, "砍2":90.0, "砍3":96.0, "砍4":102.0, "砍5":110.0, "砍6":148.0}

func on_melee_swing(payload: Dictionary) -> void:
	var slot := str(payload.get("slot", ""))
	if slot in ["瞬步", "走", "起跳", "跳", "跳中", "落", "落地"]:
		return
	var move_id := str(_mv(payload, "move_id", ""))
	var profile := _profile_of(payload, move_id)
	if profile == "bnb2" and (NORMAL_SLOT_INDEX.has(slot) or slot == "跳砍"):
		return
	var key := _move_key(slot, move_id)
	var full_key := profile + "." + key
	var pal := _resolve_palette_for(profile, payload)
	var reach := _resolve_reach_scales(profile, payload)
	var preset := _resolve_arc_preset(profile, key, slot, full_key, pal, reach)
	var arc_hint := str(payload.get("arc_kind", payload.get("melee_arc_kind", "")))
	var spec := _resolve_swing_spec(profile, key, arc_hint, slot)
	if spec.is_empty():
		return
	var face := 1 if float(payload.get("face", 1.0)) >= 0.0 else -1
	var side := int(payload.get("side", 0))
	var feet := Vector2(float(payload.get("x", 0.0)), float(payload.get("y", 0.0)))
	var base_off_x := float(spec[6]) * lerpf(1.0, reach.x, 0.65)
	var base_off_y := float(spec[7]) * lerpf(1.0, reach.y, 0.50)
	var origin := _vec(payload, "origin", feet + Vector2(float(face) * base_off_x, base_off_y))
	var life := clampi(int(payload.get("duration", 16 if not preset.is_empty() else 14)), 12, 24)
	var stage_idx := int(preset.get("stage_idx", int(NORMAL_SLOT_INDEX.get(slot, 2))))
	var raw_size := Vector2(float(spec[3]), float(spec[4]))
	var scaled_size := Vector2(raw_size.x * reach.x, raw_size.y * reach.y)
	# Avoid double-scaling lg3 whose SWING_SPECS already includes ~1.22x base enlargement
	if profile == "lg3":
		scaled_size = Vector2(raw_size.x * maxf(1.0, reach.x / 1.22), raw_size.y * maxf(1.0, reach.y / 1.18))
	_serial += 1
	if _swings.size() >= MAX_SWINGS:
		_swings.pop_front()
	var seed := (_serial * 2654435 + int(absf(origin.x)) * 97) & 0x7fffffff
	_swings.append({
		"sheet": str(spec[0]),
		"start": int(spec[1]),
		"count": int(spec[2]),
		"size": scaled_size,
		"ang": float(spec[5]),
		"glow": Color(str(preset.get("primary", spec[8]))),
		"dust": _flag(spec[9], false) or bool(preset.get("skid_dust", false)),
		"full_key": full_key,
		"slot": slot,
		"stage_idx": stage_idx,
		"additive": bool(preset.get("additive", true)),
		"preset": preset,
		"pal": pal,
		"p": origin,
		"feet": feet,
		"face": face,
		"side": side,
		"age": 0,
		"life": life,
		"seed": seed,
	})
	if _flag(spec[9], false) or bool(preset.get("skid_dust", false)):
		_add_crater(Vector2(feet.x + float(face) * (46.0 * reach.x), 0.0), face, 0, 6, Vector2(188.0 * reach.x, 88.0), 18, pal["smoke"], 0.0)
		_spawn_skid_dust(feet + Vector2(float(face) * 24.0, 0.0), face, seed + 51, 1.0 + float(maxi(0, stage_idx - 3)) * 0.22, pal["smoke"])

func on_hit_confirm(payload: Dictionary) -> void:
	var fallback := Vector2(float(payload.get("x", 0.0)), float(payload.get("y", -81.0)))
	var point := _vec(payload, "contact_point", _vec(payload, "point", fallback))
	var slot := str(payload.get("slot", "")) if bool(payload.get("stage5c", true)) else ""
	var face := 1 if float(payload.get("face", 1.0)) >= 0.0 else -1
	var profile := str(payload.get("profile_id", ""))
	var result_str := str(payload.get("result", ""))
	var guard := _flag(payload.get("is_guard", false), false)
	var parry := _flag(payload.get("is_parry", false), false)
	var guard_crush := result_str == "破防" or _flag(payload.get("is_guard_crush", false), false)
	var level := _resolve_level(payload)
	var pal: Dictionary = _resolve_palette_for(profile, payload) if profile != "" else PALETTES["neutral"]
	var side := int(payload.get("side", -1))
	var victim := int(payload.get("target_side", -1))
	var move_id := str(payload.get("move_id", ""))
	var keep_ice_body := bool(payload.get("keep_ice_body", false))
	var ice_wall := int(payload.get("ice_wall_side", 0)) if keep_ice_body else 0
	var behind_ice_body := keep_ice_body and (move_id == WHITE_BURIAL_MOVE or ice_wall != 0 or (profile == "bnb2" and NORMAL_SLOT_INDEX.has(slot)))

	if profile in ["bnb", "bnb2"] and not guard and not parry:
		var segment := int(NORMAL_SLOT_INDEX.get(slot, 0))
		var size := float(ICE_NORMAL_SPARK_SIZES[segment - 1]) if segment > 0 else 144.0 + level * 24.0
		if profile == "bnb2":
			size *= 1.12
		var show_ground_lines := profile == "bnb" and segment == 0 and slot != "跳砍" and move_id not in BASE_ICE_GROUNDLESS
		_queue_stage12(point, "ice_impact", face, ICE_HIT_ATLAS, 20,
			{"size": size, "ground_lines": show_ground_lines, "behind_fighters": keep_ice_body, "ice_wall_side": ice_wall})

	for c in _casts:
		if int(c["side"]) == victim and not guard and not parry and int(c["age"]) < int(c["st"]):
			c["end"] = mini(int(c["end"]), int(c["age"]) + 4)
		if int(c["side"]) == side and str(c["kind"]) == "tri_union" and not guard and not parry:
			c["target"] = _vec(payload, "target", c["target"])
			var flags: Dictionary = c["flags"]
			var n := int(flags.get("hitn", 0))
			flags["hitn"] = n + 1
			var hits: Array = c["hits"]
			if n < hits.size() and int(c["age"]) < int(hits[n]) and int(hits[n]) - int(c["age"]) <= 6:
				c["age"] = int(hits[n]) - 1
			return

	var target_prof := str(payload.get("target_profile_id", ""))
	var is_lg_parry := result_str.contains("九龙") or target_prof.begins_with("lg")
	if guard_crush:
		on_guard_crush(point.x, point.y, face, target_prof)
	elif guard and not parry and _last_guard_impact_tick != _clock:
		var g_ratio := float(payload.get("guard_ratio", -1.0))
		if g_ratio < 0.0 and victim >= 0 and victim < _fighters.size():
			g_ratio = _fighter_guard_ratio(_fighters[victim])
		if g_ratio < 0.0:
			g_ratio = 1.0
		var is_proj := _flag(payload.get("is_projectile", payload.get("projectile", false)), false)
		on_guard_impact(point, -face, target_prof, g_ratio, is_proj)
	if parry:
		if defense_style(target_prof).has("parry_style"):
			_casts = _casts.filter(func(c): return int(c["side"]) != victim or str(c["kind"]) != "ward")
		on_parry_counter(point.x, point.y, -face, target_prof if target_prof != "" else ("lg" if is_lg_parry else "fy"))
	elif not guard and level >= 2:
		_trigger_shine(Color.WHITE, 0.20 if level >= 4 else 0.14, behind_ice_body)

	var is_canon := defense_style(target_prof).has("guard_style")
	if not is_canon or not (parry or guard or guard_crush):
		_add_burst(point, face, level, pal, guard, parry, is_lg_parry, slot, not guard_crush, behind_ice_body, ice_wall)

# ───────────────────────────── Deterministic Simulation Step ─────────────────────────────

func step(tick: int) -> void:
	if tick == _last_tick:
		return
	_last_tick = tick
	_clock += 1
	for burst in stage12_bursts:
		burst.age += 1
	stage12_bursts = stage12_bursts.filter(func(burst): return burst.age < burst.life)

	if _shine_alpha > 0.001:
		_shine_alpha = maxf(0.0, _shine_alpha - 0.042)

	for c in _casts:
		var fdur := int(c["freeze_dur"])
		var fage := int(c["freeze_age"])
		if fage < fdur:
			c["freeze_age"] = fage + 1
			_step_cast_freeze(c)
		else:
			c["age"] = int(c["age"]) + 1
			_step_cast(c)
	_casts = _casts.filter(func(o): return int(o["age"]) <= int(o["end"]))

	for sg in _sigils:
		sg["age"] = int(sg["age"]) + 1
	_sigils = _sigils.filter(func(o): return int(o["age"]) <= int(o["life"]) + 6)

	for ci in _cutins:
		ci["age"] = int(ci["age"]) + 1
	_cutins = _cutins.filter(func(o): return int(o["age"]) < int(o["dur"]))
	for ghost in _shunpo_ghosts:
		ghost.age += 1
	_shunpo_ghosts = _shunpo_ghosts.filter(func(ghost): return int(ghost.age) < SHUNPO_GHOST_TICKS)
	for flash in _shunpo_flashes:
		flash.age += 1
	_shunpo_flashes = _shunpo_flashes.filter(func(flash): return int(flash.age) < int(flash.life))

	for mg in _motion_ghosts:
		mg["age"] = int(mg["age"]) + 1
	_motion_ghosts = _motion_ghosts.filter(func(o): return int(o["age"]) < int(o["life"]))

	for gi in _guard_impacts:
		gi["age"] = int(gi["age"]) + 1
	_guard_impacts = _guard_impacts.filter(func(o): return int(o["age"]) < int(o["life"]))

	var alive_shatters: Array = []
	for sh in _guard_shatters:
		sh["age"] = int(sh["age"]) + 1
		if int(sh["age"]) >= int(sh["life"]):
			continue
		var sv: Vector2 = sh["v"]
		sh["p"] = (sh["p"] as Vector2) + sv
		sv *= 0.94
		sv.y += 0.42
		sh["v"] = sv
		sh["rot"] = float(sh["rot"]) + float(sh["vrot"])
		alive_shatters.append(sh)
	_guard_shatters = alive_shatters

	for k in _guard_pulse.keys():
		var nv := maxf(0.0, float(_guard_pulse[k]) - 0.14)
		if nv <= 0.001:
			_guard_pulse.erase(k)
		else:
			_guard_pulse[k] = nv
	if _shot_emit_tick.size() > 64:
		_shot_emit_tick.clear()

	for w in _swings:
		w["age"] = int(w["age"]) + 1
		_step_swing(w)
	_swings = _swings.filter(func(o): return int(o["age"]) <= int(o["life"]))

	for b in _bursts:
		b["age"] = int(b["age"]) + 1
	_bursts = _bursts.filter(func(o): return int(o["age"]) <= int(o["end"]))

	for cr in _craters:
		cr["age"] = int(cr["age"]) + 1
	_craters = _craters.filter(func(o): return int(o["age"]) < int(o["life"]))

	for ev in _events:
		ev["age"] = int(ev["age"]) + 1
	_events = _events.filter(func(o): return int(o["age"]) < int(o["life"]))

	var alive: Array = []
	for q in _parts:
		q["age"] = int(q["age"]) + 1
		if int(q["age"]) >= int(q["life"]):
			continue
		var v: Vector2 = q["v"]
		q["p"] = (q["p"] as Vector2) + v
		v *= float(q["drag"])
		v.y += float(q["g"])
		q["v"] = v
		alive.append(q)
	_parts = alive

# ───────────────────────────── Render Passes ─────────────────────────────

func draw_back(canvas: CanvasItem, helpers: Dictionary) -> void:
	if canvas == null or not _ctx(canvas, helpers):
		return
	if _add_swing_item.is_valid():
		RenderingServer.canvas_item_clear(_add_swing_item)
	_add_swing_open = true
	_sample_motion_ghosts()

	var theater_freezing := bool(helpers.get("theater_freeze_active", false))
	var dim := get_dim_alpha()
	if dim > 0.003 and not _no_dim and not _mask_mode and not theater_freezing:
		canvas.draw_rect(_viewport, Color(0.016, 0.018, 0.036, dim))

	if not _mask_mode and not theater_freezing and not bool(helpers.get("suppress_banner", false)):
		_draw_legacy_portrait(canvas)

	for cr in _craters:
		_draw_crater(canvas, cr)

	# Cast Anticipation Sigils beneath casters (`E-vfx-fy-cast-sigil` / `E-vfx-lg-cast-draconic-aura`)
	for sg in _sigils:
		_draw_sigil_entry(canvas, sg)
	for c in _casts:
		_draw_cast_sigil_for_cast(canvas, c)
		_draw_cast_back(canvas, c)

	_draw_events(canvas, 0)
	_draw_motion_ghosts(canvas)
	_draw_shunpo_ghosts(canvas)
	_draw_guard_shields(canvas, false)
	for burst in stage12_bursts:
		_draw_frost_dust(canvas, burst)
	for fighter in _fighters:
		if fighter.locked and fighter.move.has("cast_vfx_layers"):
			_draw_ice_cast_layers(canvas, fighter, false)
	_draw_stage12(canvas, helpers, true)
	_draw_particles(canvas, 0)
	for burst in _bursts:
		if bool(burst.get("behind_fighters", false)):
			_draw_burst(canvas, burst)
	_draw_hit_shine(canvas, true)

func draw_front(canvas: CanvasItem, helpers: Dictionary) -> void:
	if canvas == null or not _ctx(canvas, helpers):
		return
	if not _add_swing_open and _add_swing_item.is_valid():
		RenderingServer.canvas_item_clear(_add_swing_item)
	for c in _casts:
		if int(c["freeze_age"]) >= int(c["freeze_dur"]):
			_draw_cast_front(canvas, c)
	for w in _swings:
		_draw_swing(canvas, w)
	_draw_stage12(canvas, helpers, false)
	_draw_guard_shields(canvas, true)
	_draw_guard_impacts(canvas)
	_draw_guard_shatters(canvas)
	_draw_events(canvas, 1)
	_draw_shunpo_flashes(canvas)
	_draw_particles(canvas, 1)
	for b in _bursts:
		if not bool(b.get("behind_fighters", false)):
			_draw_burst(canvas, b)
	_draw_hit_shine(canvas, false)
	_add_swing_open = false

func _draw_hit_shine(canvas: CanvasItem, behind: bool) -> void:
	if behind == _shine_behind_fighters and _shine_alpha > 0.005 and not _no_dim and not _mask_mode:
		canvas.draw_rect(_viewport, Color(_shine_color.r, _shine_color.g, _shine_color.b, _shine_alpha))

const ICE_COFFIN_BASE := 482.0 / 512.0 - 0.5  # Authored foot row relative to the effect center.
const ICE_HIT_ATLAS := "E-vfx-bnb-hit-shatter"
const ICE_SLASH_ATLAS := "E-vfx-bnb2-slash-waves"
const ICE_SHARD_ATLAS := "E-vfx-bnb-ranged-j12-shards"
const CLOSE_ICE_GAP := 200.0
const CLOSE_ICE_NORMALS := ["bnb_ranged_j3", "bnb_ranged_j5"]
const WHITE_BURIAL_MOVE := "bnb2.si"
const BASE_ICE_GROUNDLESS := ["bnb.wj", "bnb.sj"]
const ICE_DIRECTION_MOVES := ["bnb.wj", "bnb.sj", "bnb.kj", "bnb2.wj", "bnb2.sj", "bnb2.kj"]
const ICE_WALL_RANGE := 128.0
const ICE_EDGE_MARGIN := 14.0
const RANGED_ICE := {
	"bnb_ranged_j1": [ICE_SHARD_ATLAS, 108.0, 8],
	"bnb_ranged_j2": [ICE_SHARD_ATLAS, 124.0, 8],
	"bnb_ranged_j3": ["E-vfx-bnb-ranged-j3-ground-spikes", 360.0, 10],
	"bnb_ranged_j4": ["E-vfx-bnb-ranged-j4-ice-wheel", 172.0, 11],
	"bnb_ranged_j5": ["E-vfx-bnb-ranged-j5-pillar", 496.0, 12],
	"bnb_ranged_j6": ["E-vfx-bnb-ranged-j6-sword-rain", 465.0, 14],
	"bnb_ranged_kj": ["E-vfx-bnb-ranged-kj-ice-rain", 326.0, 8],
}
const ICE_MELEE := ["immortal_sweep", "immortal_reverse", "mist_sword", "immortal_weave",
	"mist_pierce", "mist_fall", "immortal_air"]
const ICE_SKILL_LOOKS := {
	"ice_bolts": Vector2(372, 296), "ice_vortex": Vector2(572, 440),
	"frost_columns": Vector2(524, 412), "frost_mirror": Vector2(352, 304),
	"frost_cross": Vector2(346, 322), "freeze": Vector2(354, 382), "blue_coffin": Vector2(460, 426),
	"serpent_mist": Vector2(548, 420), "serpent_mirror": Vector2(438, 376),
	"immortal_waves": Vector2(564, 328), "dragon_prison": Vector2(572, 425),
	"mist_clones": Vector2(590, 402),
	"frost": Vector2(570, 484), "dragon_column": Vector2(459, 420),
}
const ICE_NORMAL_SPARK_SIZES := [126.0, 138.0, 168.0, 178.0, 208.0, 236.0]

func keeps_ice_hit_body(profile: String, move_id: String, gap: float) -> bool:
	return (profile == "bnb2" and move_id == WHITE_BURIAL_MOVE) or (
		profile == "bnb" and move_id in ["bnb.j3", "bnb.j5"] and absf(gap) <= CLOSE_ICE_GAP)

static func ice_hit_wall(move_id: String, x: float, left: float, right: float) -> int:
	if move_id != WHITE_BURIAL_MOVE and move_id not in ICE_DIRECTION_MOVES:
		return 0
	return _ice_wall_side(x, left, right)

static func _ice_wall_side(x: float, left: float, right: float, reach := ICE_WALL_RANGE) -> int:
	if x <= left + reach:
		return -1
	if x >= right - reach:
		return 1
	return 0

static func _ice_wall_center(center: Vector2, width: float, wall: int, viewport: Rect2) -> Vector2:
	if wall == 0:
		return center
	# Translate the painted layer in screen space while its world anchor and span stay fixed.
	var inset := minf(width * 0.5 + ICE_EDGE_MARGIN, viewport.size.x * 0.5)
	center.x = maxf(center.x, viewport.position.x + inset) if wall < 0 else minf(center.x, viewport.end.x - inset)
	return center

func on_stage12_burst(feet: Vector2, kind: String, face: int, atlas: String = "",
		caster = null, target := Vector2.INF) -> void:
	if kind in ICE_MELEE:
		return # White Form's sword trail follows the authored pose clock.
	var life := 24
	var ranged: Array = RANGED_ICE.get(kind, [])
	var detail := {}
	if is_instance_valid(caster) and target.is_finite():
		var move_id: String = caster.move.get("move_id", "")
		var ice_wall := ice_hit_wall(move_id, target.x, caster.left_edge, caster.right_edge)
		if ice_wall != 0:
			detail["ice_wall_side"] = ice_wall
			detail["behind_fighters"] = true
	if not ranged.is_empty():
		if not target.is_finite():
			target = feet + Vector2(face * 168.0, 0)
		if is_instance_valid(caster):
			detail["caster"] = caster
			detail["slot"] = str(caster.move.get("slot", ""))
			detail["delay"] = maxi(0, int(caster.move.get("startup", 0)) - 4)
			detail["projectile"] = float(caster.move.get("projectile_speed", 0.0)) > 0.0
		detail["target"] = target
		if kind in CLOSE_ICE_NORMALS and detail.has("caster"):
			detail["behind_fighters"] = absf(target.x - feet.x) <= CLOSE_ICE_GAP
	if not ranged.is_empty():
		atlas = ranged[0]
		life = int(detail.get("delay", ranged[2])) + 28
	else:
		match kind:
			"dragon", "frost":
				life = 73
			"river", "ice_vortex", "frost_mirror", "serpent_mirror", "immortal_waves", "dragon_prison", "serpent_mist":
				life = 42
			"freeze", "shatter", "cold_eye", "ice_bolts":
				life = 34
		match kind:
			"serpent_mist":
				atlas = "E-vfx-bnb2-baixiang-serpent"
	if atlas.begins_with("E-vfx-bnb2-"):
		detail["ground_lines"] = false
	_queue_stage12(feet, kind, face, atlas, life, detail)

func _queue_stage12(feet: Vector2, kind: String, face: int, atlas: String, life: int, detail: Dictionary) -> void:
	if stage12_bursts.size() >= 64:
		stage12_bursts.pop_front()
	detail.merge({"feet": feet, "kind": kind, "face": face, "atlas": atlas, "age": 0, "life": life})
	stage12_bursts.append(detail)

func on_frost_state(fighter, source_form: String, shattered: bool, show_ground_lines := true, move_id := "") -> void:
	var prison := "E-vfx-bnb2-frost-prison" if source_form == "bnb2" else "E-vfx-bnb-ice-coffin"
	var burst := ICE_HIT_ATLAS
	var key: int = fighter.get_instance_id()
	var ice_wall := ice_hit_wall(move_id, fighter.x, fighter.left_edge, fighter.right_edge)
	if shattered:
		frost_prisons.erase(key)
	else:
		frost_prisons[key] = {"atlas": prison, "source": source_form, "ice_wall_side": ice_wall}
	_queue_stage12(Vector2(fighter.x, fighter.y), "shatter" if shattered else "freeze",
		fighter.face, burst if shattered else prison, 34,
		{"ground_lines": show_ground_lines and source_form != "bnb2" and move_id not in BASE_ICE_GROUNDLESS,
			"frost_target": fighter, "frost_source": source_form, "ice_wall_side": ice_wall})

func _frost_behind_fighters(victim, source_form: String) -> bool:
	for caster in _fighters:
		if caster == victim or caster.profile_id != source_form:
			continue
		if source_form == "bnb2" and caster.locked and (caster.move.get("move_id", "") == WHITE_BURIAL_MOVE or caster.move.has("blade_tip_reference_x")):
			return true
		if source_form == "bnb":
			for burst in stage12_bursts:
				if burst.kind in CLOSE_ICE_NORMALS and burst.get("caster") == caster and bool(burst.get("behind_fighters", false)):
					return true
	return false

func _draw_frost_prison(canvas: CanvasItem, fighter, feet: Vector2, behind: bool) -> void:
	var prison: Dictionary = frost_prisons.get(fighter.get_instance_id(), {})
	var ice_wall := int(prison.get("ice_wall_side", 0))
	if behind != (ice_wall != 0 or _frost_behind_fighters(fighter, str(prison.get("source", "")))):
		return
	var coffin := "stage5c/" + str(prison.get("atlas", "E-vfx-bnb-ice-coffin"))
	feet = _ice_wall_center(feet, 245.0 * _s, ice_wall, canvas.get_viewport_rect())
	if _atlases.has(coffin):
		var baseline := 245.0 * ICE_COFFIN_BASE if coffin == "stage5c/E-vfx-bnb-ice-coffin" else 88.0
		_draw_vfx_frame(canvas, coffin, 7 + posmod(int(_current_tick / 4), 2), feet - Vector2(0, baseline) * _s,
			Vector2(245, 245) * _s, 1, 0, Color(1, 1, 1, 0.72))
	else:
		_draw_ice_coffin(canvas, feet, 1.0)

func _draw_stage12(canvas: CanvasItem, helpers: Dictionary, behind: bool) -> void:
	for f in _fighters:
		var feet: Vector2 = _w(Vector2(f.x, f.y))
		if behind:
			if int(f.ext.get("frozen_ticks", 0)) > 0:
				_draw_frost_prison(canvas, f, feet, true)
			continue
		var charge: int = f.awakening_ticks()
		if charge >= f.AWAKENING_CUE_TICK:
			var progress: float = float(charge) / f.AWAKENING_TICKS
			var glow := Color.from_string(str(f.get_vfx_config().get("cast", "")), Color("#B6E9FF"))
			_draw_pixel_ring(canvas, feet, 78.0 * _s, progress, glow, charge)
		if int(f.ext.get("frozen_ticks", 0)) > 0:
			_draw_frost_prison(canvas, f, feet, false)
		else:
			for i in int(f.ext.get("frost_stacks", 0)):
				var angle := float(i) * TAU / 3.0 + float(_current_tick) * 0.12
				var shard := feet + Vector2(cos(angle) * 52.0, -65.0 + sin(angle) * 20.0) * _s
				_draw_ice_shard(canvas, shard, Vector2(5.0, 13.0) * _s, Color("#C6F6FF"))
		if f.locked and f.move.has("cast_vfx_layers"):
			_draw_ice_cast_layers(canvas, f, true)
		var trail := white_sword_trail_sample(f, helpers)
		if not trail.is_empty():
			var trail_wall := ice_hit_wall(str(f.move.get("move_id", "")), trail.position.x, f.left_edge, f.right_edge)
			var center := _ice_wall_center(_w(trail.position), trail.span.x * _s, trail_wall, canvas.get_viewport_rect())
			_draw_vfx_frame_smooth(canvas, trail.atlas, trail.exact_cell, center, trail.span * _s, f.face,
				0.0, Color(1, 1, 1, trail.alpha), 0.35, Color("#a6edff"), 0, -1, false, true)
		# Bluebird's cast is intentionally excluded from Arena's generic cast burst hook.
		# Its authored cell follows the move clock, so interruption also ends the bird.
		if f.locked and f.move.get("effect_kind", "") == "blue_coffin":
			var cast_t := clampf(float(f.elapsed) / maxf(1.0, float(f.move.get("frames", 45))), 0.0, 1.0)
			var position := feet + Vector2(f.face * (64.0 + cast_t * 132.0), -135.0) * _s
			var bird_alpha := 1.0 - smoothstep(0.72, 1.0, cast_t)
			_draw_vfx_frame(canvas, "E-vfx-bnb-bluebird-coffin", mini(11, int(cast_t * 12.0)),
				position, Vector2(470, 418) * _s, f.face, 0.0, Color(1, 1, 1, bird_alpha))
			_draw_ice_debris(canvas, position, cast_t, 176.0, bird_alpha, 14)
		var aura: String = str(f.get_vfx_config().get("ambient_style", ""))
		if aura == "frost":
			for i in 9:
				var angle := float(i) * TAU / 9.0 + float(_current_tick) * 0.035
				canvas.draw_rect(Rect2((feet + Vector2(cos(angle) * 60.0, sin(angle) * 9.0 - float(i % 4) * 23.0) * _s).round(), Vector2(5.0, 2.0) * _s), Color(0.61, 0.91, 0.94, 0.45))
	for burst in stage12_bursts:
		if RANGED_ICE.has(burst.kind):
			if not behind or bool(burst.get("behind_fighters", false)):
				_draw_ice_normal(canvas, burst, helpers, behind)
		elif burst.kind == "fy_cicada_phase2":
			if behind:
				continue
			var phase := float(burst.age) / float(burst.life)
			var origin := _w(burst.feet)
			_draw_pixel_ring(canvas, origin, (36.0 + phase * 230.0) * _s, 1.0,
				Color("#c8a24b", (1.0 - phase) * 0.8), burst.age)
			_draw_pixel_ring(canvas, origin - Vector2(0, phase * 149.0) * _s,
				(26.0 + phase * 118.0) * _s, 1.0, Color("#9fce80", 1.0 - phase), -burst.age)
		elif burst.kind == "ice_impact":
			var t := float(burst.age) / float(burst.life)
			var at := _w(burst.feet)
			var size := float(burst.size)
			var ice_wall := int(burst.get("ice_wall_side", 0))
			var alpha := 1.0 - smoothstep(0.43, 1.0, t)
			if behind == bool(burst.get("behind_fighters", false)):
				var center := _ice_wall_center(at, size * _s, ice_wall, canvas.get_viewport_rect())
				_draw_vfx_frame(canvas, ICE_HIT_ATLAS, mini(11, burst.age * 12 / burst.life), center,
					Vector2.ONE * size * _s, burst.face, 0.0, Color(1, 1, 1, alpha))
			if not behind:
				_draw_pixel_ring(canvas, at, size * (0.16 + t * 0.54) * _s, 1.0, Color("#d3fdff", alpha * 0.84), burst.age, ice_wall)
				_draw_ice_debris(canvas, at, t, size * 0.73, alpha, 22, ice_wall)
		else:
			var frost_target = burst.get("frost_target")
			var frost_behind := is_instance_valid(frost_target) and _frost_behind_fighters(frost_target, str(burst.frost_source))
			if behind == (int(burst.get("ice_wall_side", 0)) != 0 or frost_behind):
				_draw_stage12_burst(canvas, burst)

func _draw_ice_cast_layers(canvas: CanvasItem, caster, front: bool) -> void:
	var feet := Vector2(caster.x, caster.y)
	var white_burial: bool = caster.move.get("move_id", "") == WHITE_BURIAL_MOVE
	var aim := feet + Vector2(float(caster.face) * float(caster.move.reach), 0.0)
	for fighter in _fighters:
		if fighter != caster:
			var offset := clampf(fighter.x - caster.x, -float(caster.move.reach), float(caster.move.reach))
			aim = Vector2(feet.x + offset, fighter.y)
			break
	for layer: Dictionary in caster.move.cast_vfx_layers:
		var layer_front := bool(layer.get("front", false))
		if layer_front and layer.anchor == "impact" and white_burial:
			layer_front = false
		if layer_front != front:
			continue
		var age: int = caster.elapsed - int(layer.start)
		var duration: int = int(layer.end) - int(layer.start)
		if age < 0 or age >= duration:
			continue
		var atlas := str(layer.atlas)
		var frames := _frames(atlas)
		if frames.is_empty():
			atlas = str(layer.fallback_atlas)
			frames = _frames(atlas)
		if frames.is_empty():
			continue
		var origin := aim if layer.anchor != "caster" else feet
		if layer.anchor == "impact":
			var impact: Dictionary = caster.get_meta("cast_vfx_impact", {})
			if int(impact.get("cast", -1)) == caster.cast_serial:
				origin = impact.point
		var offset := Vector2(float(layer.offset[0]) * caster.face, float(layer.offset[1]))
		var span := Vector2(float(layer.size[0]), float(layer.size[1]))
		var alpha := float(layer.get("opacity", 1.0)) * (1.0 - smoothstep(
			float(duration - int(layer.fade)), float(duration), float(age)))
		var cell := _presentation_age(age) * frames.size() / duration
		var position := _w(origin + offset)
		if white_burial:
			var wall := _ice_wall_side(origin.x, caster.left_edge, caster.right_edge, span.x * 0.5 + ICE_WALL_RANGE)
			position = _ice_wall_center(position, span.x * _s, wall, canvas.get_viewport_rect())
		_draw_vfx_frame_smooth(canvas, atlas, cell, position, span * _s, caster.face,
			0.0, Color(1, 1, 1, alpha), 0.0, Color.WHITE, 0, -1, false, true)

func _ice_ground_point(burst: Dictionary) -> Vector2:
	var feet: Vector2 = burst.feet
	var face: int = burst.face
	match burst.kind:
		"ice_impact":
			return Vector2(feet.x, 0)
		"bnb_ranged_j3", "bnb_ranged_j5", "bnb_ranged_j6", "bnb_ranged_kj":
			var target: Vector2 = burst.target
			var reach := 240.0 if burst.kind == "bnb_ranged_j3" else 320.0
			return Vector2(feet.x + face * clampf((target.x - feet.x) * face, 36.0, reach), 0)
		_:
			return Vector2(feet.x + face * 76.0, 0)

func _draw_frost_dust(canvas: CanvasItem, burst: Dictionary) -> void:
	var kind: String = burst.kind
	if not bool(burst.get("ground_lines", true)) or not (ICE_SKILL_LOOKS.has(kind) or kind == "ice_impact"):
		return
	if burst.age < int(burst.get("delay", 0)):
		return
	var t := float(burst.age - int(burst.get("delay", 0))) / float(burst.life - int(burst.get("delay", 0)))
	var alpha := (1.0 - smoothstep(0.36, 1.0, t))
	var ground := _w(_ice_ground_point(burst))
	var span := (148.0 + 58.0 * t) * _s
	for i in range(9):
		var offset := (float(i) - 4.0) / 4.0
		var p := (ground + Vector2(offset * span, -8.0 * _s)).round()
		# Discrete frost dust instead of horizontal ground fissures and rectangular bands.
		var dust := p + Vector2(burst.face * t * 36.0, -13.0 - i % 3 * 6.0 - t * 28.0) * _s
		canvas.draw_rect(Rect2(dust.round(), Vector2.ONE * maxf(1.0, 2.0 * _s)), Color("#acd9e9", alpha * 0.35))

static func _ice_edge_alpha(x: float, wall: int, viewport: Rect2) -> float:
	if wall == 0:
		return 1.0
	var inset := x - viewport.position.x if wall < 0 else viewport.end.x - x
	return smoothstep(4.0, 32.0, inset)

func _draw_ice_debris(canvas: CanvasItem, at: Vector2, t: float, spread: float, alpha: float, count: int, wall := 0) -> void:
	var viewport := canvas.get_viewport_rect() if wall != 0 else Rect2()
	for i in count:
		var direction := Vector2.from_angle(i * 2.399963)
		var p := at + (direction * spread * t * (0.25 + float(i % 7) * 0.1) + Vector2(0, 74 * t * t)) * _s
		_draw_ice_shard(canvas, p, Vector2(2 + i % 5, 4 + i % 7) * _s,
			Color(Color("#e1faff") if i % 3 == 0 else Color("#81cde2"),
				alpha * (0.62 + (i % 3) * 0.13) * _ice_edge_alpha(p.x, wall, viewport)))

func _draw_ice_normal(canvas: CanvasItem, burst: Dictionary, helpers: Dictionary, behind: bool) -> void:
	var kind: String = burst.kind
	var face: int = burst.face
	var feet: Vector2 = burst.feet
	var hand := _w(feet + Vector2(43.0 * face, -79.0))
	var caster = burst.get("caster")
	var sample_pose: Callable = helpers.get("actor_pose", Callable())
	var world_anchor: Callable = helpers.get("pose_world_anchor", Callable())
	if is_instance_valid(caster) and sample_pose.is_valid() and world_anchor.is_valid():
		var sample: Dictionary = sample_pose.call(caster)
		if sample.has("palm") and str(caster.move.get("slot", "")) == burst.get("slot"):
			hand = _w(world_anchor.call(caster, sample, "palm"))
	var ranged: Array = RANGED_ICE.get(kind, [])
	var delay := int(burst.get("delay", int(ranged[2]) if not ranged.is_empty() else 4))
	var elapsed := int(burst.age) - delay
	if not behind and not ranged.is_empty() and elapsed < 8:
		var bloom := clampf((float(elapsed) + 10.0) / 18.0, 0.0, 1.0)
		_draw_pixel_ring(canvas, hand, (12.0 + bloom * 30.0) * _s, bloom,
			Color("#b5f2ff", sin(bloom * PI)), burst.age)
		_draw_ice_debris(canvas, hand, bloom, 50.0, sin(bloom * PI), 8)
	if elapsed < 0:
		return
	var t := float(elapsed) / float(burst.life - delay)
	var alpha := 1.0 - smoothstep(0.48, 1.0, t)
	var ground := _w(_ice_ground_point(burst))
	var cell := mini(11, int(t * 12.0))
	var size := Vector2(400, 270)
	var at := hand + Vector2(44.0 * face, 0) * _s
	if not ranged.is_empty():
		size = Vector2.ONE * float(ranged[1])
		match kind:
			"bnb_ranged_j1", "bnb_ranged_j2", "bnb_ranged_j4":
				# Active shot instances own the travelling sheet when the move creates one.
				if bool(burst.get("projectile", true)):
					return
				at = hand.lerp(ground - Vector2(0, 62.0) * _s, t)
				if kind != "bnb_ranged_j4":
					cell = mini(5, int(t * 6.0)) + (6 if kind == "bnb_ranged_j2" else 0)
			"bnb_ranged_j3", "bnb_ranged_j5":
				var foot_line := 420.0 if kind == "bnb_ranged_j3" else 441.0
				at = ground - Vector2(0, size.y * (foot_line / 512.0 - 0.5)) * _s
			"bnb_ranged_j6", "bnb_ranged_kj":
				at = ground - Vector2(0, size.y * 0.44) * _s
	# The fighters' sprite alpha covers the tall sheet where they overlap it.
	at = _ice_wall_center(at, size.x * _s, int(burst.get("ice_wall_side", 0)), canvas.get_viewport_rect())
	if behind == bool(burst.get("behind_fighters", false)):
		_draw_vfx_frame(canvas, str(burst.atlas), cell, at, size * _s, face, 0.0, Color(1, 1, 1, alpha))
	if not behind:
		_draw_ice_debris(canvas, at, t, size.x * 0.35, alpha, 12)

func white_sword_trail_sample(caster, helpers: Dictionary) -> Dictionary:
	if not caster.locked or caster.move.get("effect_kind", "") not in ICE_MELEE:
		return {}
	var strikes: Array = caster.move.get("hit_frames", [])
	if strikes.is_empty():
		return {}
	# Tie sweep and fade to the move clock. Hitstop must not advance the effect.
	var contact := int(strikes[0])
	var start := maxi(0, contact - 5)
	var end := mini(int(caster.move.get("frames", contact + 14)), contact + 14)
	var age: int = caster.elapsed - start
	var duration := end - start
	if age < 0 or age >= duration:
		return {}
	var sample_pose: Callable = helpers.get("actor_pose", Callable())
	var world_anchor: Callable = helpers.get("pose_world_anchor", Callable())
	if not sample_pose.is_valid() or not world_anchor.is_valid():
		return {}
	var sample: Dictionary = sample_pose.call(caster)
	if not sample.has("weapon") or str(sample.get("key", "")).contains("-link"):
		return {}
	var atlas := str(caster.move.get("effect_atlas", ICE_SLASH_ATLAS))
	var frames := _frames(atlas)
	if frames.is_empty():
		return {}
	var exact_cell := _presentation_age(age) * (frames.size() - 1) / maxi(1, duration - 1)
	return {
		"atlas": atlas, "cell": floori(exact_cell), "exact_cell": exact_cell,
		"position": world_anchor.call(caster, sample, "weapon"),
		"span": frames[0].get_size() * float(sample.get("render_scale", sample.get("atlas_scale", 0.69))),
		"alpha": smoothstep(-1.0, 2.0, float(age)) * (1.0 - smoothstep(0.58, 1.0, float(age) / duration)),
	}

func _draw_pixel_ring(canvas: CanvasItem, feet: Vector2, radius: float, progress: float, color: Color, age: int, wall := 0) -> void:
	var viewport := canvas.get_viewport_rect() if wall != 0 else Rect2()
	for i in ceili(48.0 * progress):
		var angle := float(i) * TAU / 48.0 + float(age) * 0.08
		var at := (feet + Vector2(cos(angle), sin(angle) * 0.26) * radius).round()
		var alpha := color.a * (0.46 if i % 3 == 0 else 0.88) * _ice_edge_alpha(at.x, wall, viewport)
		canvas.draw_rect(Rect2(at - Vector2(2, 1), Vector2(6, 3)), Color(color, alpha))

func _draw_ice_shard(canvas: CanvasItem, at: Vector2, span: Vector2, color: Color) -> void:
	var r := at.round()
	canvas.draw_colored_polygon(PackedVector2Array([r + Vector2(0, -span.y), r + Vector2(span.x, span.y * 0.25), r + Vector2(0, span.y), r + Vector2(-span.x, span.y * 0.4)]), Color(color, color.a * 0.66))
	canvas.draw_line((r + Vector2(0, -span.y)).round(), (r + Vector2(0, span.y)).round(), color, maxf(1.0, _pix * 0.64))

func _draw_ice_coffin(canvas: CanvasItem, feet: Vector2, opacity: float) -> void:
	var at := feet - Vector2(0, 62) * _s
	_draw_ice_shard(canvas, at, Vector2(53, 82) * _s, Color(0.33, 0.77, 0.97, opacity * 0.5))
	for i in 5:
		var shard := at + Vector2((i - 2) * 18, 26 + abs(i - 2) * 12) * _s
		_draw_ice_shard(canvas, shard, Vector2(13, 36 + i * 5) * _s, Color(0.63, 0.93, 1.0, opacity * 0.64))

func _draw_stage12_burst(canvas: CanvasItem, burst: Dictionary) -> void:
	var feet := _w(burst.feet)
	var kind: String = burst.kind
	var face: int = burst.face
	var t := float(burst.age) / float(burst.life)
	var alpha := 1.0 - smoothstep(0.25, 1.0, t)
	var dragon := kind == "dragon"
	var pale := kind.begins_with("immortal") or kind.begins_with("mist") or kind.begins_with("serpent")
	var hue := Color("#cf8bff") if dragon else (Color("#a0fff3") if pale else Color("#7ad9ff"))
	if kind == "river":
		hue = Color("#83eac0")
	var light := Color("#ffdb8d") if dragon or kind == "dragon_claw" else Color("#e9ffff")
	var sheet := "stage5c/" + str(burst.atlas)
	var frames: Array = _atlases.get(sheet, [])
	if not frames.is_empty():
		var size := Vector2(288, 244)
		var offset := Vector2(94, -87)
		match kind:
			"dragon":
				size = Vector2(436, 490)
				offset = Vector2(0, -208)
			"blue_coffin", "freeze", "shatter", "dragon_prison":
				size = Vector2(280, 280)
				offset = Vector2(0, -112)
			"cold_eye":
				size = Vector2(maxf(720.0, _viewport.size.x / _s), 282)
				offset = Vector2(size.x * 0.39, -110)
			"frost":
				size = Vector2(470, 398)
				offset = Vector2(110, -150)
			"frost_mirror", "serpent_mirror":
				offset = Vector2(36, -78)
		if ICE_SKILL_LOOKS.has(kind):
			size = ICE_SKILL_LOOKS[kind]
			offset = Vector2(106.0, -size.y * 0.32)
			if kind in ["freeze", "blue_coffin", "frost"]:
				offset.x = 0.0
			if kind == "freeze" and sheet == "stage5c/E-vfx-bnb-ice-coffin":
				offset.y = -size.y * ICE_COFFIN_BASE
		var center := feet + Vector2(offset.x * face, offset.y) * _s
		center = _ice_wall_center(center, size.x * _s, int(burst.get("ice_wall_side", 0)), canvas.get_viewport_rect())
		_draw_vfx_frame(canvas, sheet, mini(frames.size() - 1, int(t * frames.size())), center, size * _s, face, 0.0, Color(1, 1, 1, alpha))
		if ICE_SKILL_LOOKS.has(kind) or kind == "cold_eye":
			_draw_ice_debris(canvas, center, t, size.x * 0.5, alpha, 19)
		if kind not in ["dragon", "frost", "shatter"]:
			return
	if kind in ["dragon", "frost", "river"]:
		_draw_pixel_ring(canvas, feet, (44.0 + 240.0 * t) * _s, 1.0, Color(hue, alpha), burst.age)
		if frames.is_empty():
			for i in 10:
				var dx := sin(float(i) * 1.7 + t * 7.0) * (28.0 + t * 50.0)
				var top := (267.0 + float(i % 4) * 51.0) * minf(1.0, t * 6.0 + 0.25)
				_draw_ice_shard(canvas, feet + Vector2(dx, -top * 0.52) * _s, Vector2(6 + i % 3 * 4, top * 0.55) * _s, Color(hue.lerp(light, float(i % 3) * 0.30), alpha * 0.8))
		if dragon:
			for i in 11:
				var dx := (float(i) - 5.0) * 34.0 * t
				var crack := PackedVector2Array([feet, feet + Vector2(dx * 0.4, -7.0 * (i % 2)) * _s, feet + Vector2(dx * 0.73, 12.0) * _s, feet + Vector2(dx, 18.0 - i % 3 * 12.0) * _s])
				canvas.draw_polyline(crack, Color("#1b111f", alpha), maxf(2.0, _pix * 2.1))
				canvas.draw_polyline(crack, Color("#eeb966", alpha * 0.82), maxf(1.0, _pix * 0.70))
			for i in 12:
				var azimuth := float(i) * 2.399963 + t * 2.8
				var height := fposmod(float(i * 49) + t * 820.0, 325.0)
				var at := (feet + Vector2(cos(azimuth) * (36.0 + height * 0.22), -height) * _s).round()
				var spark := Vector2(signf(sin(azimuth)) * (4.0 + float(i % 3) * 3.0), -11.0) * _s
				canvas.draw_polyline(PackedVector2Array([at, at + spark * Vector2(0.78, 0.3),
					at + spark * Vector2(0.28, 0.58), at + spark]), Color(light, alpha * 0.85), maxf(1.0, _pix))
	elif kind in ["freeze", "blue_coffin"]:
		_draw_ice_coffin(canvas, feet, alpha)
		if kind == "blue_coffin":
			var head := feet + Vector2(face * 48.0, -108.0) * _s
			for wing in [-1.0, 1.0]:
				var points := PackedVector2Array([head, head + Vector2(-66 * face, wing * (68 + t * 26)) * _s, head + Vector2(-116 * face, wing * 47) * _s, head + Vector2(-41 * face, wing * 10) * _s])
				canvas.draw_colored_polygon(points, Color("#489dd8", alpha * 0.49))
				for i in 6:
					var span := Vector2(-float(26 + i * 14) * face, wing * float(11 + i * 9)) * _s
					canvas.draw_line((head + span * 0.64).round(), (head + span).round(), Color(light, alpha), maxf(2.0, _pix))
	elif kind == "dragon_claw":
		for i in 4:
			var claw := feet + Vector2(face * (30 + i * 11), -82 + i * 11) * _s
			var points := PackedVector2Array([claw, claw + Vector2(46 * face, -34) * _s, claw + Vector2(103 * face, -20) * _s, claw + Vector2(74 * face, 9) * _s])
			canvas.draw_polyline(points, Color("#ab62ff", alpha), maxf(2.0, _pix * 2.5))
			canvas.draw_polyline(points, Color(light, alpha), maxf(1.0, _pix * 0.6))
	elif kind == "cold_eye":
		for i in 3:
			var at := feet + Vector2(0, -77 + i * 5) * _s
			canvas.draw_line(at, at + Vector2(face * 720.0, 0) * _s, Color(light if i == 1 else hue, alpha), maxf(2, 5.0 * _s))
	elif kind.contains("column") or kind == "dragon_prison":
		for i in 6:
			var offset := (float(i) - 2.0) * (38.0 + t * 15.0)
			var height := (60.0 + i % 4 * 28.0) * sin(clampf(t * 0.8 + 0.15, 0.0, 1.0) * PI)
			_draw_ice_shard(canvas, feet + Vector2(face * offset, -height) * _s, Vector2(12 + i % 3 * 4, height) * _s, Color(hue.lerp(light, i % 2 * 0.5), alpha))
	elif kind != "shatter":
		var span := 125.0 if pale else 83.0
		var slash_seed := posmod(kind.hash(), 23)
		var swirl := kind in ["ice_vortex", "serpent_mist", "serpent_mirror"]
		for i in 24:
			var a := float(i) / 23.0 * (TAU if swirl else 2.75) - 1.42 + t * (5.0 if swirl else 0.65)
			var p := feet + Vector2(cos(a) * span * face, -62.0 + sin(a) * (31 + slash_seed * 1.2)) * _s
			var size := Vector2(4 + i % 6, 6 + i % 7) * _s
			_draw_ice_shard(canvas, p, size, Color(hue.lerp(light, float(i % 5) * 0.18), alpha))
	var spread := 210.0 if kind in ["dragon", "shatter"] else 105.0
	for i in (34 if kind == "shatter" else 16):
		var angle := i * 2.399963 + 0.14 * face
		var radius := t * spread * (0.32 + float(i % 7) * 0.095)
		var p := feet + Vector2(cos(angle) * radius, -52.0 + sin(angle) * radius + 72.0 * t * t) * _s
		_draw_ice_shard(canvas, p, Vector2(2 + i % 4, 4 + i % 8) * _s, Color(hue.lerp(light, float(i % 3) * 0.35), alpha))

func draw_custom_shot(canvas: CanvasItem, shot: Dictionary, helpers: Dictionary) -> bool:
	if canvas == null or shot.is_empty():
		return false
	var kind := str(shot.get("paint_kind", shot.get("kind", "")))
	if kind == "ice_shard" and _ctx(canvas, helpers):
		var current := Vector2(shot.x, shot.y)
		var previous := Vector2(shot.get("prev_x", current.x), shot.get("prev_y", current.y))
		var at := _w(previous.lerp(current, clampf(float(helpers.get("render_interp_alpha", 1.0)), 0.0, 1.0)))
		var velocity := Vector2(shot.v, shot.vy)
		if shot.get("ranged_normal", false) and velocity.is_zero_approx():
			# Stationary frost zones have their own authored cast atlas.
			return true
		var face := -1 if velocity.x < 0.0 else 1
		var effect := str(shot.get("effect_kind", ""))
		var look: Array = RANGED_ICE.get(effect, [])
		var wave := effect == "immortal_waves"
		var atlas: String = str(shot.get("effect_atlas", "E-vfx-bnb2-sword-qi")) if wave else ICE_SHARD_ATLAS
		var width := 156.0 if wave else 136.0
		var age := int(shot.get("age", 0))
		var cell := posmod(age, 6) + (6 if effect == "bnb_ranged_j2" else 0)
		if effect == "bnb_ranged_j4":
			atlas = look[0]
			width = look[1]
			cell = posmod(age, 12)
		var trail := velocity.normalized()
		var alpha := clampf(float(shot.get("life", 6)) / 4.0, 0.3, 1.0)
		for i in range(1, 9):
			var p := at - (trail * i * (13.0 if wave else 8.0) + Vector2(0, sin(i * 1.5 + age * 0.31) * 9)) * _s
			_draw_ice_shard(canvas, p, Vector2(8 - i * 0.55, 10 - i * 0.7) * _s,
				Color("#b6f7ff", alpha * (0.76 - i * 0.077)))
		var center := at + Vector2(0.16 * width * face, 0.0) * _s if atlas == ICE_SHARD_ATLAS else at
		if effect == "bnb_ranged_kj":
			var wall := _ice_wall_side(current.x, _stage_bounds.x, _stage_bounds.y)
			var span := width * (absf(cos(velocity.angle())) + absf(sin(velocity.angle()))) * _s
			center = _ice_wall_center(center, span, wall, canvas.get_viewport_rect())
		_draw_vfx_frame(canvas, atlas, cell, center, Vector2.ONE * width * _s, face,
			0.0 if effect == "bnb_ranged_j4" else (velocity * float(face)).angle(), Color(1, 1, 1, alpha))
		return true
	var profile := _shot_str(shot, "profile_id")
	var has_sword_idx := shot.has("sword_index")
	var handled := kind in ["sword_wave", "palm_press", "dragon_roar", "ground_wave", "air_shear"] or has_sword_idx
	var is_u := false
	if not handled:
		if profile != "" and (SHOT_U_KINDS.has(kind) or _shot_str(shot, "slot") == "招1"):
			is_u = true
		elif kind in ["anqisha", "boomerang_fang"]:
			is_u = true
	if not (handled or is_u):
		return false
	if not _ctx(canvas, helpers):
		return true
	if not _add_swing_open and _add_swing_item.is_valid():
		RenderingServer.canvas_item_clear(_add_swing_item)
		_add_swing_open = true

	var age := int(shot.get("age", 0))
	var life_left := int(shot.get("life", 28))
	var alpha := clampf(float(life_left) / 6.0, 0.18, 1.0)
	var vx := float(shot.get("v", 20.0))
	var vy := float(shot.get("vy", 0.0))
	var face := -1 if vx < 0.0 else 1
	var sx := float(shot.get("x", 0.0))
	var sy := float(shot.get("y", 0.0))
	var interp := clampf(float(helpers.get("render_interp_alpha", 1.0)), 0.0, 1.0)
	var wpos := Vector2(sx, sy)
	if interp < 0.999 and shot.has("prev_x"):
		var px := float(shot.get("prev_x", sx))
		var py := float(shot.get("prev_y", sy))
		if absf(sx - px) <= 120.0 and absf(sy - py) <= 120.0:
			wpos = Vector2(lerpf(px, sx, interp), lerpf(py, sy, interp))
	var pos := _w(wpos)
	var prev := _vec(shot, "previous", wpos - Vector2(vx, vy))
	var tangent := wpos - prev
	if tangent.length_squared() < 0.01:
		tangent = Vector2(vx, vy)
	if tangent.length_squared() < 0.01:
		tangent = Vector2(float(face), 0.0)
	var dir := tangent.normalized()
	var orient := (tangent if face > 0 else -tangent).angle()
	var pal := _resolve_palette_for(profile, {}) if profile != "" else PALETTES["fy"]
	var shot_key := str(shot.get("serial", int(shot.get("side", 0)) * 10000 + int(shot.get("stage", 0)) * 100 + age))
	var can_emit := int(_shot_emit_tick.get(shot_key, -99999)) != _current_tick
	if can_emit:
		_shot_emit_tick[shot_key] = _current_tick

	if kind == "sword_wave":
		var h := float(shot.get("height", 124.0))
		var stage := clampi(int(shot.get("stage", int(round((h - 113.0) / 41.0)))), 0, 2)
		var grow := clampf(float(age + 1) / 4.0, 0.62, 1.0)
		var pulse := 1.0 + sin(float(age) * 0.55 + float(stage) * 1.4) * 0.06
		var vel_stretch := lerpf(0.94, 1.18, clampf(absf(vx) / 24.0, 0.0, 1.0)) * (1.0 + float(stage) * 0.06)
		var span := Vector2((194.0 + float(stage) * 38.0) * vel_stretch, maxf(168.0, h * 1.48) * pulse) * _s * grow
		var gnd := _w(Vector2(wpos.x, 0.0))
		var is_fy2 := profile == "fy2"
		var c_outer: Color = Color("#125E54") if is_fy2 else Color("#183E9E")
		var c_mid: Color = pal["glow"] if profile != "" else Color("#2EE6FF")
		var c_core: Color = pal["core"] if profile != "" else Color("#F2FAFF")

		# Layer 2 (Back): Dynamic Multi-Node Curved Ribbon Slash Trail (流光丝带拖尾)
		_draw_shot_ribbon(canvas, shot, wpos, dir, face, span.y * 0.44, c_outer, c_mid, c_core, alpha, 0.58 + float(stage) * 0.10)

		# Layer 3: Ground-Plowing Mist / Debris / Spray Wake (贴地犁地碎石水雾尾迹)
		var crater_cell := float(age) * 0.52
		_draw_vfx_frame_smooth(canvas, VFX_CRATERS, crater_cell, gnd - Vector2(float(face) * 26.0 * _s, 8.0 * _s), Vector2(184.0 + float(stage) * 28.0, 78.0 + float(stage) * 10.0) * _s, face, 0.0, Color(0.86, 0.96, 1.0, 0.78 * alpha), 0.36 * alpha, c_mid, 0, 5, true)
		_draw_wave_ground_foam(canvas, gnd, face, span, c_mid, c_core, age, alpha)
		if can_emit and not _mask_mode:
			var wseed := (_current_tick * 977 + stage * 131 + int(absf(wpos.x))) & 0x7fffffff
			var wake_base := Vector2(wpos.x - float(face) * 14.0, -4.0)
			_emit(wake_base + Vector2(0.0, -_h(wseed, 1) * 18.0), Vector2(-float(face) * (3.2 + _h(wseed, 2) * 4.5), -3.8 - _h(wseed, 3) * 4.2), 12 + stage * 2, 3.6 + float(stage) * 0.6, c_mid, K_SPARK, 1, 0.24, 0.93)
			_emit(wake_base + Vector2(-float(face) * 10.0, -2.0), Vector2(-float(face) * (2.2 + _h(wseed, 4) * 3.2), -2.4 - _h(wseed, 5) * 3.0), 15, 4.0 + float(stage) * 0.5, c_core if (age % 2 == 0) else c_outer, K_DEBRIS, 1, 0.36, 0.94)
			if age % 2 == 0:
				_emit(wake_base + Vector2(-float(face) * 18.0, 0.0), Vector2(-float(face) * 1.8, -0.6), 14, 5.5 + float(stage) * 1.1, Color(0.76, 0.92, 0.98, 0.72), K_DUST, 0, 0.0, 0.92)

		# Layer 1: 60fps Sub-Frame Cross-Blended Dynamic Breathing Wave Blade (动态呼吸主浪刃)
		var exact_cell := 2.0 + float(age) * 0.52
		# Tapered ghost echo trailing smoothly behind the wave
		_draw_additive_vfx_frame_smooth(canvas, VFX_FY_TSUNAMI, exact_cell - 0.65, pos - Vector2(float(face) * 28.0 * _s, 4.0 * _s), span * Vector2(0.92, 0.88), face, -0.04 * float(face), Color(c_mid.r, c_mid.g, c_mid.b, 0.30 * alpha), 2, 10, true)
		_draw_vfx_frame_smooth(canvas, VFX_FY_TSUNAMI, exact_cell, pos, span, face, 0.0, Color(1, 1, 1, alpha), 0.58, c_mid, 2, 10, true)
		_draw_additive_vfx_frame_smooth(canvas, VFX_FY_TSUNAMI, exact_cell + 0.35, pos + Vector2(float(face) * 8.0 * _s, 0.0), span * 1.03, face, 0.0, Color(c_mid.r, c_mid.g, c_mid.b, 0.24 * alpha), 2, 10, true)

		# Layer 4: Incandescent Piercing Crescent Leading Edge (浪尖高亮破空月牙锋芒)
		_draw_wave_crescent_edge(canvas, pos, gnd, face, span, c_mid, c_core, age, stage, alpha)
		return true

	if kind == "palm_press":
		var pstage := clampi(int(shot.get("stage", 0)), 0, 2)
		var pspan := Vector2([348.0, 428.0, 504.0][pstage], [308.0, 376.0, 444.0][pstage]) * _s
		var pcell := clampf(3.0 + float(age) * 0.42, 3.0, 9.0)
		_draw_shot_ribbon(canvas, shot, wpos, dir, face, pspan.y * 0.28, Color("#7A5218"), Color("#E8C468"), Color("#FFF8DC"), alpha, 0.52)
		_draw_additive_vfx_frame_smooth(canvas, VFX_FY_PALM, maxf(3.0, pcell - 0.8), pos - dir * 32.0 * _s, pspan * 0.92, face, 0.0, Color(0.95, 0.82, 0.44, 0.46 * alpha), 3, 9, false)
		_draw_vfx_frame_smooth(canvas, VFX_FY_PALM, pcell, pos, pspan, face, 0.0, Color(1, 1, 1, alpha), 0.88, Color("#E8C468"), 3, 9, false)
		if wpos.y >= -36.0:
			var pg := _w(Vector2(wpos.x, 0.0))
			_draw_vfx_frame_smooth(canvas, VFX_CRATERS, 6.0 + minf(5.0, float(age) * 0.45), pg, Vector2(328.0, 120.0) * _s, face, 0.0, Color(1, 1, 1, 0.86 * alpha), 0.42, Color("#E8C468"), 6, 11, false)
		return true

	if has_sword_idx:
		var sidx := int(shot.get("sword_index", 0))
		var finisher := sidx >= 4
		var sspan := (Vector2(376.0, 216.0) if finisher else Vector2(226.0, 138.0)) * _s
		var scell := (5.0 if finisher else 4.0) + float(age) * 0.58
		_draw_shot_ribbon(canvas, shot, wpos, dir, face, sspan.y * 0.30, Color("#146E5A"), Color("#46E0B8"), Color("#FFFDF0"), alpha, 0.68 if finisher else 0.54)
		_draw_additive_vfx_frame_smooth(canvas, VFX_FY2_SWORDS, scell - 0.6, pos - dir * 44.0 * _s, sspan * 0.88, face, orient, Color(0.75, 1.0, 0.92, 0.52 * alpha), 4, 8, true)
		_draw_vfx_frame_smooth(canvas, VFX_FY2_SWORDS, scell, pos, sspan, face, orient, Color(1, 1, 1, alpha), 0.94 if finisher else 0.76, Color("#FFFDF0"), 4, 8, true)
		if can_emit and not _mask_mode:
			_emit(wpos - dir * 24.0, -dir * 3.5 + Vector2(0.0, -1.2), 10, 3.2, Color("#7CF5DA"), K_SPARK, 1, 0.04, 0.90)
		return true

	if kind == "dragon_roar":
		var rscale := 0.86 + minf(1.0, float(age) / 10.0) * 0.42
		var rpulse := 1.0 + sin(float(age) * 0.62) * 0.05
		var rspan := Vector2(354.0, 236.0 * rpulse) * _s * rscale
		var rcell := 4.0 + float(age) * 0.56
		_draw_shot_ribbon(canvas, shot, wpos, dir, face, rspan.y * 0.34, Color("#9E2A0A"), pal["mid"], Color("#FFFDF0"), alpha, 0.64)
		_draw_additive_vfx_frame_smooth(canvas, VFX_LG_ROAR, rcell - 0.7, pos - Vector2(float(face) * 68.0 * _s, 0.0), rspan * 0.90, face, 0.0, Color(1.0, 0.74, 0.34, 0.52 * alpha), 4, 9, true)
		_draw_vfx_frame_smooth(canvas, VFX_LG_ROAR, rcell, pos, rspan, face, 0.0, Color(1, 1, 1, alpha), 0.92, Color("#FFD84D"), 4, 9, true)
		if can_emit and not _mask_mode:
			_emit(wpos - Vector2(float(face) * 28.0, 0.0), Vector2(-float(face) * 4.0, -1.8), 11, 3.8, Color("#FFD84D"), K_EMBER, 1, 0.05, 0.92)
		return true

	if kind == "ground_wave":
		var gspan := Vector2(246.0, 192.0) * _s
		var gcell := clampf(7.0 + float(age) * 0.48, 7.0, 11.0)
		_draw_shot_ribbon(canvas, shot, wpos, dir, face, gspan.y * 0.28, Color("#7A3408"), pal["mid"], Color("#FFF6D6"), alpha, 0.56)
		_draw_vfx_frame_smooth(canvas, VFX_CRATERS, 6.0 + float(age) * 0.52, pos + Vector2(0.0, 12.0 * _s), Vector2(232.0, 96.0) * _s, face, 0.0, Color(1, 1, 1, 0.88 * alpha), 0.25, pal["mid"], 6, 11, true)
		_draw_vfx_frame_smooth(canvas, VFX_LG_HAMMER, gcell, pos - Vector2(0.0, 34.0 * _s), gspan, face, 0.0, Color(1, 1, 1, alpha), 0.86, Color("#FFAE19"), 7, 11, false)
		if can_emit and not _mask_mode:
			_emit(Vector2(wpos.x, -4.0), Vector2(-float(face) * 3.0, -4.5), 14, 4.2, pal["mid"], K_DEBRIS, 1, 0.36, 0.94)
		return true

	if kind == "air_shear":
		var lg_air := profile.begins_with("lg")
		var asheet := VFX_LG_CLAWS if lg_air else VFX_FY_BLOOD_ARC
		var acell := float(age) * 0.58
		var aglow: Color = pal["glow"] if profile != "" else (Color("#FFAE19") if lg_air else Color("#FF6B6B"))
		_draw_shot_ribbon(canvas, shot, wpos, dir, face, 52.0 * _s, pal["dark"].lightened(0.25), aglow, pal["core"], alpha, 0.54)
		_draw_vfx_frame_smooth(canvas, asheet, acell, pos, Vector2(224.0, 192.0) * _s, face, orient, Color(1, 1, 1, alpha), 0.76, aglow, 0, 5, true)
		return true

	# U Ranged Projectiles (`anqisha`, `boomerang_fang`, `profile_bolt` & future fighters) — 60fps Ribbon + Cross-Blend
	var is_lg_u := profile.begins_with("lg") or kind == "boomerang_fang"
	var trail_segs := mini(3, 1 + int(age / 2))
	var exact_trail := float(age) * 0.56
	if is_lg_u:
		var u_glow: Color = pal["mid"] if profile != "" else Color("#FFD84D")
		_draw_shot_ribbon(canvas, shot, wpos, dir, face, 44.0 * _s, Color("#8A3A0A"), u_glow, Color("#FFFDF0"), alpha, 0.60)
		for seg in range(trail_segs, 0, -1):
			var w_cell := exact_trail + float(seg) * 1.4
			var w_pos := pos - dir * (float(seg) * 44.0 * _s)
			var w_span := Vector2(188.0, 118.0) * _s * (1.0 - float(seg) * 0.16)
			var w_a := (0.60 - float(seg) * 0.14) * alpha
			_draw_additive_vfx_frame_smooth(canvas, VFX_FY_U_TRAIL, w_cell, w_pos, w_span, face, orient, Color(u_glow.r, u_glow.g, u_glow.b, w_a), 0, 11, true)
		var fcell := 6.0 + float(age) * 0.62
		var fspan := Vector2(202.0, 186.0) * _s
		_draw_additive_vfx_frame_smooth(canvas, VFX_LG_SONIC, fcell - 0.6, pos - dir * 24.0 * _s, fspan * 0.86, face, orient, Color(1.0, 0.84, 0.40, 0.52 * alpha), 6, 11, true)
		_draw_vfx_frame_smooth(canvas, VFX_LG_SONIC, fcell, pos, fspan, face, orient, Color(1, 1, 1, alpha), 0.82, u_glow, 6, 11, true)
	else:
		var is_fy2 := profile == "fy2"
		var wake_glow: Color = Color("#46E0B8") if is_fy2 else (pal["glow"] if profile != "" else Color("#2EE6FF"))
		var wake_tint: Color = Color(0.45, 0.98, 0.86, 1.0) if is_fy2 else wake_glow.lightened(0.28)
		_draw_shot_ribbon(canvas, shot, wpos, dir, face, 46.0 * _s, pal["accent"], wake_glow, pal["core"], alpha, 0.62)
		for seg in range(trail_segs, 0, -1):
			var t_cell := exact_trail + float(seg) * 1.4
			var t_pos := pos - dir * (float(seg) * 48.0 * _s)
			var t_span := Vector2(226.0, 134.0) * _s * (1.0 - float(seg) * 0.15)
			var t_a := (0.72 - float(seg) * 0.17) * alpha
			_draw_additive_vfx_frame_smooth(canvas, VFX_FY_U_TRAIL, t_cell, t_pos, t_span, face, orient, Color(wake_tint.r, wake_tint.g, wake_tint.b, t_a), 0, 11, true)
		var dcell := float(age) * 0.62
		var dspan := Vector2(224.0, 172.0) * _s
		_draw_additive_vfx_frame_smooth(canvas, VFX_FY_DARKSWORD, dcell - 0.6, pos - dir * 28.0 * _s, dspan * 0.88, face, orient, Color(pal["accent"].r, pal["accent"].g, pal["accent"].b, 0.50 * alpha), 0, 11, true)
		_draw_vfx_frame_smooth(canvas, VFX_FY_DARKSWORD, dcell, pos, dspan, face, orient, Color(1, 1, 1, alpha), 0.86, wake_glow, 0, 11, true)
	if can_emit and not _mask_mode and age % 2 == 0:
		_emit(wpos - dir * 18.0, -dir * 2.8 + Vector2(0.0, -0.8), 9, 2.8, pal["spark"], K_SPARK, 1, 0.02, 0.90)
	return true

func get_caster_offset(side: int) -> Vector2:
	var curve := [0.0, -5.0, -8.0, -6.0, -4.0, -2.0, -1.0]
	for i in range(_casts.size() - 1, -1, -1):
		var c: Dictionary = _casts[i]
		if int(c["side"]) != side or int(c["freeze_age"]) < int(c["freeze_dur"]):
			continue
		if not (str(c["kind"]) in ["roar", "five_swords", "wave_cast", "hammer"]):
			continue
		var r := int(c["age"]) - int(c["st"])
		if r >= 0 and r < curve.size():
			var mult := 0.65 if str(c["kind"]) == "hammer" else 1.0
			return Vector2(float(curve[r]) * float(c["face"]) * mult, 0.0)
	return Vector2.ZERO

func get_dim_alpha() -> float:
	var dim := 0.0
	for c in _casts:
		dim = maxf(dim, _dim_amount(c))
	for ci in _cutins:
		var cdur := maxi(1, int(ci["dur"]))
		var cage := int(ci["age"])
		var env := minf(clampf(float(cage + 1) / 4.0, 0.0, 1.0), clampf(float(cdur - cage) / 6.0, 0.0, 1.0))
		var peak := FREEZE_DIM_TIER2 if int(ci["tier"]) >= 2 else FREEZE_DIM_TIER1
		dim = maxf(dim, peak * env)
	return dim

func is_active() -> bool:
	return not (
		_casts.is_empty()
		and _sigils.is_empty()
		and _swings.is_empty()
		and _bursts.is_empty()
		and _craters.is_empty()
		and _events.is_empty()
		and _cutins.is_empty()
		and _guard_impacts.is_empty()
		and _guard_shatters.is_empty()
		and _motion_ghosts.is_empty()
		and _parts.is_empty()
		and _shine_alpha <= 0.005
	)

# ───────────────────────────── Move & Tier Routing ─────────────────────────────

func _route(profile: String, key: String, style: String, behavior: String, slot: String) -> String:
	var lg := profile.begins_with("lg")
	var fy := profile.begins_with("fy")
	var st := style.to_lower()
	var bh := behavior.to_lower()

	if st in ["tri_union", "tri_qi_barrage", "sanqi"] or bh == "tri_union" or (profile == "lg3" and key == "si"):
		return "tri_union"
	if st in ["hammer", "hammer_slam", "quake", "ground_slam"] or bh in ["hammer", "hammer_slam", "quake"] or (lg and key == "i"):
		return "hammer"
	if st in ["pillar", "qi_pillar", "pillar_super", "dragon_gate", "mountain_crush"] or bh == "gate_crush" or (lg and key == "si"):
		return "pillar"
	if st in ["dragon_roar_wave", "dragon_roar", "dragon_beam", "breath", "roar_wave"] or bh in ["pierce", "tri_breath"] or (lg and key == "wi"):
		return "roar"
	if st in ["palm_press", "palm", "giant_palm", "myriad_palm"] or (profile == "fy" and key == "si"):
		return "palm"
	if st in ["five_swords", "sword", "swords", "fist_sword"] or (fy and key == "si"):
		return "five_swords"
	if st in ["wanjiao_zone", "jiao_sky", "wanjiao"] or bh == "sky_zone" or (fy and key == "wi"):
		return "wanjiao"
	if st in ["sword_waves", "sword_wave", "triple_wave"] or (fy and key == "i"):
		return "wave_cast"
	if st in ["vortex", "spiral", "awakening", "cicada"] or slot == "万解":
		return "vortex"
	if key == "su" or st in ["barrier_ring", "ward", "parry", "river_parry"]:
		return "ward"
	if key == "wu" or st in ["melee", "lunge", "backstep"]:
		return "melee"
	return "aura"

func _resolve_super_tier(kind: String, key: String, slot: String, payload: Dictionary) -> int:
	if payload.has("super_tier"):
		return clampi(int(payload["super_tier"]), 0, 2)
	if kind in TIER2_CUTIN_KINDS or key == "si" or slot == "超必杀":
		return 2
	if kind in TIER1_CUTIN_KINDS or key in ["i", "wi", "ki"] or slot in ["必杀", "上必杀", "空中必杀", "万解"]:
		return 1
	return 0

func _resolve_swing_spec(profile: String, key: String, arc_kind: String, slot: String) -> Array:
	var full := profile + "." + key
	if SWING_SPECS.has(full):
		return SWING_SPECS[full]
	var base := "lg" if profile.begins_with("lg") else ("fy" if profile.begins_with("fy") else "")
	if base != "" and SWING_SPECS.has(base + "." + key):
		return SWING_SPECS[base + "." + key]
	var ak := arc_kind.to_lower()
	if ak != "":
		for kw in ARC_KEYWORDS:
			if ak.contains(str(kw[0])):
				return [kw[1], kw[2], kw[3], kw[4], kw[5], 0.0, 52.0, -64.0, kw[6], kw[7]]
	# Universal fallback for any un-hardcoded future fighter!
	var stage_idx := int(NORMAL_SLOT_INDEX.get(slot, 0))
	if stage_idx == 0 and key.begins_with("j") and key.length() == 2:
		stage_idx = clampi(int(key.substr(1, 1)), 1, 6)
	if stage_idx > 0 or key in ["kj", "sj", "sfj", "wj", "a", "b"]:
		var s_idx := maxi(1, stage_idx)
		var size_x := 204.0 + float(s_idx - 1) * 22.0
		var size_y := 184.0 + float(s_idx - 1) * 18.0
		var off_x := 44.0 + float(s_idx - 1) * 6.0
		var ang := -0.22 + float(s_idx % 3 - 1) * 0.22
		var sheet := VFX_FY_BLOOD_ARC if s_idx <= 2 else (VFX_FY2_SOUL if s_idx <= 4 else VFX_FY_GHOST_HAND)
		var start_c := 0 if (s_idx % 2 == 1) else 6
		return [sheet, start_c, 6, size_x, size_y, ang, off_x, -66.0, "#66E0FF", s_idx >= 4]
	if key != "" or slot != "" or base == "":
		return []
	if base == "lg":
		return [VFX_LG_CLAWS, 0, 4, 220.0, 200.0, 0.0, 48.0, -64.0, "#FFB838", false]
	return [VFX_FY_BLOOD_ARC, 0, 6, 210.0, 196.0, -0.2, 46.0, -64.0, "#FF6B6B", false]

# ───────────────────────────── Simulation Step Helpers ─────────────────────────────

func _step_cast_freeze(c: Dictionary) -> void:
	var fa := int(c["freeze_age"])
	var seed := int(c["seed"])
	var pal: Dictionary = c["pal"]
	var palm: Vector2 = c["palm"]
	if fa % 4 == 0:
		var start := palm + Vector2.from_angle(_h(seed, fa * 17) * TAU) * (76.0 + _h(seed, fa + 51) * 44.0)
		_emit(start, (palm - start) / 8.0, 8, 4.0, pal["core"], K_EMBER, 1, 0.0, 1.0)

func _step_cast(c: Dictionary) -> void:
	var a := int(c["age"])
	var st := int(c["st"])
	var face := int(c["face"])
	var seed := int(c["seed"])
	var pal: Dictionary = c["pal"]
	var palm: Vector2 = c["palm"]
	var feet: Vector2 = c["feet"]
	var tg: Vector2 = c["target"]
	var kind := str(c["kind"])
	var hits: Array = c["hits"]

	if kind != "ward" and a < int(c["impact_tick"]):
		if a % 3 == 0:
			var start := palm + Vector2.from_angle(_h(seed, a) * TAU) * (64.0 + _h(seed, a + 99) * 48.0)
			_emit(start, (palm - start) / 7.0, 7, 4.0, pal["spark"], K_EMBER, 1, 0.0, 1.0)
		if a % 6 == 1:
			_spawn_dust(feet, seed + a * 97, 2, 0.78, pal["smoke"])

	match kind:
		"hammer":
			var imp := Vector2(float(c["impact_x"]), 0.0)
			if a == st:
				_add_crater(imp, face, 6, 6, Vector2(376.0, 142.0), 46, Color("#FFAE19"), 0.76)
				_add_crater(imp - Vector2(84.0, 0.0), -1, 0, 6, Vector2(220.0, 96.0), 28, Color.WHITE, 0.0)
				_add_crater(imp + Vector2(84.0, 0.0), 1, 0, 6, Vector2(220.0, 96.0), 28, Color.WHITE, 0.0)
				_spray(imp, 16, -2.75, -0.39, 14.0, 24, 6.0, [pal["mid"], pal["core"], Color("#6B21A8")], K_DEBRIS, 0.50, seed + 401)
				_trigger_shine(Color("#FFF6D6"), 0.22)
			elif a > st and a < st + int(c["ac"]) and a % 3 == 0:
				var off_x := (_h(seed, a * 11) - 0.5) * 156.0
				_emit(imp + Vector2(off_x, -_h(seed, a * 13 + 7) * 190.0), Vector2(0.0, -6.0), 13, 4.0, pal["core"] if a % 6 == 0 else pal["mid"], K_EMBER, 1, 0.0, 0.96)

		"palm":
			var ph: Array = hits if not hits.is_empty() else [st, st + 12, st + 24]
			if ph.has(a):
				var pg := Vector2(tg.x, 0.0)
				(c["erupt"] as Array).append([a, tg.x])
				_add_crater(pg, face, 6, 6, Vector2(406.0, 148.0), 44, Color("#E8C468"), 0.68)
				_add_crater(pg, face, 0, 6, Vector2(332.0, 112.0), 26, Color("#D6C08D"), 0.0)
				_spray(pg, 14, -2.8, -0.34, 13.0, 22, 5.0, [Color("#E8C468"), Color("#FFF8DC"), OUTLINE_INK], K_DEBRIS, 0.48, seed + a)
				if a == int(ph[0]):
					_trigger_shine(Color("#FFF8DC"), 0.22)

		"roar":
			if a == st:
				_trigger_shine(Color("#FFD84D"), 0.18)
			if a >= st and a <= st + int(c["ac"]) and a % 4 == 0:
				var rx := palm.x + float(face) * (84.0 + _h(seed, a * 7) * 460.0)
				_add_crater(Vector2(rx, 0.0), face, 0, 6, Vector2(176.0, 76.0), 18, Color("#FFD84D"), 0.0)

		"pillar":
			var specs: Array = c["specs"]
			for i in specs.size():
				var t := a - int(specs[i][1])
				var gx := float(specs[i][0])
				var wm := float(specs[i][2])
				if t == 0:
					var pg2 := Vector2(gx, 0.0)
					_add_crater(pg2, face, 6, 6, Vector2(324.0, 126.0) * wm, 40, pal["mid"], 0.65)
					_add_crater(pg2, face, 0, 6, Vector2(260.0, 98.0) * wm, 24, Color.WHITE, 0.0)
					_spray(pg2, 12, -2.65, -0.49, 13.0 * (0.65 + wm * 0.5), 22, 5.0, [pal["mid"], pal["core"], pal["glow"]], K_DEBRIS, 0.50, seed + i * 53)

		"tri_union":
			_step_tri_union(c, a)

		"five_swords":
			var sw_ticks: Array = c.get("sword_ticks", [st, st + 14, st + 28, st + 42, st + 56])
			for i in sw_ticks.size():
				var t2 := a - int(sw_ticks[i])
				if t2 == 3:
					var sg := Vector2(tg.x + float(i - 2) * 52.0, 0.0)
					var finisher := i == 4
					_add_crater(sg, face, 6, 6, Vector2(236.0 if not finisher else 360.0, 100.0 if not finisher else 136.0), 32, Color("#46E0B8"), 0.62)
					_spray(sg, 11 if not finisher else 16, -2.8, -0.35, 12.5, 16, 4.2, [Color("#FFFDF0"), Color("#46E0B8")], K_SPARK, 0.20, seed + i * 29)
					if finisher:
						_trigger_shine(Color("#FFFDF0"), 0.24)

		"wanjiao":
			for i in 8:
				var js := _jiao_state(c, i, a)
				if not _flag(js.get("on", false), false):
					continue
				var jt := int(js["t"])
				var jg := Vector2(float(js["x"]), 0.0)
				if (_flag(js["up"], false) and jt == 0) or (not _flag(js["up"], false) and jt == 10):
					_add_crater(jg, face, 6, 6, Vector2(204.0, 88.0), 24, Color("#5AF2D6"), 0.48)
					_spray(jg, 8, -2.7, -0.44, 10.5, 18, 4.0, [Color("#5AF2D6"), Color("#ECFFFA"), Color("#0E4D42")], K_DEBRIS, 0.48, seed + i * 31)

		"wave_cast":
			var wh: Array = hits if hits.size() >= 3 else [st, st + 10, st + 20]
			var wi := wh.find(a)
			if wi >= 0:
				_add_crater(Vector2(feet.x + float(face) * 48.0, 0.0), face, 0, 6, Vector2(198.0 + wi * 32.0, 86.0), 22, Color("#2EE6FF"), 0.0)

func _step_tri_union(c: Dictionary, a: int) -> void:
	var h: Array = c["hits"]
	var seed := int(c["seed"])
	var palm: Vector2 = c["palm"]
	var tg: Vector2 = c["target"]
	var chest := tg + Vector2(0.0, -58.0)
	var act := _tri_act(c, a)
	if act == 1 and a % 3 == 0:
		var p := chest + Vector2((_h(seed, a * 3) - 0.5) * 48.0, (_h(seed, a * 3 + 9) - 0.5) * 72.0)
		_emit(p, (palm - p) / 9.0, 9, 4.0, Color("#E61938"), K_EMBER, 1, 0.0, 1.0)
	var hi := h.find(a)
	if hi < 0:
		return
	var grp := clampi(int(hi / 3), 0, 2)
	var gcols := [Color("#E61938"), Color("#D98218"), Color("#38C4FF")]
	var col: Color = gcols[grp]
	_add_burst(chest, int(c["face"]), 5 if hi == 8 else 3, {"dark": OUTLINE_INK, "mid": col, "glow": col, "core": Color("#FFFDF0"), "smoke": Color("#6A6468"), "spark": Color("#FFFDF0")}, false, false, false)
	if grp == 1:
		var gx := tg.x + float([-42.0, 42.0, 0.0][hi - 3])
		(c["erupt"] as Array).append([a, gx])
		_add_crater(Vector2(gx, 0.0), int(c["face"]), 6, 6, Vector2(276.0, 114.0), 32, Color("#D98218"), 0.60)
	if hi == 8:
		c["dome"] = [a, tg.x]
		_add_crater(Vector2(tg.x, 0.0), int(c["face"]), 6, 6, Vector2(446.0, 160.0), 42, Color("#38C4FF"), 0.86)
		_trigger_shine(Color("#FFFDF0"), 0.25)

func _step_swing(w: Dictionary) -> void:
	var a := int(w["age"])
	var f := float(w["face"])
	var preset: Dictionary = w.get("preset", {})
	if not preset.is_empty():
		var storm_tier := int(preset.get("storm_tier", 0))
		var origin: Vector2 = (w["p"] as Vector2) + Vector2(f * (38.0 + storm_tier * 8.0), 0.0)
		var tri_cols: Array = [
			Color(str(preset.get("primary", "#38C4FF"))),
			Color(str(preset.get("secondary", "#FFD84D"))),
			Color(str(preset.get("tertiary", "#E61938"))),
			Color("#FFFDF0"),
		]
		var sp_cnt := int(preset.get("sparks", 8))
		if a == 2:
			_spray(origin, sp_cnt, -1.05 if f > 0.0 else PI - 1.05, 1.05 if f > 0.0 else PI + 1.05, 10.0 + storm_tier * 1.4, 11 + storm_tier, 3.8 + storm_tier * 0.25, tri_cols, K_SPARK, 0.10, int(w["seed"]))
		elif a == 5 and storm_tier >= 1:
			_spray(origin + Vector2(f * 16.0, -8.0), maxi(6, sp_cnt - 2), 0.0, TAU, 11.5 + storm_tier * 1.5, 12 + storm_tier, 4.2, tri_cols, K_SPARK, 0.06, int(w["seed"]) + 1337)
		return
	if a != 3:
		return
	var gcol: Color = w["glow"]
	_spray((w["p"] as Vector2) + Vector2(f * 36.0, 0.0), 5, -0.85 if f > 0.0 else PI - 0.85, 0.85 if f > 0.0 else PI + 0.85, 8.0, 8, 3.5, [gcol, Color.WHITE], K_SPARK, 0.18, int(w["seed"]))

# ───────────────────────────── Cast Anticipation Sigil (`E-vfx-*-cast-*`) ─────────────────────────────

func _spawn_cast_sigil(feet: Vector2, face: int, profile: String, side: int, windup_ticks: int, is_super: bool) -> void:
	_sigils = _sigils.filter(func(o): return int(o["side"]) != side or side < 0)
	if _sigils.size() >= MAX_SIGILS:
		_sigils.pop_front()
	_sigils.append({
		"feet": feet,
		"face": face,
		"profile": profile,
		"side": side,
		"age": 0,
		"life": maxi(14, windup_ticks),
		"super": is_super,
	})

func _draw_cast_sigil_for_cast(canvas: CanvasItem, c: Dictionary) -> void:
	if str(c["kind"]) == "ward" and defense_style(str(c["profile"])).has("guard_style"):
		return
	var fdur := int(c["freeze_dur"])
	var fage := int(c["freeze_age"])
	var a := int(c["age"])
	var impact := int(c["impact_tick"])
	if a > impact + 6:
		return
	var sigil_clock := fage if fage < fdur else (fdur + a)
	var fade_in := clampf(float(sigil_clock + 1) / 4.0, 0.0, 1.0)
	var fade_out := 1.0 if a <= impact else (1.0 - smoothstep(float(impact), float(impact + 6), float(a)))
	var vis := fade_in * fade_out
	if vis <= 0.02:
		return
	var is_super := int(c["cut_tier"]) > 0
	var flare := 1.12 if (a >= impact - 2 and a <= impact + 3) else 1.0
	_render_cast_sigil(canvas, c["feet"], int(c["face"]), str(c["profile"]), sigil_clock, vis, is_super, flare)

func _draw_sigil_entry(canvas: CanvasItem, sg: Dictionary) -> void:
	var a := int(sg["age"])
	var life := int(sg["life"])
	var vis := clampf(float(a + 1) / 3.0, 0.0, 1.0) * (1.0 - smoothstep(float(life), float(life + 6), float(a)))
	if vis <= 0.02:
		return
	_render_cast_sigil(canvas, sg["feet"], int(sg["face"]), str(sg["profile"]), a, vis, _flag(sg["super"], false), 1.0)

func _render_cast_sigil(canvas: CanvasItem, feet: Vector2, face: int, profile: String, tick_age: int, vis: float, is_super: bool, flare: float) -> void:
	var is_lg := profile.begins_with("lg")
	var sheet := VFX_LG_CAST_SIGIL if is_lg else VFX_FY_CAST_SIGIL
	var pal := _resolve_palette_for(profile, {})
	var glow_c: Color = Color("#38C4FF") if profile == "lg3" else (Color("#FFC83B") if is_lg else (Color("#46E0B8") if profile == "fy2" else pal["mid"]))
	var exact_cell := float(tick_age) * 0.34
	var gnd := _w(Vector2(feet.x, feet.y))
	var base_span := Vector2(386.0, 238.0) if is_super else Vector2(304.0, 188.0)
	var span := base_span * _s * flare * lerpf(0.84, 1.04, clampf(float(tick_age) / 8.0, 0.0, 1.0))
	_draw_vfx_frame_smooth(canvas, sheet, exact_cell, gnd - Vector2(0.0, 18.0 * _s), span, face, 0.0, Color(1, 1, 1, 0.94 * vis), 0.82 * vis, glow_c, 0, 11, true)

# BlackBackView portrait layer

func clear_portrait() -> void:
	if _portrait_item.is_valid():
		RenderingServer.canvas_item_clear(_portrait_item)

func draw_super_portrait(canvas: CanvasItem, viewport: Rect2, state: Dictionary, atlases: Dictionary) -> void:
	var id := str(state.get("cutin_key", ""))
	if id.is_empty():
		return
	_atlases = atlases
	var face := -1 if state.banner_side == "right" else 1
	_draw_portrait(canvas, viewport, id, face, int(state.age), float(state.banner_alpha))

func _draw_legacy_portrait(canvas: CanvasItem) -> void:
	if not _cutins.is_empty():
		var entry: Dictionary = _cutins.back()
		var id := _profile_cutin(str(entry.profile))
		var vis := 1.0 - smoothstep(float(entry.dur - 6), float(entry.dur), float(entry.age))
		_draw_portrait(canvas, _viewport, id, int(entry.face), int(entry.age), vis)
		return
	for idx in range(_casts.size() - 1, -1, -1):
		var cast: Dictionary = _casts[idx]
		if int(cast.cut_tier) <= 0:
			continue
		var age := int(cast.freeze_age) if int(cast.freeze_dur) > 0 else int(cast.age)
		var duration := int(cast.freeze_dur) if int(cast.freeze_dur) > 0 else int(cast.cut_dur)
		if age < duration:
			var vis := 1.0 - smoothstep(float(duration - 6), float(duration), float(age))
			_draw_portrait(canvas, _viewport, _profile_cutin(str(cast.profile)), int(cast.face), age, vis)
			return

func _profile_cutin(profile: String) -> String:
	var registry = preload("res://scripts/fighter_manifest/fighter_registry.gd").shared()
	var manifest = registry.get_manifest_for_profile(profile)
	return str(manifest.get_art_config(profile).get("cutin", "")) if manifest != null else ""

func _draw_portrait(canvas: CanvasItem, viewport: Rect2, id: String, face: int, age: int, opacity: float) -> void:
	var frames := _cutin_frames(id)
	if frames.is_empty() or opacity <= 0.0:
		return
	var texture: Texture2D = frames[mini(age / 4, frames.size() - 1)]
	var scale := minf(viewport.size.x * 0.62 / texture.get_width(), viewport.size.y * 0.80 / texture.get_height())
	var size := texture.get_size() * scale
	var enter := clampf(float(age + 1) / 5.0, 0.0, 1.0)
	var cx := (0.65 if face > 0 else 0.35) + (1.0 - enter) * face * 0.16
	var center := (viewport.position + viewport.size * Vector2(cx, 0.37)).round()
	var parent := canvas.get_canvas_item()
	if not _portrait_item.is_valid() or parent != _portrait_parent:
		if _portrait_item.is_valid():
			RenderingServer.free_rid(_portrait_item)
		_portrait_item = RenderingServer.canvas_item_create()
		_portrait_parent = parent
		RenderingServer.canvas_item_set_parent(_portrait_item, parent)
		RenderingServer.canvas_item_set_z_index(_portrait_item, PORTRAIT_Z)
	clear_portrait()
	RenderingServer.canvas_item_set_transform(_portrait_item, Transform2D(Vector2(face, 0), Vector2.DOWN, center))
	texture.draw_rect(_portrait_item, Rect2(-size * 0.5, size), false, Color(1, 1, 1, opacity))

func _draw_shunpo_ghosts(canvas: CanvasItem) -> void:
	for index in range(_shunpo_ghosts.size() - 1, -1, -1):
		var ghost := _shunpo_ghosts[index]
		var sample: Dictionary = ghost.sample
		var texture: Texture2D = sample.texture
		var scale := float(sample.render_scale) * _s
		var face := float(ghost.face)
		var foot := _w(ghost.p) + Vector2(0, float(sample.get("stride_bob", 0.0)) * _s)
		var fade := 1.0 - float(maxi(0, ghost.age)) / SHUNPO_GHOST_TICKS
		canvas.draw_set_transform(foot.round(), float(sample.get("lean", 0.0)) * face, Vector2(face, 1))
		canvas.draw_texture_rect(texture, Rect2(-sample.foot * scale, texture.get_size() * scale), false, Color(1, 1, 1, float(ghost.alpha) * fade))
		canvas.draw_set_transform(Vector2.ZERO)

func _draw_shunpo_flashes(canvas: CanvasItem) -> void:
	for flash in _shunpo_flashes:
		var alpha := 1.0 - float(maxi(0, flash.age)) / float(flash.life)
		var point := _w(flash.point + Vector2(0, -58)).round()
		var accent: Color = flash.color
		accent.a = alpha * 0.65
		var white := Color(1.0, 1.0, 1.0, alpha)
		if flash.arrival:
			var stretch: float = (30.0 + 5.0 * flash.age) * float(flash.face) * _s
			for offset in [-18.0, 0.0, 18.0]:
				var line: Vector2 = point + Vector2(0.0, offset * _s)
				canvas.draw_line(line - Vector2(stretch, offset * 0.4 * _s),
					line + Vector2(stretch * 0.55, -offset * 0.4 * _s), accent, 4.0 * _s)
				canvas.draw_line(line - Vector2(stretch * 0.6, offset * 0.24 * _s),
					line + Vector2(stretch * 0.35, -offset * 0.24 * _s), white, 2.0 * _s)
		else:
			var top := point - Vector2(0.0, 69.0 * _s)
			var bottom := point + Vector2(0.0, 50.0 * _s)
			canvas.draw_line(top, bottom, accent, maxf(1.0, 12.0 * _s * alpha))
			canvas.draw_line(top, bottom, white, maxf(1.0, 3.0 * _s * alpha))

# ───────────────────────────── Draw Casts (EffectView 512x512, 4..5 ticks/cell) ─────────────────────────────

func _draw_cast_back(canvas: CanvasItem, c: Dictionary) -> void:
	if int(c["freeze_age"]) < int(c["freeze_dur"]):
		return
	var a := int(c["age"])
	var st := int(c["st"])
	var face := int(c["face"])
	var fade := _cast_fade(c)
	if fade <= 0.01:
		return
	var kind := str(c["kind"])
	var tg_gnd := _w(Vector2(float((c["target"] as Vector2).x), 0.0))

	match kind:
		"hammer":
			var imp_gnd := _w(Vector2(float(c["impact_x"]), 0.0))
			if a < st:
				var pre := clampf(float(a) / float(maxi(1, st)), 0.0, 1.0)
				_draw_vfx_frame(canvas, VFX_CRATERS, 6, imp_gnd, Vector2(220.0 + 76.0 * pre, 82.0) * _s, face, 0.0, Color(1.0, 0.72, 0.25, 0.52 * pre), 0.36 * pre, Color("#FFAE19"))
		"palm":
			if a < st:
				var u := 1.0 - clampf(float(a) / float(maxi(1, st)), 0.0, 1.0)
				for i in 2:
					var sgn := -1.0 if i == 0 else 1.0
					var gp := _w((c["feet"] as Vector2) + Vector2(sgn * (38.0 + 96.0 * u), -68.0))
					_draw_vfx_frame(canvas, VFX_FY_PALM, int(a / 5) % 3, gp, Vector2(216.0, 216.0) * _s, face, 0.0, Color(1, 1, 1, 0.60 * (1.0 - u * 0.38)), 0.44, Color("#E8C468"))
			_draw_vfx_frame(canvas, VFX_CRATERS, 6 + mini(5, maxi(0, a - st) / 5), tg_gnd, Vector2(356.0, 122.0) * _s, face, 0.0, Color(0.95, 0.82, 0.48, 0.58 * fade), 0.0, Color.WHITE)
		"wanjiao":
			var pre_w := clampf(float(a) / float(maxi(1, st)), 0.0, 1.0) * fade
			_draw_vfx_frame(canvas, VFX_CRATERS, 6 + int(a / 5) % 4, tg_gnd, Vector2(348.0, 118.0) * _s, face, 0.0, Color(0.35, 0.95, 0.84, 0.66 * pre_w), 0.36 * pre_w, Color("#5AF2D6"))
			_draw_wanjiao_pack(canvas, c, false)
		"pillar":
			_draw_pillars(canvas, c, false)
		"tri_union":
			_draw_tri_union(canvas, c, false)
		"ward":
			_draw_ward(canvas, c, false)
		"vortex":
			_draw_vortex(canvas, c, false)

func _draw_cast_front(canvas: CanvasItem, c: Dictionary) -> void:
	var a := int(c["age"])
	var st := int(c["st"])
	var face := int(c["face"])
	var pal: Dictionary = c["pal"]
	var pp := _w(c["palm"])
	var kind := str(c["kind"])

	# Crisp BVN emitter charge seal at palm during windup (`4` ticks/cell)
	if kind in ["aura", "wave_cast", "roar", "five_swords"] and a <= st + 3:
		var sheet := VFX_FY_DARKSWORD if str(c["profile"]).begins_with("fy") and str(c["key"]) == "u" else (VFX_LG_SONIC if str(c["profile"]).begins_with("lg") and str(c["key"]) == "u" else VFX_HITSPARKS)
		var base_c := 0 if sheet != VFX_HITSPARKS else 4
		var cspan := Vector2(156.0, 156.0) * _s * clampf(float(a + 2) / float(maxi(2, st)), 0.55, 1.16)
		_draw_vfx_frame(canvas, sheet, base_c + int(a / 4) % 3, pp, cspan, face, float(a) * 0.16, Color(1, 1, 1, 0.88), 0.70, pal["glow"])

	match kind:
		"hammer":
			_draw_hammer(canvas, c)
		"palm":
			_draw_palm(canvas, c)
		"roar":
			_draw_roar(canvas, c)
		"pillar":
			_draw_pillars(canvas, c, true)
		"tri_union":
			_draw_tri_union(canvas, c, true)
		"five_swords":
			_draw_five_swords(canvas, c)
		"wanjiao":
			_draw_wanjiao_pack(canvas, c, true)
		"wave_cast":
			_draw_wave_cast(canvas, c)
		"ward":
			_draw_ward(canvas, c, true)
		"vortex":
			_draw_vortex(canvas, c, true)

# ── 撼世龙锤 (`lg.i`, `lg2.i`, `lg3.i` · `[18, 34, 24]` = 76t) ──
func _draw_hammer(canvas: CanvasItem, c: Dictionary) -> void:
	var a := int(c["age"])
	var st := int(c["st"])
	var ac := int(c["ac"])
	var face := int(c["face"])
	var fade := _cast_fade(c)
	if fade <= 0.01:
		return
	var feet: Vector2 = c["feet"]
	var imp := Vector2(float(c["impact_x"]), 0.0)
	var imp_scr := _w(imp)
	var overhead := _w(feet + Vector2(float(face) * 20.0, -182.0))

	if a < st:
		var u := clampf(float(a) / float(maxi(1, st)), 0.0, 1.0)
		if u < 0.66:
			var span := Vector2(368.0, 368.0) * _s * lerpf(0.68, 1.06, u / 0.66)
			_draw_vfx_frame_smooth(canvas, VFX_LG_HAMMER, u / 0.66 * 3.0, overhead, span, face, 0.0, Color(1, 1, 1, 0.96), 0.64, Color("#FFAE19"), 0, 3, false)
		else:
			var su := clampf((u - 0.66) / 0.34, 0.0, 1.0)
			var cell2 := 4.0 + su * 2.0
			var cur := overhead.lerp(imp_scr - Vector2(0.0, 98.0 * _s), su * su)
			var span2 := Vector2(418.0, 418.0) * _s
			_draw_additive_vfx_frame_smooth(canvas, VFX_LG_HAMMER, maxf(4.0, cell2 - 0.8), overhead.lerp(cur, 0.55), span2 * 0.90, face, 0.0, Color(0.75, 0.35, 1.0, 0.48), 4, 6, false)
			_draw_vfx_frame_smooth(canvas, VFX_LG_HAMMER, cell2, cur, span2, face, 0.0, Color(1, 1, 1, 1.0), 0.90, Color("#FFD84D"), 4, 6, false)
		return

	var t := a - st
	if t < 24:
		var dcell := clampf(7.0 + float(t) * 0.22, 7.0, 9.0)
		var da := clampf(1.0 - float(maxi(0, t - 15)) / 9.0, 0.0, 1.0) * fade
		var dspan := Vector2(452.0, 412.0) * _s * lerpf(0.86, 1.14, clampf(float(t) / 7.0, 0.0, 1.0))
		_draw_vfx_frame_smooth(canvas, VFX_LG_HAMMER, dcell, imp_scr - Vector2(0.0, 120.0 * _s), dspan, face, 0.0, Color(1, 1, 1, da), 0.96 * da, Color("#FFF6D6"), 7, 9, false)

	if t >= 3:
		var pt := t - 3
		var pcell := 10.0 + float(pt) * 0.25
		var pgrow := clampf(float(pt + 1) / 6.0, 0.48, 1.0)
		var pspan := Vector2(332.0 * lerpf(1.0, 0.56, 1.0 - fade), 478.0 * pgrow) * _s
		_draw_vfx_frame_smooth(canvas, VFX_LG_HAMMER, pcell, imp_scr - Vector2(0.0, pspan.y * 0.44), pspan, face, 0.0, Color(1, 1, 1, fade), 0.86 * fade, Color("#C06CFF"), 10, 11, true)

	if str(c["profile"]) == "lg3" and t <= ac:
		var fa := clampf(1.0 - float(t) / float(maxi(1, ac)), 0.0, 1.0) * fade
		for sgn in [-1, 1]:
			var fp := _w(Vector2(imp.x + float(sgn) * (94.0 + float(t) * 4.5), -44.0))
			_draw_vfx_frame(canvas, VFX_LG_FISTS, 6 + int(t / 4) % 6, fp, Vector2(236.0, 216.0) * _s, sgn, 0.0, Color(1, 1, 1, fa), 0.72 * fa, Color("#38C4FF"))

# ── 万我第一式·大手印 (`fy.si` · `[28, 36, 28]` = 92t post-freeze!) ──
func _draw_palm(canvas: CanvasItem, c: Dictionary) -> void:
	var a := int(c["age"])
	var st := int(c["st"])
	var face := int(c["face"])
	var fade := _cast_fade(c)
	if fade <= 0.01:
		return
	var tx := float((c["target"] as Vector2).x)
	var sky := _w(Vector2(tx, -346.0))
	var gnd := _w(Vector2(tx, 0.0))

	# Stage 1 (0..27 = 28t): Manifestation — abyssal black-ink & jade-gold palm glyphs converging in sky
	if a < st:
		var u := clampf(float(a) / float(maxi(1, st)), 0.0, 1.0)
		var cell := clampi(int(u * 3.0), 0, 2)
		var span := Vector2(376.0, 356.0) * _s * lerpf(0.62, 1.08, u)
		_draw_vfx_frame(canvas, VFX_FY_PALM, cell, sky.lerp(gnd - Vector2(0.0, 196.0 * _s), u * 0.42), span, face, 0.0, Color(1, 1, 1, 0.95 * fade), 0.68, Color("#E8C468"))
		return

	var t := a - st
	var ac := int(c["ac"])
	# Stage 2 (28..63 = 36t): Colossal Descent (cells 3..6 @ 4.5t/cell) -> Colossal Crush Hold (cells 7..9 @ 5t/cell)
	if t <= ac:
		var descend_span := maxi(16, int(ac * 0.5))
		var du := clampf(float(t) / float(descend_span), 0.0, 1.0)
		var center_y := lerpf(sky.y + 36.0 * _s, gnd.y - 148.0 * _s, 1.0 - pow(1.0 - du, 2.3))
		var palm_pos := Vector2(gnd.x, center_y)
		var dcell := clampi(3 + int(t / 4), 3, 6) if t < descend_span else 6
		var pspan := Vector2(480.0, 458.0) * _s
		_draw_vfx_frame(canvas, VFX_FY_PALM, maxi(3, dcell - 1), palm_pos - Vector2(0.0, 38.0 * _s), pspan * 0.92, face, 0.0, Color(0.91, 0.77, 0.41, 0.44 * fade), 0.0, Color.WHITE)
		_draw_vfx_frame(canvas, VFX_FY_PALM, dcell, palm_pos, pspan, face, 0.0, Color(1, 1, 1, fade), 0.86 * fade, Color("#E8C468"))

		for e: Array in c["erupt"]:
			var et := a - int(e[0])
			if et >= 0 and et < 18:
				var icell := clampi(7 + int(et / 5), 7, 9)
				var ia := (1.0 - float(et) / 18.0) * fade
				var ig := _w(Vector2(float(e[1]), -118.0))
				_draw_vfx_frame(canvas, VFX_FY_PALM, icell, ig, Vector2(506.0, 440.0) * _s, face, 0.0, Color(1, 1, 1, ia), 0.96 * ia, Color("#FFF8DC"))
	else:
		# Stage 3 (64..92 = 28t): Crater Embers (cells 10..11 @ 5t/cell)
		var rt := t - ac
		var rcell := 10 + int(rt / 5) % 2
		_draw_vfx_frame(canvas, VFX_FY_PALM, rcell, gnd - Vector2(0.0, 134.0 * _s), Vector2(452.0, 388.0) * _s, face, 0.0, Color(1, 1, 1, fade), 0.56 * fade, Color("#E8C468"))

# ── 龙啸波 (`lg.wi`, `lg2.wi`, `lg3.wi` · `[16, 36, 22]` = 74t) ──
func _draw_roar(canvas: CanvasItem, c: Dictionary) -> void:
	var a := int(c["age"])
	var st := int(c["st"])
	var ac := int(c["ac"])
	var face := int(c["face"])
	var fade := _cast_fade(c)
	if fade <= 0.01:
		return
	var muzzle := _w(c["palm"])

	if a < st:
		var u := clampf(float(a) / float(maxi(1, st)), 0.0, 1.0)
		var wcell := clampi(int(a / 5), 0, 2)
		_draw_vfx_frame(canvas, VFX_LG_ROAR, wcell, muzzle + Vector2(float(face) * 28.0 * _s, -6.0 * _s), Vector2(288.0, 264.0) * _s * lerpf(0.72, 1.04, u), face, 0.0, Color(1, 1, 1, 0.95), 0.68 * u, Color("#FFD84D"))
		return

	var t := a - st
	var grow := clampf(float(t + 1) / 5.0, 0.35, 1.0)
	var thin := 1.0 if t <= ac else clampf(1.0 - float(t - ac) / float(maxi(1, int(c["rc"]))), 0.25, 1.0)
	var edge_x := (_viewport.position.x + _viewport.size.x + 80.0) if face > 0 else (_viewport.position.x - 80.0)
	var end_x := lerpf(muzzle.x, edge_x, grow)
	var total_w := maxf(190.0 * _s, absf(end_x - muzzle.x))

	if t <= ac:
		var bcell := 5.0 + float(t) * 0.34
		var segs := clampi(int(ceil(total_w / (240.0 * _s))), 1, 4)
		for i in segs:
			var su := (float(i) + 0.5) / float(segs)
			var sx := lerpf(muzzle.x + float(face) * 44.0 * _s, end_x, su)
			var seg_w := (total_w / float(segs)) * 1.28
			var seg_size := Vector2(maxf(240.0 * _s, seg_w), 242.0 * _s * thin)
			_draw_vfx_frame_smooth(canvas, VFX_LG_ROAR, bcell, Vector2(sx, muzzle.y), seg_size, face, 0.0, Color(1, 1, 1, fade), 0.90 * fade, Color("#FFD84D"), 5, 9, true)
			if str(c["profile"]) == "lg3":
				var tri_cols := [Color("#E61938"), Color("#D98218"), Color("#38C4FF")]
				var tc: Color = tri_cols[(i + int(t / 4)) % 3]
				_draw_vfx_frame_smooth(canvas, VFX_LG3_SANQI, 4.0 + float(t) * 0.34 + float(i), Vector2(sx, muzzle.y), seg_size * Vector2(0.75, 0.72), face, 0.0, Color(tc.r, tc.g, tc.b, 0.54 * fade), 0.66 * fade, tc, 4, 8, true)
		_draw_vfx_frame_smooth(canvas, VFX_LG_ROAR, 3.0 + float(t) * 0.34, muzzle + Vector2(float(face) * 42.0 * _s, -4.0 * _s), Vector2(316.0, 284.0) * _s * thin, face, 0.0, Color(1, 1, 1, fade), 0.94 * fade, Color("#FFFDF0"), 3, 4, true)
	else:
		var rcell := 10.0 + float(t - ac) * 0.28
		var mid_x := lerpf(muzzle.x, end_x, 0.5)
		_draw_vfx_frame_smooth(canvas, VFX_LG_ROAR, rcell, Vector2(mid_x, muzzle.y), Vector2(total_w * 0.92, 214.0 * _s * thin), face, 0.0, Color(1, 1, 1, fade), 0.56 * fade, Color("#FF4D0A"), 10, 11, true)

# ── 气盖山河 (`lg.si` 94t) & 龙门崩界 (`lg2.si` 96t) ──
func _draw_pillars(canvas: CanvasItem, c: Dictionary, front: bool) -> void:
	var a := int(c["age"])
	var face := int(c["face"])
	var cut := smoothstep(0.0, 5.0, float(int(c["end"]) - a))
	if cut <= 0.01:
		return
	var is_gate := str(c["var"]) == "gate"
	var specs: Array = c["specs"]

	for i in specs.size():
		var erupt_tick := int(specs[i][1])
		var wm := float(specs[i][2])
		var is_post := _flag(specs[i][3], false)
		var gnd := _w(Vector2(float(specs[i][0]), 0.0))
		var t := a - erupt_tick
		var is_last := i == specs.size() - 1

		if t < 0:
			if front and t >= -18:
				var pre_u := clampf(float(t + 18) / 18.0, 0.0, 1.0)
				var sheet_pre := VFX_LG2_GATE if is_gate else VFX_LG_QIGAI
				var cell_pre := clampi(int(pre_u * 3.99), 0, 3)
				var cy := lerpf(gnd.y - 298.0 * _s, gnd.y - 168.0 * _s, pre_u * pre_u)
				_draw_vfx_frame(canvas, sheet_pre, cell_pre, Vector2(gnd.x, cy), Vector2(318.0, 328.0) * _s * maxf(0.74, wm), face, 0.0, Color(1, 1, 1, 0.90 * cut * pre_u), 0.60 * pre_u, Color("#FFC83B"))
			continue

		var hold := maxi(24, int(c["st"]) + int(c["ac"]) - erupt_tick + 8) if is_last else (int(specs[-1][1]) - erupt_tick + 16 if is_post else 22)
		var fade := (1.0 - smoothstep(float(hold), float(hold + 16), float(t))) * cut
		if fade <= 0.01:
			continue

		if not front:
			_draw_vfx_frame(canvas, VFX_CRATERS, int(t / 4) % 6, gnd, Vector2(288.0, 108.0) * _s * wm, face, 0.0, Color(1, 1, 1, 0.80 * fade), 0.0, Color.WHITE)
			continue

		var sheet := VFX_LG2_GATE if is_gate else VFX_LG_QIGAI
		var grow := clampf(float(t + 1) / 5.0, 0.48, 1.0)
		var active_cell := clampi(4 + int(t / 4) % 6, 4, 9) if t <= hold - 6 else clampi(10 + int((t - (hold - 6)) / 5) % 2, 10, 11)
		var psize := Vector2(356.0 * wm, (398.0 if is_post else 494.0) * grow) * _s
		_draw_vfx_frame(canvas, sheet, active_cell, gnd - Vector2(0.0, psize.y * 0.45), psize, face, 0.0, Color(1, 1, 1, fade), 0.90 * fade, Color("#FFC83B"))
		if is_gate and is_last and t < 24:
			_draw_vfx_frame(canvas, VFX_LG_QIGAI, 4 + int(t / 4) % 5, gnd - Vector2(0.0, 214.0 * _s), Vector2(388.0, 468.0) * _s, face, 0.0, Color(1, 1, 1, 0.84 * fade), 0.88 * fade, Color("#FFF9E6"))

# ── 三气归来·九击终焉 (`lg3.si` · `[24, 60, 28]` = 112t, 9 rhythmic impacts!) ──
func _draw_tri_union(canvas: CanvasItem, c: Dictionary, front: bool) -> void:
	var a := int(c["age"])
	var face := int(c["face"])
	var h: Array = c["hits"]
	var dome: Array = c["dome"]
	var cut := smoothstep(0.0, 5.0, float(int(c["end"]) - a))
	var fade := cut * (1.0 if dome.is_empty() else 1.0 - smoothstep(10.0, 28.0, float(a - int(dome[0]))))
	if fade <= 0.01 and dome.is_empty():
		return

	var feet_mid := _w((c["feet"] as Vector2) + Vector2(0.0, -86.0))
	var tg: Vector2 = c["target"]
	var tc := _w(tg + Vector2(0.0, -84.0))
	var gnd := _w(Vector2(tg.x, 0.0))
	var act := _tri_act(c, a)

	if not front:
		if a < int(h[0]):
			var cell0 := int(a / 5) % 3
			_draw_vfx_frame(canvas, VFX_LG3_SANQI, cell0, feet_mid, Vector2(332.0, 332.0) * _s, face, 0.0, Color(1, 1, 1, 0.88 * cut), 0.70, Color("#38C4FF"))
		elif act >= 2:
			_draw_vfx_frame(canvas, VFX_CRATERS, 6 + int(a / 5) % 5, gnd, Vector2(368.0, 132.0) * _s, face, 0.0, Color(1, 1, 1, 0.78 * fade), 0.0, Color.WHITE)
		return

	var seal_cols := [Color("#E61938"), Color("#D98218"), Color("#38C4FF")]
	for i in 3:
		var spos := _w((c["feet"] as Vector2) + Vector2(float(i - 1) * 32.0, -144.0 - (10.0 if i == 1 else 0.0)))
		var lit := act >= i + 1
		var scol: Color = seal_cols[i]
		_draw_vfx_frame(canvas, VFX_HITSPARKS, 4 + (int(a / 4) + i) % 4, spos, Vector2(56.0 if lit else 38.0, 56.0 if lit else 38.0) * _s, 1, float(a) * 0.10, Color(scol.r, scol.g, scol.b, (0.96 if lit else 0.48) * cut), 0.78 if lit else 0.0, scol)

	if act == 1:
		var pp := _w(c["palm"])
		var dv := pp - tc
		var cell1 := 1 + int(a / 4) % 3
		_draw_vfx_frame(canvas, VFX_LG3_SANQI, cell1, tc, Vector2(320.0, 310.0) * _s, face, 0.0, Color(1.0, 0.42, 0.52, 0.92 * fade), 0.82 * fade, Color("#E61938"))
		_draw_vfx_frame(canvas, VFX_LG3_SANQI, cell1, tc.lerp(pp, 0.52), Vector2(maxf(228.0 * _s, dv.length() * 0.95), 174.0 * _s), 1, dv.angle(), Color(1.0, 0.35, 0.48, 0.80 * fade), 0.74 * fade, Color("#E61938"))
	elif act == 2:
		for e: Array in c["erupt"]:
			var et := a - int(e[0])
			if et >= 0 and et < 18:
				var eg := _w(Vector2(float(e[1]), -142.0))
				var ea := (1.0 - float(et) / 18.0) * cut
				_draw_vfx_frame(canvas, VFX_LG_QIGAI, 4 + int(et / 4) % 5, eg, Vector2(288.0, 368.0) * _s, face, 0.0, Color(1.0, 0.78, 0.36, ea), 0.84 * ea, Color("#D98218"))
		_draw_vfx_frame(canvas, VFX_LG3_SANQI, 4 + int(a / 4) % 3, tc, Vector2(350.0, 330.0) * _s, face, 0.0, Color(1, 1, 1, 0.90 * fade), 0.82 * fade, Color("#D98218"))
	elif act == 3 and dome.is_empty():
		_draw_vfx_frame(canvas, VFX_LG3_SANQI, 5 + int(a / 4) % 4, tc, Vector2(418.0, 404.0) * _s, face, 0.0, Color(1, 1, 1, 0.96 * fade), 0.90 * fade, Color("#38C4FF"))

	if not dome.is_empty():
		var dt := a - int(dome[0])
		if dt >= 0 and dt <= 28:
			var dcell := clampi(9 + int(dt / 5), 9, 11)
			var da := (1.0 - smoothstep(14.0, 28.0, float(dt))) * cut
			var dgrow := clampf(float(dt + 2) / 6.0, 0.60, 1.16)
			var dg := _w(Vector2(float(dome[1]), -158.0))
			_draw_vfx_frame(canvas, VFX_LG3_SANQI, dcell, dg, Vector2(512.0, 478.0) * _s * dgrow, face, 0.0, Color(1, 1, 1, da), 0.98 * da, Color("#FFFDF0"))

# ── 五指拳心剑 (`fy2.si` · `[20, 56, 28]` = 104t, 5 distinct sword impacts spaced 14t apart!) ──
func _draw_five_swords(canvas: CanvasItem, c: Dictionary) -> void:
	var a := int(c["age"])
	var st := int(c["st"])
	var face := int(c["face"])
	var cut := smoothstep(0.0, 5.0, float(int(c["end"]) - a))
	if cut <= 0.01:
		return
	var pp := _w(c["palm"])
	var tx := float((c["target"] as Vector2).x)
	var sw_ticks: Array = c.get("sword_ticks", [st, st + 14, st + 28, st + 42, st + 56])
	var last_sw := int(sw_ticks[-1])

	# Stage 1 & Active Anchor: Five-petal celadon-jade sword lotus blooming & pulsing at palm (5 ticks/cell)
	if a <= last_sw + 10:
		var la := clampf(1.0 - float(maxi(0, a - (last_sw + 2))) / 8.0, 0.0, 1.0) * cut
		var lcell := clampi(int(a / 5), 0, 3) if a < st else (2 + int((a - st) / 5) % 2)
		_draw_vfx_frame(canvas, VFX_FY2_SWORDS, lcell, pp, Vector2(276.0, 276.0) * _s, face, 0.0, Color(1, 1, 1, la), 0.80 * la, Color("#46E0B8"))

	# Stage 2 & 3: 5 distinct Sword-Qi Dragon Beams spaced 14 ticks apart (4..5 ticks/cell!)
	for i in sw_ticks.size():
		var t := a - int(sw_ticks[i])
		var beam_life := 28 if i == 4 else 22
		if t < 0 or t > beam_life:
			continue
		var is_finisher := i == 4
		var sg := _w(Vector2(tx + float(i - 2) * 52.0, -76.0))
		var fade := (1.0 - smoothstep(float(beam_life - 10), float(beam_life), float(t))) * cut
		if t < 16:
			var bcell := clampi(4 + int(t / 4), 4, 8)
			var dv := sg - pp
			var mid := pp.lerp(sg, clampf(float(t + 1) / 4.0, 0.35, 0.62))
			var bspan := Vector2(maxf(296.0 * _s, dv.length() * 1.14), (258.0 if is_finisher else 166.0) * _s)
			_draw_vfx_frame(canvas, VFX_FY2_SWORDS, bcell, mid, bspan, 1, dv.angle(), Color(1, 1, 1, fade), 0.96 if is_finisher else 0.78, Color("#FFFDF0"))
		else:
			var scell := clampi(9 + int((t - 16) / 4), 9, 11)
			_draw_vfx_frame(canvas, VFX_FY2_SWORDS, scell, sg, Vector2(296.0 if is_finisher else 220.0, 274.0 if is_finisher else 204.0) * _s, face, 0.0, Color(1, 1, 1, fade), 0.72 * fade, Color("#46E0B8"))

# ── 万蛟 (`fy.wi`, `fy2.wi` · `[18, 36, 20]` = 74t) ──
func _draw_wanjiao_pack(canvas: CanvasItem, c: Dictionary, front: bool) -> void:
	var a := int(c["age"])
	var face := int(c["face"])
	var cut := smoothstep(0.0, 5.0, float(int(c["end"]) - a))
	if cut <= 0.01:
		return
	for i in 8:
		if ((i % 3) != 2) != front:
			continue
		var js := _jiao_state(c, i, a)
		if not _flag(js.get("on", false), false):
			continue
		var jt := int(js["t"])
		var up := _flag(js["up"], false)
		var jx := float(js["x"])
		var u := float(js["k"])
		var wy := lerpf(-60.0, -248.0, sin(u * PI * 0.74)) if up else lerpf(-348.0, -84.0, u)
		var jpos := _w(Vector2(jx, wy))
		var cell := (0.0 if up else 6.0) + float(jt) * 0.36
		var ja := float(js["alpha"]) * cut
		var jspan := Vector2(284.0, 332.0) * _s * (0.86 if not front else 1.0)
		var flip := face if (i % 2 == 0) else -face
		_draw_vfx_frame_smooth(canvas, VFX_FY_WANJIAO, cell, jpos, jspan, flip, 0.0 if up else PI * 0.08 * float(flip), Color(1, 1, 1, ja), 0.74 * ja, Color("#5AF2D6"), 0 if up else 6, 5 if up else 11, true)

# ── 剑浪三叠 (`fy.i`, `fy2.i` · `[16, 30, 20]` = 66t) ──
# Strictly in-place startup converging sword-vortex + foot-ground sword-qi eruption!
# (Zero duplicate translating VFX_FY_TSUNAMI square — projectiles own all forward motion!)
func _draw_wave_cast(canvas: CanvasItem, c: Dictionary) -> void:
	var a := int(c["age"])
	var st := int(c["st"])
	var face := int(c["face"])
	var fade := _cast_fade(c)
	if fade <= 0.01:
		return
	var hits: Array = c["hits"]
	var wh: Array = hits if hits.size() >= 3 else [st, st + 10, st + 20]
	var feet: Vector2 = c["feet"]
	var palm: Vector2 = c["palm"]
	var pal: Dictionary = c["pal"]
	var c_glow: Color = pal["glow"]
	var c_core: Color = pal["core"]
	var gnd := _w(Vector2(feet.x, 0.0))
	var pp := _w(palm)

	# 1. In-place startup & release converging sword-qi vortex around caster
	var last_wh := int(wh[-1])
	if a <= last_wh + 12:
		var vortex_fade := clampf(float(a + 1) / 4.0, 0.0, 1.0) * (1.0 - smoothstep(float(last_wh + 2), float(last_wh + 12), float(a))) * fade
		if vortex_fade > 0.02:
			var v_pulse := 1.0 + sin(float(a) * 0.45) * 0.08
			var sigil_sz := Vector2(316.0, 148.0) * _s * v_pulse
			_draw_additive_vfx_frame_smooth(canvas, VFX_FY_CAST_SIGIL, float(a) * 0.48, gnd - Vector2(0.0, 10.0 * _s), sigil_sz, face, 0.0, Color(c_glow.r, c_glow.g, c_glow.b, 0.72 * vortex_fade), 0, 11, true)
			# Converging rotating sword-qi vortex arcs around palm
			var ring_r := lerpf(62.0, 34.0, clampf(float(a) / float(maxi(1, st)), 0.0, 1.0)) * _s * v_pulse
			for k in 3:
				var base_a := float(a) * 0.24 * float(face) + float(k) * TAU / 3.0
				var arc_pts := PackedVector2Array()
				for s_i in 9:
					var u := float(s_i) / 8.0
					var ang := base_a + u * 1.45 * float(face)
					var rr := ring_r * (1.14 - u * 0.32)
					arc_pts.append(pp + Vector2(cos(ang) * rr, sin(ang) * rr * 0.72))
				canvas.draw_polyline(arc_pts, Color(c_glow.r, c_glow.g, c_glow.b, 0.78 * vortex_fade), maxf(2.0, 4.2 * _s), true)
				canvas.draw_polyline(arc_pts, Color(c_core.r, c_core.g, c_core.b, 0.88 * vortex_fade), maxf(1.2, 1.8 * _s), true)

	# 2. In-place foot-ground sword-qi eruption on each of the 3 wave releases
	var erupt_base := _w(Vector2(feet.x + float(face) * 34.0, 0.0))
	for i in wh.size():
		var t := a - int(wh[i])
		if t < 0 or t >= 14:
			continue
		var u := clampf(float(t) / 14.0, 0.0, 1.0)
		var efade := (1.0 - smoothstep(0.35, 1.0, u)) * fade
		var tier_mul := 1.0 + float(i) * 0.22
		# Ground rupture crater + additive upward sword-qi fan anchored at launch point
		_draw_vfx_frame_smooth(canvas, VFX_CRATERS, 6.0 + float(t) * 0.55, erupt_base, Vector2(210.0 * tier_mul, 86.0 * tier_mul) * _s, face, 0.0, Color(0.86, 0.96, 1.0, 0.84 * efade), 0.62 * efade, c_glow, 6, 11, false)
		var fan_h := lerpf(58.0, 134.0, 1.0 - pow(1.0 - u, 2.0)) * tier_mul * _s
		var fan_w := lerpf(24.0, 68.0, u) * tier_mul * _s
		for ray in 3:
			var r_ang := (-PI * 0.5) + float(face) * (0.16 + float(ray) * 0.26)
			var tip := erupt_base + Vector2(cos(r_ang) * fan_w * 1.4, sin(r_ang) * fan_h)
			var perp := Vector2(-sin(r_ang), cos(r_ang)) * (5.5 * (1.0 - u * 0.55) * _s)
			var poly := PackedVector2Array([erupt_base - perp, erupt_base + perp, tip])
			canvas.draw_colored_polygon(poly, Color(c_glow.r, c_glow.g, c_glow.b, 0.62 * efade))
			var core_poly := PackedVector2Array([erupt_base - perp * 0.45, erupt_base + perp * 0.45, erupt_base.lerp(tip, 0.88)])
			canvas.draw_colored_polygon(core_poly, Color(c_core.r, c_core.g, c_core.b, 0.88 * efade))

# ── 逆流护身印 (`fy.su`) & 九龙纹护身 (`lg.su` · `[16, 28, 20]` = 64t) ──
func _draw_ward(canvas: CanvasItem, c: Dictionary, front: bool) -> void:
	var a := int(c["age"])
	var total := int(c["st"]) + int(c["ac"]) + 8
	var k := smoothstep(0.0, 4.0, float(a)) * (1.0 - smoothstep(float(total), float(int(c["end"])), float(a)))
	if k <= 0.01:
		return
	var defense := defense_style(str(c["profile"]))
	var style := str(defense.get("guard_style", ""))
	if not style.is_empty():
		var feet: Vector2 = c["feet"]
		DefenseFX.guard(canvas, _w(feet + Vector2(0, -65)), _s, int(c["face"]), a * 2, front, style, DefenseFX.colors(defense, style == "dragon_qi_barrier"), k, 1.0)
		return
	var is_lg := str(c["profile"]).begins_with("lg")
	var sheet := VFX_LG_NINE_DRAG if is_lg else VFX_FY_RIVER
	var glow_c := Color("#FFC83B") if is_lg else Color("#2B9CFF")
	var center := _w((c["feet"] as Vector2) + Vector2(0.0, -68.0))
	var cell := float(a) * 0.34 if a <= total - 6 else (9.0 + float(a - (total - 6)) * 0.30)
	var span := Vector2(268.0, 268.0) * _s * (0.86 + 0.14 * k)
	var lo_c := 0 if a <= total - 6 else 9
	var hi_c := 4 if a <= total - 6 else 11
	if not front:
		_draw_vfx_frame_smooth(canvas, sheet, cell, center, span * 1.06, int(c["face"]), 0.0, Color(1, 1, 1, 0.48 * k), 0.0, Color.WHITE, lo_c, hi_c, a <= total - 6)
	else:
		_draw_vfx_frame_smooth(canvas, sheet, cell, center, span, int(c["face"]), 0.0, Color(1, 1, 1, 0.90 * k), 0.65 * k, glow_c, lo_c, hi_c, a <= total - 6)

# ── 春秋蝉重生觉醒 / 龙公狂暴觉醒 (`vortex` / `万解` · `[18, 36, 22]` = 76t) ──
func _draw_vortex(canvas: CanvasItem, c: Dictionary, front: bool) -> void:
	var a := int(c["age"])
	var fade := _cast_fade(c)
	if fade <= 0.01:
		return
	var is_lg := str(c["profile"]).begins_with("lg")
	var center := _w((c["feet"] as Vector2) + Vector2(0.0, -126.0))
	var gnd := _w(Vector2((c["feet"] as Vector2).x, 0.0))
	if not front:
		_draw_vfx_frame(canvas, VFX_CRATERS, int(a / 4) % 6, gnd, Vector2(312.0, 112.0) * _s, int(c["face"]), 0.0, Color(1, 1, 1, 0.74 * fade), 0.0, Color.WHITE)
		return
	var sheet := VFX_LG_QIGAI if is_lg else VFX_FY_AWAKEN
	var cell := float(a) * 0.36
	var glow_c := Color("#FFC83B") if is_lg else Color("#46E0B8")
	_draw_vfx_frame_smooth(canvas, sheet, cell, center, Vector2(372.0, 432.0) * _s, int(c["face"]), 0.0, Color(1, 1, 1, fade), 0.88 * fade, glow_c, 0, 11, true)

# ───────────────────────────── Draw Events, Swings, Craters, Bursts, Particles ─────────────────────────────

func _draw_events(canvas: CanvasItem, layer: int) -> void:
	for ev in _events:
		if int(ev["layer"]) != layer:
			continue
		var age := int(ev["age"])
		if age < 0:
			continue
		var life := maxi(1, int(ev["life"]))
		var t := clampf(float(age) / float(life), 0.0, 1.0)
		var fade := 1.0 - smoothstep(0.62, 1.0, t)
		if fade <= 0.01:
			continue
		if str(ev["kind"]) == "canon_parry":
			var point: Vector2 = ev["p"]
			var config: Dictionary = ev["defense"]
			if config.get("parry_style") == "dragon_scale_qi_wall":
				DefenseFX.crack(canvas, _w(Vector2(point.x, 0.0)), _s, int(ev["face"]), t, config)
			DefenseFX.parry(canvas, _w(point), _s, int(ev["face"]), t, config)
			continue
		var ft := maxf(1.0, float(ev.get("ft", 4)))
		var start_c := int(ev.get("start_cell", 0))
		var count_c := int(ev.get("cell_count", 12))
		var exact_cell := float(start_c) + minf(float(count_c - 1), float(age) / ft)
		var pos := _w(ev["p"])
		var grow := lerpf(0.86, 1.05, clampf(float(age + 1) / 4.0, 0.0, 1.0))
		var sz: Vector2 = (ev["size"] as Vector2) * _s * grow
		var tint: Color = ev["tint"]
		var glow_pw := float(ev["glow_pw"]) * (1.0 - smoothstep(0.35, 1.0, t))
		_draw_vfx_frame_smooth(canvas, str(ev["sheet"]), exact_cell, pos, sz, int(ev["face"]), float(ev["ang"]), Color(tint.r, tint.g, tint.b, tint.a * fade), glow_pw, ev["glow"], start_c, start_c + count_c - 1, false)

func _ensure_additive_swing_item(canvas: CanvasItem) -> RID:
	var parent := canvas.get_canvas_item()
	if not _add_swing_item.is_valid() or parent != _add_swing_parent:
		if _add_swing_item.is_valid():
			RenderingServer.free_rid(_add_swing_item)
		if _add_swing_mat == null:
			_add_swing_mat = CanvasItemMaterial.new()
			_add_swing_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		_add_swing_item = RenderingServer.canvas_item_create()
		_add_swing_parent = parent
		RenderingServer.canvas_item_set_parent(_add_swing_item, parent)
		RenderingServer.canvas_item_set_material(_add_swing_item, _add_swing_mat.get_rid())
	return _add_swing_item

func _draw_additive_vfx_frame(canvas: CanvasItem, id: String, cell: int, pos: Vector2, size: Vector2, face: int, angle: float, tint: Color) -> void:
	if tint.a <= 0.01 or size.x <= 1.0 or size.y <= 1.0:
		return
	var frames := _frames(id)
	if frames.is_empty():
		return
	var tex: Texture2D = frames[clampi(cell, 0, frames.size() - 1)]
	if tex == null:
		return
	var item := _ensure_additive_swing_item(canvas)
	var fsign := -1.0 if face < 0 else 1.0
	var xf := Transform2D(angle, pos.round()) * Transform2D(Vector2(fsign, 0.0), Vector2(0.0, 1.0), Vector2.ZERO)
	RenderingServer.canvas_item_add_set_transform(item, xf)
	tex.draw_rect(item, Rect2(-size * 0.5, size), false, tint)
	RenderingServer.canvas_item_add_set_transform(item, Transform2D.IDENTITY)

# Sample between the last two simulation ticks, never ahead of the hit clock.
func _presentation_age(age: int) -> float:
	return maxf(0.0, float(age) - 1.0 + _render_fraction)

func _draw_swing(canvas: CanvasItem, w: Dictionary) -> void:
	var a := _presentation_age(int(w["age"]))
	var life := maxi(1, int(w["life"]))
	var t := clampf(float(a) / float(life), 0.0, 1.0)
	var fade := 1.0 - smoothstep(0.54, 1.0, t)
	if fade <= 0.01:
		return
	var start := int(w["start"])
	var count := maxi(1, int(w["count"]))
	var exact_cell := float(start) + clampf(t * float(count - 1), 0.0, float(maxi(0, count - 1)))
	var max_c := start + count - 1
	var face := int(w["face"])
	var ang := float(w["ang"]) * float(face)
	var pos := _w(w["p"])
	var grow := lerpf(0.84, 1.08, clampf(float(a + 1) / 3.0, 0.0, 1.0))
	var sz: Vector2 = (w["size"] as Vector2) * _s * grow
	var glow_c: Color = w["glow"]
	var glow_pw := (0.82 if a <= 5 else 0.38) * fade
	var stage_idx := int(w.get("stage_idx", 2))

	if bool(w.get("additive", false)):
		var preset: Dictionary = w.get("preset", {})
		var c_primary := Color(str(preset.get("primary", "#38C4FF")))
		var c_secondary := Color(str(preset.get("secondary", "#FFD84D")))
		var c_tertiary := Color(str(preset.get("tertiary", "#FFFDF0")))
		var off := float(preset.get("offset_px", 16.0)) * _s
		var rift_scale := float(preset.get("scale", 1.12))
		var is_tri_qi := str(w.get("full_key", "")).begins_with("lg3.")
		var sheet := str(w["sheet"])
		if is_tri_qi:
			# Awakening lg3 Tri-Qi Rift: full-intensity multi-color additive storm
			_draw_additive_vfx_frame_smooth(canvas, sheet, maxf(float(start), exact_cell - 0.85), pos - Vector2(float(face) * off, 5.0 * _s), sz * 0.96, face, ang - 0.07 * float(face), Color(c_secondary.r, c_secondary.g, c_secondary.b, 0.56 * fade), start, max_c, false)
			_draw_additive_vfx_frame_smooth(canvas, sheet, exact_cell, pos + Vector2(float(face) * off * 0.62, 3.0 * _s), sz * rift_scale * 0.96, face, ang + 0.06 * float(face), Color(c_primary.r, c_primary.g, c_primary.b, 0.50 * fade), start, max_c, false)
			if preset.has("quaternary"):
				var c_quat := Color(str(preset["quaternary"]))
				_draw_additive_vfx_frame_smooth(canvas, sheet, exact_cell, pos + Vector2(float(face) * off * 0.30, -9.0 * _s), sz * rift_scale * 1.04, face, ang - 0.04 * float(face), Color(c_quat.r, c_quat.g, c_quat.b, 0.38 * fade), start, max_c, false)
			_draw_vfx_frame_smooth(canvas, sheet, exact_cell, pos, sz, face, ang, Color(1, 1, 1, fade), minf(1.0, glow_pw * 1.15), c_primary, start, max_c, false)
			_draw_additive_vfx_frame_smooth(canvas, sheet, exact_cell, pos, sz * 1.04, face, ang, Color(c_primary.r, c_primary.g, c_primary.b, 0.58 * fade), start, max_c, false)
		else:
			# Crisp non-whiteout dual-layer BLEND_MODE_ADD slash arcs preserving vibrant hue & fighter readability
			var size_trim := lerpf(0.76, 0.96, clampf(float(stage_idx - 1) / 5.0, 0.0, 1.0))
			var csz := sz * size_trim
			_draw_additive_vfx_frame_smooth(canvas, sheet, maxf(float(start), exact_cell - 0.85), pos - Vector2(float(face) * off * 0.72, 4.0 * _s), csz * 0.94, face, ang - 0.06 * float(face), Color(c_secondary.r, c_secondary.g, c_secondary.b, 0.28 * fade), start, max_c, false)
			_draw_vfx_frame_smooth(canvas, sheet, exact_cell, pos, csz, face, ang, Color(1, 1, 1, 0.88 * fade), glow_pw * 0.52, c_primary, start, max_c, false)
			_draw_additive_vfx_frame_smooth(canvas, sheet, exact_cell, pos + Vector2(float(face) * off * 0.42, 2.0 * _s), csz * minf(1.10, rift_scale * 0.92), face, ang + 0.05 * float(face), Color(c_primary.r, c_primary.g, c_primary.b, 0.32 * fade), start, max_c, false)
		# Layer 3: Razor-sharp 60fps procedural incandescent blade-crescent accent
		_draw_swing_crescent_ribbon(canvas, pos, sz * (1.0 if is_tri_qi else 0.86), face, ang, t, fade, stage_idx, c_primary, c_secondary, c_tertiary)
		# Layer 4: Escalating storm ring for lg3.j3..j6 or high-stage finishers
		var storm_tier := int(preset.get("storm_tier", 0))
		if storm_tier >= 1:
			var ring_base: Vector2 = preset.get("storm_size", Vector2(240.0, 200.0))
			var ring_grow := lerpf(0.74, 1.24 + float(storm_tier) * 0.06, clampf(t * 1.25, 0.0, 1.0))
			var ring_sz := ring_base * _s * ring_grow
			var ring_exact := 2.0 + t * 6.5
			var ring_pos := pos + Vector2(float(face) * (16.0 + float(storm_tier) * 6.0) * _s, 0.0)
			var ring_alpha := (0.48 + float(storm_tier) * 0.10) * (1.0 - smoothstep(0.45, 1.0, t))
			_draw_additive_vfx_frame_smooth(canvas, VFX_LG3_SANQI, ring_exact, ring_pos, ring_sz, face, ang * 0.5, Color(c_secondary.r, c_secondary.g, c_secondary.b, ring_alpha), 2, 8, false)
			if storm_tier >= 3:
				_draw_additive_vfx_frame_smooth(canvas, VFX_LG3_SANQI, ring_exact + 0.8, ring_pos + Vector2(float(face) * 10.0 * _s, -4.0 * _s), ring_sz * 1.12, face, -ang * 0.4, Color(c_tertiary.r, c_tertiary.g, c_tertiary.b, ring_alpha * 0.72), 2, 9, false)
		return

	if a >= 1 and a <= 5:
		_draw_vfx_frame_smooth(canvas, str(w["sheet"]), maxf(float(start), exact_cell - 0.8), pos - Vector2(float(face) * 18.0 * _s, 0.0), sz * 0.94, face, ang, Color(glow_c.r, glow_c.g, glow_c.b, 0.36 * fade), 0.0, Color.WHITE, start, max_c, false)
	_draw_vfx_frame_smooth(canvas, str(w["sheet"]), exact_cell, pos, sz, face, ang, Color(1, 1, 1, fade), glow_pw, glow_c, start, max_c, false)

func _draw_crater(canvas: CanvasItem, cr: Dictionary) -> void:
	var age := int(cr["age"])
	var life := maxi(1, int(cr["life"]))
	var t := clampf(float(age) / float(life), 0.0, 1.0)
	var fade := 1.0 - smoothstep(0.52, 1.0, t)
	if fade <= 0.01:
		return
	var start := int(cr["start"])
	var count := maxi(1, int(cr["count"]))
	var cell := start + clampi(int(floor(minf(1.0, t * 1.4) * float(count))), 0, count - 1)
	var pos := _w(cr["p"])
	var sz: Vector2 = (cr["size"] as Vector2) * _s * (lerpf(0.76, 1.18, t) if start == 0 else 1.0)
	var tint: Color = cr["tint"]
	var glow_pw := float(cr["glow"]) * (1.0 - smoothstep(0.0, 0.48, t)) * fade
	_draw_vfx_frame(canvas, VFX_CRATERS, cell, pos, sz, int(cr["face"]), 0.0, Color(tint.r, tint.g, tint.b, fade), glow_pw, tint)

func _draw_burst(canvas: CanvasItem, b: Dictionary) -> void:
	var a := int(b["age"])
	var life := maxi(1, int(b["life"]))
	var lvl := int(b["level"])
	var face := int(b["face"])
	var pal: Dictionary = b["pal"]
	var pos := _w(b["p"])
	var guard := _flag(b["guard"], false)
	var parry := _flag(b["parry"], false)
	var slot_str := str(b.get("slot", ""))
	var is_cross_finisher := bool(b.get("cross_finisher", false))
	var canvas_glow := bool(b.get("behind_fighters", false))
	var ice_wall := int(b.get("ice_wall_side", 0))

	if a <= life:
		var t := clampf(float(a) / float(life), 0.0, 1.0)
		var fade := 1.0 - smoothstep(0.52, 1.0, t)
		if ice_wall != 0:
			# Keep the contact flare on the hit point and send the shock cone into the stage.
			var first := 0 if lvl <= 1 else 4
			_draw_vfx_frame_smooth(canvas, VFX_HITSPARKS, float(first) + t * 3.0, pos,
				Vector2.ONE * 120.0 * _s, face, 0.0, Color(1, 1, 1, 0.78 * fade),
				0.25 * fade, pal["glow"], first, first + 3, false, true)
			_draw_impact_shock_cone(canvas, pos, -ice_wall, t, fade * 0.64, 0.84, pal)
		elif parry:
			var psheet := VFX_LG_NINE_DRAG if _flag(b["lg_parry"], false) else VFX_FY_RIVER
			var pcell := 5.0 + t * 3.0
			var pglow := Color("#FFC83B") if _flag(b["lg_parry"], false) else Color("#2B9CFF")
			_draw_vfx_frame_smooth(canvas, psheet, pcell, pos, Vector2(280.0, 280.0) * _s, face, 0.0, Color(1, 1, 1, fade), 0.94 * fade, pglow, 5, 8, false)
			_draw_vfx_frame_smooth(canvas, VFX_HITSPARKS, 8.0 + t * 3.0, pos, Vector2(210.0, 210.0) * _s, face, 0.0, Color(1, 1, 1, fade), 0.80 * fade, Color("#FFFDF0"), 8, 11, false)
		elif float(b["normal_size"]) > 0.0:
			var first := 8 if guard else (4 if slot_str == "砍6" else 0)
			var exact_c := float(first) + t * 3.0
			var glow: Color = Color("#66CCFF") if guard else pal["glow"]
			var span := Vector2.ONE * float(b["normal_size"]) * _s
			_draw_vfx_frame_smooth(canvas, VFX_HITSPARKS, exact_c, pos, span, face, 0.0, Color(1, 1, 1, fade), 0.84 * fade, glow, first, first + 3, false)
			if not guard:
				var st_idx := int(NORMAL_SLOT_INDEX.get(slot_str, 2))
				_draw_impact_shock_cone(canvas, pos, face, t, fade, 0.72 + float(st_idx) * 0.14, pal)
		elif guard:
			var gcell := 8.0 + t * 3.0
			_draw_vfx_frame_smooth(canvas, VFX_HITSPARKS, gcell, pos, Vector2(182.0, 182.0) * _s, face, 0.0, Color(1, 1, 1, fade), 0.68 * fade, Color("#66CCFF"), 8, 11, false)
		elif lvl <= 1:
			var scell := t * 3.0
			var sang := float(b["rot"])
			var sspan := Vector2(168.0 + lvl * 24.0, 168.0 + lvl * 24.0) * _s
			_draw_vfx_frame_smooth(canvas, VFX_HITSPARKS, scell, pos, sspan, face, sang, Color(1, 1, 1, fade), 0.82 * fade, pal["glow"], 0, 3, false, canvas_glow)
			_draw_impact_shock_cone(canvas, pos, face, t, fade, 0.90 + float(lvl) * 0.16, pal)
		else:
			var hcell := 4.0 + t * 3.0
			var hspan := Vector2(228.0 + lvl * 28.0, 228.0 + lvl * 28.0) * _s
			_draw_vfx_frame_smooth(canvas, VFX_HITSPARKS, hcell, pos, hspan, face, float(b["rot"]) * 0.35, Color(1, 1, 1, fade), 0.96 * fade, pal["core"], 4, 7, false, canvas_glow)
			_draw_impact_shock_cone(canvas, pos, face, t, fade, 1.10 + float(lvl) * 0.18, pal)
		# Finisher Cross Sky-Split Slash (终结技十字裂空斩)
		if is_cross_finisher and not guard and not parry and ice_wall == 0:
			_draw_cross_sky_split(canvas, pos, face, t, fade, pal)

	var ta := float(a - int(b["delay"])) / float(maxi(1, int(b["after_life"])))
	if int(b["after_life"]) > 0 and ta >= 0.0 and ta < 1.0 and (lvl >= 2 or guard or parry):
		var acell := ta * 5.0
		var afade := (1.0 - smoothstep(0.45, 1.0, ta)) * 0.72
		_draw_vfx_frame_smooth(canvas, VFX_CRATERS, acell, pos, Vector2(172.0 + lvl * 18.0, 120.0 + lvl * 12.0) * _s, face, 0.0, Color(1, 1, 1, afade), 0.0, Color.WHITE, 0, 5, false)

func _draw_particles(canvas: CanvasItem, layer: int) -> void:
	for q in _parts:
		if int(q.layer) != layer:
			continue
		var t := float(q.age) / float(maxi(1, int(q.life)))
		var p := _w(q.p)
		var sz := maxf(_pix, roundf(float(q.size) * _s / _pix) * _pix)
		var col: Color = q.col
		var kind := int(q.kind)
		if kind == K_DUST:
			_draw_vfx_frame(canvas, VFX_CRATERS, clampi(int(t * 6.0), 0, 5), p, Vector2(sz * 4.2, sz * 2.6), 1, 0.0, Color(col, 0.52 * (1.0 - t)), 0.0, Color.WHITE)
			continue
		var spark := kind == K_SPARK
		var velocity: Vector2 = q.v
		var angle := velocity.angle() if spark else 0.0
		var size := Vector2(sz * 3.4, sz * 1.2) if spark else Vector2.ONE * sz * 1.5
		var stamp := _SPARK_STAMP if spark else _EMBER_STAMP
		var alpha := col.a * (1.0 - smoothstep(0.25, 1.0, t))
		canvas.draw_set_transform(_snap(p), angle, Vector2.ONE)
		canvas.draw_texture_rect(stamp, Rect2(-size * 0.5, size), false, Color(col, alpha))
		canvas.draw_set_transform(Vector2.ZERO)

# ───────────────────────────── Dual-Pass Bitmap Frame Renderer ─────────────────────────────

func _draw_vfx_frame(canvas: CanvasItem, id: String, cell: int, pos: Vector2, size: Vector2, face: int = 1, angle: float = 0.0, tint: Color = Color.WHITE, glow_power: float = 0.0, glow_col: Color = Color.WHITE, canvas_glow := false) -> void:
	if tint.a <= 0.01 or size.x <= 1.0 or size.y <= 1.0:
		return
	var frames := _frames(id)
	if frames.is_empty():
		return
	var idx := clampi(cell, 0, frames.size() - 1)
	var tex: Texture2D = frames[idx]
	if tex == null:
		return
	var fsign := -1.0 if face < 0 else 1.0
	var p := pos.round()

	# Pass 1: Base cel-shaded bitmap (`MIX` pass)
	canvas.draw_set_transform(p, angle, Vector2(fsign, 1.0))
	canvas.draw_texture_rect(tex, Rect2(-size * 0.5, size), false, tint)
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# Pass 2: High-energy `BLEND_MODE_ADD` glow pass (`draw_glow_frame` / `draw_glow` with `bvn_vfx_glow.gdshader`)
	if glow_power > 0.02:
		var ga := clampf(glow_power * tint.a, 0.0, 1.0)
		var gtint := Color(glow_col.r, glow_col.g, glow_col.b, ga)
		var glow_size := size * 1.05
		if _has_glow_fn and not canvas_glow:
			var called_atlas := _invoke_glow(id, idx, tex, p, glow_size, -1 if face < 0 else 1, angle, gtint)
			if called_atlas and not _has_external_atlas(id):
				canvas.draw_set_transform(p, angle, Vector2(fsign, 1.0))
				canvas.draw_texture_rect(tex, Rect2(-glow_size * 0.5, glow_size), false, Color(glow_col.lightened(0.35), ga * 0.26))
				canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		else:
			canvas.draw_set_transform(p, angle, Vector2(fsign, 1.0))
			canvas.draw_texture_rect(tex, Rect2(-glow_size * 0.5, glow_size), false, Color(glow_col.lightened(0.35), ga * 0.28))
			canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

## 60fps Sub-Frame Cross-Blend Renderer (`frac = fmod(exact_cell, 1.0)` + `BLEND_MODE_ADD` optical-flow morph)
func _draw_vfx_frame_smooth(canvas: CanvasItem, id: String, exact_cell: float, pos: Vector2, size: Vector2, face: int = 1, angle: float = 0.0, tint: Color = Color.WHITE, glow_power: float = 0.0, glow_col: Color = Color.WHITE, min_cell: int = 0, max_cell: int = -1, loop: bool = false, canvas_glow := false) -> void:
	if tint.a <= 0.01 or size.x <= 1.0 or size.y <= 1.0:
		return
	var frames := _frames(id)
	if frames.is_empty():
		return
	var hi := (frames.size() - 1) if max_cell < 0 else mini(max_cell, frames.size() - 1)
	var lo := clampi(min_cell, 0, hi)
	var span_len := maxi(1, hi - lo + 1)
	var c0 := lo
	var c1 := lo
	var frac := 0.0
	if span_len > 1:
		var rel := exact_cell - float(lo)
		if loop:
			rel = fposmod(rel, float(span_len))
			var base_i := int(floor(rel))
			c0 = lo + (base_i % span_len)
			c1 = lo + ((base_i + 1) % span_len)
			frac = rel - floor(rel)
		else:
			rel = clampf(rel, 0.0, float(span_len - 1))
			var base_i2 := int(floor(rel))
			c0 = lo + base_i2
			c1 = mini(hi, c0 + 1)
			frac = rel - floor(rel)
	var w0 := 1.0 - frac * 0.44
	_draw_vfx_frame(canvas, id, c0, pos, size, face, angle, Color(tint.r, tint.g, tint.b, tint.a * w0), glow_power * (1.0 - frac * 0.48), glow_col, canvas_glow)
	if c1 != c0 and frac > 0.04:
		var smooth_f := smoothstep(0.0, 1.0, frac)
		_draw_vfx_frame(canvas, id, c1, pos, size, face, angle, Color(tint.r, tint.g, tint.b, tint.a * smooth_f * 0.86), glow_power * smooth_f * 0.65, glow_col, canvas_glow)
		# Luminous additive cross-blend bridge during mid-transition for silky 60fps flow
		var bridge := sin(frac * PI) * 0.34 * tint.a
		if bridge > 0.02:
			var bcol := glow_col.lightened(0.24)
			var bridge_tint := Color(bcol.r, bcol.g, bcol.b, bridge)
			# Keep the bridge in the same pass so child glow sprites cannot cross the fighters.
			if canvas_glow:
				_draw_vfx_frame(canvas, id, c1, pos, size * 1.02, face, angle, bridge_tint)
			else:
				_draw_additive_vfx_frame(canvas, id, c1, pos, size * 1.02, face, angle, bridge_tint)

func _draw_additive_vfx_frame_smooth(canvas: CanvasItem, id: String, exact_cell: float, pos: Vector2, size: Vector2, face: int, angle: float, tint: Color, min_cell: int = 0, max_cell: int = -1, loop: bool = false) -> void:
	if tint.a <= 0.01 or size.x <= 1.0 or size.y <= 1.0:
		return
	var frames := _frames(id)
	if frames.is_empty():
		return
	var hi := (frames.size() - 1) if max_cell < 0 else mini(max_cell, frames.size() - 1)
	var lo := clampi(min_cell, 0, hi)
	var span_len := maxi(1, hi - lo + 1)
	var c0 := lo
	var c1 := lo
	var frac := 0.0
	if span_len > 1:
		var rel := exact_cell - float(lo)
		if loop:
			rel = fposmod(rel, float(span_len))
			var base_i := int(floor(rel))
			c0 = lo + (base_i % span_len)
			c1 = lo + ((base_i + 1) % span_len)
			frac = rel - floor(rel)
		else:
			rel = clampf(rel, 0.0, float(span_len - 1))
			var base_i2 := int(floor(rel))
			c0 = lo + base_i2
			c1 = mini(hi, c0 + 1)
			frac = rel - floor(rel)
	_draw_additive_vfx_frame(canvas, id, c0, pos, size, face, angle, Color(tint.r, tint.g, tint.b, tint.a * (1.0 - frac * 0.62)))
	if c1 != c0 and frac > 0.04:
		_draw_additive_vfx_frame(canvas, id, c1, pos, size, face, angle, Color(tint.r, tint.g, tint.b, tint.a * (0.28 + frac * 0.72)))

# ───────────────────────────── Stage 9 Fluid Ribbon, Slash, Impact & Guard Shield Painters ─────────────────────────────

func _draw_shot_ribbon(canvas: CanvasItem, shot: Dictionary, wpos: Vector2, dir: Vector2, face: int, half_w: float, c_outer: Color, c_mid: Color, c_core: Color, alpha: float, intensity: float) -> void:
	if alpha <= 0.02 or half_w <= 2.0:
		return
	var spine: Array[Vector2] = []
	var raw_trail = shot.get("trail", [])
	if raw_trail is Array:
		for pt in raw_trail:
			if pt is Vector2:
				spine.append(_w(pt))
	var head_scr := _w(wpos)
	if spine.is_empty() or spine[-1].distance_to(head_scr) > 2.0:
		spine.append(head_scr)
	if spine.size() < 4:
		spine.clear()
		var seg_len := maxf(24.0, half_w * 0.58)
		for k in range(5, -1, -1):
			spine.append(head_scr - dir * (float(k) * seg_len))
	var n := spine.size()
	if n < 2:
		return
	var age_f := float(int(shot.get("age", 0)))
	# Draw 3 layered tapered fluid ribbons (outer envelope -> mid luminous band -> incandescent core)
	var layers := [
		[1.00, c_outer, 0.34 * intensity * alpha],
		[0.62, c_mid, 0.58 * intensity * alpha],
		[0.24, c_core, 0.82 * intensity * alpha],
	]
	for layer_cfg in layers:
		var w_mul := float(layer_cfg[0])
		var lcol: Color = layer_cfg[1]
		var lalpha := float(layer_cfg[2])
		var upper: Array[Vector2] = []
		var lower: Array[Vector2] = []
		var u_cols: Array[Color] = []
		var l_cols: Array[Color] = []
		for i in n:
			var u := float(i) / float(n - 1)
			var tan_v: Vector2
			if i == 0:
				tan_v = spine[1] - spine[0]
			elif i == n - 1:
				tan_v = spine[n - 1] - spine[n - 2]
			else:
				tan_v = spine[i + 1] - spine[i - 1]
			if tan_v.length_squared() < 0.001:
				tan_v = Vector2(float(face), 0.0)
			else:
				tan_v = tan_v.normalized()
			var nrm := Vector2(-tan_v.y, tan_v.x)
			var wave_off := sin(u * 6.5 - age_f * 0.52) * half_w * 0.10 * (1.0 - u)
			var taper := pow(u, 0.72) * (1.0 - maxf(0.0, (u - 0.86) / 0.14) * 0.25)
			var hw := maxf(1.5, half_w * w_mul * taper)
			var center := spine[i] + nrm * wave_off
			upper.append(center + nrm * hw)
			lower.append(center - nrm * hw)
			var c_pt := Color(lcol.r, lcol.g, lcol.b, lalpha * pow(u, 1.15))
			u_cols.append(c_pt)
			l_cols.append(c_pt)
		for i in range(n - 1):
			var p0: Vector2 = upper[i]
			var p1: Vector2 = upper[i + 1]
			var p2: Vector2 = lower[i + 1]
			var p3: Vector2 = lower[i]
			# Draw two simple non-degenerate triangles to prevent bowtie triangulation errors on turning projectiles
			if absf((p1 - p0).cross(p2 - p0)) > 0.5:
				canvas.draw_polygon(PackedVector2Array([p0, p1, p2]), PackedColorArray([u_cols[i], u_cols[i + 1], l_cols[i + 1]]))
			if absf((p2 - p0).cross(p3 - p0)) > 0.5:
				canvas.draw_polygon(PackedVector2Array([p0, p2, p3]), PackedColorArray([u_cols[i], l_cols[i + 1], l_cols[i]]))

func _draw_wave_ground_foam(canvas: CanvasItem, gnd: Vector2, face: int, span: Vector2, c_mid: Color, c_core: Color, age: int, alpha: float) -> void:
	var f := float(face)
	var base_w := span.x * 0.68
	var plow := gnd + Vector2(f * span.x * 0.14, -4.0 * _s)
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	for i in 8:
		var u := float(i) / 7.0
		var x := plow.x - f * base_w * u
		var lift := (1.0 - u) * (20.0 + sin(float(age) * 0.7 + u * 7.0) * 6.0) * _s
		pts.append(Vector2(x, plow.y - lift))
		cols.append(Color(c_core.r, c_core.g, c_core.b, (1.0 - u) * 0.72 * alpha))
	if pts.size() >= 2:
		canvas.draw_polyline(pts, Color(c_mid.r, c_mid.g, c_mid.b, 0.70 * alpha), maxf(2.0, 5.0 * _s), true)
		canvas.draw_polyline(pts, Color(c_core.r, c_core.g, c_core.b, 0.85 * alpha), maxf(1.2, 2.2 * _s), true)

func _draw_wave_crescent_edge(canvas: CanvasItem, pos: Vector2, gnd: Vector2, face: int, span: Vector2, c_mid: Color, c_core: Color, age: int, stage: int, alpha: float) -> void:
	var f := float(face)
	var rx := span.x * 0.42
	var ry := span.y * 0.48
	var cx := pos.x + f * span.x * 0.06
	var cy := pos.y
	var segs := 14
	var outer_pts: Array[Vector2] = []
	var inner_pts: Array[Vector2] = []
	var thick := (12.0 + float(stage) * 3.5) * _s * (1.0 + sin(float(age) * 0.65) * 0.14)
	for i in range(segs + 1):
		var u := float(i) / float(segs)
		var ang := lerpf(-1.28, 1.24, u)
		var tip_taper := sin(u * PI)
		var ox := cx + f * cos(ang) * rx
		var oy := minf(gnd.y - 2.0 * _s, cy + sin(ang) * ry)
		var ix := ox - f * thick * tip_taper
		var iy := oy + sin(ang) * thick * 0.18 * tip_taper
		outer_pts.append(Vector2(ox, oy))
		inner_pts.append(Vector2(ix, iy))
	for i in segs:
		var u0 := float(i) / float(segs)
		var u1 := float(i + 1) / float(segs)
		var a0 := sin(u0 * PI) * alpha
		var a1 := sin(u1 * PI) * alpha
		var p0: Vector2 = outer_pts[i]
		var p1: Vector2 = outer_pts[i + 1]
		var p2: Vector2 = inner_pts[i + 1]
		var p3: Vector2 = inner_pts[i]
		var c0 := Color(c_core.r, c_core.g, c_core.b, 0.96 * a0)
		var c1 := Color(c_core.r, c_core.g, c_core.b, 0.96 * a1)
		var c2 := Color(c_mid.r, c_mid.g, c_mid.b, 0.56 * a1)
		var c3 := Color(c_mid.r, c_mid.g, c_mid.b, 0.56 * a0)
		if absf((p1 - p0).cross(p2 - p0)) > 0.5:
			canvas.draw_polygon(PackedVector2Array([p0, p1, p2]), PackedColorArray([c0, c1, c2]))
		if absf((p2 - p0).cross(p3 - p0)) > 0.5:
			canvas.draw_polygon(PackedVector2Array([p0, p2, p3]), PackedColorArray([c0, c2, c3]))
	# Tapered 4-point diamond star glint at crest apex
	var crest := outer_pts[3]
	var glint_r := (14.0 + float(stage) * 4.5) * _s * (0.86 + 0.24 * absf(sin(float(age) * 0.72)))
	var w_core := maxf(2.0, glint_r * 0.20)
	var h_diamond := PackedVector2Array([
		crest - Vector2(glint_r * 1.15, 0.0),
		crest - Vector2(0.0, w_core),
		crest + Vector2(glint_r * 1.15, 0.0),
		crest + Vector2(0.0, w_core),
	])
	canvas.draw_polygon(h_diamond, PackedColorArray([
		Color(c_mid.r, c_mid.g, c_mid.b, 0.0),
		Color(c_core.r, c_core.g, c_core.b, 0.94 * alpha),
		Color(c_mid.r, c_mid.g, c_mid.b, 0.0),
		Color(c_core.r, c_core.g, c_core.b, 0.94 * alpha),
	]))
	var v_diamond := PackedVector2Array([
		crest - Vector2(0.0, glint_r * 0.85),
		crest + Vector2(w_core * 0.85, 0.0),
		crest + Vector2(0.0, glint_r * 0.85),
		crest - Vector2(w_core * 0.85, 0.0),
	])
	canvas.draw_polygon(v_diamond, PackedColorArray([
		Color(c_mid.r, c_mid.g, c_mid.b, 0.0),
		Color(c_core.r, c_core.g, c_core.b, 0.90 * alpha),
		Color(c_mid.r, c_mid.g, c_mid.b, 0.0),
		Color(c_core.r, c_core.g, c_core.b, 0.90 * alpha),
	]))

func _draw_swing_crescent_ribbon(canvas: CanvasItem, pos: Vector2, sz: Vector2, face: int, ang: float, t: float, fade: float, stage_idx: int, c_pri: Color, c_sec: Color, c_core: Color) -> void:
	var vis := sin(clampf(t, 0.0, 1.0) * PI) * fade
	if vis <= 0.05:
		return
	var f := float(face)
	var rx := sz.x * 0.40
	var ry := sz.y * 0.36
	var sweep_span := lerpf(1.65, 2.35, clampf(float(stage_idx - 1) / 5.0, 0.0, 1.0))
	var head_ang := lerpf(-sweep_span * 0.52, sweep_span * 0.54, clampf(t * 1.18, 0.0, 1.0))
	var tail_ang := head_ang - sweep_span * lerpf(0.75, 0.35, t)
	var thick := (7.0 + float(stage_idx) * 2.1) * _s
	var segs := 10
	var outer: Array[Vector2] = []
	var inner: Array[Vector2] = []
	for i in range(segs + 1):
		var u := float(i) / float(segs)
		var a := lerpf(tail_ang, head_ang, u)
		var local_o := Vector2(cos(a) * rx, sin(a) * ry).rotated(ang)
		var local_i := Vector2(cos(a) * maxf(4.0, rx - thick * sin(u * PI)), sin(a) * maxf(4.0, ry - thick * sin(u * PI))).rotated(ang)
		outer.append(pos + Vector2(local_o.x * f, local_o.y))
		inner.append(pos + Vector2(local_i.x * f, local_i.y))
	for i in segs:
		var u0 := float(i) / float(segs)
		var u1 := float(i + 1) / float(segs)
		var w0 := pow(u0, 0.85) * vis
		var w1 := pow(u1, 0.85) * vis
		var quad := PackedVector2Array([outer[i], outer[i + 1], inner[i + 1], inner[i]])
		var qcols := PackedColorArray([
			Color(c_core.r, c_core.g, c_core.b, 0.88 * w0),
			Color(c_core.r, c_core.g, c_core.b, 0.88 * w1),
			Color(c_pri.r, c_pri.g, c_pri.b, 0.42 * w1),
			Color(c_sec.r, c_sec.g, c_sec.b, 0.28 * w0),
		])
		canvas.draw_polygon(quad, qcols)

func _draw_impact_shock_cone(canvas: CanvasItem, pos: Vector2, face: int, t: float, fade: float, power: float, pal: Dictionary) -> void:
	if fade <= 0.03:
		return
	var f := float(face)
	var grow := clampf(t * 2.2 + 0.25, 0.25, 1.35)
	var cone_len := (66.0 + 38.0 * grow) * power * _s
	var cone_w := (20.0 + 18.0 * grow) * power * _s * (1.0 - t * 0.35)
	var c_glow: Color = pal["glow"]
	var c_core: Color = pal["core"]
	var tip := pos - Vector2(f * 8.0 * _s, 0.0)
	var far_u := pos + Vector2(f * cone_len, -cone_w)
	var far_d := pos + Vector2(f * cone_len, cone_w)
	var outer_poly := PackedVector2Array([tip, far_u, pos + Vector2(f * cone_len * 0.72, 0.0), far_d])
	var outer_cols := PackedColorArray([
		Color(c_core.r, c_core.g, c_core.b, 0.78 * fade),
		Color(c_glow.r, c_glow.g, c_glow.b, 0.0),
		Color(c_glow.r, c_glow.g, c_glow.b, 0.36 * fade),
		Color(c_glow.r, c_glow.g, c_glow.b, 0.0),
	])
	canvas.draw_polygon(outer_poly, outer_cols)
	var core_poly := PackedVector2Array([tip, pos + Vector2(f * cone_len * 0.72, -cone_w * 0.42), pos + Vector2(f * cone_len * 0.92, 0.0), pos + Vector2(f * cone_len * 0.72, cone_w * 0.42)])
	var core_cols := PackedColorArray([
		Color(c_core.r, c_core.g, c_core.b, 0.92 * fade),
		Color(c_core.r, c_core.g, c_core.b, 0.14 * fade),
		Color(c_glow.r, c_glow.g, c_glow.b, 0.0),
		Color(c_core.r, c_core.g, c_core.b, 0.14 * fade),
	])
	canvas.draw_polygon(core_poly, core_cols)

func _draw_cross_sky_split(canvas: CanvasItem, pos: Vector2, face: int, t: float, fade: float, pal: Dictionary) -> void:
	if fade <= 0.03:
		return
	var expand := lerpf(0.45, 1.38, 1.0 - pow(1.0 - clampf(t * 1.4, 0.0, 1.0), 2.4))
	var c_glow: Color = pal["glow"]
	var c_mid: Color = pal["mid"]
	var c_core: Color = pal["core"]
	var angles := [-0.56 * float(face), 0.78 * float(face)]
	for idx in angles.size():
		var ang := float(angles[idx])
		var len_arm := (156.0 if idx == 0 else 128.0) * expand * _s
		var thick := (12.0 if idx == 0 else 9.0) * (1.0 - t * 0.58) * _s
		var d := Vector2.from_angle(ang)
		var n := Vector2(-d.y, d.x)
		var p0 := pos - d * len_arm
		var p1 := pos + d * len_arm
		var outer := PackedVector2Array([p0, pos + n * thick, p1, pos - n * thick])
		var ocol: Color = c_glow if idx == 0 else c_mid
		canvas.draw_polygon(outer, PackedColorArray([
			Color(ocol.r, ocol.g, ocol.b, 0.0),
			Color(ocol.r, ocol.g, ocol.b, 0.82 * fade),
			Color(ocol.r, ocol.g, ocol.b, 0.0),
			Color(ocol.r, ocol.g, ocol.b, 0.82 * fade),
		]))
		var inner := PackedVector2Array([pos - d * len_arm * 0.82, pos + n * thick * 0.42, pos + d * len_arm * 0.82, pos - n * thick * 0.42])
		canvas.draw_polygon(inner, PackedColorArray([
			Color(c_core.r, c_core.g, c_core.b, 0.0),
			Color(c_core.r, c_core.g, c_core.b, 0.96 * fade),
			Color(c_core.r, c_core.g, c_core.b, 0.0),
			Color(c_core.r, c_core.g, c_core.b, 0.96 * fade),
		]))

func _spawn_skid_dust(pos: Vector2, face: int, seed: int, strength: float, col: Color) -> void:
	var f := float(face)
	for i in 5:
		var v := Vector2(f * (2.6 + _h(seed, i + 11) * 3.8) * strength, -0.55 - _h(seed, i + 17) * 0.95)
		_emit(Vector2(pos.x + f * float(i) * 8.0, -2.0), v, 15 + int(_h(seed, i + 23) * 7.0), (5.5 + _h(seed, i + 29) * 3.5) * minf(strength, 1.5), col, K_DUST, 0, 0.02, 0.91)

# ───────────────────────────── S-Key True Guard Shield & Shatter Painters ─────────────────────────────

func _fighter_guard_ratio(fighter) -> float:
	if fighter == null:
		return 1.0
	var gm := 100.0
	var gmax := 100.0
	if "guard_meter" in fighter:
		gm = float(fighter.get("guard_meter"))
	if "guard_meter_max" in fighter:
		gmax = float(fighter.get("guard_meter_max"))
	if gmax <= 0.001:
		gmax = 100.0
	return clampf(gm / gmax, 0.0, 1.0)

func defense_style(profile: String) -> Dictionary:
	if not _defense_cache.has(profile):
		var manifest = FighterRegistryScript.shared().get_manifest_for_profile(profile)
		_defense_cache[profile] = manifest.get_vfx_config(profile) if manifest != null else {}
	return _defense_cache[profile]

func _draw_guard_shields(canvas: CanvasItem, front: bool) -> void:
	if _mask_mode:
		return
	for idx in _fighters.size():
		var fighter = _fighters[idx]
		if fighter == null or not ("action" in fighter) or str(fighter.action) not in ["防御", "防御恢复"]:
			continue
		var config := defense_style(str(fighter.profile_id) if "profile_id" in fighter else "")
		var style := str(config.get("guard_style", "ink_guard"))
		var center := _w(Vector2(float(fighter.x), float(fighter.y) - 65.0))
		var opacity := 0.66 if str(fighter.action) == "防御恢复" else 1.0
		var pulse := float(_guard_pulse.get(idx, 0.0))
		var ward_atlas := ""
		if style == "frost":
			ward_atlas = "stage5c/E-vfx-bnb-frost-mirror"
		elif style == "baixiang":
			ward_atlas = "stage5c/E-vfx-bnb2-baixiang-serpent"
		if not ward_atlas.is_empty() and _atlases.has(ward_atlas):
			if front:
				var face: int = fighter.face
				var position := center + Vector2(12.0 * face, -8.0) * _s
				var cell := 3
				_draw_vfx_frame(canvas, ward_atlas, cell, position, Vector2(230, 228) * _s * (1.0 + pulse * 0.08),
					face, 0.0, Color(1, 1, 1, opacity * lerpf(0.42, 0.88, _fighter_guard_ratio(fighter))))
			continue
		DefenseFX.guard(canvas, center, _s * (1.0 + pulse * 0.08), int(fighter.face), _current_tick, front, style, DefenseFX.colors(config, style == "dragon_qi_barrier"), opacity, _fighter_guard_ratio(fighter))

func _draw_guard_impacts(canvas: CanvasItem) -> void:
	for impact in _guard_impacts:
		var t := float(impact["age"]) / maxi(1, int(impact["life"]))
		var cols: Array[Color] = [impact["outer"], impact["outer"], impact["rim"], impact["core"]]
		DefenseFX.splinters(canvas, _w(impact["p"]), _s, int(impact["face"]), t, cols, bool(impact.get("is_projectile", false)))

func _draw_guard_shatters(canvas: CanvasItem) -> void:
	for sh in _guard_shatters:
		var age := int(sh["age"])
		var life := maxi(1, int(sh["life"]))
		var t := clampf(float(age) / float(life), 0.0, 1.0)
		var fade := 1.0 - smoothstep(0.45, 1.0, t)
		if fade <= 0.02:
			continue
		var pos := _w(sh["p"])
		var sz := float(sh["size"]) * _s * (1.0 - t * 0.25)
		var outer: Color = sh["col"]
		var rim: Color = sh["rim"]
		var unit := maxf(_pix, roundf(sz / _pix) * _pix)
		var size := Vector2(unit * 1.5, unit)
		canvas.draw_set_transform(_snap(pos), snappedf(float(sh["rot"]), PI * 0.25), Vector2.ONE)
		canvas.draw_texture_rect(_EMBER_STAMP, Rect2(-size * 0.5, size), false, Color(outer, 0.9 * fade))
		canvas.draw_texture_rect(_EMBER_STAMP, Rect2(-size * 0.37, size * 0.46), false, Color(rim, 0.86 * fade))
		canvas.draw_set_transform(Vector2.ZERO)

# ───────────────────────────── Heavy-Swing & Rush Motion Ghosts (Separate from _shunpo_ghosts!) ─────────────────────────────

func _sample_motion_ghosts() -> void:
	if _mask_mode or not _has_actor_pose_fn or _fighters.is_empty():
		return
	if _current_tick == _last_ghost_tick:
		return
	_last_ghost_tick = _current_tick
	for idx in _fighters.size():
		var f = _fighters[idx]
		if f == null:
			continue
		var sample = _actor_pose_fn.call(f)
		if not (sample is Dictionary):
			continue
		if not bool((sample as Dictionary).get("motion_ghost", false)):
			continue
		if not ((sample as Dictionary).get("texture", null) is Texture2D):
			continue
		# Sample every 2 ticks and cap to 3 ghosts per fighter for clean 2~3 frame trails
		if (_current_tick + idx) % 2 != 0:
			continue
		var per_side := 0
		for mg in _motion_ghosts:
			if int(mg["side"]) == idx:
				per_side += 1
		if per_side >= 3:
			for k in _motion_ghosts.size():
				if int(_motion_ghosts[k]["side"]) == idx:
					_motion_ghosts.remove_at(k)
					break
		if _motion_ghosts.size() >= MAX_MOTION_GHOSTS:
			_motion_ghosts.pop_front()
		var prof := str(f.profile.id) if ("profile" in f and f.profile != null and "id" in f.profile) else ""
		var pal := _resolve_palette_for(prof, {})
		var tint: Color = (sample as Dictionary).get("ghost_tint", pal["glow"])
		_motion_ghosts.append({
			"side": idx,
			"sample": sample,
			"p": Vector2(float(f.x), float(f.y)),
			"face": -1 if int(f.face) < 0 else 1,
			"tint": tint,
			"lean_rad": float((sample as Dictionary).get("lean_rad", 0.0)),
			"micro_scale": (sample as Dictionary).get("micro_scale", Vector2.ONE),
			"age": 0,
			"life": 6,
		})

func _draw_motion_ghosts(canvas: CanvasItem) -> void:
	for mg in _motion_ghosts:
		var sample: Dictionary = mg["sample"]
		var tex: Texture2D = sample.get("texture", null)
		if tex == null:
			continue
		var age := int(mg["age"])
		var life := maxi(1, int(mg["life"]))
		var fade := (1.0 - float(age) / float(life)) * 0.40
		if fade <= 0.02:
			continue
		var face := float(mg["face"])
		var ms: Vector2 = mg.get("micro_scale", Vector2.ONE)
		var scale := float(sample.get("render_scale", 1.0)) * _s
		var foot := _w(mg["p"]) + Vector2(0.0, float(sample.get("stride_bob", 0.0)) * _s)
		var lean_ang := (float(sample.get("lean", 0.0)) + float(mg.get("lean_rad", 0.0))) * face
		var tint: Color = mg["tint"]
		canvas.draw_set_transform(foot.round(), lean_ang, Vector2(face * ms.x, ms.y))
		canvas.draw_texture_rect(tex, Rect2(-sample.foot * scale, tex.get_size() * scale), false, Color(tint.r, tint.g, tint.b, fade))
		canvas.draw_set_transform(Vector2.ZERO)

# ───────────────────────────── Universal Data-Driven FighterManifest Palette & Reach Resolver ─────────────────────────────

func _parse_color_safe(val, fallback: Color) -> Color:
	if val is Color:
		return val
	if val is String and not (val as String).is_empty():
		return Color.from_string(val as String, fallback)
	return fallback

func _resolve_palette_for(profile: String, payload: Dictionary = {}) -> Dictionary:
	var base: Dictionary
	if PALETTES.has(profile):
		base = (PALETTES[profile] as Dictionary).duplicate(true)
	elif profile != "":
		if not _manifest_vfx_cache.has(profile):
			var built: Dictionary = {}
			var registry = FighterRegistryScript.shared()
			var manifest = registry.get_manifest_for_profile(profile) if registry != null else null
			if manifest != null and manifest.has_method("get_vfx_config"):
				var vcfg: Dictionary = manifest.get_vfx_config(profile)
				var sub_pal = vcfg.get("palette", {})
				var src: Dictionary = sub_pal if (sub_pal is Dictionary and not (sub_pal as Dictionary).is_empty()) else vcfg
				if not src.is_empty():
					var c_glow := _parse_color_safe(src.get("glow", src.get("swing", src.get("primary", src.get("tint", "")))), Color("#2EE6FF"))
					var c_mid := _parse_color_safe(src.get("mid", src.get("cast", src.get("secondary", src.get("tint", "")))), c_glow.lerp(Color("#FFD84D"), 0.35))
					var c_accent := _parse_color_safe(src.get("accent", src.get("cinematic", src.get("tertiary", ""))), c_glow.darkened(0.25))
					var c_core := _parse_color_safe(src.get("core", ""), c_glow.lightened(0.75))
					var c_spark := _parse_color_safe(src.get("spark", ""), c_mid.lightened(0.55))
					built = {
						"dark": _parse_color_safe(src.get("dark", ""), OUTLINE_INK),
						"mid": c_mid,
						"glow": c_glow,
						"core": c_core,
						"accent": c_accent,
						"smoke": _parse_color_safe(src.get("smoke", ""), Color("#6A6D76")),
						"spark": c_spark,
					}
			_manifest_vfx_cache[profile] = built
		var cached: Dictionary = _manifest_vfx_cache[profile]
		if not cached.is_empty():
			base = cached.duplicate(true)
		else:
			base = (PALETTES["lg"] if profile.begins_with("lg") else (PALETTES["fy"] if profile.begins_with("fy") else PALETTES["neutral"])).duplicate(true)
	else:
		base = (PALETTES["neutral"] as Dictionary).duplicate(true)

	# Overlay any live payload palette (passed by arena.gd from fighter.profile.vfx_palette)
	var ppal = payload.get("palette", null)
	if ppal is Dictionary and not (ppal as Dictionary).is_empty():
		var pd: Dictionary = ppal
		if pd.has("swing"):
			base["glow"] = _parse_color_safe(pd["swing"], base["glow"])
		if pd.has("tint"):
			base["mid"] = _parse_color_safe(pd["tint"], base["mid"])
		if pd.has("cast"):
			base["accent"] = _parse_color_safe(pd["cast"], base["accent"])
		for k in ["dark", "mid", "glow", "core", "accent", "smoke", "spark"]:
			if pd.has(k):
				base[k] = _parse_color_safe(pd[k], base[k])
	return base

func _resolve_reach_scales(profile: String, payload: Dictionary = {}) -> Vector2:
	if payload.has("normal_reach_scale") or payload.has("normal_height_scale"):
		return Vector2(
			maxf(0.75, float(payload.get("normal_reach_scale", 1.0))),
			maxf(0.75, float(payload.get("normal_height_scale", 1.0)))
		)
	if profile != "" and not _manifest_reach_cache.has(profile):
		var def_v: Vector2 = DEFAULT_REACH_SCALES.get(profile, Vector2.ONE)
		var rx := def_v.x
		var ry := def_v.y
		var registry = FighterRegistryScript.shared()
		var manifest = registry.get_manifest_for_profile(profile) if registry != null else null
		if manifest != null and manifest.has_method("get_transform_config"):
			var tcfg: Dictionary = manifest.get_transform_config(profile)
			if tcfg.has("normal_reach_scale"):
				rx = maxf(0.75, float(tcfg["normal_reach_scale"]))
			if tcfg.has("normal_height_scale"):
				ry = maxf(0.75, float(tcfg["normal_height_scale"]))
		_manifest_reach_cache[profile] = Vector2(rx, ry)
	return _manifest_reach_cache.get(profile, DEFAULT_REACH_SCALES.get(profile, Vector2.ONE))

func _resolve_arc_preset(profile: String, key: String, slot: String, full_key: String, pal: Dictionary, reach: Vector2) -> Dictionary:
	var stage_idx := int(NORMAL_SLOT_INDEX.get(slot, 0))
	if stage_idx == 0 and key.begins_with("j") and key.length() == 2:
		stage_idx = clampi(int(key.substr(1, 1)), 1, 6)
	if ARC_PRESETS.has(full_key):
		var p: Dictionary = (ARC_PRESETS[full_key] as Dictionary).duplicate(true)
		p["stage_idx"] = maxi(1, stage_idx)
		p["skid_dust"] = stage_idx >= 4
		return p
	if stage_idx <= 0:
		stage_idx = 4 if key in ["wj", "sfj", "a", "b"] else 2
	var c_glow: Color = pal["glow"]
	var c_mid: Color = pal["mid"]
	var c_acc: Color = pal["accent"]
	var c_core: Color = pal["core"]
	# Escalate primary/secondary/tertiary harmoniously across j1..j6 for any fighter!
	var pri: Color = c_glow if stage_idx <= 2 else (c_mid if stage_idx <= 4 else c_core.lerp(c_glow, 0.35))
	var sec: Color = c_mid if stage_idx <= 2 else (c_acc if stage_idx <= 4 else c_glow)
	var ter: Color = c_core if stage_idx <= 4 else c_mid
	var base_scale: float = float([0.92, 0.96, 1.00, 1.06, 1.12, 1.22][clampi(stage_idx - 1, 0, 5)])
	var storm_t := 0
	return {
		"additive": true,
		"primary": "#" + pri.to_html(false),
		"secondary": "#" + sec.to_html(false),
		"tertiary": "#" + ter.to_html(false),
		"scale": base_scale * lerpf(1.0, reach.x, 0.20),
		"offset_px": (10.0 + float(stage_idx) * 2.2) * lerpf(1.0, reach.x, 0.35),
		"storm_tier": storm_t,
		"storm_size": Vector2.ZERO,
		"sparks": 5 + stage_idx * 2,
		"stage_idx": stage_idx,
		"skid_dust": stage_idx >= 4,
	}

func _invoke_glow(id: String, frame_idx: int, tex: Texture2D, pos: Vector2, size: Vector2, face: int, angle: float, tint: Color) -> bool:
	if not _has_glow_fn or not _glow_fn.is_valid():
		return false
	var mode := _detect_glow_mode(_glow_fn)
	var atlas_key := _resolve_atlas_key(id)
	match mode:
		"atlas7":
			_glow_fn.call(atlas_key, frame_idx, pos, size, face, angle, tint)
			return true
		"atlas5":
			_glow_fn.call(atlas_key, frame_idx, pos, size, face)
			return true
		"tex5_alpha":
			_glow_fn.call(tex, pos, size, face, tint.a)
			return false
		"tex6":
			_glow_fn.call(tex, pos, size, face, angle, tint)
			return false
		"tex5":
			_glow_fn.call(tex, pos, size, face, tint)
			return false
		"tex4":
			_glow_fn.call(tex, pos, size, tint)
			return false
		"tex3":
			_glow_fn.call(tex, pos, size)
			return false
		"tex2":
			_glow_fn.call(tex, pos)
			return false
		"tex1":
			_glow_fn.call(tex)
			return false
		"canvas7":
			_glow_fn.call(tex, frame_idx, pos, size, face, angle, tint)
			return false
	_glow_fn.call(tex, pos, size, face, angle, tint)
	return false

func _detect_glow_mode(fn: Callable) -> String:
	var argc := fn.get_argument_count()
	if fn.is_standard():
		var obj := fn.get_object()
		if obj != null:
			var mname := String(fn.get_method())
			var ckey := str(obj.get_instance_id()) + ":" + mname
			if _glow_sig_cache.has(ckey):
				return str(_glow_sig_cache[ckey])
			var resolved := ""
			for m in obj.get_method_list():
				if str(m.get("name", "")) != mname:
					continue
				var args: Array = m.get("args", [])
				if args.size() >= 7:
					var a0_type := int(args[0].get("type", TYPE_NIL))
					var a0_name := str(args[0].get("name", "")).to_lower()
					if a0_type == TYPE_OBJECT or a0_name in ["tex", "texture", "frame_tex"]:
						resolved = "canvas7"
					else:
						resolved = "atlas7"
				elif args.size() == 6:
					resolved = "tex6"
				elif args.size() == 5:
					var a1_name := str(args[1].get("name", "")).to_lower()
					var a4_type := int(args[4].get("type", TYPE_NIL))
					var a4_name := str(args[4].get("name", "")).to_lower()
					if a1_name in ["frame", "cell", "idx", "index"]:
						resolved = "atlas5"
					elif a4_type == TYPE_FLOAT or a4_name in ["alpha", "opacity", "power", "intensity"]:
						resolved = "tex5_alpha"
					else:
						resolved = "tex5"
				elif args.size() == 4:
					resolved = "tex4"
				elif args.size() == 3:
					resolved = "tex3"
				break
			if resolved != "":
				_glow_sig_cache[ckey] = resolved
				return resolved
	if argc >= 7:
		return "atlas7"
	if argc == 6:
		return "tex6"
	if argc == 5:
		return "tex5"
	if argc == 4:
		return "tex4"
	if argc == 3:
		return "tex3"
	if argc == 2:
		return "tex2"
	if argc == 1:
		return "tex1"
	return "tex6"

# ───────────────────────────── Atlas & Stamp Resolution ─────────────────────────────

func _resolve_atlas_key(id: String) -> String:
	for k in ["enhanced/" + id, "stage5c/" + id, "stage4b/" + id, id]:
		if _atlases.has(k):
			return k
	return "stage4b/" + id

func _has_external_atlas(id: String) -> bool:
	for k in ["enhanced/" + id, "stage5c/" + id, "stage4b/" + id, id]:
		if _atlases.has(k):
			return true
	return false

func _frames(id: String) -> Array:
	if STAGE5C_VFX_PLACEHOLDERS.has(id):
		var stage5c: Array = _atlases.get("stage5c/" + id, [])
		if not stage5c.is_empty() and not is_stage5c_vfx_placeholder(id, stage5c[0].atlas):
			return stage5c
		return _STAMP_CACHE.get(id, [])
	for k in ["enhanced/" + id, "stage5c/" + id, "stage4b/" + id, id]:
		if _atlases.has(k):
			var v = _atlases[k]
			if v is Array and not (v as Array).is_empty() and v[0] is Texture2D:
				return v
			if v is Texture2D:
				return _slice_sheet(k, v as Texture2D, 4, 3)
	if not _DISK_CACHE.has(id):
		_DISK_CACHE[id] = []
		for path in [
			"res://assets/sprites/enhanced/%s.png" % id,
			"res://art/pixel/stage4b/%s.png" % id,
			"res://art/pixel/%s.png" % id,
		]:
			if ResourceLoader.exists(path):
				var res = ResourceLoader.load(path)
				if res is Texture2D:
					_DISK_CACHE[id] = _slice_sheet(path, res as Texture2D, 4, 3)
					break
	var disk: Array = _DISK_CACHE[id]
	if not disk.is_empty():
		return disk
	return _STAMP_CACHE.get(id, [])

func _cutin_frames(id: String) -> Array:
	var frames: Array = _atlases.get("stage5c/" + id, [])
	if not frames.is_empty():
		return frames
	if id == CUTIN_FY2_HQ:
		frames = _atlases.get("stage5c/" + CUTIN_FY_HQ, [])
		if not frames.is_empty():
			return frames
	return _frames(id)

static func is_stage5c_vfx_placeholder(id: String, texture: Texture2D) -> bool:
	if not STAGE5C_VFX_PLACEHOLDERS.has(id):
		return false
	var key := texture.get_rid()
	if not _VFX_PLACEHOLDER_CACHE.has(key):
		var image := texture.get_image()
		image.convert(Image.FORMAT_RGBA8)
		var digest := HashingContext.new()
		digest.start(HashingContext.HASH_SHA256)
		digest.update(image.get_data())
		_VFX_PLACEHOLDER_CACHE[key] = digest.finish().hex_encode()
	return _VFX_PLACEHOLDER_CACHE[key] == STAGE5C_VFX_PLACEHOLDERS[id]

func _slice_sheet(cache_key: String, tex: Texture2D, cols: int, rows: int) -> Array:
	if _SLICE_CACHE.has(cache_key):
		return _SLICE_CACHE[cache_key]
	var out: Array = []
	var cw := int(tex.get_width() / maxi(1, cols))
	var ch := int(tex.get_height() / maxi(1, rows))
	if cw <= 0 or ch <= 0:
		out.append(tex)
		_SLICE_CACHE[cache_key] = out
		return out
	for r in rows:
		for col in cols:
			var at := AtlasTexture.new()
			at.atlas = tex
			at.region = Rect2(float(col * cw), float(r * ch), float(cw), float(ch))
			out.append(at)
	_SLICE_CACHE[cache_key] = out
	return out

# ───────────────────────────── Cast / Burst / Event Helpers ─────────────────────────────

func _pillar_specs(c: Dictionary) -> Array:
	var st := int(c["st"])
	var tx := float((c["target"] as Vector2).x)
	var hits: Array = c["hits"]
	if str(c["var"]) == "gate":
		var hf: Array = hits if (hits.size() >= 3 and int(hits[2]) - int(hits[0]) >= 22) else [st, st + 14, st + 30]
		var f := float(c["face"])
		return [[tx - 122.0 * f, int(hf[0]), 0.80, true], [tx + 122.0 * f, int(hf[1]), 0.80, true], [tx, int(hf[2]), 1.20, false]]
	var hf2: Array = hits if (hits.size() >= 4 and int(hits[3]) - int(hits[0]) >= 24) else [st, st + 10, st + 20, st + 30]
	var offs := [-82.0, 86.0, 42.0, 0.0]
	var wms := [0.70, 0.82, 0.94, 1.14]
	var out: Array = []
	for i in 4:
		out.append([tx + float(offs[i]), int(hf2[i]), float(wms[i]), false])
	return out

func _tri_act(c: Dictionary, a: int) -> int:
	var h: Array = c["hits"]
	if a >= int(h[6]) - 3:
		return 3
	if a >= int(h[3]) - 3:
		return 2
	return 1 if a >= int(h[0]) - 4 else 0

func _jiao_state(c: Dictionary, i: int, a: int) -> Dictionary:
	var t := a - (int(c["st"]) + i * int(c["gap"]))
	if t < 0 or t > 22:
		return {"on": false}
	var seed := int(c["seed"])
	var xoff := (_h(seed, i * 7 + 1) - 0.5) * 246.0
	return {
		"on": true,
		"t": t,
		"up": (i % 2) == 0,
		"x": float((c["target"] as Vector2).x) + xoff,
		"k": clampf(float(t) / 10.0, 0.0, 1.0),
		"alpha": 1.0 - smoothstep(15.0, 22.0, float(t)),
	}

func _push_event(ev: Dictionary) -> void:
	if _events.size() >= MAX_EVENTS:
		_events.pop_front()
	_events.append(ev)

func _add_crater(world_p: Vector2, face: int, start_cell: int, count: int, size: Vector2, life: int, tint: Color, glow: float) -> void:
	if _craters.size() >= MAX_CRATERS:
		_craters.pop_front()
	_craters.append({
		"p": world_p,
		"face": face,
		"start": start_cell,
		"count": count,
		"size": size,
		"age": 0,
		"life": maxi(6, life),
		"tint": tint,
		"glow": glow,
	})

func _add_burst(point: Vector2, face: int, level: int, pal: Dictionary, guard: bool, parry: bool, lg_parry: bool, slot := "", can_finish := true, behind_fighters := false, ice_wall := 0) -> void:
	var after_frames := 4 if (guard or parry) else clampi(4 + int(round(float(level) * 0.8)), 4, 6)
	var life := 9 if (guard or parry) else 9 + level * 2
	var finisher := slot == "砍6" and not guard and not parry and can_finish
	var cross_finisher := (finisher or (level >= 4 and can_finish)) and not guard and not parry
	var normal_size := float(NORMAL_SPARK_SIZES.get(slot, 0.0)) if not parry and (slot != "砍6" or finisher) else 0.0
	if normal_size > 0.0:
		after_frames = 0
		life = 11 if finisher else 8
	_serial += 1
	var seed := (_serial * 15485863 + int(absf(point.x)) * 131 + int(absf(point.y)) * 17) & 0x7fffffff
	if _bursts.size() >= MAX_BURSTS:
		_bursts.pop_front()
	_bursts.append({
		"p": point,
		"face": face,
		"level": level,
		"guard": guard,
		"parry": parry,
		"lg_parry": lg_parry,
		"slot": slot,
		"normal_size": normal_size,
		"cross_finisher": cross_finisher,
		"behind_fighters": behind_fighters,
		"ice_wall_side": ice_wall,
		"pal": pal,
		"seed": seed,
		"rot": (_h(seed, 3) - 0.5) * 1.1,
		"age": 0,
		"life": life,
		"delay": 4,
		"after_life": after_frames * 3,
		"end": maxi(life, 4 + after_frames * 3),
	})
	if finisher:
		_add_crater(Vector2(point.x, 0.0), face, 0, 6, Vector2(196.0, 78.0), 20, pal["glow"], 0.45)
	if not guard and not parry and (slot in ["砍4", "砍5", "砍6"] or level >= 3):
		_spawn_skid_dust(Vector2(point.x, 0.0), face, seed + 511, 1.0 + float(level) * 0.14, pal["smoke"])
	if normal_size > 0.0:
		if not guard:
			var st_i := int(NORMAL_SLOT_INDEX.get(slot, 1))
			var n_sparks := 3 + st_i
			var base_a := 0.0 if face > 0 else PI
			_spray(point, n_sparks, base_a - 0.95, base_a + 0.95, 8.5 + float(st_i) * 1.1, 8 + st_i, 3.0 + float(st_i) * 0.22, [pal["core"], pal["glow"], pal["spark"]], K_SPARK, 0.08, seed + 73)
		return
	var debris := 4 if guard else (3 + level if level <= 1 else 6 + level * 2)
	for i in debris:
		var dir := Vector2(float(face), 0.0).rotated((_h(seed, i) * 2.0 - 1.0) * 1.15) + Vector2(0.0, -0.55)
		var col: Color = [pal["spark"], pal["mid"], pal["core"], pal["glow"]][i % 4]
		_emit(point, dir.normalized() * (3.2 + _h(seed, i + 40) * 5.0 + float(level) * 0.6), 11 + int(_h(seed, i + 80) * 8.0), 3.0 + _h(seed, i + 120) * 3.0, col, K_EMBER if i % 3 == 0 else K_DEBRIS, 1, 0.38, 0.95)
	var sparks := 4 if guard else (3 if level <= 1 else 6 + level)
	for i in sparks:
		var dir2 := Vector2.from_angle(_h(seed, i + 200) * TAU)
		if dir2.x * float(face) < 0.0:
			dir2.x *= 0.5
		_emit(point, dir2 * (8.0 + _h(seed, i + 240) * 5.0), 6 + int(_h(seed, i + 260) * 3.0), 3.0, pal["core"], K_SPARK, 1, 0.0, 0.84)

func _spawn_dust(pos: Vector2, seed: int, count: int, strength: float, col: Color) -> void:
	for i in count:
		var sgn := -1.0 if i % 2 == 0 else 1.0
		var v := Vector2(sgn * (1.3 + _h(seed, i + 7) * 2.1) * strength, -0.35 - _h(seed, i + 13) * 0.45)
		_emit(pos + Vector2(sgn * (8.0 + _h(seed, i) * 18.0), -2.0), v, 16 + int(_h(seed, i + 19) * 8.0), (6.0 + _h(seed, i + 23) * 4.0) * minf(strength, 1.4), col, K_DUST, 0, 0.0, 0.93)

func _spray(p: Vector2, n: int, a0: float, a1: float, spd: float, life: int, size: float, cols: Array, kind: int, grav: float, seed: int) -> void:
	for i in n:
		var d := Vector2.from_angle(lerpf(a0, a1, _h(seed, i)))
		_emit(p, d * spd * (0.42 + _h(seed, i + 50)), life + int(_h(seed, i + 90) * float(life) * 0.45), size * (0.72 + _h(seed, i + 130) * 0.55), cols[i % cols.size()], kind, 1, grav, 0.94)

func _trigger_shine(col: Color, alpha: float, behind_fighters := false) -> void:
	if alpha >= _shine_alpha:
		_shine_alpha = alpha
		_shine_behind_fighters = behind_fighters
		_shine_color = col

func _dim_amount(c: Dictionary) -> float:
	var fdur := int(c["freeze_dur"])
	var fage := int(c["freeze_age"])
	var tier := int(c["cut_tier"])
	if fdur > 0 and fage < fdur and tier > 0:
		var fenv := minf(clampf(float(fage + 1) / 4.0, 0.0, 1.0), clampf(float(fdur - fage + 4) / 6.0, 0.0, 1.0))
		return (FREEZE_DIM_TIER2 if tier >= 2 else FREEZE_DIM_TIER1) * fenv

	var base := float(KIND_DIM.get(str(c["kind"]), 0.0))
	var a := int(c["age"])
	if fdur == 0 and tier > 0 and a < int(c["cut_dur"]):
		var cdur := int(c["cut_dur"])
		var cenv := minf(clampf(float(a + 1) / 4.0, 0.0, 1.0), clampf(float(cdur - a) / 6.0, 0.0, 1.0))
		base = maxf(base, (FREEZE_DIM_TIER2 if tier >= 2 else FREEZE_DIM_TIER1) * cenv)

	if base <= 0.0:
		return 0.0
	if str(c["kind"]) == "roar" and a >= int(c["st"]) - 3 and a <= int(c["st"]) + 2:
		return maxf(base, 0.64)
	var cut := smoothstep(0.0, 5.0, float(int(c["end"]) - a))
	var enter := 1.0 if fdur > 0 else smoothstep(0.0, 4.0, float(a))
	return base * cut * enter * (1.0 - smoothstep(0.0, maxf(6.0, float(c["rc"]) * 0.65), float(a - int(c["dim_end"]))))

func _cast_fade(c: Dictionary) -> float:
	var a := int(c["age"])
	var edge := int(c["st"]) + int(c["ac"])
	var cut := smoothstep(0.0, 5.0, float(int(c["end"]) - a))
	return cut if a <= edge else cut * (1.0 - smoothstep(0.0, float(c["rc"]), float(a - edge)))

# ───────────────────────────── Context & Field Extractors ─────────────────────────────

func _ctx(canvas: CanvasItem, helpers: Dictionary) -> bool:
	if _flag(helpers.get("suppress_vfx", false), false):
		return false
	var f = helpers.get("scr", null)
	if f is Callable and (f as Callable).is_valid():
		_scr = f
	else:
		_scr = _fallback_scr

	var gf = helpers.get("draw_glow_frame", helpers.get("draw_glow", null))
	if gf is Callable and (gf as Callable).is_valid():
		_glow_fn = gf
		_has_glow_fn = true
	else:
		_has_glow_fn = false

	_zoom = _num(helpers.get("zoom_factor", 1.0), 1.0)
	_s = _num(helpers.get("projection_scale", _zoom), _zoom)
	if _s <= 0.0:
		_s = 1.0
	var at = helpers.get("pixel_atlases", {})
	_atlases = at if at is Dictionary else {}
	var pc = helpers.get("pics", null)
	if pc is Dictionary:
		_pics = pc
	elif canvas != null and "pics" in canvas and canvas.get("pics") is Dictionary:
		_pics = canvas.get("pics")
	else:
		_pics = {}

	var vp = helpers.get("viewport", Rect2(0.0, 0.0, 800.0, 600.0))
	_viewport = vp if vp is Rect2 else Rect2(0.0, 0.0, 800.0, 600.0)
	var sb = helpers.get("stage_bounds", Vector2(0.0, 2047.0))
	if sb is Vector2:
		_stage_bounds = sb
	elif sb is Array and (sb as Array).size() >= 2:
		_stage_bounds = Vector2(float(sb[0]), float(sb[1]))
	_no_dim = _flag(helpers.get("suppress_dimming", false), false)
	_mask_mode = _flag(helpers.get("mask", false), false)
	_pix = maxf(2.0, roundf(2.0 * _s))
	_current_tick = int(helpers.get("tick", _clock))
	_render_fraction = clampf(float(helpers.get("render_interp_alpha", 1.0)), 0.0, 1.0)
	var flist = helpers.get("fighters", null)
	if flist is Array:
		_fighters = flist
	var apf = helpers.get("actor_pose", null)
	if apf is Callable and (apf as Callable).is_valid():
		_actor_pose_fn = apf
		_has_actor_pose_fn = true
	return true

func _extract_xy(x, y, def_y: float) -> Vector2:
	if x is Vector2:
		return x
	if x is Vector2i:
		return Vector2(x)
	if x is Dictionary:
		var d: Dictionary = x
		if d.has("point") and d["point"] is Vector2:
			return d["point"]
		return Vector2(float(d.get("x", 0.0)), float(d.get("y", def_y)))
	if x is Array and (x as Array).size() >= 2:
		return Vector2(float(x[0]), float(x[1]))
	var fx := float(x) if (x is int or x is float) else 0.0
	var fy := float(y) if (y is int or y is float) else def_y
	return Vector2(fx, fy)

func _mv(payload: Dictionary, key: String, def = null):
	var v = payload.get(key, null)
	if v == null or (v is String and v == ""):
		var m = payload.get("move", null)
		if m is Dictionary:
			v = m.get(key, null)
	return def if v == null or (v is String and v == "") else v

func _profile_of(payload: Dictionary, move_id: String) -> String:
	var p := str(payload.get("profile_id", payload.get("profile", "")))
	if p == "" and move_id.contains("."):
		p = move_id.get_slice(".", 0)
	return p

func _move_key(slot: String, move_id: String) -> String:
	if move_id.contains("."):
		return move_id.get_slice(".", 1)
	return str(SLOT_KEY.get(slot, ""))

func _shot_str(shot: Dictionary, key: String) -> String:
	var s := str(shot.get(key, ""))
	var d = shot.get("def", {})
	return str(d.get(key, "")) if s == "" and d is Dictionary else s

func _num(v, def: float) -> float:
	if v is Callable:
		v = (v as Callable).call() if (v as Callable).is_valid() else def
	if v is float or v is int:
		return float(v)
	return def

func _flag(v, def: bool) -> bool:
	if typeof(v) == TYPE_BOOL:
		return v
	if v is int or v is float:
		return float(v) != 0.0
	if v is String:
		return (v as String).to_lower() in ["true", "1", "yes"]
	return def

func _fallback_scr(x: float, y: float) -> Vector2:
	return Vector2(400.0 + x, 448.0 + y)

func _w(p: Vector2) -> Vector2:
	var r = _scr.call(p.x, p.y + GROUND_OFFSET)
	return r if r is Vector2 else Vector2(p.x, p.y)

func _snap(v: Vector2) -> Vector2:
	return (v / _pix).round() * _pix

func _emit(p: Vector2, v: Vector2, life: int, size: float, col: Color, kind: int, layer: int, grav: float = 0.0, drag: float = 0.92) -> void:
	if _parts.size() >= MAX_PARTICLES:
		_parts.pop_front()
	_parts.append({"p": p, "v": v, "age": 0, "life": maxi(1, life), "size": size, "col": col, "kind": kind, "layer": layer, "g": grav, "drag": drag})

func _palette(profile: String) -> Dictionary:
	if PALETTES.has(profile):
		return PALETTES[profile]
	return PALETTES["lg"] if profile.begins_with("lg") else PALETTES["fy"]

func _resolve_level(payload: Dictionary) -> int:
	if payload.has("level"):
		return clampi(int(payload["level"]), 0, 5)
	if payload.has("tier_name"):
		var i := TIER_NAMES.find(str(payload["tier_name"]))
		if i >= 0:
			return i
	var tier = payload.get("tier", [])
	if tier is Array and not (tier as Array).is_empty():
		var head = tier[0]
		if head is String or head is StringName:
			return maxi(0, TIER_NAMES.find(str(head)))
		var value := int(head)
		var level := 0
		for k in TIER_THRESHOLDS.size():
			if value >= int(TIER_THRESHOLDS[k]):
				level = k
		return level
	return 1

func _vec(d: Dictionary, key: String, def: Vector2) -> Vector2:
	var v = d.get(key, null)
	if v is Vector2:
		return v
	if v is Vector2i:
		return Vector2(v)
	if v is Array and (v as Array).size() >= 2:
		return Vector2(float(v[0]), float(v[1]))
	if v is Dictionary and (v as Dictionary).has("x"):
		return Vector2(float(v["x"]), float(v.get("y", 0.0)))
	return def

func _h(a: int, b: int = 0) -> float:
	var n: int = ((a & 0xfffffff) * 73856093) ^ ((b & 0xfffffff) * 19349663) ^ 0x5bd1e995
	n = (n ^ (n >> 15)) & 0x7fffffff
	n = (n * 1274126177) & 0x7fffffff
	n = n ^ (n >> 13)
	return float(n & 0xffff) / 65535.0

# ═════════════════════════════════════════════════════════════════════════════
# Pre-Baked Procedural Pixel-Art Stamp Generator (`_init` Cache)
#   - 64x64 quantized indexed pixel canvas upscaled 2x (`INTERPOLATE_NEAREST` -> 128x128)
#     producing exact 2px `#0A0B12` outlines and 4x4 Bayer-dithered incandescent cores!
#   - Covers all 24 Stage 5B + 12 Stage 5C sheets (36 total). ZERO runtime vector polygons!
# ═════════════════════════════════════════════════════════════════════════════
func _bake_particle_stamp(pixels: Array[String]) -> ImageTexture:
	var image := Image.create(pixels[0].length(), pixels.size(), false, Image.FORMAT_RGBA8)
	for y in pixels.size():
		for x in pixels[y].length():
			var pixel := pixels[y][x]
			if pixel != ".":
				image.set_pixel(x, y, OUTLINE_INK if pixel == "#" else Color.WHITE)
	return ImageTexture.create_from_image(image)

func _ensure_baked_stamps() -> void:
	if _SPARK_STAMP == null:
		_SPARK_STAMP = _bake_particle_stamp(["..##.....", ".#++###..", "#++++++##", ".#++###..", "..##....."])
		_EMBER_STAMP = _bake_particle_stamp(["..#..", ".#+#.", "#+++#", ".#+#.", "..#.."])
	if not _STAMP_CACHE.is_empty():
		return

	# Part A: Stage 5B Fang Yuan 12 Mega VFX Sheets
	_STAMP_CACHE[VFX_FY_PALM] = _bake_seq("palm", [Color("#1E1912"), Color("#9C7424"), Color("#E8C468"), Color("#FFF8DC")])
	_STAMP_CACHE[VFX_FY2_SWORDS] = _bake_seq("five_swords", [Color("#0E4A42"), Color("#28B899"), Color("#8CF7DC"), Color("#FFFDF0")])
	_STAMP_CACHE[VFX_FY_WANJIAO] = _bake_seq("wanjiao", [Color("#0A362E"), Color("#0E6B5B"), Color("#5AF2D6"), Color("#ECFFFA")])
	_STAMP_CACHE[VFX_FY_TSUNAMI] = _bake_seq("tsunami", [Color("#121B52"), Color("#1F479E"), Color("#2EE6FF"), Color("#F2FAFF")])
	_STAMP_CACHE[VFX_FY_RIVER] = _bake_seq("river", [Color("#0B254A"), Color("#2B9CFF"), Color("#8ED4FF"), Color("#F5FBFF")])
	_STAMP_CACHE[VFX_FY_BLOOD_ARC] = _bake_seq("blood_arc", [Color("#5C0610"), Color("#A80F1E"), Color("#FF6B6B"), Color("#FFE8E8")])
	_STAMP_CACHE[VFX_FY_SCISSOR_FAN] = _bake_seq("scissor_fan", [Color("#0F4F2E"), Color("#19964B"), Color("#4EF28A"), Color("#E8FFF0")])
	_STAMP_CACHE[VFX_FY_GHOST_HAND] = _bake_seq("ghost_hand", [Color("#1A1026"), Color("#4B286E"), Color("#F5BC38"), Color("#FFF6CC")])
	_STAMP_CACHE[VFX_FY_DINGXIAN] = _bake_seq("dingxian", [Color("#0B4A3A"), Color("#18B88C"), Color("#7CFCE0"), Color("#F0FFF9")])
	_STAMP_CACHE[VFX_FY2_SOUL] = _bake_seq("soul_seal", [Color("#2B1E4A"), Color("#6E56B8"), Color("#C8B8FF"), Color("#FFFDF5")])
	_STAMP_CACHE[VFX_FY_DARKSWORD] = _bake_seq("darksword", [Color("#160A2E"), Color("#5828B8"), Color("#2EE6FF"), Color("#F4FFFF")])
	_STAMP_CACHE[VFX_FY_AWAKEN] = _bake_seq("awaken", [Color("#144A3C"), Color("#28B888"), Color("#F0C85A"), Color("#FFFDF0")])

	# Part B: Stage 5B Duke Long & Common 12 Mega VFX Sheets
	_STAMP_CACHE[VFX_LG_HAMMER] = _bake_seq("hammer", [Color("#3B0F66"), Color("#6B21A8"), Color("#FFAE19"), Color("#FFF6D6")])
	_STAMP_CACHE[VFX_LG_ROAR] = _bake_seq("roar", [Color("#7A1206"), Color("#FF4D0A"), Color("#FFD84D"), Color("#FFFDF0")])
	_STAMP_CACHE[VFX_LG_QIGAI] = _bake_seq("qigai", [Color("#7A0D16"), Color("#D91E2A"), Color("#FFC83B"), Color("#FFF9E6")])
	_STAMP_CACHE[VFX_LG2_GATE] = _bake_seq("gate", [Color("#59140E"), Color("#B8321A"), Color("#FFC83B"), Color("#FFF9E6")])
	_STAMP_CACHE[VFX_LG3_SANQI] = _bake_seq("sanqi", [Color("#8F0F24"), Color("#E61938"), Color("#D98218"), Color("#FFFDF0")], [Color("#10446E"), Color("#38C4FF")])
	_STAMP_CACHE[VFX_LG_CLAWS] = _bake_seq("claws", [Color("#6E0C08"), Color("#D92B14"), Color("#FFB838"), Color("#FFF8E0")])
	_STAMP_CACHE[VFX_LG_FISTS] = _bake_seq("fists", [Color("#42106B"), Color("#8A2BE2"), Color("#FFAE19"), Color("#FFF8DC")])
	_STAMP_CACHE[VFX_LG_RISING] = _bake_seq("rising", [Color("#3A0E63"), Color("#7B2CBF"), Color("#FFC436"), Color("#FFF8E6")])
	_STAMP_CACHE[VFX_LG_NINE_DRAG] = _bake_seq("nine_drag", [Color("#5C2808"), Color("#C96A12"), Color("#FFD24C"), Color("#FFFBE6")])
	_STAMP_CACHE[VFX_LG_SONIC] = _bake_seq("sonic", [Color("#52260A"), Color("#D97718"), Color("#FFE07D"), Color("#FFFFFF")])
	_STAMP_CACHE[VFX_HITSPARKS] = _bake_seq("hitsparks", [Color("#6E2208"), Color("#FF6A1A"), Color("#FFE066"), Color("#FFFFFF")], [Color("#12487A"), Color("#5CE1FF")])
	_STAMP_CACHE[VFX_CRATERS] = _bake_seq("craters", [Color("#2B2320"), Color("#5C4B42"), Color("#A68F7E"), Color("#FFE29A")])

	# Legacy Cut-In Fallbacks
	_STAMP_CACHE[CUTIN_FY] = [_bake_cutin(false)]
	_STAMP_CACHE[CUTIN_LG] = [_bake_cutin(true)]

	# Part C: Stage 5C 12 New 512x512 Polish VFX Sheets
	_STAMP_CACHE[VFX_FY_CAST_SIGIL] = _bake_seq("fy_cast_sigil", [Color("#4A0814"), Color("#B81D33"), Color("#E8C468"), Color("#FFF8DC")])
	_STAMP_CACHE[VFX_LG_CAST_SIGIL] = _bake_seq("lg_cast_sigil", [Color("#3D1808"), Color("#C95B12"), Color("#FFD24C"), Color("#FFFDF0")])
	_STAMP_CACHE[CUTIN_FY_HQ] = _bake_seq("cutin_fy_hq", [Color("#120A1A"), Color("#8F1124"), Color("#46E0B8"), Color("#FFFDF0")], [Color("#6B1220"), Color("#E8C468")])
	_STAMP_CACHE[CUTIN_LG_HQ] = _bake_seq("cutin_lg_hq", [Color("#24080E"), Color("#B81D2A"), Color("#FFC83B"), Color("#FFFDF0")], [Color("#4B1D7A"), Color("#38C4FF")])
	_STAMP_CACHE[VFX_CLASH] = _bake_seq("clash_shockwave", [Color("#591C0A"), Color("#FF5E1A"), Color("#FFD84D"), Color("#FFFFFF")], [Color("#124E78"), Color("#5CE1FF")])
	_STAMP_CACHE[VFX_GUARD_CRUSH] = _bake_seq("guard_crush", [Color("#0B3B36"), Color("#189E88"), Color("#7CFCE0"), Color("#FFFFFF")], [Color("#8F5B10"), Color("#FFD84D")])
	_STAMP_CACHE[VFX_TELEPORT] = _bake_seq("teleport_afterimage", [Color("#180E2A"), Color("#6640A4"), Color("#BB8EFF"), Color("#F6EDFF")])
	_STAMP_CACHE[VFX_DASH_DUST] = _bake_seq("dash_dust", [Color("#362E28"), Color("#706256"), Color("#C4B29E"), Color("#FFF7E6")])
	_STAMP_CACHE[VFX_WALL_BOUNCE] = _bake_seq("wall_bounce", [Color("#2E241E"), Color("#6E5646"), Color("#E0B878"), Color("#FFFDF0")])
	_STAMP_CACHE[VFX_PARRY_FLASH] = _bake_seq("parry_flash", [Color("#4D2C08"), Color("#C97E12"), Color("#FFE066"), Color("#FFFFFF")], [Color("#0E4A42"), Color("#5AF2D6")])
	_STAMP_CACHE[VFX_FY_U_TRAIL] = _bake_seq("fy_u_trail", [Color("#1A0C36"), Color("#5E28B8"), Color("#2EE6FF"), Color("#F5FFFF")])

func _bake_seq(kind: String, pal: Array, alt_pal: Array = []) -> Array:
	var frames: Array = []
	var w := 64
	var h := 64
	var buf := PackedByteArray()
	buf.resize(w * h)
	for f in 12:
		buf.fill(0)
		_paint_stamp_frame(buf, w, h, kind, f)
		frames.append(_finalize_stamp(buf, w, h, pal, alt_pal, 128, 128))
	return frames

func _paint_stamp_frame(buf: PackedByteArray, w: int, h: int, kind: String, f: int) -> void:
	var u := float(f) / 11.0
	match kind:
		"hammer":
			if f <= 3:
				var sc := 0.72 + 0.28 * (float(f) / 3.0)
				_ib_seg(buf, w, h, 32.0, 52.0, 32.0, 20.0, 2.6 * sc, 2.6 * sc, 3)
				_ib_seg(buf, w, h, 14.0, 22.0, 50.0, 22.0, 9.5 * sc, 8.5 * sc, 3)
				_ib_seg(buf, w, h, 18.0, 22.0, 46.0, 22.0, 6.0 * sc, 5.5 * sc, 4)
				_ib_disc(buf, w, h, 32.0, 22.0, 5.5 * sc, 5.0 * sc, 5)
				_ib_seg(buf, w, h, 16.0, 16.0, 8.0, 9.0, 3.0 * sc, 1.0, 4)
				_ib_seg(buf, w, h, 48.0, 16.0, 56.0, 9.0, 3.0 * sc, 1.0, 4)
			elif f <= 6:
				var su := float(f - 4) / 2.0
				var ang := lerpf(-1.2, 0.45, su)
				var hx := 26.0 + cos(ang) * 18.0
				var hy := 28.0 + sin(ang) * 18.0
				_ib_crescent(buf, w, h, 30.0, 30.0, ang - 0.3, 22.0, 7.0, 2.1, 4)
				_ib_seg(buf, w, h, 16.0, 28.0, hx, hy, 2.8, 3.2, 3)
				_ib_disc(buf, w, h, hx, hy, 10.5, 8.5, 4)
				_ib_disc(buf, w, h, hx + 2.0, hy, 5.5, 4.5, 5)
			elif f <= 9:
				var du := float(f - 7) / 2.0
				var rx := lerpf(18.0, 28.0, du)
				var ry := lerpf(16.0, 24.0, du)
				_ib_disc(buf, w, h, 32.0, 52.0, rx, ry, 3)
				_ib_disc(buf, w, h, 32.0, 52.0, rx * 0.76, ry * 0.76, 4)
				_ib_disc(buf, w, h, 32.0, 52.0, rx * 0.48, ry * 0.48, 5)
				_ib_star(buf, w, h, 32.0, 46.0, rx * 1.08, rx * 0.35, 7, du * 0.4, 5)
				for k in 5:
					var a := -2.7 + float(k) * 0.6
					_ib_disc(buf, w, h, 32.0 + cos(a) * (rx + 4.0), 48.0 + sin(a) * (ry + 4.0), 2.6, 2.2, 4)
			else:
				var pw := 15.0 if f == 10 else 11.0
				_ib_seg(buf, w, h, 32.0, 58.0, 32.0, 6.0, pw, pw * 0.78, 3)
				_ib_seg(buf, w, h, 32.0, 58.0, 32.0, 6.0, pw * 0.66, pw * 0.5, 4)
				_ib_seg(buf, w, h, 32.0, 58.0, 32.0, 8.0, pw * 0.34, pw * 0.25, 5)
				_ib_ring(buf, w, h, 32.0, 36.0 if f == 10 else 22.0, pw * 1.35, 4.5, 2.5, 5, 0.0, TAU)

		"palm":
			if f <= 2:
				var r := 20.0 - float(f) * 4.0
				_ib_ring(buf, w, h, 32.0, 32.0, r, r, 3.0, 4, 0.0, TAU)
				_ib_star(buf, w, h, 32.0, 32.0, r * 0.85, r * 0.35, 6, float(f) * 0.35, 5)
			elif f <= 6:
				var py := 22.0 + float(f - 3) * 3.0
				_ib_disc(buf, w, h, 32.0, py, 14.0, 12.0, 2)
				_ib_ring(buf, w, h, 32.0, py, 10.0, 8.5, 2.4, 4, 0.0, TAU)
				_ib_star(buf, w, h, 32.0, py, 7.5, 3.0, 4, 0.0, 5)
				for fi in 5:
					var fx := 16.0 + float(fi) * 8.0
					var flen := 17.0 - absf(float(fi) - 2.0) * 2.5
					var tip_x := fx + (float(fi) - 2.0) * 1.8
					_ib_seg(buf, w, h, fx, py + 6.0, tip_x, py + 6.0 + flen, 3.4, 2.2, 2)
					_ib_seg(buf, w, h, fx, py + 7.0, tip_x, py + 5.0 + flen, 1.6, 1.2, 4)
					_ib_disc(buf, w, h, tip_x, py + 6.0 + flen, 2.0, 2.0, 5)
			elif f <= 9:
				var ir := 18.0 + float(f - 7) * 4.5
				_ib_disc(buf, w, h, 32.0, 48.0, ir, 11.0, 2)
				_ib_ring(buf, w, h, 32.0, 48.0, ir + 3.0, 9.0, 3.2, 4, 0.0, TAU)
				_ib_star(buf, w, h, 32.0, 44.0, ir * 1.05, 7.0, 8, float(f) * 0.2, 5)
				_ib_seg(buf, w, h, 32.0, 48.0, 32.0, 14.0, 11.0 - float(f - 7) * 2.5, 5.0, 4)
			else:
				for k in 9:
					var ex := 12.0 + float((k * 13 + f * 7) % 40)
					var ey := 52.0 - float((k * 9 + (f - 9) * 11) % 38)
					_ib_disc(buf, w, h, ex, ey, 2.6, 3.2, 4 if k % 2 == 0 else 5)

		"roar":
			var open := clampf(float(f) / 2.0, 0.25, 1.0)
			if f <= 9:
				_ib_seg(buf, w, h, 8.0, 26.0, 24.0, 22.0 - open * 5.0, 6.5, 3.5, 3)
				_ib_seg(buf, w, h, 9.0, 36.0, 23.0, 38.0 + open * 6.0, 5.5, 3.0, 3)
				_ib_seg(buf, w, h, 14.0, 20.0, 4.0, 10.0, 3.2, 1.2, 4)
				_ib_disc(buf, w, h, 15.0, 23.0, 2.4, 2.0, 5)
				if f >= 3:
					var bw := 11.0 + sin(float(f) * 0.9) * 1.5
					_ib_seg(buf, w, h, 18.0, 32.0, 60.0, 32.0, bw, bw * 1.08, 3)
					_ib_seg(buf, w, h, 18.0, 32.0, 60.0, 32.0, bw * 0.72, bw * 0.76, 4)
					_ib_seg(buf, w, h, 18.0, 32.0, 60.0, 32.0, bw * 0.38, bw * 0.40, 5)
					for r in 3:
						var rx := 24.0 + fposmod(float(f * 5 + r * 12), 34.0)
						_ib_ring(buf, w, h, rx, 32.0, 4.5, bw * 1.28, 2.4, 5, 0.0, TAU)
				else:
					_ib_disc(buf, w, h, 19.0, 31.0, 4.0 + open * 4.0, 4.0 + open * 4.0, 5)
			else:
				var bw2 := 6.0 if f == 10 else 3.5
				_ib_seg(buf, w, h, 8.0, 32.0, 60.0, 32.0, bw2, bw2, 4)
				_ib_ring(buf, w, h, 36.0, 32.0, 6.0, 16.0, 2.2, 5, 0.0, TAU)

		"qigai":
			if f <= 3:
				var cy := 14.0 + float(f) * 4.0
				_ib_disc(buf, w, h, 32.0, cy, 24.0, 8.0, 3)
				_ib_disc(buf, w, h, 32.0, cy, 18.0, 5.0, 4)
				_ib_disc(buf, w, h, 32.0, cy, 10.0, 3.0, 5)
			elif f <= 9:
				var pw := 16.0
				_ib_seg(buf, w, h, 32.0, 58.0, 32.0, 6.0, pw, pw * 0.85, 3)
				_ib_seg(buf, w, h, 32.0, 58.0, 32.0, 6.0, pw * 0.65, pw * 0.55, 4)
				_ib_seg(buf, w, h, 32.0, 58.0, 32.0, 6.0, pw * 0.32, pw * 0.28, 5)
				for k in 4:
					var sy := 52.0 - float(k) * 12.0 - float(f % 3) * 3.0
					_ib_ring(buf, w, h, 32.0, sy, pw * 1.2, 4.0, 2.2, 4 if k % 2 == 0 else 5, 0.0, PI)
			else:
				_ib_ring(buf, w, h, 32.0, 48.0, 24.0, 7.0, 3.0, 4, 0.0, TAU)
				_ib_ring(buf, w, h, 32.0, 30.0, 18.0, 5.0, 2.2, 5, 0.0, TAU)

		"gate":
			if f <= 4:
				var dx := lerpf(20.0, 8.0, float(f) / 4.0)
				_ib_seg(buf, w, h, 32.0 - dx, 56.0, 32.0 - dx, 12.0, 5.5, 5.0, 3)
				_ib_seg(buf, w, h, 32.0 + dx, 56.0, 32.0 + dx, 12.0, 5.5, 5.0, 3)
				_ib_seg(buf, w, h, 32.0 - dx - 4.0, 14.0, 32.0 + dx + 4.0, 14.0, 4.5, 4.5, 4)
				_ib_disc(buf, w, h, 32.0, 34.0, 5.0, 5.0, 5)
			elif f <= 9:
				_ib_seg(buf, w, h, 24.0, 56.0, 24.0, 12.0, 5.5, 5.0, 3)
				_ib_seg(buf, w, h, 40.0, 56.0, 40.0, 12.0, 5.5, 5.0, 3)
				_ib_seg(buf, w, h, 16.0, 14.0, 48.0, 14.0, 5.0, 5.0, 4)
				_ib_star(buf, w, h, 32.0, 34.0, 24.0, 8.0, 8, float(f) * 0.25, 5)
				_ib_ring(buf, w, h, 32.0, 34.0, 20.0, 20.0, 2.8, 4, 0.0, TAU)
			else:
				_ib_ring(buf, w, h, 32.0, 34.0, 22.0, 22.0, 2.4, 4, 0.0, TAU)

		"sanqi":
			if f <= 8:
				var rad := lerpf(22.0, 13.0, float(f) / 8.0)
				for d in 3:
					var a0 := float(f) * 0.65 + float(d) * TAU / 3.0
					var cidx := 3 if d == 0 else (4 if d == 1 else 6)
					_ib_crescent(buf, w, h, 32.0, 32.0, a0, rad, 6.5, 2.2, cidx)
				_ib_disc(buf, w, h, 32.0, 32.0, 6.5, 6.5, 5)
			else:
				var dr := 18.0 + float(f - 9) * 4.5
				_ib_disc(buf, w, h, 32.0, 46.0, dr, dr * 0.85, 6)
				_ib_ring(buf, w, h, 32.0, 46.0, dr + 2.0, dr * 0.88, 3.2, 3, PI, TAU)
				_ib_star(buf, w, h, 32.0, 40.0, dr * 0.95, 8.0, 9, float(f) * 0.2, 5)

		"five_swords":
			if f <= 3:
				for p in 5:
					var ang := -PI * 0.5 + float(p) * TAU / 5.0 + float(f) * 0.18
					_ib_seg(buf, w, h, 32.0, 32.0, 32.0 + cos(ang) * 22.0, 32.0 + sin(ang) * 22.0, 4.5, 1.2, 4)
				_ib_disc(buf, w, h, 32.0, 32.0, 7.0, 7.0, 5)
			elif f <= 8:
				_ib_seg(buf, w, h, 6.0, 32.0, 58.0, 32.0, 9.0, 4.0, 3)
				_ib_seg(buf, w, h, 8.0, 32.0, 59.0, 32.0, 5.5, 2.2, 4)
				_ib_seg(buf, w, h, 10.0, 32.0, 60.0, 32.0, 2.8, 1.2, 5)
				_ib_star(buf, w, h, 48.0, 32.0, 14.0, 4.0, 4, 0.0, 5)
			else:
				_ib_star(buf, w, h, 32.0, 32.0, 24.0, 5.0, 6, float(f) * 0.35, 4)
				_ib_disc(buf, w, h, 32.0, 32.0, 6.0, 6.0, 5)

		"wanjiao":
			var up := f < 6
			var ph := float(f % 6) * 0.8
			for s in 8:
				var su := float(s) / 7.0
				var sy := lerpf(56.0, 10.0, su) if up else lerpf(8.0, 54.0, su)
				var sx := 32.0 + sin(su * 5.0 + ph) * 11.0
				_ib_disc(buf, w, h, sx, sy, lerpf(3.2, 6.8, su), lerpf(3.2, 6.8, su), 3 if s < 6 else 4)
				if s % 2 == 0:
					_ib_disc(buf, w, h, sx, sy, 2.8, 2.8, 5)
			var head_y := 10.0 if up else 54.0
			var head_x := 32.0 + sin(5.0 + ph) * 11.0
			_ib_star(buf, w, h, head_x, head_y, 10.0, 4.0, 4, 0.4, 5)

		"tsunami":
			_ib_crescent(buf, w, h, 26.0, 32.0, 0.0, 22.0, 10.5, 2.3, 3)
			_ib_crescent(buf, w, h, 28.0, 32.0, 0.0, 21.0, 6.8, 2.1, 4)
			_ib_crescent(buf, w, h, 30.0, 32.0, 0.0, 20.0, 3.4, 1.9, 5)
			for b in 3:
				var by := 18.0 + float(b) * 14.0
				_ib_seg(buf, w, h, 14.0, by, 34.0, by, 2.4, 1.0, 5)

		"river", "nine_drag":
			if f <= 4:
				_ib_ring(buf, w, h, 32.0, 32.0, 22.0, 22.0, 4.5, 3, 0.0, TAU)
				_ib_ring(buf, w, h, 32.0, 32.0, 17.0, 17.0, 2.8, 4, float(f) * 0.7, float(f) * 0.7 + 4.4)
				_ib_ring(buf, w, h, 32.0, 32.0, 12.0, 12.0, 2.0, 5, -float(f) * 0.8, -float(f) * 0.8 + 3.8)
			elif f <= 8:
				var rr := 18.0 + float(f - 5) * 3.0
				_ib_ring(buf, w, h, 32.0, 32.0, rr, rr, 4.2, 4, 0.0, TAU)
				_ib_star(buf, w, h, 32.0, 32.0, rr + 5.0, rr * 0.55, 8, float(f) * 0.25, 5)
			else:
				_ib_ring(buf, w, h, 32.0, 32.0, 24.0, 24.0, 2.0, 4, 0.0, TAU)

		"blood_arc":
			if f < 6:
				_ib_crescent(buf, w, h, 28.0, 32.0, -0.35 + float(f) * 0.14, 22.0, 8.5, 2.2, 3)
				_ib_crescent(buf, w, h, 30.0, 32.0, -0.35 + float(f) * 0.14, 21.0, 4.5, 1.9, 5)
			else:
				_ib_seg(buf, w, h, 8.0, 32.0, 58.0, 32.0, 5.5, 1.2, 3)
				_ib_seg(buf, w, h, 12.0, 32.0, 59.0, 32.0, 2.6, 1.0, 5)
				_ib_star(buf, w, h, 52.0, 32.0, 11.0, 3.0, 4, 0.4, 5)

		"scissor_fan":
			if f < 6:
				var cl := lerpf(0.65, 0.18, float(f) / 5.0)
				_ib_seg(buf, w, h, 10.0, 32.0 - sin(cl) * 20.0, 54.0, 32.0 + sin(cl) * 20.0, 5.0, 1.5, 4)
				_ib_seg(buf, w, h, 10.0, 32.0 + sin(cl) * 20.0, 54.0, 32.0 - sin(cl) * 20.0, 5.0, 1.5, 4)
				_ib_star(buf, w, h, 34.0, 32.0, 12.0, 3.5, 4, 0.0, 5)
			else:
				for k in 3:
					var a := float(f) * 0.8 + float(k) * TAU / 3.0
					_ib_crescent(buf, w, h, 32.0, 32.0, a, 20.0, 6.8, 1.8, 4)
				_ib_disc(buf, w, h, 32.0, 32.0, 5.5, 5.5, 5)

		"ghost_hand":
			var up_claw := f >= 6
			var gx := 30.0 if not up_claw else 32.0
			var gy := 32.0 if not up_claw else 38.0
			_ib_disc(buf, w, h, gx, gy, 12.0, 11.0, 2)
			_ib_disc(buf, w, h, gx, gy, 6.5, 6.0, 4)
			for fi in 5:
				var ang := (-0.7 + float(fi) * 0.35) + (-PI * 0.5 if up_claw else 0.0)
				_ib_seg(buf, w, h, gx + cos(ang) * 7.0, gy + sin(ang) * 7.0, gx + cos(ang) * 24.0, gy + sin(ang) * 24.0, 3.5, 1.4, 2)
				_ib_disc(buf, w, h, gx + cos(ang) * 24.0, gy + sin(ang) * 24.0, 2.4, 2.4, 5)

		"dingxian":
			var rw := 10.0 * sin(clampf(u, 0.08, 0.92) * PI) + 3.0
			_ib_seg(buf, w, h, 32.0, 6.0, 32.0, 58.0, rw, rw, 3)
			_ib_seg(buf, w, h, 32.0, 10.0, 32.0, 54.0, rw * 0.55, rw * 0.55, 5)
			_ib_star(buf, w, h, 32.0, 32.0, 22.0, 5.0, 4, float(f) * 0.25, 5)

		"soul_seal":
			if f < 6:
				_ib_crescent(buf, w, h, 30.0, 32.0, -0.2 + float(f) * 0.1, 22.0, 6.5, 2.0, 4)
				_ib_seg(buf, w, h, 8.0, 32.0, 58.0, 32.0, 4.0, 1.2, 5)
			else:
				_ib_ring(buf, w, h, 32.0, 32.0, 22.0, 22.0, 4.0, 3, 0.0, TAU)
				_ib_star(buf, w, h, 32.0, 32.0, 20.0, 7.5, 6, float(f) * 0.3, 4)
				_ib_disc(buf, w, h, 32.0, 32.0, 7.0, 7.0, 5)

		"darksword":
			_ib_crescent(buf, w, h, 28.0, 32.0, sin(float(f) * 0.6) * 0.18, 20.0, 8.0, 2.2, 3)
			_ib_crescent(buf, w, h, 30.0, 32.0, sin(float(f) * 0.6) * 0.18, 19.0, 4.2, 1.8, 4)
			_ib_seg(buf, w, h, 14.0, 32.0, 56.0, 32.0, 3.2, 1.2, 5)

		"awaken":
			_ib_seg(buf, w, h, 32.0, 58.0, 32.0, 6.0, 14.0, 12.0, 3)
			_ib_ring(buf, w, h, 32.0, 32.0, 20.0, 10.0, 3.0, 4, float(f) * 0.5, float(f) * 0.5 + 4.5)
			_ib_seg(buf, w, h, 32.0, 24.0, 16.0, 38.0, 4.5, 2.0, 5)
			_ib_seg(buf, w, h, 32.0, 24.0, 48.0, 38.0, 4.5, 2.0, 5)
			_ib_disc(buf, w, h, 32.0, 28.0, 4.5, 7.5, 5)

		"claws":
			var mode := int(f / 4)
			var ang := -0.35 if mode == 0 else (0.0 if mode == 1 else 0.35)
			for c_i in 4:
				var off := (float(c_i) - 1.5) * 6.5
				var nx := -sin(ang) * off
				var ny := cos(ang) * off
				_ib_seg(buf, w, h, 12.0 + nx, 32.0 + ny - sin(ang) * 14.0, 54.0 + nx, 32.0 + ny + sin(ang) * 14.0, 3.4, 1.2, 4 if c_i in [1, 2] else 3)
				_ib_seg(buf, w, h, 18.0 + nx, 32.0 + ny - sin(ang) * 10.0, 52.0 + nx, 32.0 + ny + sin(ang) * 10.0, 1.5, 0.9, 5)

		"fists":
			if f < 6:
				_ib_disc(buf, w, h, 38.0, 32.0, 14.0, 12.0, 4)
				_ib_disc(buf, w, h, 40.0, 32.0, 7.5, 6.5, 5)
				_ib_ring(buf, w, h, 26.0, 32.0, 8.0, 20.0, 3.2, 3, -1.3, 1.3)
			else:
				for k in 3:
					var fx2 := 24.0 + float((k * 13 + f * 5) % 26)
					var fy2 := 18.0 + float(k) * 14.0
					_ib_disc(buf, w, h, fx2, fy2, 9.0, 7.5, 4)
					_ib_disc(buf, w, h, fx2 + 2.0, fy2, 4.5, 4.0, 5)

		"rising":
			_ib_seg(buf, w, h, 32.0, 58.0, 32.0, 8.0, 13.0, 8.0, 3)
			for s in 7:
				var su2 := float(s) / 6.0
				var sx2 := 32.0 + sin(su2 * 6.0 - float(f) * 0.7) * 12.0
				var sy2 := lerpf(54.0, 10.0, su2)
				_ib_disc(buf, w, h, sx2, sy2, 5.5, 5.0, 4 if s % 2 == 0 else 5)

		"sonic":
			if f < 6:
				for r in 2:
					var rr2 := 12.0 + float(f) * 2.2 + float(r) * 7.0
					_ib_ring(buf, w, h, 32.0, 32.0, rr2 * 0.65, rr2, 3.0, 4 if r == 0 else 5, -1.2, 1.2)
			else:
				for blade in 3:
					var ba := float(f) * 0.75 + float(blade) * TAU / 3.0
					_ib_crescent(buf, w, h, 32.0, 32.0, ba, 18.0, 6.2, 1.7, 5 if blade == 0 else 4)
				_ib_disc(buf, w, h, 32.0, 32.0, 5.5, 5.5, 5)

		"hitsparks":
			if f < 4:
				var sa := -0.68
				_ib_seg(buf, w, h, 32.0 - cos(sa) * 24.0, 32.0 - sin(sa) * 24.0, 32.0 + cos(sa) * 24.0, 32.0 + sin(sa) * 24.0, 4.8 - float(f) * 0.8, 1.2, 4)
				_ib_seg(buf, w, h, 32.0 - cos(sa + 1.57) * 12.0, 32.0 - sin(sa + 1.57) * 12.0, 32.0 + cos(sa + 1.57) * 12.0, 32.0 + sin(sa + 1.57) * 12.0, 3.0, 1.0, 5)
				_ib_disc(buf, w, h, 32.0, 32.0, 4.5, 4.5, 5)
			elif f < 8:
				var hr := 18.0 + float(f - 4) * 2.5
				_ib_star(buf, w, h, 32.0, 32.0, hr + 5.0, hr * 0.36, 8, float(f) * 0.2, 4)
				_ib_star(buf, w, h, 32.0, 32.0, hr * 0.75, hr * 0.25, 8, float(f) * 0.2 + 0.2, 5)
			else:
				var gr := 16.0 + float(f - 8) * 2.8
				_ib_ring(buf, w, h, 32.0, 32.0, gr, gr, 4.2, 6, -1.2, 1.2)
				_ib_star(buf, w, h, 36.0, 32.0, 13.0, 4.0, 6, 0.25, 5)

		"craters":
			if f < 6:
				var dx2 := 10.0 + float(f) * 3.2
				for sgn2 in [-1.0, 1.0]:
					_ib_disc(buf, w, h, 32.0 + sgn2 * dx2, 42.0, 9.0 - float(f) * 0.6, 6.5, 3)
					_ib_disc(buf, w, h, 32.0 + sgn2 * (dx2 - 3.0), 40.0, 5.5, 4.0, 4)
			else:
				_ib_disc(buf, w, h, 32.0, 44.0, 26.0, 8.5, 2)
				_ib_ring(buf, w, h, 32.0, 44.0, 26.0, 8.5, 2.8, 3, 0.0, TAU)
				_ib_seg(buf, w, h, 10.0, 44.0, 54.0, 44.0, 2.2, 2.2, 5)
				for rk in 4:
					var rx2 := 12.0 + float(rk) * 13.0
					var ry2 := 30.0 - float((f - 6) * 2 + rk % 2 * 4)
					_ib_disc(buf, w, h, rx2, ry2, 3.2, 2.6, 3)

		# ── 12 New Stage 5C Stamp Painters ──
		"fy_cast_sigil":
			var rot := float(f) * TAU / 12.0
			_ib_ring(buf, w, h, 32.0, 42.0, 26.0, 11.5, 3.0, 3, 0.0, TAU)
			_ib_ring(buf, w, h, 32.0, 42.0, 18.5, 8.0, 2.4, 4, rot, rot + 5.0)
			for r_i in 6:
				var ra := rot + float(r_i) * TAU / 6.0
				var rx0 := 32.0 + cos(ra) * 24.0
				var ry0 := 42.0 + sin(ra) * 10.5
				_ib_disc(buf, w, h, rx0, ry0, 2.8, 2.2, 5)
				_ib_seg(buf, w, h, rx0, ry0, rx0, ry0 - 8.0 - float((f + r_i) % 4) * 2.5, 1.6, 1.0, 4)
			_ib_star(buf, w, h, 32.0, 42.0, 14.0, 4.0, 6, -rot, 5)

		"lg_cast_sigil":
			var rot2 := -float(f) * TAU / 12.0
			_ib_ring(buf, w, h, 32.0, 42.0, 27.0, 12.0, 3.4, 3, 0.0, TAU)
			_ib_ring(buf, w, h, 32.0, 42.0, 20.0, 8.8, 2.6, 4, 0.0, TAU)
			for d_i in 4:
				var da := rot2 + float(d_i) * PI * 0.5
				var px0 := 32.0 + cos(da) * 25.0
				var py0 := 42.0 + sin(da) * 11.0
				_ib_seg(buf, w, h, px0, py0, px0, py0 - 16.0 - float(f % 3) * 3.0, 2.8, 1.2, 4)
				_ib_disc(buf, w, h, px0, py0 - 4.0, 3.0, 2.4, 5)
			_ib_star(buf, w, h, 32.0, 42.0, 16.0, 5.0, 8, rot2 * 0.5, 5)

		"cutin_fy_hq":
			# Fang Yuan fierce gaze + Blood Moon + Spring Autumn Cicada wings + diagonal slash
			_ib_disc(buf, w, h, 46.0, 24.0, 13.0, 13.0, 6)
			_ib_seg(buf, w, h, 8.0, 36.0, 56.0, 28.0, 13.0, 9.0, 2)
			_ib_seg(buf, w, h, 14.0, 34.0, 50.0, 28.0, 6.0, 4.2, 3)
			_ib_seg(buf, w, h, 20.0, 33.0, 42.0, 29.0, 3.2, 2.0, 4)
			_ib_disc(buf, w, h, 31.0, 31.0, 4.0, 2.8, 5)
			_ib_star(buf, w, h, 32.0 + sin(float(f) * 0.5) * 1.5, 31.0, 10.0, 2.4, 4, 0.2, 5)
			_ib_seg(buf, w, h, 6.0, 54.0, 58.0, 12.0, 2.4, 1.4, 5)

		"cutin_lg_hq":
			# Duke Long dragon-horned glare + golden lightning + diagonal slash
			_ib_seg(buf, w, h, 10.0, 36.0, 56.0, 30.0, 14.0, 10.0, 2)
			_ib_seg(buf, w, h, 24.0, 22.0, 8.0, 7.0, 4.8, 1.4, 4)
			_ib_seg(buf, w, h, 34.0, 22.0, 18.0, 9.0, 3.8, 1.2, 4)
			_ib_seg(buf, w, h, 20.0, 34.0, 44.0, 29.0, 3.8, 2.2, 4)
			_ib_disc(buf, w, h, 32.0, 31.0, 4.6, 3.0, 5)
			_ib_seg(buf, w, h, 10.0, 14.0 + float(f % 3) * 2.0, 56.0, 48.0, 2.2, 1.6, 6)
			_ib_star(buf, w, h, 33.0, 31.0, 12.0, 3.0, 6, float(f) * 0.25, 5)

		"clash_shockwave":
			var cr := lerpf(10.0, 27.0, u)
			_ib_ring(buf, w, h, 32.0, 32.0, cr, cr, maxf(1.8, 4.6 * (1.0 - u * 0.55)), 4 if f < 8 else 6, 0.0, TAU)
			var arm := lerpf(26.0, 14.0, u * 0.5)
			_ib_seg(buf, w, h, 32.0 - arm, 32.0 - arm * 0.78, 32.0 + arm, 32.0 + arm * 0.78, 4.2 * (1.0 - u * 0.4), 1.4, 5)
			_ib_seg(buf, w, h, 32.0 - arm, 32.0 + arm * 0.78, 32.0 + arm, 32.0 - arm * 0.78, 4.2 * (1.0 - u * 0.4), 1.4, 5)
			if f <= 7:
				_ib_star(buf, w, h, 32.0, 32.0, 18.0 + float(f) * 1.2, 5.0, 8, float(f) * 0.2, 5)

		"guard_crush":
			var hr2 := lerpf(14.0, 26.0, minf(1.0, u * 1.3))
			for side_i in 6:
				var a0 := float(side_i) * TAU / 6.0
				var a1 := float(side_i + 1) * TAU / 6.0
				var drift := u * 9.0
				var mx := cos((a0 + a1) * 0.5) * drift
				var my := sin((a0 + a1) * 0.5) * drift
				if f <= 3 or (side_i + f) % 2 == 0:
					_ib_seg(buf, w, h, 32.0 + mx + cos(a0) * hr2 * 0.75, 32.0 + my + sin(a0) * hr2 * 0.75, 32.0 + mx + cos(a1) * hr2 * 0.75, 32.0 + my + sin(a1) * hr2 * 0.75, 3.0 * (1.0 - u * 0.45), 2.2 * (1.0 - u * 0.45), 4 if side_i % 2 == 0 else 6)
			if f <= 6:
				_ib_star(buf, w, h, 32.0, 32.0, 22.0, 5.5, 6, 0.52, 5)

		"teleport_afterimage":
			var slide := float(f % 4) * 1.8
			for line in 4:
				var x := 6.0 + float(line % 2) * 10.0 + slide
				var y := 18.0 + float(line) * 9.0
				_ib_seg(buf, w, h, x, y, 56.0 - float(line) * 4.0, y - 1.0, 1.5, 0.6, 4 + line % 2)
			var ridge := 27.0 + slide
			_ib_seg(buf, w, h, 15.0, 33.0, ridge, 24.0, 1.2, 0.8, 4)
			_ib_seg(buf, w, h, ridge, 24.0, ridge + 4.0, 37.0, 1.0, 0.8, 5)
			_ib_seg(buf, w, h, ridge + 4.0, 37.0, 56.0, 26.0, 1.2, 0.5, 4)

		"dash_dust":
			if f < 4:
				var pu := float(f) / 3.0
				_ib_disc(buf, w, h, 24.0 - pu * 8.0, 46.0 - pu * 8.0, 11.0 - pu * 2.0, 8.0, 3)
				_ib_disc(buf, w, h, 36.0 - pu * 4.0, 48.0 - pu * 4.0, 8.0 - pu * 1.5, 6.0, 4)
				_ib_seg(buf, w, h, 18.0, 50.0, 48.0, 44.0, 2.5, 1.2, 5)
			elif f < 8:
				var bu := float(f - 4) / 3.0
				_ib_disc(buf, w, h, 38.0 + bu * 6.0, 46.0 - bu * 6.0, 10.0 - bu * 2.0, 7.5, 3)
				_ib_disc(buf, w, h, 28.0 + bu * 4.0, 48.0, 6.5, 5.0, 4)
			else:
				var lu := float(f - 8) / 3.0
				var lx := 12.0 + lu * 12.0
				_ib_disc(buf, w, h, 32.0 - lx, 48.0, 8.5 - lu * 2.0, 5.5, 3)
				_ib_disc(buf, w, h, 32.0 + lx, 48.0, 8.5 - lu * 2.0, 5.5, 3)
				_ib_ring(buf, w, h, 32.0, 50.0, 10.0 + lu * 14.0, 4.5, 2.0, 4, 0.0, TAU)

		"wall_bounce":
			_ib_seg(buf, w, h, 10.0, 6.0, 10.0, 58.0, 3.5, 3.5, 3)
			_ib_ring(buf, w, h, 14.0, 32.0, 10.0 + u * 18.0, 18.0 + u * 10.0, 3.0 * (1.0 - u * 0.45), 4, -1.35, 1.35)
			for cr_i in 5:
				var ca := -1.1 + float(cr_i) * 0.55
				var clen := (16.0 + float((cr_i * 7) % 12)) * minf(1.0, u * 1.8 + 0.35)
				_ib_seg(buf, w, h, 10.0, 32.0, 10.0 + cos(ca) * clen, 32.0 + sin(ca) * clen, 2.4, 1.0, 5 if cr_i == 2 else 4)

		"parry_flash":
			var pr := lerpf(12.0, 26.0, u)
			_ib_ring(buf, w, h, 32.0, 32.0, pr, pr, 4.2 * (1.0 - u * 0.4), 4, 0.0, TAU)
			_ib_ring(buf, w, h, 32.0, 32.0, pr * 0.68, pr * 0.68, 2.6, 6, float(f) * 0.6, float(f) * 0.6 + 4.2)
			_ib_star(buf, w, h, 32.0, 32.0, 24.0 * (1.0 - u * 0.25), 6.0, 8, float(f) * 0.22, 5)

		"fy_u_trail":
			for r_k in 2:
				var wy0 := 26.0 + float(r_k) * 12.0
				for seg_i in 8:
					var su3 := float(seg_i) / 7.0
					var sx0 := lerpf(8.0, 56.0, su3)
					var sy0 := wy0 + sin(su3 * 4.8 - float(f) * 0.7 + float(r_k) * 1.5) * 5.0
					_ib_disc(buf, w, h, sx0, sy0, lerpf(1.6, 4.8, su3), lerpf(1.4, 3.8, su3), 4 if r_k == 0 else 3)
			_ib_seg(buf, w, h, 16.0, 32.0, 56.0, 32.0, 1.6, 3.4, 5)

		"corner_totems":
			var tianting := f >= 6
			var c_body := 6 if tianting else 3
			_ib_seg(buf, w, h, 32.0, 58.0, 32.0, 10.0, 10.5, 8.5, 2)
			_ib_seg(buf, w, h, 20.0, 58.0, 44.0, 58.0, 5.0, 5.0, c_body)
			_ib_seg(buf, w, h, 22.0, 12.0, 42.0, 12.0, 4.5, 4.5, c_body)
			_ib_disc(buf, w, h, 32.0, 26.0 + sin(float(f) * 0.9) * 2.0, 5.2, 6.5, 5)
			_ib_ring(buf, w, h, 32.0, 26.0, 9.5, 9.5, 2.0, 4, 0.0, TAU)

func _bake_cutin(is_lg: bool) -> ImageTexture:
	var w := 128
	var h := 48
	var buf := PackedByteArray()
	buf.resize(w * h)
	buf.fill(0)
	var pal: Array = [Color("#2B070C"), Color("#8F1622"), Color("#FFC83B"), Color("#FFFDF0")] if is_lg else [Color("#0D121E"), Color("#1E2D4A"), Color("#46E0B8"), Color("#FFFDF0")]

	_ib_seg(buf, w, h, 14.0, 26.0, 114.0, 22.0, 16.0, 11.0, 2)
	_ib_seg(buf, w, h, 24.0, 24.0, 98.0, 20.0, 9.0, 6.0, 3)
	if is_lg:
		_ib_seg(buf, w, h, 38.0, 14.0, 12.0, 4.0, 5.0, 1.5, 4)
		_ib_seg(buf, w, h, 52.0, 16.0, 24.0, 7.0, 4.0, 1.2, 4)
		_ib_seg(buf, w, h, 46.0, 26.0, 78.0, 21.0, 4.2, 2.0, 4)
		_ib_disc(buf, w, h, 62.0, 24.0, 6.0, 3.5, 5)
	else:
		_ib_seg(buf, w, h, 10.0, 16.0, 82.0, 12.0, 5.5, 2.0, 2)
		_ib_seg(buf, w, h, 44.0, 25.0, 78.0, 22.0, 3.8, 1.8, 4)
		_ib_disc(buf, w, h, 62.0, 24.0, 5.0, 3.2, 5)
		_ib_star(buf, w, h, 64.0, 24.0, 11.0, 2.5, 4, 0.15, 5)

	return _finalize_stamp(buf, w, h, pal, [], 256, 96)

# ───────────────────────────── Indexed Pixel Primitives ─────────────────────────────
func _ib_px(buf: PackedByteArray, w: int, h: int, x: int, y: int, c: int) -> void:
	if x < 1 or x >= w - 1 or y < 1 or y >= h - 1:
		return
	var idx := y * w + x
	if c > buf[idx]:
		buf[idx] = c

func _ib_disc(buf: PackedByteArray, w: int, h: int, cx: float, cy: float, rx: float, ry: float, c: int) -> void:
	if rx < 0.8 or ry < 0.8:
		return
	var x0 := maxi(1, int(floor(cx - rx)))
	var x1 := mini(w - 2, int(ceil(cx + rx)))
	var y0 := maxi(1, int(floor(cy - ry)))
	var y1 := mini(h - 2, int(ceil(cy + ry)))
	var irx := 1.0 / maxf(0.8, rx)
	var iry := 1.0 / maxf(0.8, ry)
	for y in range(y0, y1 + 1):
		var dy := (float(y) - cy) * iry
		var dy2 := dy * dy
		if dy2 > 1.0:
			continue
		for x in range(x0, x1 + 1):
			var dx := (float(x) - cx) * irx
			if dx * dx + dy2 <= 1.0:
				_ib_px(buf, w, h, x, y, c)

func _ib_seg(buf: PackedByteArray, w: int, h: int, x0: float, y0: float, x1: float, y1: float, r0: float, r1: float, c: int) -> void:
	var dist := Vector2(x1 - x0, y1 - y0).length()
	var steps := maxi(1, int(ceil(dist / 1.25)))
	for i in steps + 1:
		var u := float(i) / float(steps)
		var rr := lerpf(r0, r1, u)
		_ib_disc(buf, w, h, lerpf(x0, x1, u), lerpf(y0, y1, u), rr, rr, c)

func _ib_ring(buf: PackedByteArray, w: int, h: int, cx: float, cy: float, rx: float, ry: float, thick: float, c: int, a0: float, a1: float) -> void:
	var span := absf(a1 - a0)
	var steps := clampi(int(ceil(maxf(rx, ry) * span / 1.4)), 8, 96)
	var hr := maxf(1.0, thick * 0.5)
	for i in steps + 1:
		var ang := lerpf(a0, a1, float(i) / float(steps))
		_ib_disc(buf, w, h, cx + cos(ang) * rx, cy + sin(ang) * ry, hr, hr, c)

func _ib_crescent(buf: PackedByteArray, w: int, h: int, cx: float, cy: float, dir_ang: float, rad: float, thick: float, span: float, c: int) -> void:
	var steps := 24
	for i in steps + 1:
		var u := float(i) / float(steps)
		var th := lerpf(-span * 0.5, span * 0.5, u)
		var taper := sin(u * PI)
		var rr := maxf(1.0, thick * 0.5 * taper)
		var a := dir_ang + th
		_ib_disc(buf, w, h, cx + cos(a) * rad, cy + sin(a) * rad, rr, rr, c)

func _ib_star(buf: PackedByteArray, w: int, h: int, cx: float, cy: float, r_out: float, r_in: float, spikes: int, rot: float, c: int) -> void:
	var n := maxi(3, spikes)
	for i in n:
		var a := rot + float(i) * TAU / float(n)
		_ib_seg(buf, w, h, cx, cy, cx + cos(a) * r_out, cy + sin(a) * r_out, maxf(1.4, r_in * 0.42), 1.0, c)

func _finalize_stamp(buf: PackedByteArray, w: int, h: int, pal: Array, alt_pal: Array, out_w: int, out_h: int) -> ImageTexture:
	# 1-texel morphological `#0A0B12` outline -> becomes exact 2px `#0A0B12` after 2x NEAREST upscale!
	var outlined := buf.duplicate()
	for y in range(1, h - 1):
		var row := y * w
		for x in range(1, w - 1):
			var idx := row + x
			if buf[idx] >= 2:
				if outlined[idx - 1] == 0: outlined[idx - 1] = 1
				if outlined[idx + 1] == 0: outlined[idx + 1] = 1
				if outlined[idx - w] == 0: outlined[idx - w] = 1
				if outlined[idx + w] == 0: outlined[idx + w] = 1
				if outlined[idx - w - 1] == 0: outlined[idx - w - 1] = 1
				if outlined[idx - w + 1] == 0: outlined[idx - w + 1] = 1
				if outlined[idx + w - 1] == 0: outlined[idx + w - 1] = 1
				if outlined[idx + w + 1] == 0: outlined[idx + w + 1] = 1

	var c_dark: Color = pal[0]
	var c_mid: Color = pal[1]
	var c_hi: Color = pal[2]
	var c_core: Color = pal[3]
	var c_alt_mid: Color = alt_pal[0] if alt_pal.size() >= 2 else c_mid
	var c_alt_hi: Color = alt_pal[1] if alt_pal.size() >= 2 else c_hi

	var rgba := PackedByteArray()
	rgba.resize(w * h * 4)
	for y in h:
		var row := y * w
		var by := (y & 3) << 2
		for x in w:
			var v := outlined[row + x]
			if v == 0:
				continue
			var o := (row + x) * 4
			var col: Color
			if v == 1:
				col = OUTLINE_INK
			else:
				var dither := int(BAYER4[(x & 3) | by])
				if v == 2:
					col = c_mid if dither >= 11 else c_dark
				elif v == 3:
					col = c_hi if dither >= 10 else (c_dark if dither < 2 else c_mid)
				elif v == 4:
					col = c_core if dither >= 9 else c_hi
				elif v == 6:
					col = c_alt_hi if dither >= 7 else c_alt_mid
				else:
					col = c_core if dither >= 3 else c_hi
			rgba[o] = clampi(roundi(col.r * 255.0), 0, 255)
			rgba[o + 1] = clampi(roundi(col.g * 255.0), 0, 255)
			rgba[o + 2] = clampi(roundi(col.b * 255.0), 0, 255)
			rgba[o + 3] = 255

	var img := Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, rgba)
	if out_w != w or out_h != h:
		img.resize(out_w, out_h, Image.INTERPOLATE_NEAREST)
	return ImageTexture.create_from_image(img)
