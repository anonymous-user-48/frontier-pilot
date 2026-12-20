extends CanvasLayer
# Touch HUD default layout matched to Logan's screenshot (normalized coords).
# Custom multi-touch: every finger is tracked by index and assigned ONE role
# (joystick / look / a specific button) on press, so move + look + fire work
# simultaneously. No Godot Buttons for gameplay controls and no mouse
# emulation, which previously made touches fight each other.

var touch_state := {"move": Vector2.ZERO, "look_delta": Vector2.ZERO, "weapon": -1}
var ammo_label: Label
var weapon_label: Label
var msg_label: Label
var hitmarker: Label
var settings_panel: PanelContainer
var settings_list: VBoxContainer
var joy_base: Panel
var joy_knob: Panel
const Icons = preload("res://scripts/icons.gd")
var slot_panels: Array = []
# Proper FPS HUD cards: bottom-center weapons flanked by lethal
# (left) and tactical (right); burn-card chip under the minimap.
var weapon_cards: Array = []  # {panel, icon, name, ammo}
var lethal_card := {}
var tactical_card := {}
var special_card := {}
var passive_card := {}
# Screen-edge vignettes (Logan): red tinge deepens as health
# lowers; green tinge while stim is active.
var _vignette_red: ColorRect
var _vignette_green: ColorRect
var _vignette_red_strength := 0.0
var _vignette_green_strength := 0.0
# Health bar back (Logan video 2026-12-19, overrides vignette-only):
# bar + numeric HP bottom-center above the weapon cards; the red
# vignette stays as the low-health warning on top of it.
var health_bg: Panel
var health_fill: Panel
var health_label: Label
var _health_frac := 1.0
var hud_weapon_rects: Array = [Rect2(), Rect2()]
var _hud_state_key := ""
var prompt_label: Label
var speed_label: Label
var speed_lines: Control
var _speed_alpha := 0.0  # C3 speedometer (Settings toggle, default on)
var score_panel: Panel
var score_label: Label
var announce_label: Label
var death_card_label: Label
var smart_warn_label: Label
var ach_label
var _ach_t := 0.0
var oob_label: Label
var score_bar_label: Label
var objective_label: Label
var sound_label: Label
var _announce_t := 0.0
var _oob_t := 0.0
var _smart_warn_t := 0.0
var slot_labels: Array = []
var ability_label: Label
var lock_panels: Array = []  # Smart Pistol lock boxes (pool)
var lock_labels: Array = []
var smart_overlay: SmartOverlay
var threat_overlay: ThreatOverlay
var scope_overlay: ScopeOverlay
var scope_active := false  # sniper/DMR ADS: dim touch UI under the glass
var _smart_equipped := false  # Smart Pistol equipped: no crosshair
var loadout := [0, 3]  # weapon indices in the 2 touch slots
const SLOT_NAMES := ["AR", "SMG", "GL", "Pistol", "LMG", "Rev", "SG", "Smart"]
var touch_controls_visible := true
var btn_scale := 1.0
var btn_alpha := 1.0
# Per-button size/opacity: edit sliders only affect the last
# touched button (Logan); global values are the fallback default
var btn_scale_map := {}
var btn_alpha_map := {}
var btn_hidden_map := {}  # id -> true: hidden in gameplay (gear/settings can never hide)
var edit_selected := "fire"

func _btn_scale(id: String) -> float:
	return clampf(float(btn_scale_map.get(id, btn_scale)), 0.6, 1.6)

func _btn_alpha(id: String) -> float:
	return clampf(float(btn_alpha_map.get(id, btn_alpha)), 0.15, 1.0)
var btn_defaults := {}  # id -> default normalized center
var joy_default := JOY_CENTER
var joy_pos := JOY_CENTER
var edit_mode := false
var edit_label: Label
var edit_done_panel: Panel
var edit_reset_panel: Panel
var edit_done_label: Label
var edit_reset_label: Label
var edit_done_rect := Rect2()
var edit_reset_rect := Rect2()
var edit_hide_panel: Panel
var edit_hide_label: Label
var edit_hide_rect := Rect2()
# In-edit-mode size/opacity sliders (live preview, saved)
var edit_size_rect := Rect2()
var edit_alpha_rect := Rect2()
var edit_size_track: Panel
var edit_alpha_track: Panel
var edit_size_knob: Panel
var edit_alpha_knob: Panel
var edit_size_label: Label
var edit_alpha_label: Label
var _touch_override := false  # player tapped screen while pad connected
var _pad_hiding := false  # latched on first pad input; tap/disconnect returns touch UI

# id -> {label, center (normalized), radius (fraction of screen height), key, toggle, panel, lbl}
var buttons: Array = []
var touch_roles := {} # touch index -> role string ("joy", "look", button id, "slot:N", "gear", "settings")
var joy_id := -1
var look_id := -1
var joy_center := Vector2.ZERO
var settings_rows: Array = [] # {rect, action, label}


# TF2 Smart Pistol HUD (researched 2026-12-19): wide frame-like
# reticle -- keep targets inside the red brackets to lock; thin
# curving red lines from the pistol to each lock show the rounds'
# paths; diamond lock markers shrink as locks stack, yellow while
# acquiring, red when enough locks to kill (TF Mk5/Mk6 colour rule);
# diamond pips under each marker = completed locks (pilots 3).
# No normal crosshair while the Smart Pistol is equipped.
class SmartOverlay:
	extends Control
	var boxes: Array = []
	var active := false
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_preset(Control.PRESET_FULL_RECT)
	func _process(_d: float) -> void:
		if active and visible:
			queue_redraw()  # animate line pulse / marker settle
	func _diamond(c: Vector2, r: float) -> PackedVector2Array:
		return PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0), c + Vector2(0, -r)])
	func _draw() -> void:
		if not active:
			return
		var vp := size
		if vp.x <= 0.0:
			vp = get_viewport_rect().size
		var center := vp * 0.5
		var t := float(Time.get_ticks_msec()) / 1000.0
		var any_lock := false
		var any_full := false
		for b in boxes:
			if float(b["prog"]) >= 1.0: any_lock = true
			if float(b["prog"]) >= float(b.get("cap", 3.0)): any_full = true
		# Frame colour rule: pale idle, yellow locked, red lethal stack
		var frame := Color(1.0, 0.30, 0.22, 0.95) if any_full else (Color(1.0, 0.78, 0.20, 0.95) if any_lock else Color(1.0, 0.45, 0.35, 0.75))
		var red := Color(1.0, 0.16, 0.10, 0.95)
		var yellow := Color(1.0, 0.80, 0.22, 0.95)
		# Wide frame reticle: thin edges, heavy corner brackets,
		# mid-edge ticks (TF2 lock zone)
		var zw := vp.x * 0.26
		var zh := vp.y * 0.33
		var cl := vp.y * 0.075
		var tl := center + Vector2(-zw, -zh)
		var tr := center + Vector2(zw, -zh)
		var br := center + Vector2(zw, zh)
		var bl := center + Vector2(-zw, zh)
		var edge := Color(frame.r, frame.g, frame.b, 0.35)
		draw_line(tl + Vector2(cl, 0), tr - Vector2(cl, 0), edge, 2.0, true)
		draw_line(bl + Vector2(cl, 0), br - Vector2(cl, 0), edge, 2.0, true)
		draw_line(tl + Vector2(0, cl), bl - Vector2(0, cl), edge, 2.0, true)
		draw_line(tr + Vector2(0, cl), br - Vector2(0, cl), edge, 2.0, true)
		for c in [tl, tr, br, bl]:
			var sx := 1.0 if c.x < center.x else -1.0
			var sy := 1.0 if c.y < center.y else -1.0
			draw_line(c, c + Vector2(sx * cl, 0), frame, 4.0, true)
			draw_line(c, c + Vector2(0, sy * cl), frame, 4.0, true)
		# Mid-edge ticks pointing inward
		for p in [center + Vector2(0, -zh), center + Vector2(0, zh)]:
			var dir := 1.0 if p.y < center.y else -1.0
			draw_line(p, p + Vector2(0, dir * vp.y * 0.028), frame, 3.0, true)
		for p in [center + Vector2(-zw, 0), center + Vector2(zw, 0)]:
			var dir := 1.0 if p.x < center.x else -1.0
			draw_line(p, p + Vector2(dir * vp.y * 0.028, 0), frame, 3.0, true)
		# Curving red lines from the pistol to each lock (bullet paths),
		# glow pass + core pass, pulse travelling toward the target
		var origin := Vector2(vp.x * 0.62, vp.y * 0.78)
		for b in boxes:
			var target: Vector2 = b["pos"]
			var prog: float = float(b["prog"])
			var cap: float = float(b.get("cap", 3.0))
			var ctrl := (origin + target) * 0.5 + Vector2((target.x - center.x) * 0.30, -vp.y * 0.12)
			var line := PackedVector2Array()
			for i in 33:
				var u := float(i) / 32.0
				line.append(origin.lerp(ctrl, u).lerp(ctrl.lerp(target, u), u))
			var a := 0.35 + 0.60 * clampf(prog / cap, 0.0, 1.0)
			draw_polyline(line, Color(1.0, 0.15, 0.08, a * 0.35), 6.0, true)
			draw_polyline(line, Color(1.0, 0.20, 0.12, a), 2.5, true)
			var pu := fmod(t * 0.9 + prog * 0.13, 1.0)
			var pp := origin.lerp(ctrl, pu).lerp(ctrl.lerp(target, pu), pu)
			draw_circle(pp, 3.0, Color(1.0, 0.55, 0.30, a))
		# Lock markers: shrinking diamond, yellow acquiring -> red full;
		# completed locks also shown as filled diamonds stacked in pips
		for b in boxes:
			var pos: Vector2 = b["pos"]
			var prog: float = float(b["prog"])
			var cap: float = float(b.get("cap", 3.0))
			var full := prog >= cap
			var col := red if full else yellow
			var settle := clampf(prog / cap, 0.0, 1.0)
			var r := lerpf(vp.y * 0.082, vp.y * 0.046, settle)
			if full:
				r *= 1.0 + 0.06 * sin(t * 9.0)  # lethal-stack pulse
			# Outer acquisition diamond + inner diamond per whole lock
			draw_polyline(_diamond(pos, r), col, 3.0, true)
			for i in int(floor(prog)):
				var ir := r * (0.68 - 0.20 * float(i))
				if ir > 3.0:
					draw_polyline(_diamond(pos, ir), red, 2.5, true)
			draw_circle(pos, 3.0, col)
			# Corner brackets around the marker, closing in as it locks
			var bs := r * lerpf(1.55, 1.22, settle)
			var bll := r * 0.42
			for sx in [-1.0, 1.0]:
				for sy in [-1.0, 1.0]:
					var corner := pos + Vector2(sx * bs, sy * bs)
					draw_line(corner, corner - Vector2(sx * bll, 0), col, 2.5, true)
					draw_line(corner, corner - Vector2(0, sy * bll), col, 2.5, true)
			# Pips: filled red diamond = completed lock, hollow = pending;
			# partial lock fills its pip from the bottom via a small bar
			for i in int(cap):
				var pip := pos + Vector2((float(i) - (cap - 1.0) * 0.5) * vp.y * 0.034, bs + vp.y * 0.034)
				var pr := vp.y * 0.013
				if prog >= float(i + 1):
					draw_colored_polygon(_diamond(pip, pr), red)
				elif prog > float(i):
					draw_polyline(_diamond(pip, pr), yellow, 2.0, true)
					var frac := prog - float(i)
					draw_line(pip + Vector2(-pr, pr + 4.0), pip + Vector2(lerpf(-pr, pr, frac), pr + 4.0), yellow, 3.0, true)
				else:
					draw_polyline(_diamond(pip, pr), Color(1, 1, 1, 0.40), 1.5, true)

# Threat Scope mod: while ADS with mod 5 equipped, red corner
# brackets outline enemies on screen (through walls, like TF2's
# Threat Scope). Positions projected each frame in _process.
class ThreatOverlay:
	extends Control
	var boxes: Array = []  # [Vector2 centre, float half_h, float dist]
	var active := false
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_preset(Control.PRESET_FULL_RECT)
	func _draw() -> void:
		if not active:
			return
		var red := Color(1.0, 0.22, 0.14, 0.95)
		var glow := Color(1.0, 0.22, 0.14, 0.30)
		for b in boxes:
			var c: Vector2 = b[0]
			var hh: float = clampf(float(b[1]), 14.0, size.y * 0.42)
			var hw := hh * 0.42
			var cl := clampf(hh * 0.38, 8.0, 42.0)
			for sx in [-1.0, 1.0]:
				for sy in [-1.0, 1.0]:
					var corner := c + Vector2(sx * hw, sy * hh)
					draw_line(corner, corner - Vector2(sx * cl, 0), glow, 6.0, true)
					draw_line(corner, corner - Vector2(0, sy * cl), glow, 6.0, true)
					draw_line(corner, corner - Vector2(sx * cl, 0), red, 2.5, true)
					draw_line(corner, corner - Vector2(0, sy * cl), red, 2.5, true)
			draw_circle(c + Vector2(0, -hh - 7.0), 3.0, red)

# Real minimap (Logan): actual map footprints scanned from the built
# map geometry, player arrow with facing cone. Multiplayer: teammates
# always show green (arrow + name + HP bar); enemy pilots always show
# red (Logan), with an expanding ring emphasis when they fire and a
# pulsing ring + flag glyph while carrying. SP NPC enemies: red dots.
# Objectives: CTF flags/bases/carriers, Hardpoint zone + holder.
class Minimap:
	extends Control
	var rects: Array = []  # [Rect2 world xz, Color]
	var bounds := Rect2(-90, -34, 180, 68)
	var player_pos := Vector2.ZERO
	var player_yaw := 0.0
	var enemy_pts: Array = []  # SP NPC bots: Vector2
	# MP pilots: [Vector2 pos, float yaw, bool carrying, float hp_frac, String name, bool alive]
	var teammate_pts: Array = []
	# [Vector2 pos, float yaw, bool carrying, float ping_age 0..1 (1 = no recent shot)]
	var enemy_pilot_pts: Array = []
	# [String kind, Vector2 pos, int team, String state, int holder]
	# kind: flag / base / hardpoint / hp_next; holder: -1 none, 0 blue, 1 red, 2 contested
	var objective_pts: Array = []
	var legend := ""
	var map_name := ""
	func _scale() -> float:
		var pad := 7.0
		var avail := size - Vector2(pad, pad) * 2.0
		return minf(avail.x / bounds.size.x, avail.y / bounds.size.y)
	func _w2m(p: Vector2) -> Vector2:
		var sc := _scale()
		var origin := (size - bounds.size * sc) * 0.5
		var mp := origin + (p - bounds.position) * sc
		return mp.clamp(Vector2(6, 6), size - Vector2(6, 6))
	func _team_col(team: int) -> Color:
		return Color(0.3, 0.6, 1.0) if team == 0 else Color(1.0, 0.32, 0.24)
	func _draw_flag(mp: Vector2, col: Color, s: float) -> void:
		draw_line(mp + Vector2(0, s), mp + Vector2(0, -s), Color(1, 1, 1, 0.95), 1.6)
		draw_colored_polygon(PackedVector2Array([mp + Vector2(0, -s),
			mp + Vector2(s * 1.15, -s * 0.55), mp + Vector2(0, -s * 0.1)]), col)
	func _draw_pilot(mp: Vector2, yaw: float, col: Color, r: float) -> void:
		var fwd := Vector2(-sin(yaw), -cos(yaw))
		var side := Vector2(-fwd.y, fwd.x)
		var tri := PackedVector2Array([mp + fwd * r, mp - fwd * r * 0.7 + side * r * 0.62,
			mp - fwd * r * 0.7 - side * r * 0.62])
		draw_colored_polygon(tri, col)
		draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2], tri[0]]),
			Color(1, 1, 1, 0.85), 1.1)
	func _draw() -> void:
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color(0.05, 0.08, 0.1, 0.78)
		bg.set_corner_radius_all(14)
		bg.border_color = Color(0.35, 0.8, 0.9, 0.65)
		bg.set_border_width_all(2)
		draw_style_box(bg, Rect2(Vector2.ZERO, size))
		# Map boundary + building/cover footprints
		var b0 := _w2m(bounds.position)
		var b1 := _w2m(bounds.position + bounds.size)
		draw_rect(Rect2(b0, b1 - b0), Color(0.16, 0.22, 0.2, 0.9))
		for r in rects:
			var wr: Rect2 = r[0]
			var p0 := _w2m(wr.position)
			var p1 := _w2m(wr.position + wr.size)
			draw_rect(Rect2(p0, (p1 - p0).max(Vector2(1.5, 1.5))), r[1])
		var pulse := 0.5 + 0.5 * sin(float(Time.get_ticks_msec()) / 1000.0 * 5.0)
		# Objectives under pilot markers
		for o in objective_pts:
			var kind := String(o[0])
			var mp := _w2m(o[1])
			var team := int(o[2])
			if kind == "hardpoint":
				var holder := int(o[4])
				var zcol := Color(1.0, 0.72, 0.2) if holder < 0 else (Color(1, 1, 1) if holder == 2 else _team_col(holder))
				var zr := maxf(7.0 * _scale(), 9.0)
				draw_circle(mp, zr, Color(zcol, 0.20 + 0.10 * pulse))
				draw_arc(mp, zr, 0, TAU, 36, Color(zcol, 0.95), 2.2)
				draw_string(get_theme_default_font(), mp + Vector2(-5, 5), "HP",
					HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(zcol, 0.95))
			elif kind == "hp_next":
				draw_arc(mp, maxf(7.0 * _scale(), 9.0), 0, TAU, 28, Color(1.0, 0.72, 0.2, 0.35), 1.4)
				draw_string(get_theme_default_font(), mp + Vector2(-14, 4), "next",
					HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1.0, 0.8, 0.4, 0.7))
			elif kind == "base":
				var bcol := _team_col(team)
				var hot := String(o[3]) == "capture"
				draw_arc(mp, 11.0 + (3.0 * pulse if hot else 0.0), 0, TAU, 28,
					Color(bcol, 0.95 if hot else 0.45), 2.4 if hot else 1.4)
			elif kind == "flag":
				var fcol := _team_col(team)
				var st := String(o[3])
				if st == "dropped":
					draw_arc(mp, 8.0 + 4.0 * pulse, 0, TAU, 24, Color(fcol, 0.9), 2.0)
				elif st == "home":
					draw_arc(mp, 7.0, 0, TAU, 24, Color(fcol, 0.55), 1.4)
				_draw_flag(mp, fcol, 7.0)
		# Teammates (MP): always visible, name + HP bar; X while down
		for tp in teammate_pts:
			var mp2 := _w2m(tp[0])
			if not bool(tp[5]):
				var xc := Color(0.75, 0.8, 0.85, 0.7)
				draw_line(mp2 + Vector2(-4, -4), mp2 + Vector2(4, 4), xc, 1.8)
				draw_line(mp2 + Vector2(-4, 4), mp2 + Vector2(4, -4), xc, 1.8)
				continue
			if bool(tp[2]):  # carrying: pulsing ring + flag glyph
				draw_arc(mp2, 10.0 + 3.0 * pulse, 0, TAU, 24, Color(1.0, 0.85, 0.3, 0.95), 2.0)
			_draw_pilot(mp2, float(tp[1]), Color(0.35, 1.0, 0.62), 6.5)
			if bool(tp[2]):
				_draw_flag(mp2 + Vector2(7, -7), Color(1.0, 0.85, 0.3), 5.0)
			var nm := String(tp[4]).substr(0, 8)
			if nm != "":
				draw_string(get_theme_default_font(), mp2 + Vector2(-22, -9), nm,
					HORIZONTAL_ALIGNMENT_CENTER, 44, 9, Color(0.8, 1.0, 0.88, 0.9))
			var hpf := clampf(float(tp[3]), 0.0, 1.0)
			draw_rect(Rect2(mp2 + Vector2(-7, 7), Vector2(14, 2.6)), Color(0, 0, 0, 0.55))
			draw_rect(Rect2(mp2 + Vector2(-7, 7), Vector2(14.0 * hpf, 2.6)),
				Color(0.35, 1.0, 0.62) if hpf > 0.35 else Color(1.0, 0.45, 0.3))
		# Enemy pilots (MP): always a red arrow (Logan); firing adds an
		# expanding ping ring, carrying adds a pulsing ring + flag glyph
		for ep2 in enemy_pilot_pts:
			var mp3 := _w2m(ep2[0])
			var age := clampf(float(ep2[3]), 0.0, 1.0)
			if age < 1.0:
				var a := 1.0 - age
				draw_arc(mp3, 5.0 + 11.0 * age, 0, TAU, 24, Color(1.0, 0.35, 0.25, 0.75 * a), 1.8)
			if bool(ep2[2]):
				draw_arc(mp3, 10.0 + 3.0 * pulse, 0, TAU, 24, Color(1.0, 0.4, 0.3, 0.95), 2.0)
			_draw_pilot(mp3, float(ep2[1]), Color(1.0, 0.16, 0.1), 6.5)
			if bool(ep2[2]):
				_draw_flag(mp3 + Vector2(7, -7), Color(1.0, 0.85, 0.3), 5.0)
		# Enemies (SP NPC bots): red dots
		for ep in enemy_pts:
			var mp := _w2m(ep)
			draw_circle(mp, 5.0, Color(1.0, 0.16, 0.1))
			draw_arc(mp, 5.0, 0, TAU, 16, Color(1, 1, 1, 0.85), 1.3)
		# Player arrow + facing cone (forward = (-sin yaw, -cos yaw) in xz)
		var pp := _w2m(player_pos)
		var fwd := Vector2(-sin(player_yaw), -cos(player_yaw))
		var side := Vector2(-fwd.y, fwd.x)
		var cone := PackedVector2Array([pp, pp + (fwd * 26.0 + side * 11.0),
			pp + (fwd * 26.0 - side * 11.0)])
		draw_colored_polygon(cone, Color(0.4, 0.85, 1.0, 0.22))
		var tri := PackedVector2Array([pp + fwd * 8.0, pp - fwd * 5.5 + side * 4.6,
			pp - fwd * 5.5 - side * 4.6])
		draw_colored_polygon(tri, Color(0.45, 0.9, 1.0))
		draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2], tri[0]]),
			Color(1, 1, 1, 0.9), 1.4)
		if map_name != "":
			draw_string(get_theme_default_font(), Vector2(9, 17), map_name,
				HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.85, 0.92, 0.95, 0.9))
		# North is up (fixed orientation): arrow + N, top-right
		var nc := Vector2(size.x - 15, 13)
		draw_colored_polygon(PackedVector2Array([nc + Vector2(0, -7),
			nc + Vector2(4.5, 4), nc + Vector2(-4.5, 4)]), Color(0.95, 0.6, 0.2, 0.95))
		draw_string(get_theme_default_font(), nc + Vector2(-4, 16), "N",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.95, 0.6, 0.2, 0.95))
		if legend != "":
			draw_rect(Rect2(Vector2(5, size.y - 17), Vector2(size.x - 10, 13)),
				Color(0.03, 0.05, 0.07, 0.72))
			draw_string(get_theme_default_font(), Vector2(8, size.y - 6), legend,
				HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.85, 0.92, 0.95, 0.9))

var minimap: Minimap
var _minimap_map := -99
var _minimap_t := 0.0

const JOY_CENTER := Vector2(0.186, 0.750)
const JOY_R := 0.168 # fraction of height (Logan's screenshot layout)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # hide HUD cards in menus (tree paused)
	add_to_group("hud")
	_build()
	_build_extra_hud()
	apply_button_settings()
	get_viewport().size_changed.connect(_layout)
	_layout()
	set_weapon("Assault Rifle", 30, 180, 0)
	if msg_label:
		msg_label.visible = false  # no top-center status text (Logan)

class SpeedLines:
	extends Control
	var alpha := 0.0
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_preset(Control.PRESET_FULL_RECT)
	func _draw() -> void:
		if alpha <= 0.01:
			return
		var vp := size
		var c := vp * 0.5
		for i in 14:
			var ang := float(i) / 14.0 * TAU + 0.3
			var dir := Vector2(cos(ang), sin(ang))
			var r0 := vp.y * 0.42
			var r1 := r0 + vp.y * 0.16 * alpha
			draw_line(c + dir * r0, c + dir * r1, Color(1, 1, 1, 0.35 * alpha), 3.0)

func _mk_label(txt: String, size_px: int, col: Color) -> Label:
	var l := Label.new(); l.text = txt; l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", size_px); l.add_theme_color_override("font_color", col)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; l.visible = false; add_child(l); return l
func _build_extra_hud() -> void:
	announce_label = _mk_label("", 30, Color(1,0.85,0.4))
	ach_label = _mk_label("", 26, Color(1,0.85,0.25))
	death_card_label = _mk_label("", 24, Color(1,0.55,0.45))
	smart_warn_label = _mk_label("⚠ SMART LOCK ON YOU — BREAK LINE OF SIGHT / CLOAK", 24, Color(1,0.25,0.2))
	oob_label = _mk_label("oops you shouldn't be there", 34, Color(1,0.8,0.3))
	score_bar_label = _mk_label("", 20, Color(0.9,0.95,1))
	objective_label = _mk_label("", 22, Color(1,0.8,0.3))
	sound_label = _mk_label("", 20, Color(1,0.6,0.4))
func show_achievement(txt: String) -> void:
	if ach_label: ach_label.text = txt; ach_label.visible = true; _ach_t = 4.5
func show_announcer(txt: String) -> void:
	if announce_label: announce_label.text = txt; announce_label.visible = true; _announce_t = 3.2
func show_death_card(txt: String) -> void:
	if death_card_label: death_card_label.text = txt; death_card_label.visible = true
func hide_death_card() -> void:
	if death_card_label: death_card_label.visible = false
func show_smart_warning() -> void:
	if smart_warn_label: smart_warn_label.visible = true; _smart_warn_t = 1.2
func show_oob() -> void:
	if oob_label: oob_label.visible = true; _oob_t = 2.2
func _layout_extra() -> void:
	var vp := get_viewport().get_visible_rect().size
	for pair in [[announce_label,0.16],[ach_label,0.20],[smart_warn_label,0.24],[oob_label,0.30],[death_card_label,0.62],[score_bar_label,0.035],[objective_label,0.09],[sound_label,0.13]]:
		var l: Label = pair[0]
		if l: l.position = Vector2(vp.x*0.15, vp.y*float(pair[1])); l.size = Vector2(vp.x*0.7, 44)

func _is_hidden(id: String) -> bool:
	return id != "gear" and bool(btn_hidden_map.get(id, false))

# Single place deciding touch-button visibility: pad-mode hide,
# per-button hide (Logan), TECH/RESET conditional buttons. In the
# layout editor hidden buttons stay visible but dimmed so they can
# be selected and un-hidden; gear (settings) can never be hidden.
func _refresh_button_visibility() -> void:
	var game := get_tree().get_first_node_in_group("game")
	# Touch controls belong to a match: never over menu/pause/loadout
	# panels (layout editor excepted, it is opened from the menu).
	var in_game: bool = edit_mode or (game != null and str(game.get("state")) == "playing")
	for b in buttons:
		var vis: bool = in_game and (touch_controls_visible or edit_mode)
		if _is_hidden(b["id"]) and not edit_mode:
			vis = false
		if b["id"] == "tech_btn" and not edit_mode:
			vis = vis and game != null and bool(game.settings.get("tech_button_on", false))
		if b["id"] == "reset_btn" and not edit_mode:
			vis = vis and game != null and bool(game.get("gauntlet_active"))
		b["panel"].visible = vis
		b["lbl"].visible = vis
		var dim := 0.35 if (edit_mode and _is_hidden(b["id"])) else 1.0
		if scope_active and not edit_mode:
			# Keep FIRE/ADS findable, fade the rest out of the scope view.
			dim *= 0.55 if b["id"] in ["fire", "ads_big"] else 0.22
		b["panel"].modulate.a = dim
		b["lbl"].modulate.a = _btn_alpha(b["id"]) * dim
		b["lbl"].text = b["text"] + ("\n(hidden)" if edit_mode and _is_hidden(b["id"]) else "")
	if joy_base:
		var jvis: bool = in_game and (touch_controls_visible or edit_mode) and (edit_mode or not _is_hidden("joystick"))
		joy_base.visible = jvis
		joy_knob.visible = jvis
		joy_base.modulate.a = _btn_alpha("joystick") * (0.35 if edit_mode and _is_hidden("joystick") else 1.0) * (0.3 if scope_active and not edit_mode else 1.0)
		joy_knob.modulate.a = joy_base.modulate.a

func set_touch_controls_visible(v: bool) -> void:
	if edit_mode:
		v = true
	if touch_controls_visible == v:
		_refresh_button_visibility()
		return
	if not v:
		clear_touch_state()
	touch_controls_visible = v
	_refresh_button_visibility()
	# Weapon/lethal/tactical/special HUD cards stay visible either way
	# (proper HUD for controller too); only touch buttons hide.
	# Kept visible either way: crosshair, hitmarker, minimap,
	# message + prompt labels.

func _process(_delta: float) -> void:
	var game := get_tree().get_first_node_in_group("game")
	if game == null:
		return
	var pad_connected: bool = not Input.get_connected_joypads().is_empty()
	if not pad_connected:
		_pad_hiding = false
		_touch_override = false
	elif game.pad_mode():
		# Any pad input hides touch buttons (any controller, not
		# name-gated); they return on disconnect or a screen tap.
		_pad_hiding = true
		_touch_override = false
	set_touch_controls_visible(not _pad_hiding or _touch_override)
	# HUD cards are not touch buttons: they stay up with a controller
	# too, but only in gameplay (not menus/pause/button-edit).
	_update_minimap(game, _delta)
	_update_threat_scope(game)
	var show_cards: bool = str(game.get("state")) == "playing" and not edit_mode
	for c in weapon_cards + [lethal_card, tactical_card, special_card, passive_card]:
		if c.is_empty():
			continue
		for k in ["panel", "icon", "title", "status"]:
			c[k].visible = show_cards
	if health_bg:
		health_bg.visible = show_cards
		health_fill.visible = show_cards
		health_label.visible = show_cards
	# Scoped ADS: fade cards/minimap/score so they don't clutter the glass
	# (the black surround covers them outside the circle anyway).
	var scope_dim := 0.3 if scope_active else 1.0
	for c in weapon_cards + [lethal_card, tactical_card, special_card, passive_card]:
		if c.is_empty():
			continue
		for k in ["panel", "icon", "title", "status"]:
			c[k].modulate.a = scope_dim
	if health_bg:
		health_bg.modulate.a = scope_dim
		health_fill.modulate.a = scope_dim
		health_label.modulate.a = scope_dim
	if minimap:
		minimap.modulate.a = scope_dim
	if score_panel:
		score_panel.modulate.a = scope_dim
		score_label.modulate.a = scope_dim
	_update_vignettes(game, show_cards, _delta)
	_layout_extra()
	_announce_t -= _delta; _ach_t -= _delta; _oob_t -= _delta; _smart_warn_t -= _delta
	if announce_label and _announce_t <= 0.0: announce_label.visible = false
	if ach_label and _ach_t <= 0.0: ach_label.visible = false
	if oob_label and _oob_t <= 0.0: oob_label.visible = false
	if smart_warn_label and _smart_warn_t <= 0.0: smart_warn_label.visible = false
	if not show_cards:
		# Exited/paused: no match HUD may ghost over menu panels.
		if announce_label: announce_label.visible = false
		if oob_label: oob_label.visible = false
		if smart_warn_label: smart_warn_label.visible = false
		if prompt_label: prompt_label.visible = false
		if hitmarker: hitmarker.visible = false
		if score_panel: score_panel.visible = false
		if score_label: score_label.visible = false
		if charge_bg: charge_bg.visible = false
		if charge_fill: charge_fill.visible = false
		if smart_overlay: smart_overlay.visible = false
		if threat_overlay: threat_overlay.visible = false
		if scope_overlay: scope_overlay.visible = false
		for panel in lock_panels: panel.visible = false
		for lbl in lock_labels: lbl.visible = false
		if ability_label: ability_label.visible = false
		_speed_alpha = 0.0
		if speed_lines: speed_lines.alpha = 0.0
	if death_card_label and str(game.get("state")) == "menu":
		death_card_label.visible = false
	var cross := get_node_or_null("crosshair") as Label
	if cross:
		cross.visible = show_cards and not scope_active and not _smart_equipped
	if prompt_label and show_cards:
		prompt_label.visible = prompt_label.text != ""
	if smart_overlay and show_cards:
		smart_overlay.visible = true
	if threat_overlay and show_cards:
		threat_overlay.visible = true
	if score_bar_label:
		score_bar_label.visible = show_cards
		var sb: Array = game.get("score_bar_state") if game.get("score_bar_state") else []
		if sb.size() >= 4:
			var filled := int(clampf(float(sb[0]) / maxf(float(sb[2]),1.0),0,1)*20)
			var filled2 := int(clampf(float(sb[1]) / maxf(float(sb[2]),1.0),0,1)*20)
			score_bar_label.text = "YOU %d [%s%s] %d  ENEMY %d [%s%s]  %s" % [int(sb[0]), "█".repeat(filled), "░".repeat(20-filled), int(sb[2]), int(sb[1]), "█".repeat(filled2), "░".repeat(20-filled2), str(sb[3])]
	if objective_label:
		var ot := str(game.get("objective_arrow_text")) if game.get("objective_arrow_text") else ""
		objective_label.visible = show_cards and ot != ""; objective_label.text = ot
	if sound_label:
		var st := str(game.get("sound_icon_text")) if game.get("sound_icon_text") else ""
		sound_label.visible = show_cards and st != ""; sound_label.text = st
	if bool(touch_state.get("gauntlet_reset", false)):
		touch_state["gauntlet_reset"] = false
		if bool(game.get("gauntlet_active")):
			game._gauntlet_reset()
	_refresh_button_visibility()
	if speed_lines:
		var pl2: Node = game.get("player_node")
		var hs2 := 0.0
		if pl2 and show_cards:
			var v2: Vector3 = pl2.get("velocity")
			hs2 = Vector2(v2.x, v2.z).length()
		var target_a := clampf((hs2 - 14.0) / 8.0, 0.0, 1.0) if bool(game.settings.get("speed_lines_on", true)) else 0.0
		_speed_alpha = lerpf(_speed_alpha, target_a, clampf(_delta * 5.0, 0.0, 1.0))
		speed_lines.alpha = _speed_alpha
		speed_lines.queue_redraw()
	# C3 speedometer: horizontal speed; unit from Settings
	# (speed_unit 0 = km/h default, 1 = mph).
	if speed_label:
		var show_speed: bool = show_cards and bool(game.settings.get("speedometer_on", true))
		speed_label.visible = show_speed
		if show_speed:
			var pl: Node = game.get("player_node")
			if pl:
				var vel: Vector3 = pl.get("velocity")
				var hs := Vector2(vel.x, vel.z).length()
				if int(game.settings.get("speed_unit", 0)) == 1:
					speed_label.text = "%d mph" % int(round(hs * 2.23694))
				else:
					speed_label.text = "%d km/h" % int(round(hs * 3.6))
				speed_label.add_theme_color_override("font_color",
					Color(1.0, 0.62, 0.15, 0.95) if hs > 11.0 else Color(1, 1, 1, 0.85))

func _update_vignettes(game: Node, playing: bool, delta: float) -> void:
	if _vignette_red == null or _vignette_green == null:
		return
	var red_target := 0.0
	var green_target := 0.0
	var hp_frac := 1.0
	if playing:
		var player: Node = game.get("player_node")
		if player:
			hp_frac = clampf(float(player.get("hp")) / 100.0, 0.0, 1.0)
			if hp_frac > 0.0 and hp_frac < 1.0:
				# Vignette deepens with damage (health bar is back too): faint
				# tinge when scratched, clearly red by half health,
				# heavy closing-in red when critical.
				red_target = clampf(pow(1.0 - hp_frac, 1.35) * 0.95, 0.0, 0.95)
			if float(player.get("stim_t")) > 0.0:
				green_target = 0.50
	_health_frac = hp_frac
	if health_fill and playing:
		var vp := get_viewport().get_visible_rect().size
		var sc := clampf(vp.y / 720.0, 0.75, 1.25)
		var bw := 380.0 * sc
		var bh := 26.0 * sc
		var bx := (vp.x - bw) * 0.5
		var by := vp.y - 94.0 * sc - bh - 8.0 * sc
		health_bg.position = Vector2(bx, by)
		health_bg.size = Vector2(bw, bh)
		health_fill.position = Vector2(bx + 3.0 * sc, by + 3.0 * sc)
		health_fill.size = Vector2(maxf((bw - 6.0 * sc) * clampf(hp_frac, 0.0, 1.0), 0.0), bh - 6.0 * sc)
		var hcol := Color(0.30, 0.95, 0.45, 0.95) if hp_frac > 0.5 else (Color(1.0, 0.75, 0.20, 0.95) if hp_frac > 0.25 else Color(1.0, 0.25, 0.15, 0.95))
		var hfs := health_fill.get_theme_stylebox("panel") as StyleBoxFlat
		if hfs:
			hfs.bg_color = hcol
		health_label.position = Vector2(bx, by - 2.0 * sc)
		health_label.size = Vector2(bw, bh + 4.0 * sc)
		health_label.add_theme_font_size_override("font_size", maxi(13, int(19.0 * sc)))
		var hp_now := 100
		var pl: Node = game.get("player_node")
		if pl:
			hp_now = int(ceil(maxf(float(pl.get("hp")), 0.0)))
		health_label.text = "HP %d" % hp_now
	_vignette_red_strength = lerpf(_vignette_red_strength, red_target, 1.0 - exp(-delta * 6.0))
	_vignette_green_strength = lerpf(_vignette_green_strength, green_target, 1.0 - exp(-delta * 8.0))
	var t := float(Time.get_ticks_msec()) / 1000.0
	var red_show := _vignette_red_strength
	if playing and hp_frac < 0.50 and hp_frac > 0.0:
		# Pulse quickens/deepens as HP drops: slow+subtle near 50%,
		# fast+strong below 25% (replaces low-health sound).
		var sev := clampf((0.50 - hp_frac) / 0.50, 0.0, 1.0)
		var pulse_rate := lerpf(2.2, 7.5, sev)
		var pulse_amp := lerpf(0.03, 0.22, sev * sev)
		red_show += pulse_amp * (0.5 + 0.5 * sin(t * pulse_rate))
	var green_show := _vignette_green_strength
	if green_show > 0.003:
		green_show += 0.04 * sin(t * 7.0)  # stim shimmer

	_vignette_red.visible = playing and red_show > 0.003
	_vignette_green.visible = playing and green_show > 0.003
	if _vignette_red.visible:
		(_vignette_red.material as ShaderMaterial).set_shader_parameter("strength", clampf(red_show, 0.0, 0.95))
	if _vignette_green.visible:
		(_vignette_green.material as ShaderMaterial).set_shader_parameter("strength", clampf(green_show, 0.0, 0.95))

func _update_threat_scope(game: Node) -> void:
	if threat_overlay == null:
		return
	var boxes: Array = []
	var player: Node3D = game.get("player_node")
	var on := false
	if player and str(game.get("state")) == "playing" and bool(player.get("ads")) \
			and player.has_method("_weapon_mod") and int(player._weapon_mod()) == 5:
		on = true
		var cam := get_viewport().get_camera_3d()
		if cam:
			var vp := get_viewport().get_visible_rect().size
			var spots: Array = []
			# SP / bot enemies
			for e in game.get("enemies"):
				if bool(e.get("dead", false)) or bool(e.get("hacked", false)):
					continue
				var body: Node3D = e.get("body")
				if body and is_instance_valid(body):
					spots.append(body.global_position)
			# MP enemy pilots (not teammates, not self, alive)
			if bool(game.get("mp_active")):
				var gm := int(game.settings.get("gamemode", 0))
				var my_team := int(game.call("_mp_local_team")) if game.has_method("_mp_local_team") else 0
				var peers: Dictionary = game.get("mp_peers")
				for pid in peers.keys():
					if int(pid) == multiplayer.get_unique_id():
						continue
					var pe: Dictionary = peers[pid]
					if not bool(pe.get("alive", false)) or not bool(pe.get("seen", false)):
						continue
					if gm > 0 and int(pe.get("team", 0)) == my_team:
						continue
					var node: Node3D = pe.get("node")
					if node and is_instance_valid(node):
						spots.append(node.global_position)
					else:
						spots.append(Vector3(pe.get("target_pos", Vector3.ZERO)))
			for pos in spots:
				var centre: Vector3 = pos + Vector3(0, 0.1, 0)
				if cam.is_position_behind(centre):
					continue
				var dist := cam.global_position.distance_to(centre)
				if dist > 90.0:
					continue
				var sp := cam.unproject_position(centre)
				var top := cam.unproject_position(pos + Vector3(0, 1.0, 0))
				var bot := cam.unproject_position(pos + Vector3(0, -0.9, 0))
				var hh := absf(bot.y - top.y) * 0.5
				if sp.x < -80.0 or sp.x > vp.x + 80.0 or sp.y < -80.0 or sp.y > vp.y + 80.0:
					continue
				boxes.append([sp, hh, dist])
	threat_overlay.boxes = boxes
	threat_overlay.active = on
	if on:
		threat_overlay.queue_redraw()

func _update_minimap(game: Node, delta: float) -> void:
	if minimap == null:
		return
	var playing: bool = str(game.get("state")) in ["playing", "paused"] and not edit_mode
	minimap.visible = playing
	if not playing:
		return
	_minimap_t -= delta
	if _minimap_map != int(game.get("built_map")):
		_minimap_map = int(game.get("built_map"))
		_scan_minimap(game)
	if _minimap_t > 0.0:
		return
	_minimap_t = 0.08
	var player: Node3D = game.get("player_node")
	if player:
		minimap.player_pos = Vector2(player.global_position.x, player.global_position.z)
		minimap.player_yaw = float(player.get("yaw"))
	var pts: Array = []
	for e in game.get("enemies"):
		var body: Node3D = e.get("body")
		if body and body.visible and float(body.get_meta("hp", 100.0)) > 0.0:
			pts.append(Vector2(body.global_position.x, body.global_position.z))
	minimap.enemy_pts = pts
	_update_minimap_mp(game)
	minimap.queue_redraw()

# Multiplayer + objective markers. Teammates always green; enemy
# pilots always red (Logan), firing ping age only drives the ring
# emphasis. Attrition (gm 0) is free-for-all: everyone else is red.
func _update_minimap_mp(game: Node) -> void:
	var mates: Array = []
	var foes: Array = []
	var objs: Array = []
	var gm := int(game.settings.get("gamemode", 0))
	var mp: bool = bool(game.get("mp_active")) and bool(game.get("mp_started"))
	var my_team := 0
	if mp and game.has_method("_mp_local_team"):
		my_team = int(game.call("_mp_local_team"))
	var carriers := {}  # peer_id -> true (carrying the enemy flag)
	var f_state: Array = game.get("flag_state")
	var f_carrier: Array = game.get("flag_carrier")
	var f_pos: Array = game.get("flag_pos")
	for team in 2:
		var c := String(f_carrier[team])
		if c.begins_with("peer"):
			carriers[int(c.substr(4))] = true
	if mp:
		var peers: Dictionary = game.get("mp_peers")
		var my_id := multiplayer.get_unique_id()
		var now := Time.get_ticks_msec()
		for pid in peers.keys():
			if int(pid) == my_id:
				continue
			var e: Dictionary = peers[pid]
			if not bool(e.get("seen", false)):
				continue
			var pos: Vector3 = e.get("target_pos", Vector3.ZERO)
			var node: Node3D = e.get("node")
			if node and is_instance_valid(node) and bool(e.get("alive", true)):
				pos = node.global_position
			var p2 := Vector2(pos.x, pos.z)
			var yaw := float(e.get("target_yaw", 0.0))
			var carrying: bool = carriers.has(int(pid))
			if gm > 0 and int(e.get("team", 0)) == my_team:
				mates.append([p2, yaw, carrying,
					clampf(float(e.get("hp", 100.0)) / 100.0, 0.0, 1.0),
					String(e.get("name", "")), bool(e.get("alive", true))])
			elif bool(e.get("alive", true)):
				var age := float(now - int(e.get("last_shot_ms", -100000))) / 2500.0
				foes.append([p2, yaw, carrying, clampf(age, 0.0, 1.0)])
	# Objectives (MP + SP)
	if gm == 2 and not bool(game.get("dev_mode")):
		var bases: Array = game.get("mode_bases")
		var i_carry: bool = String(f_carrier[1 - my_team]) == "player" \
			or String(f_carrier[1 - my_team]) == "peer%d" % multiplayer.get_unique_id()
		for team in 2:
			var bp: Vector3 = bases[team]
			objs.append(["base", Vector2(bp.x, bp.z), team,
				"capture" if (team == my_team and i_carry) else "", -1])
			var fp: Vector3 = f_pos[team]
			if String(f_state[team]) == "carried":
				fp = _minimap_carrier_pos(game, String(f_carrier[team]), fp)
			objs.append(["flag", Vector2(fp.x, fp.z), team, String(f_state[team]), -1])
	elif gm in [3, 5] and not bool(game.get("dev_mode")):
		var hp_pts: Array = game.get("hp_points")
		if not hp_pts.is_empty():
			var idx := clampi(int(game.get("hp_index")), 0, hp_pts.size() - 1)
			var zone: Vector3 = hp_pts[idx]
			objs.append(["hardpoint", Vector2(zone.x, zone.z), -1, "",
				_minimap_hp_holder(game, zone, mp)])
			if hp_pts.size() > 1:
				var nxt: Vector3 = hp_pts[(idx + 1) % hp_pts.size()]
				objs.append(["hp_next", Vector2(nxt.x, nxt.z), -1, "", -1])
	minimap.teammate_pts = mates
	minimap.enemy_pilot_pts = foes
	minimap.objective_pts = objs
	if mp and gm == 2:
		minimap.legend = "green team  red enemy  flag = objective"
	elif mp and gm == 3:
		minimap.legend = "green team  red enemy  HP = hardpoint"
	elif mp and gm == 0:
		minimap.legend = "red = enemy pilots"
	elif mp:
		minimap.legend = "green team  red = enemy"
	elif gm == 2:
		minimap.legend = "red bots  flags = objective"
	elif gm == 3:
		minimap.legend = "red bots  HP = hardpoint"
	else:
		minimap.legend = "pulse!" if float(game.get("pulse_reveal_t")) > 0.0 else ""

func _minimap_carrier_pos(game: Node, carrier: String, fallback: Vector3) -> Vector3:
	if carrier == "player":
		var pl: Node3D = game.get("player_node")
		return pl.global_position if pl else fallback
	if carrier.begins_with("peer"):
		var pid := int(carrier.substr(4))
		if pid == multiplayer.get_unique_id():
			var pl2: Node3D = game.get("player_node")
			return pl2.global_position if pl2 else fallback
		var peers: Dictionary = game.get("mp_peers")
		if peers.has(pid):
			var n: Node3D = peers[pid].get("node")
			if n and is_instance_valid(n):
				return n.global_position
			return Vector3(peers[pid].get("target_pos", fallback))
	if carrier.begins_with("bot"):
		var idx := int(carrier.substr(3))
		for e in game.get("enemies"):
			if int(e.get("idx", -1)) == idx:
				return (e["body"] as Node3D).global_position
	return fallback

# Who is standing in the hardpoint right now: -1 empty, 0/1 team, 2 contested
func _minimap_hp_holder(game: Node, zone: Vector3, mp: bool) -> int:
	var counts := [0, 0]
	var pl: Node3D = game.get("player_node")
	if mp:
		var peers: Dictionary = game.get("mp_peers")
		for pid in peers.keys():
			var e: Dictionary = peers[pid]
			if not bool(e.get("alive", true)) or not bool(e.get("seen", false)):
				continue
			var pos: Vector3 = pl.global_position if (int(pid) == multiplayer.get_unique_id() and pl) \
				else Vector3(e.get("target_pos", Vector3.ZERO))
			if Vector2(pos.x - zone.x, pos.z - zone.z).length() < 7.0:
				counts[clampi(int(e.get("team", 0)), 0, 1)] += 1
	else:
		if pl and Vector2(pl.global_position.x - zone.x, pl.global_position.z - zone.z).length() < 7.0:
			counts[0] += 1
		for e in game.get("enemies"):
			if not bool(e.get("dead", false)):
				var bp: Vector3 = (e["body"] as Node3D).global_position
				if Vector2(bp.x - zone.x, bp.z - zone.z).length() < 7.0:
					counts[1] += 1
	if counts[0] > 0 and counts[1] > 0:
		return 2
	if counts[0] > counts[1]:
		return 0
	if counts[1] > counts[0]:
		return 1
	return -1

func _scan_minimap(game: Node) -> void:
	var bounds_list := [Rect2(-90, -34, 180, 68), Rect2(-62, -62, 124, 124),
		Rect2(-90, -70, 180, 140), Rect2(-35, -40, 70, 80),
		Rect2(-95, -25, 215, 50)]  # Gauntlet course
	minimap.bounds = bounds_list[clampi(_minimap_map, 0, 4)]
	minimap.map_name = game.MAP_NAMES[clampi(_minimap_map, 0, 4)]
	# Footprints are captured by main before the map meshes are
	# merged into chunks (merged geometry has no per-building
	# footprints left to scan).
	var captured: Array = game.get("minimap_rects")
	if captured != null and not captured.is_empty():
		minimap.rects = captured
		minimap.queue_redraw()
		return
	var rects: Array = []
	var root_node: Node = game.get("map_root")
	if root_node:
		for n in root_node.get_children():
			if not (n is StaticBody3D) or n.get_child_count() == 0:
				continue
			if n.name in ["Ground", "Perimeter", "InvisibleBorder", "DirtRoad", "DirtRoad2"]:
				continue
			var mi := n.get_child(0) as MeshInstance3D
			if mi == null:
				continue
			var pos: Vector3 = (n as Node3D).position
			if pos.y > 26.0:
				continue
			var col := Color(0.62, 0.66, 0.7, 0.95)
			if mi.mesh is BoxMesh:
				var sz: Vector3 = (mi.mesh as BoxMesh).size
				if sz.y < 0.7 or (minf(sz.x, sz.z) < 1.6 and maxf(sz.x, sz.z) < 3.0):
					continue
				var mat := (mi.mesh as BoxMesh).material as StandardMaterial3D
				if mat:
					col = mat.albedo_color.lightened(0.12)
					col.a = 0.95
				rects.append([Rect2(pos.x - sz.x * 0.5, pos.z - sz.z * 0.5, sz.x, sz.z), col])
			elif mi.mesh is CylinderMesh:
				var r: float = (mi.mesh as CylinderMesh).bottom_radius
				if r < 1.0:
					continue
				rects.append([Rect2(pos.x - r, pos.z - r, r * 2, r * 2), col])
	minimap.rects = rects
	minimap.queue_redraw()

func _circle_style(c: Color, radius: float) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.corner_radius_top_left = int(radius)
	s.corner_radius_top_right = int(radius)
	s.corner_radius_bottom_left = int(radius)
	s.corner_radius_bottom_right = int(radius)
	s.border_color = Color(1, 1, 1, 0.25)
	s.set_border_width_all(2)
	return s

func _make_panel(color: Color) -> Panel:
	var p := Panel.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", _circle_style(color, 999.0))
	add_child(p)
	return p

func _make_label(text: String, size_px: int) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 1)
	add_child(l)
	return l

func _add_button(id: String, text: String, center: Vector2, radius_h: float, key: String, toggle: bool = false) -> void:
	var panel := _make_panel(Color(0.05, 0.06, 0.08, 0.45))
	var lbl := _make_label(text, 16)
	btn_defaults[id] = center
	buttons.append({"id": id, "text": text, "center": center, "r": radius_h,
		"key": key, "toggle": toggle, "panel": panel, "lbl": lbl, "touch": -1, "on": false})
	if key != "":
		touch_state[key] = false

func _make_vignette(tint: Color) -> ColorRect:
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.color = Color(1, 1, 1, 1)
	rect.visible = false
	var shader := Shader.new()
	shader.code = "shader_type canvas_item;\nuniform vec4 tint : source_color = vec4(1.0, 0.0, 0.0, 1.0);\nuniform float strength = 0.0;\nvoid fragment() {\n\tvec2 uv = UV * 2.0 - 1.0;\n\tuv.x *= 0.82;\n\tfloat d = length(uv);\n\tfloat v = smoothstep(0.58 - 0.30 * strength, 1.28, d);\n\tCOLOR = vec4(tint.rgb, tint.a * v * strength);\n}\n"
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("tint", tint)
	mat.set_shader_parameter("strength", 0.0)
	rect.material = mat
	add_child(rect)
	return rect

func _build() -> void:
	_vignette_red = _make_vignette(Color(0.85, 0.05, 0.03, 1.0))
	_vignette_green = _make_vignette(Color(0.10, 0.85, 0.25, 1.0))
	# Real minimap top-left
	minimap = Minimap.new()
	minimap.name = "minimap"
	minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	minimap.clip_contents = true
	add_child(minimap)
	# Crosshair + hitmarker
	var cross := _make_label("+", 30)
	cross.name = "crosshair"
	smart_overlay = SmartOverlay.new()
	add_child(smart_overlay)
	threat_overlay = ThreatOverlay.new()
	add_child(threat_overlay)
	hitmarker = _make_label("X", 32)
	hitmarker.z_index = 60  # stays visible over the scope overlay
	hitmarker.add_theme_color_override("font_color", Color(1, 0.3, 0.2))
	hitmarker.visible = false
	weapon_label = _make_label("", 18)
	ammo_label = _make_label("", 24)
	msg_label = _make_label("", 17)
	prompt_label = _make_label("", 22)
	speed_label = _make_label("", 20)
	speed_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.85))
	score_panel = _make_panel(Color(0.04, 0.06, 0.09, 0.85))
	score_panel.visible = false
	score_label = _make_label("", 26)
	score_label.visible = false
	# Joystick
	joy_base = _make_panel(Color(0.05, 0.06, 0.08, 0.35))
	joy_knob = _make_panel(Color(0.85, 0.85, 0.88, 0.55))
	# Buttons (normalized center, radius as frac of height). Default layout
	# measured from Logan's 2026-12-18 screenshot (45668_15_9pfy.png):
	# Crouch/Jump centre-top, big FIRE top-right, big ADS bottom-right,
	# Lethal/Reload/Tactical/Melee around them, joystick bottom-left.
	# Saved custom positions/sizes still override these defaults; Reset
	# touch buttons returns to exactly this layout. No prone/Sprint button
	# (sprint is automatic when moving forward).
	_add_button("crouch_btn", "Crouch", Vector2(0.353, 0.222), 0.095, "crouch")
	_add_button("jump2", "Jump", Vector2(0.417, 0.272), 0.087, "jump")
	# Right side
	_add_button("gadget", "Lethal", Vector2(0.560, 0.275), 0.090, "gadget")
	_add_button("fire", "FIRE", Vector2(0.685, 0.231), 0.168, "fire")
	_add_button("heal", "Spec", Vector2(0.835, 0.210), 0.085, "special")
	_add_button("reload", "Reload", Vector2(0.775, 0.405), 0.095, "reload")
	_add_button("gadget2_btn", "Tactical", Vector2(0.902, 0.373), 0.090, "gadget2")
	_add_button("melee", "Melee", Vector2(0.687, 0.544), 0.095, "melee")
	_add_button("ads_big", "ADS", Vector2(0.838, 0.683), 0.168, "ads", true)
	_add_button("gear", "⚙", Vector2(0.955, 0.080), 0.050, "")
	_add_button("tech_btn", "TECH", Vector2(0.285, 0.375), 0.070, "tech")
	_add_button("reset_btn", "RESET", Vector2(0.075, 0.13), 0.055, "gauntlet_reset")
	speed_lines = SpeedLines.new()
	add_child(speed_lines)
	move_child(speed_lines, 0)
	_build_hud_cards()
	_build_settings()

func _card_style(selected: bool, ready: bool = false) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.10, 0.13, 0.17, 0.88) if selected else Color(0.04, 0.06, 0.09, 0.78)
	st.border_color = Color(0.95, 0.55, 0.15, 0.95) if selected else (Color(0.35, 0.9, 1.0, 0.8) if ready else Color(1, 1, 1, 0.28))
	st.set_border_width_all(3 if selected else 2)
	st.set_corner_radius_all(10)
	return st

func _make_card() -> Dictionary:
	var panel := Panel.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", _card_style(false))
	add_child(panel)
	var icon := TextureRect.new()
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	add_child(icon)
	var title := _make_label("", 15)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var status := _make_label("", 20)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	return {"panel": panel, "icon": icon, "title": title, "status": status}

func _build_hud_cards() -> void:
	lethal_card = _make_card()
	for i in 2:
		var c := _make_card()
		weapon_cards.append(c)
		slot_panels.append(c["panel"])
		slot_labels.append(c["title"])
	tactical_card = _make_card()
	special_card = _make_card()
	passive_card = _make_card()
	health_bg = _make_panel(Color(0.04, 0.06, 0.09, 0.85))
	var hbg := health_bg.get_theme_stylebox("panel") as StyleBoxFlat
	if hbg:
		hbg.border_color = Color(1, 1, 1, 0.45)
		hbg.set_border_width_all(2)
		hbg.set_corner_radius_all(7)
	health_fill = Panel.new()
	health_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hfill := StyleBoxFlat.new()
	hfill.bg_color = Color(0.30, 0.95, 0.45, 0.95)
	hfill.set_corner_radius_all(5)
	health_fill.add_theme_stylebox_override("panel", hfill)
	add_child(health_fill)
	health_label = _make_label("HP 100", 19)
	health_bg.visible = false
	health_fill.visible = false
	health_label.visible = false
	# Legacy center labels replaced by the cards.
	weapon_label.visible = false
	ammo_label.visible = false
	set_hud_state({"primary": 0, "secondary": 3, "cur": 0, "ammo": [30, 12],
		"reserve": [180, 96], "lethal_kind": "axe", "lethal_status": "x2",
		"lethal_ready": true, "tactical_kind": "cloak", "tactical_status": "READY",
		"tactical_ready": true, "special_kind": "", "special_status": "",
		"special_ready": false, "burn_id": "", "burn_name": "", "hp": 100})

func _layout_card(c: Dictionary, rect: Rect2, icon_h_frac: float = 0.58, status_frac: float = 0.26, status_top: bool = false) -> void:
	c["panel"].position = rect.position
	c["panel"].size = rect.size
	var pad := rect.size.y * 0.08
	c["icon"].position = rect.position + Vector2(pad, pad * 0.5)
	c["icon"].size = Vector2((rect.size.x * 0.68 if status_top else rect.size.x - pad * 2.0), rect.size.y * icon_h_frac)
	c["title"].position = rect.position + Vector2(pad + 2, rect.size.y * 0.62)
	c["title"].size = Vector2(rect.size.x * (0.92 if status_top else 0.56), rect.size.y * 0.34)
	c["title"].add_theme_font_size_override("font_size", maxi(11, int(rect.size.y * 0.18)))
	c["status"].position = rect.position + Vector2(rect.size.x * 0.56, rect.size.y * (0.04 if status_top else 0.58))
	c["status"].size = Vector2(rect.size.x * 0.40, rect.size.y * 0.38)
	c["status"].add_theme_font_size_override("font_size", maxi(12, int(rect.size.y * status_frac)))

func _slot_rect(i: int, vp: Vector2) -> Rect2:
	if hud_weapon_rects[i].size.x > 0.0:
		return hud_weapon_rects[i]
	var sc := clampf(vp.y / 720.0, 0.75, 1.25)
	var w := 196.0 * sc
	var h := 80.0 * sc
	return Rect2(Vector2(vp.x * 0.5 - w - 52.0 * sc + i * (w + 8.0 * sc), vp.y - h - 14.0 * sc), Vector2(w, h))

func set_loadout(lo: Array) -> void:
	if lo.size() < 2:
		return
	loadout = [int(lo[0]), int(lo[1])]
	_hud_state_key = ""  # force card refresh with new loadout
	_layout()

func _layout() -> void:
	var vp := get_viewport().get_visible_rect().size
	if vp.x <= 0.0:
		return
	if scope_overlay:
		scope_overlay.position = Vector2.ZERO
		scope_overlay.size = vp
		if scope_overlay.visible:
			scope_overlay.queue_redraw()
	if minimap:
		var d := vp.y * 0.27
		minimap.position = Vector2(vp.x * 0.018, vp.y * 0.035)
		minimap.size = Vector2(d, d)
	var cross := get_node_or_null("crosshair") as Label
	if cross:
		cross.position = vp * 0.5 - Vector2(20, 24)
		cross.size = Vector2(40, 48)
	hitmarker.position = vp * 0.5 - Vector2(20, 26)
	hitmarker.size = Vector2(40, 52)
	weapon_label.visible = false
	ammo_label.visible = false
	msg_label.visible = false
	prompt_label.position = Vector2(vp.x * 0.30, vp.y * 0.62)
	prompt_label.size = Vector2(vp.x * 0.40, 34)
	if speed_label:
		var ssc := clampf(vp.y / 720.0, 0.75, 1.25)
		speed_label.position = Vector2(vp.x * 0.5 - 100.0 * ssc, vp.y - 172.0 * ssc)
		speed_label.size = Vector2(200.0 * ssc, 30.0 * ssc)
		speed_label.add_theme_font_size_override("font_size", maxi(13, int(20.0 * ssc)))
	score_panel.position = Vector2(vp.x * 0.32, vp.y * 0.22)
	score_panel.size = Vector2(vp.x * 0.36, vp.y * 0.4)
	score_label.position = score_panel.position
	score_label.size = score_panel.size
	joy_center = Vector2(vp.x * joy_pos.x, vp.y * joy_pos.y)
	var jr := vp.y * JOY_R * _btn_scale("joystick")
	joy_base.position = joy_center - Vector2(jr, jr)
	joy_base.size = Vector2(jr, jr) * 2.0
	if joy_id == -1:
		_place_knob(Vector2.ZERO)
	for b in buttons:
		var r: float = vp.y * b["r"] * _btn_scale(b["id"])
		var c := Vector2(vp.x * b["center"].x, vp.y * b["center"].y)
		b["panel"].position = c - Vector2(r, r)
		b["panel"].size = Vector2(r, r) * 2.0
		b["lbl"].position = c - Vector2(r, r)
		b["lbl"].size = Vector2(r, r) * 2.0
		b["lbl"].add_theme_font_size_override("font_size", maxi(13, int(r * 0.42)))
	_layout_hud_cards(vp)
	if settings_panel:
		settings_panel.position = Vector2(vp.x * 0.5 - 240, vp.y * 0.08)
		settings_panel.size = Vector2(480, vp.y * 0.84)

func _layout_hud_cards(vp: Vector2) -> void:
	if weapon_cards.is_empty():
		return
	var sc := clampf(vp.y / 720.0, 0.75, 1.25)
	var wh := 80.0 * sc
	var ww := 196.0 * sc
	var sw := 118.0 * sc
	var gap := 8.0 * sc
	var total := sw + gap + ww + gap + ww + gap + sw
	var x := (vp.x - total) * 0.5
	var y := vp.y - wh - 14.0 * sc
	_layout_card(lethal_card, Rect2(Vector2(x, y), Vector2(sw, wh)), 0.52, 0.19, true)
	x += sw + gap
	for i in 2:
		hud_weapon_rects[i] = Rect2(Vector2(x, y), Vector2(ww, wh))
		_layout_card(weapon_cards[i], hud_weapon_rects[i])
		x += ww + gap
	_layout_card(tactical_card, Rect2(Vector2(x, y), Vector2(sw, wh)), 0.52, 0.19, true)
	# Burn-card chip + passive card under the minimap (top-left, Logan)
	var spw := 238.0 * sc
	var card_x := vp.x * 0.018
	var card_y := vp.y * 0.035 + vp.y * 0.27 + 8.0 * sc
	_layout_card(special_card, Rect2(Vector2(card_x, card_y), Vector2(spw, wh)))
	# Passive indicator under the burn-card chip (smaller)
	_layout_card(passive_card, Rect2(Vector2(card_x, card_y + wh + 6.0 * sc), Vector2(spw, 52.0 * sc)), 0.62, 0.24, true)
var charge_bg: Panel
var charge_fill: Panel
const WEAPON_TITLES := {0: "ASSAULT RIFLE", 1: "SMG", 2: "GRENADE LNCHR", 3: "PISTOL",
	4: "LMG", 5: "REVOLVER", 6: "SHOTGUN", 7: "SMART PISTOL", 8: "DBL-BARREL SNIPER",
	9: "THUNDER .50", 10: "BURST PISTOL", 11: "AK RIFLE", 12: "HI-PWR REVOLVER",
	13: "RPG-7", 14: "AUTO GL", 15: "DMR"}
const ITEM_TITLES := {"axe": "AXE", "frag": "FRAG", "cloak": "CLOAK",
	"stim": "STIM", "grapple": "GRAPPLE", "molotov": "MOLOTOV", "smoke": "SMOKE", "pulse": "PULSE BLADE", "holo": "HOLO PILOT", "phase": "PHASE SHIFT", "arc": "ARC STAR", "gravity": "GRAVITY STAR", "awall": "A-WALL", "smart": "SMART PISTOL",
	"hmg": "M2 HMG", "shield": "SHIELD", "slide_boost": "SLIDE BOOSTERS",
		"jump_boost": "JUMP BOOSTERS", "wall_hang": "WALL HANGS", "booster_pack": "BOOSTER PACK"}

func set_hud_state(d: Dictionary) -> void:
	if weapon_cards.is_empty():
		return
	var key := str(d)
	if key == _hud_state_key:
		return
	_hud_state_key = key
	var prim := int(d.get("primary", loadout[0]))
	var sec := int(d.get("secondary", loadout[1]))
	loadout = [prim, sec]
	var cur := int(d.get("cur", prim))
	var ammo: Array = d.get("ammo", [0, 0])
	var reserve: Array = d.get("reserve", [0, 0])
	var ammo_short: Array = d.get("ammo_short", ["", ""])
	var sec_icon := str(d.get("secondary_icon", ""))
	for i in 2:
		var wi: int = prim if i == 0 else sec
		var c: Dictionary = weapon_cards[i]
		if i == 1 and sec_icon != "":
			c["icon"].texture = Icons.item_texture(sec_icon)
		else:
			c["icon"].texture = Icons.weapon_texture(wi)
		c["title"].text = str(d.get("secondary_title", WEAPON_TITLES.get(wi, ""))) if i == 1 and d.has("secondary_title") else str(WEAPON_TITLES.get(wi, ""))
		var a_short := str(ammo_short[i]) if i < ammo_short.size() else ""
		c["status"].text = ("%d/%d %s" % [int(ammo[i]), int(reserve[i]), a_short]) if a_short != "" else ("%d/%d" % [int(ammo[i]), int(reserve[i])])
		var selected: bool = cur == wi
		if cur == -1:
			selected = false
		c["panel"].add_theme_stylebox_override("panel", _card_style(selected))
		c["title"].add_theme_color_override("font_color", Color(0.95, 0.62, 0.18) if selected else Color(0.82, 0.85, 0.9))
		c["icon"].modulate = Color(1, 1, 1, 1) if selected else Color(0.75, 0.78, 0.84, 0.9)
	for pair in [[lethal_card, "lethal"], [tactical_card, "tactical"]]:
		var c2: Dictionary = pair[0]
		var kind := str(d.get(pair[1] + "_kind", ""))
		if kind != "":
			c2["icon"].texture = Icons.item_texture(kind)
		c2["title"].text = str(ITEM_TITLES.get(kind, kind.to_upper()))
		c2["status"].text = str(d.get(pair[1] + "_status", ""))
		var ready: bool = bool(d.get(pair[1] + "_ready", false))
		c2["panel"].add_theme_stylebox_override("panel", _card_style(false, ready))
		c2["icon"].modulate = Color(1, 1, 1, 1) if ready else Color(0.55, 0.58, 0.64, 0.85)
		c2["status"].add_theme_color_override("font_color", Color(0.35, 0.9, 1.0) if ready else Color(0.75, 0.78, 0.84))
		c2["title"].add_theme_color_override("font_color", Color(0.82, 0.85, 0.9))
	# Burn-card chip (was the special card): active card name for
	# this life; status/icon come from its special (Smart/HMG/Shield)
	# when it has one. No card burned = dimmed NO BURN CARD.
	if not special_card.is_empty():
		var burn_id := str(d.get("burn_id", ""))
		var burn_name := str(d.get("burn_name", ""))
		var spec_kind := str(d.get("special_kind", ""))
		var spec_status := str(d.get("special_status", ""))
		var spec_ready: bool = bool(d.get("special_ready", false))
		if burn_name == "" and burn_id != "":
			burn_name = str(ITEM_TITLES.get(burn_id, burn_id.replace("_", " ").to_upper()))
		special_card["title"].autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if burn_id == "" and burn_name == "":
			special_card["icon"].texture = null
			special_card["title"].text = "NO BURN CARD"
			special_card["status"].text = ""
			special_card["panel"].add_theme_stylebox_override("panel", _card_style(false, false))
			special_card["icon"].modulate = Color(1, 1, 1, 0.35)
			special_card["title"].add_theme_color_override("font_color", Color(0.5, 0.54, 0.6))
			special_card["status"].add_theme_color_override("font_color", Color(0.5, 0.54, 0.6))
		else:
			special_card["icon"].texture = Icons.item_texture(spec_kind if spec_kind != "" else burn_id)
			special_card["title"].text = burn_name
			special_card["status"].text = spec_status if spec_status != "" and spec_status != burn_name and spec_status != "NO CARD" else "ACTIVE"
			var chip_ready: bool = spec_ready or spec_kind == ""
			special_card["panel"].add_theme_stylebox_override("panel", _card_style(false, chip_ready))
			special_card["icon"].modulate = Color(1, 1, 1, 1) if chip_ready else Color(0.55, 0.58, 0.64, 0.85)
			special_card["title"].add_theme_color_override("font_color", Color(1.0, 0.85, 0.25) if bool(d.get("burn_rare", false)) else Color(0.95, 0.62, 0.18))
			special_card["status"].add_theme_color_override("font_color", Color(0.35, 0.9, 1.0) if chip_ready else Color(0.75, 0.78, 0.84))
	if not passive_card.is_empty() and d.has("passive_kind"):
		var pk := str(d["passive_kind"])
		passive_card["icon"].texture = Icons.item_texture(pk)
		passive_card["title"].text = str(ITEM_TITLES.get(pk, pk.to_upper()))
		passive_card["status"].text = str(d.get("passive_status", "PASSIVE"))
		var passive_ready: bool = bool(d.get("passive_ready", true))
		passive_card["panel"].add_theme_stylebox_override("panel", _card_style(false, passive_ready))
		passive_card["icon"].modulate = Color(1, 1, 1, 1) if passive_ready else Color(0.55, 0.58, 0.64, 0.85)
		passive_card["status"].add_theme_color_override("font_color", Color(0.35, 0.9, 1.0) if passive_ready else Color(0.75, 0.78, 0.84))
		passive_card["title"].add_theme_color_override("font_color", Color(0.82, 0.85, 0.9))

func _place_knob(offset: Vector2) -> void:
	var vp := get_viewport().get_visible_rect().size
	var kr := vp.y * 0.064 * _btn_scale("joystick")
	joy_knob.position = joy_center + offset - Vector2(kr, kr)
	joy_knob.size = Vector2(kr, kr) * 2.0

func _build_settings() -> void:
	settings_panel = PanelContainer.new()
	settings_panel.visible = false
	settings_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(settings_panel)
	var scroll := ScrollContainer.new()
	scroll.mouse_filter = Control.MOUSE_FILTER_IGNORE
	settings_panel.add_child(scroll)
	settings_list = VBoxContainer.new()
	settings_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scroll.add_child(settings_list)

func refresh_settings() -> void:
	if settings_list == null:
		return
	for c in settings_list.get_children():
		c.queue_free()
	settings_rows.clear()
	var title := Label.new()
	title.text = "Controller remap — tap an action, then press a gamepad button. Tap ⚙ to close."
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	settings_list.add_child(title)
	var game := get_tree().get_first_node_in_group("game")
	if game:
		for action in game.pad_map.keys():
			var l := Label.new()
			l.text = "  %s : %s" % [game.action_label(action), game.pad_button_name(int(game.pad_map[action]))]
			l.custom_minimum_size = Vector2(440, 44)
			l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			l.add_theme_font_size_override("font_size", 20)
			settings_list.add_child(l)
			settings_rows.append({"label": l, "action": action})
	var note := Label.new()
	note.text = "Keyboard/mouse: WASD (auto-sprint forward), Ctrl/C crouch-slide, Space jump, R reload, 1/2/Q swap weapons, RMB ADS, LMB fire."
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	settings_list.add_child(note)

func set_weapon(wname: String, mag: int, reserve: int, idx: int) -> void:
	# Cards are driven by set_hud_state (player, every frame); this
	# keeps selection/ammo sane for one-off callers (HMG mount etc).
	_hud_state_key = ""
	if weapon_cards.is_empty():
		return
	var active_slot := loadout.find(idx)
	for i in weapon_cards.size():
		var c: Dictionary = weapon_cards[i]
		c["panel"].add_theme_stylebox_override("panel", _card_style(i == active_slot))
		if i == active_slot:
			c["status"].text = "%d/%d" % [mag, reserve]

func set_charge(frac: float) -> void:
	if charge_bg == null:
		charge_bg = Panel.new()
		charge_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		charge_bg.add_theme_stylebox_override("panel", _card_style(false))
		add_child(charge_bg)
		charge_fill = Panel.new()
		charge_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var fs := StyleBoxFlat.new()
		fs.bg_color = Color(0.35, 0.9, 1.0, 0.95)
		fs.set_corner_radius_all(5)
		charge_fill.add_theme_stylebox_override("panel", fs)
		add_child(charge_fill)
	var vp := get_viewport().get_visible_rect().size
	charge_bg.visible = frac > 0.01
	charge_fill.visible = frac > 0.01
	charge_bg.position = Vector2(vp.x * 0.5 - 110, vp.y * 0.56)
	charge_bg.size = Vector2(220, 16)
	charge_fill.position = charge_bg.position + Vector2(3, 3)
	charge_fill.size = Vector2(214.0 * clampf(frac, 0.0, 1.0), 10)

func set_prompt(s: String) -> void:
	if prompt_label:
		prompt_label.text = s

func toggle_scoreboard(kills: int) -> void:
	var show := not score_panel.visible
	score_panel.visible = show
	score_label.visible = show
	if show:
		score_label.text = "SCOREBOARD\n\nDummies down: %d\n\nBack / Tab to close" % kills

func show_message(_s: String) -> void:
	pass  # top-center status popups removed (Logan); HUD cards carry state

func show_hitmarker(kill: bool, headshot: bool = false) -> void:
	hitmarker.visible = true
	hitmarker.text = "✕" if headshot else "X"
	hitmarker.add_theme_font_size_override("font_size", 44 if headshot else 32)
	hitmarker.add_theme_color_override("font_color", Color(1, 0.15, 0.1) if kill else (Color(1, 0.45, 0.2) if headshot else Color(1,1,1)))
	var tw := create_tween()
	tw.tween_interval(0.18)
	tw.tween_callback(func() -> void: hitmarker.visible = false)

func _set_button_visual(b: Dictionary) -> void:
	var active: bool = b["touch"] != -1 or b["on"]
	var st := b["panel"].get_theme_stylebox("panel") as StyleBoxFlat
	if st:
		var ba := _btn_alpha(b["id"])
		st.bg_color = Color(0.25, 0.5, 0.75, 0.75 * ba) if active else Color(0.05, 0.06, 0.08, 0.45 * ba)

func _ads_hold() -> bool:
	var game := get_tree().get_first_node_in_group("game")
	return game != null and bool(game.settings.get("ads_hold", false))

func reset_ads_button() -> void:
	touch_state["ads"] = false
	for b in buttons:
		if b["key"] == "ads":
			b["on"] = false
			_set_button_visual(b)

func _press_button(b: Dictionary, index: int) -> void:
	# Controller mode: on-screen FIRE/ADS are dead (palm taps while holding
	# phone+pad re-latched touch fire). Finger becomes look-drag instead
	# via role assignment below by simply not claiming the button.
	if b["key"] in ["fire", "ads"]:
		var game := get_tree().get_first_node_in_group("game")
		if game and game.pad_mode():
			touch_roles[index] = "look" if look_id == -1 else "dead"
			if look_id == -1:
				look_id = index
			return
	b["touch"] = index
	touch_roles[index] = b["id"]
	if b["id"] == "gear":
		var game := get_tree().get_first_node_in_group("game")
		if game:
			game.pause_game()
	elif b["toggle"] and not (b["key"] == "ads" and _ads_hold()):
		# Hold-to-ADS (Settings): touch ADS is momentary, not toggle
		b["on"] = not b["on"]
		touch_state[b["key"]] = b["on"]
		# Keep buttons sharing a key (two ADS buttons) in sync, otherwise
		# one can hold the state on while the other shows off.
		for other in buttons:
			if other != b and other["key"] == b["key"]:
				other["on"] = b["on"]
				_set_button_visual(other)
	elif b["key"] != "":
		touch_state[b["key"]] = true
	_set_button_visual(b)

func _release_button(b: Dictionary) -> void:
	b["touch"] = -1
	if b["key"] == "ads" and _ads_hold():
		b["on"] = false
		touch_state["ads"] = false
		_set_button_visual(b)
		return
	if not b["toggle"] and b["key"] != "":
		# Only clear if no other held button shares this key (e.g. two FIRE buttons)
		var still := false
		for other in buttons:
			if other != b and other["key"] == b["key"] and other["touch"] != -1:
				still = true
		if not still:
			touch_state[b["key"]] = false
	_set_button_visual(b)

func _input(event: InputEvent) -> void:
	var vp := get_viewport().get_visible_rect().size
	if event is InputEventScreenTouch:
		var p: Vector2 = event.position
		if event.pressed:
			_on_press(event.index, p, vp)
		else:
			_on_release(event.index)
	elif event is InputEventScreenDrag:
		if edit_mode:
			_edit_drag(event.index, event.position, vp)
			return
		var role: String = touch_roles.get(event.index, "")
		if role == "joy":
			_update_joy(event.position, vp)
		elif role in ["look", "look2"]:
			touch_state["look_delta"] = touch_state.get("look_delta", Vector2.ZERO) + event.relative
		elif role != "" and role not in ["slot", "settings", "dead", "gear"]:
			# Holding a touch button (FIRE/ADS/jump/...) and dragging
			# that same finger rotates the camera too (Logan), while
			# the button stays held even if the finger slides off it
			touch_state["look_delta"] = touch_state.get("look_delta", Vector2.ZERO) + event.relative
	elif event is InputEventMouseButton and (edit_mode or not DisplayServer.is_touchscreen_available()):
		# Desktop testing: treat mouse as a single touch (index 999)
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_on_press(999, event.position, vp)
			else:
				_on_release(999)
	elif event is InputEventMouseMotion and (edit_mode or not DisplayServer.is_touchscreen_available()):
		if edit_mode and touch_roles.has(999):
			_edit_drag(999, event.position, vp)
			return
		var role2: String = touch_roles.get(999, "")
		if role2 == "joy":
			_update_joy(event.position, vp)
		elif role2 == "look":
			touch_state["look_delta"] = touch_state.get("look_delta", Vector2.ZERO) + event.relative

func _on_press(index: int, p: Vector2, vp: Vector2) -> void:
	if edit_mode:
		_edit_press(index, p, vp)
		return
	var game0 := get_tree().get_first_node_in_group("game")
	if game0 == null or str(game0.get("state")) != "playing":
		return  # menu/pause panels own touches outside a match
	if touch_roles.has(index):
		return
	if not touch_controls_visible:
		# First tap with a pad connected just brings the touch UI back.
		_touch_override = true
		set_touch_controls_visible(true)
		touch_roles[index] = "dead"
		return
	# Settings panel open: taps go to remap rows (or gear to close)
	if settings_panel.visible:
		for b in buttons:
			if b["id"] == "gear" and _hit(b, p, vp):
				_press_button(b, index)
				return
		for row in settings_rows:
			var l: Label = row["label"]
			if l.get_global_rect().has_point(p):
				var game := get_tree().get_first_node_in_group("game")
				if game:
					game.remap_action = row["action"]
					game.remap_armed = false
					l.text = "  %s : press a gamepad button…" % row["action"]
				touch_roles[index] = "settings"
				return
		touch_roles[index] = "settings"
		return
	# Buttons first (smallest radius first so overlapping big buttons don't steal)
	var sorted := buttons.duplicate()
	sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["r"] < b["r"])
	for b in sorted:
		if _is_hidden(b["id"]):
			continue  # hidden buttons are non-interactive in gameplay
		if _hit(b, p, vp):
			_press_button(b, index)
			return
	# Weapon slots: 2 loadout slots -> weapon index
	for i in 2:
		if _slot_rect(i, vp).has_point(p):
			touch_state["weapon"] = loadout[i]
			touch_state["weapon_hold"] = true
			touch_roles[index] = "slot"
			return
	# Joystick: generous zone around its center, bottom-left
	if joy_id == -1 and not _is_hidden("joystick") and p.distance_to(joy_center) < vp.y * 0.22 * _btn_scale("joystick"):
		joy_id = index
		touch_roles[index] = "joy"
		_update_joy(p, vp)
		return
	# Everything else on the right 2/3 is look-drag; a second look
	# finger still rotates even while the first is down / firing
	if p.x > vp.x * 0.30:
		if look_id == -1:
			look_id = index
			touch_roles[index] = "look"
		else:
			touch_roles[index] = "look2"
		return
	# Left side fallback: joystick if free
	if joy_id == -1 and not _is_hidden("joystick"):
		joy_id = index
		touch_roles[index] = "joy"
		_update_joy(p, vp)

func _hit(b: Dictionary, p: Vector2, vp: Vector2) -> bool:
	var c := Vector2(vp.x * b["center"].x, vp.y * b["center"].y)
	# Slightly generous hit radius for thumbs
	return p.distance_to(c) <= vp.y * b["r"] * _btn_scale(b["id"]) * 1.15

func _on_release(index: int) -> void:
	if edit_mode:
		touch_roles.erase(index)
		_save_button_positions()
		return
	var role: String = touch_roles.get(index, "")
	if role == "slot":
		touch_state["weapon_hold"] = false
	touch_roles.erase(index)
	if role == "joy":
		joy_id = -1
		touch_state["move"] = Vector2.ZERO
		_place_knob(Vector2.ZERO)
	elif role == "look":
		look_id = -1
	else:
		for b in buttons:
			if b["id"] == role and b["touch"] == index:
				_release_button(b)

func _update_joy(p: Vector2, vp: Vector2) -> void:
	var max_r := vp.y * JOY_R * _btn_scale("joystick")
	var d := (p - joy_center).limit_length(max_r)
	_place_knob(d)
	var v := d / max_r
	if v.length() < 0.12:
		v = Vector2.ZERO
	touch_state["move"] = v

# --- Touch button customization (size / opacity / positions) ---
func apply_button_settings() -> void:
	var game := get_tree().get_first_node_in_group("game")
	if game == null:
		return
	btn_scale = clampf(float(game.settings.get("btn_scale", 1.0)), 0.6, 1.6)
	btn_alpha = clampf(float(game.settings.get("btn_alpha", 1.0)), 0.15, 1.0)
	btn_scale_map = (game.settings.get("btn_scale_map", {}) as Dictionary).duplicate()
	btn_alpha_map = (game.settings.get("btn_alpha_map", {}) as Dictionary).duplicate()
	btn_hidden_map = (game.settings.get("btn_hidden", {}) as Dictionary).duplicate()
	btn_hidden_map.erase("gear")  # settings button can never be hidden
	var pos: Dictionary = game.settings.get("btn_pos", {})
	for b in buttons:
		if pos.has(b["id"]):
			var a: Array = pos[b["id"]]
			b["center"] = Vector2(float(a[0]), float(a[1]))
		elif btn_defaults.has(b["id"]):
			b["center"] = btn_defaults[b["id"]]
		_set_button_visual(b)
		b["lbl"].modulate.a = _btn_alpha(b["id"])
	if pos.has("joystick"):
		var ja: Array = pos["joystick"]
		joy_pos = Vector2(float(ja[0]), float(ja[1]))
	else:
		joy_pos = joy_default
	if joy_base:
		joy_base.modulate.a = _btn_alpha("joystick")
		joy_knob.modulate.a = _btn_alpha("joystick")
	_layout()
	_refresh_button_visibility()

func _save_button_positions() -> void:
	var game := get_tree().get_first_node_in_group("game")
	if game == null:
		return
	var pos := {}
	for b in buttons:
		if b["center"] != btn_defaults.get(b["id"], b["center"]):
			pos[b["id"]] = [b["center"].x, b["center"].y]
	if joy_pos != joy_default:
		pos["joystick"] = [joy_pos.x, joy_pos.y]
	game.settings["btn_pos"] = pos
	game.settings["btn_scale_map"] = btn_scale_map
	game.settings["btn_alpha_map"] = btn_alpha_map
	game.settings["btn_hidden"] = btn_hidden_map
	game.save_settings()

func begin_button_edit() -> void:
	edit_mode = true
	var game0 := get_tree().get_first_node_in_group("game")
	if game0:
		set_loadout([int(game0.settings.get("loadout_primary", 0)), int(game0.settings.get("loadout_secondary", 3))])
	process_mode = Node.PROCESS_MODE_ALWAYS  # game is paused in menus
	clear_touch_state()
	set_touch_controls_visible(true)
	if edit_label == null:
		edit_label = _make_label("", 26)
	edit_label.text = "Drag to move · tap a button, then HIDE/SHOW · sliders edit last touched"
	edit_label.visible = true
	if edit_done_panel == null:
		edit_done_panel = _make_panel(Color(0.1, 0.45, 0.2, 0.92))
		edit_reset_panel = _make_panel(Color(0.5, 0.15, 0.12, 0.92))
		edit_done_label = _make_label("DONE", 30)
		edit_reset_label = _make_label("RESET", 30)
	if edit_size_track == null:
		edit_size_track = _make_panel(Color(0.05, 0.06, 0.08, 0.75))
		edit_alpha_track = _make_panel(Color(0.05, 0.06, 0.08, 0.75))
		edit_size_knob = _make_panel(Color(0.95, 0.55, 0.15, 0.95))
		edit_alpha_knob = _make_panel(Color(0.2, 0.75, 0.9, 0.95))
		edit_size_label = _make_label("", 22)
		edit_alpha_label = _make_label("", 22)
	if edit_hide_panel == null:
		edit_hide_panel = _make_panel(Color(0.35, 0.25, 0.55, 0.92))
		edit_hide_label = _make_label("HIDE", 26)
	for n in [edit_done_panel, edit_reset_panel, edit_done_label, edit_reset_label,
			edit_size_track, edit_alpha_track, edit_size_knob, edit_alpha_knob,
			edit_size_label, edit_alpha_label, edit_hide_panel, edit_hide_label]:
		n.visible = true
	_refresh_button_visibility()
	_layout_edit_ui()

func _layout_edit_ui() -> void:
	var vp := get_viewport().get_visible_rect().size
	edit_done_rect = Rect2(Vector2(vp.x * 0.40, vp.y * 0.03), Vector2(vp.x * 0.20, vp.y * 0.09))
	edit_reset_rect = Rect2(Vector2(vp.x * 0.63, vp.y * 0.03), Vector2(vp.x * 0.20, vp.y * 0.09))
	edit_hide_rect = Rect2(Vector2(vp.x * 0.40, vp.y * 0.85), Vector2(vp.x * 0.20, vp.y * 0.09))
	if edit_hide_panel:
		edit_hide_panel.position = edit_hide_rect.position
		edit_hide_panel.size = edit_hide_rect.size
		edit_hide_label.position = edit_hide_rect.position
		edit_hide_label.size = edit_hide_rect.size
		edit_hide_label.add_theme_font_size_override("font_size", 20)
		edit_hide_label.text = "SETTINGS (can't hide)" if edit_selected == "gear" else ("SHOW " if _is_hidden(edit_selected) else "HIDE ") + edit_selected.to_upper()
		edit_hide_panel.modulate.a = 0.45 if edit_selected == "gear" else 1.0
	if edit_label:
		edit_label.position = Vector2(vp.x * 0.25, vp.y * 0.13)
		edit_label.size = Vector2(vp.x * 0.5, 40)
	if edit_done_panel:
		edit_done_panel.position = edit_done_rect.position
		edit_done_panel.size = edit_done_rect.size
		edit_done_label.position = edit_done_rect.position
		edit_done_label.size = edit_done_rect.size
		edit_reset_panel.position = edit_reset_rect.position
		edit_reset_panel.size = edit_reset_rect.size
		edit_reset_label.position = edit_reset_rect.position
		edit_reset_label.size = edit_reset_rect.size
	# Size + opacity sliders, top-left, adjustable while dragging buttons
	edit_size_rect = Rect2(Vector2(vp.x * 0.035, vp.y * 0.045), Vector2(vp.x * 0.30, vp.y * 0.045))
	edit_alpha_rect = Rect2(Vector2(vp.x * 0.035, vp.y * 0.125), Vector2(vp.x * 0.30, vp.y * 0.045))
	if edit_size_track:
		edit_size_track.position = edit_size_rect.position
		edit_size_track.size = edit_size_rect.size
		edit_alpha_track.position = edit_alpha_rect.position
		edit_alpha_track.size = edit_alpha_rect.size
		var kd := vp.y * 0.055
		var sf := (_btn_scale(edit_selected) - 0.6) / 1.0
		var af := (_btn_alpha(edit_selected) - 0.15) / 0.85
		edit_size_knob.position = Vector2(edit_size_rect.position.x + sf * edit_size_rect.size.x - kd * 0.5,
			edit_size_rect.get_center().y - kd * 0.5)
		edit_size_knob.size = Vector2(kd, kd)
		edit_alpha_knob.position = Vector2(edit_alpha_rect.position.x + af * edit_alpha_rect.size.x - kd * 0.5,
			edit_alpha_rect.get_center().y - kd * 0.5)
		edit_alpha_knob.size = Vector2(kd, kd)
		edit_size_label.text = "%s size  %.2f" % [edit_selected.to_upper(), _btn_scale(edit_selected)]
		edit_size_label.position = edit_size_rect.position + Vector2(0, -vp.y * 0.042)
		edit_size_label.size = edit_size_rect.size
		edit_alpha_label.text = "%s opacity  %.2f" % [edit_selected.to_upper(), _btn_alpha(edit_selected)]
		edit_alpha_label.position = edit_alpha_rect.position + Vector2(0, -vp.y * 0.042)
		edit_alpha_label.size = edit_alpha_rect.size

func end_button_edit() -> void:
	edit_mode = false
	_save_button_positions()
	if edit_label:
		edit_label.visible = false
	for n in [edit_done_panel, edit_reset_panel, edit_done_label, edit_reset_label,
			edit_size_track, edit_alpha_track, edit_size_knob, edit_alpha_knob,
			edit_size_label, edit_alpha_label, edit_hide_panel, edit_hide_label]:
		if n:
			n.visible = false
	_refresh_button_visibility()
	get_tree().call_group("menu", "show_panel", "settings")

func _edit_press(index: int, p: Vector2, vp: Vector2) -> void:
	if edit_size_rect.grow(vp.y * 0.03).has_point(p):
		touch_roles[index] = "edit:size"
		_edit_drag(index, p, vp)
		return
	if edit_alpha_rect.grow(vp.y * 0.03).has_point(p):
		touch_roles[index] = "edit:opacity"
		_edit_drag(index, p, vp)
		return
	if edit_hide_rect.has_point(p):
		if edit_selected != "gear":
			if _is_hidden(edit_selected):
				btn_hidden_map.erase(edit_selected)
			else:
				btn_hidden_map[edit_selected] = true
			_save_button_positions()
			_refresh_button_visibility()
			_layout_edit_ui()
		return
	if edit_done_rect.has_point(p):
		end_button_edit()
		return
	if edit_reset_rect.has_point(p):
		for b in buttons:
			b["center"] = btn_defaults[b["id"]]
		btn_scale_map.clear()
		btn_alpha_map.clear()
		btn_hidden_map.clear()
		_refresh_button_visibility()
		joy_pos = joy_default
		_save_button_positions()
		_layout()
		return
	var sorted := buttons.duplicate()
	sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["r"] < b["r"])
	for b in sorted:
		if _hit(b, p, vp):
			touch_roles[index] = "edit:" + b["id"]
			edit_selected = b["id"]
			_layout_edit_ui()
			return
	if p.distance_to(joy_center) < vp.y * JOY_R * _btn_scale("joystick") * 1.3:
		touch_roles[index] = "edit:joystick"
		edit_selected = "joystick"
		_layout_edit_ui()

func _edit_drag(index: int, p: Vector2, vp: Vector2) -> void:
	var role: String = touch_roles.get(index, "")
	if not role.begins_with("edit:"):
		return
	var id := role.substr(5)
	if id in ["size", "opacity"]:
		# Sliders only affect the last touched button (Logan)
		var game := get_tree().get_first_node_in_group("game")
		if id == "size":
			var f := clampf((p.x - edit_size_rect.position.x) / edit_size_rect.size.x, 0.0, 1.0)
			btn_scale_map[edit_selected] = 0.6 + f * 1.0
		else:
			var f2 := clampf((p.x - edit_alpha_rect.position.x) / edit_alpha_rect.size.x, 0.0, 1.0)
			btn_alpha_map[edit_selected] = 0.15 + f2 * 0.85
			for b in buttons:
				if b["id"] == edit_selected:
					_set_button_visual(b)
					b["lbl"].modulate.a = _btn_alpha(b["id"])
			if edit_selected == "joystick":
				joy_base.modulate.a = _btn_alpha("joystick")
				joy_knob.modulate.a = _btn_alpha("joystick")
		if game:
			game.settings["btn_scale_map"] = btn_scale_map
			game.settings["btn_alpha_map"] = btn_alpha_map
			game.save_settings()
		_layout()
		_layout_edit_ui()
		return
	var c := Vector2(clampf(p.x / vp.x, 0.03, 0.97), clampf(p.y / vp.y, 0.04, 0.96))
	if id == "joystick":
		joy_pos = c
	else:
		for b in buttons:
			if b["id"] == id:
				b["center"] = c
	_layout()

# Clear one touch key (and its buttons' toggle/held state). Called by the
# game on controller trigger press/release so a touch ADS toggle (or a
# palm-tapped FIRE button) can never hold aim/fire on after LT/RT is let go.
func clear_touch_key(key: String) -> void:
	touch_state[key] = false
	for b in buttons:
		if b["key"] == key:
			b["on"] = false
			if b["touch"] != -1:
				touch_roles.erase(b["touch"])
				b["touch"] = -1
			_set_button_visual(b)

# Called on every menu/pause transition: a touch release missed while the HUD
# was paused must never leave fire/ADS/etc. latched on.
func clear_touch_state() -> void:
	touch_roles.clear()
	joy_id = -1
	look_id = -1
	for b in buttons:
		b["touch"] = -1
		b["on"] = false
		_set_button_visual(b)
	for k in touch_state.keys():
		if k == "move" or k == "look_delta":
			touch_state[k] = Vector2.ZERO
		elif k == "weapon":
			touch_state[k] = -1
		else:
			touch_state[k] = false
	_place_knob(Vector2.ZERO)

# Smart Pistol lock boxes: one per locked dummy, box shrinks and
# turns cyan->orange as locks fill (pips show lock count).
# Sniper scope view: black outside the glass, mil-dot crosshair.
class ScopeOverlay:
	extends Control
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_preset(Control.PRESET_FULL_RECT)
		z_index = 50  # over buttons/cards, under hitmarker
		resized.connect(queue_redraw)
	func _draw() -> void:
		var vp := size
		if vp.x <= 0.0 or vp.y <= 0.0:
			vp = get_viewport_rect().size
		if vp.x <= 0.0 or vp.y <= 0.0:
			return
		var c := vp * 0.5
		# Glass diameter = 92% of the smaller screen dimension, so the whole
		# circle always fits (landscape phone: 92% of height), any aspect.
		var r := minf(vp.x, vp.y) * 0.46
		# Black surround: rects beyond the glass bounding square, plus an
		# exact fan of quads from the circle edge out to that square
		# (ray/bounds intersection per segment). No fat ring, no square
		# corners of game view left visible, no corner leaks. This is a 2D
		# overlay only: viewport size/aspect/render scale never change.
		draw_rect(Rect2(0, 0, vp.x, c.y - r), Color.BLACK)
		draw_rect(Rect2(0, c.y + r, vp.x, vp.y - c.y - r), Color.BLACK)
		draw_rect(Rect2(0, c.y - r, c.x - r, r * 2.0), Color.BLACK)
		draw_rect(Rect2(c.x + r, c.y - r, vp.x - c.x - r, r * 2.0), Color.BLACK)
		var bounds := Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0)
		var segs := 96
		for i in segs:
			var a0 := TAU * float(i) / float(segs)
			var a1 := TAU * float(i + 1) / float(segs)
			var d0 := Vector2(cos(a0), sin(a0))
			var d1 := Vector2(cos(a1), sin(a1))
			draw_colored_polygon(PackedVector2Array([
				c + d0 * r, c + d1 * r,
				c + d1 * _ray_to_bounds(c, d1, bounds),
				c + d0 * _ray_to_bounds(c, d0, bounds)]),
				Color.BLACK)
		# Thin scope ring on the glass edge.
		draw_arc(c, r, 0, TAU, 128, Color(0.02, 0.02, 0.03), maxf(3.0, vp.y * 0.006), true)
		# Mil-dot reticle, centered on the shot point (screen center).
		var col := Color(0.05, 0.05, 0.05, 0.9)
		var lw := maxf(1.5, vp.y * 0.0025)
		draw_line(c + Vector2(-r, 0), c + Vector2(r, 0), col, lw, true)
		draw_line(c + Vector2(0, -r), c + Vector2(0, r), col, lw, true)
		for i in range(-4, 5):
			if i == 0:
				continue
			draw_circle(c + Vector2(i * r * 0.18, 0), maxf(2.0, vp.y * 0.004), col)
			draw_circle(c + Vector2(0, i * r * 0.18), maxf(2.0, vp.y * 0.004), col)
	func _ray_to_bounds(c: Vector2, d: Vector2, bounds: Rect2) -> float:
		# Distance from center to the bounds-rect edge along direction d.
		var t := 1e9
		if d.x > 0.0001:
			t = minf(t, (bounds.end.x - c.x) / d.x)
		elif d.x < -0.0001:
			t = minf(t, (c.x - bounds.position.x) / -d.x)
		if d.y > 0.0001:
			t = minf(t, (bounds.end.y - c.y) / d.y)
		elif d.y < -0.0001:
			t = minf(t, (c.y - bounds.position.y) / -d.y)
		return t

func set_scope(on: bool) -> void:
	if scope_overlay == null:
		scope_overlay = ScopeOverlay.new()
		add_child(scope_overlay)
	if scope_active == on and scope_overlay.visible == on:
		return  # called every physics frame; only act on change
	scope_active = on
	scope_overlay.visible = on
	if on:
		scope_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
		scope_overlay.position = Vector2.ZERO
		scope_overlay.size = get_viewport().get_visible_rect().size
		scope_overlay.queue_redraw()
	var cross := get_node_or_null("crosshair") as Label
	if cross:
		cross.visible = not on
	_refresh_button_visibility()


func set_smart_locks(boxes: Array, active: bool = false, smart_equipped: bool = false) -> void:
	if smart_overlay == null:
		return
	smart_overlay.boxes = boxes
	smart_overlay.active = active
	_smart_equipped = smart_equipped
	smart_overlay.queue_redraw()
	var cross := get_node_or_null("crosshair") as Label
	if cross:
		cross.visible = not smart_equipped and not scope_active  # Smart Pistol / scope: no crosshair
	for panel in lock_panels:
		panel.visible = false
	for lbl in lock_labels:
		lbl.visible = false

func set_abilities(_text: String) -> void:
	# Replaced by the structured HUD cards (set_hud_state).
	if ability_label:
		ability_label.visible = false

# Touch presets / layout codes / mirror (#17)
func layout_code() -> String:
	var d := {}
	for b in buttons: d[b["id"]] = [b["center"].x, b["center"].y, _btn_scale(b["id"])]
	d["joy"] = [joy_pos.x, joy_pos.y]
	return Marshalls.utf8_to_base64(JSON.stringify(d))
func apply_layout_code(code: String) -> bool:
	var parsed = JSON.parse_string(Marshalls.base64_to_utf8(code.strip_edges()))
	if typeof(parsed) != TYPE_DICTIONARY: return false
	for b in buttons:
		if parsed.has(b["id"]):
			var a: Array = parsed[b["id"]]; b["center"] = Vector2(float(a[0]), float(a[1]))
	if parsed.has("joy"): joy_pos = Vector2(float(parsed["joy"][0]), float(parsed["joy"][1]))
	_layout(); return true
func mirror_layout() -> void:
	for b in buttons: b["center"].x = 1.0 - b["center"].x
	joy_pos.x = 1.0 - joy_pos.x; _layout()
func apply_touch_preset(n: int) -> void:
	# 0 default, 1 claw (fire top), 2 thumbs (big), 3 compact
	for b in buttons: b["center"] = btn_defaults.get(b["id"], b["center"])
	joy_pos = joy_default
	if n == 1:
		for b in buttons:
			if b["id"] == "fire": b["center"] = Vector2(0.88, 0.28)
			if b["id"] == "jump": b["center"] = Vector2(0.72, 0.22)
	elif n == 2:
		btn_scale = 1.25
	elif n == 3:
		btn_scale = 0.8
	_layout()
