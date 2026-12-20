extends CanvasLayer
# Main menu / pause / settings / controls. Touch-friendly big buttons,
# controller navigable (D-pad/stick focus + A to select, B to go back).

const Icons = preload("res://scripts/icons.gd")
const PilotRigid = preload("res://scripts/pilot_rigid.gd")
const DISCORD_URL := "https://discord.gg/F5UKEbcB7c"
var game: Node
var root: Control
var panels := {}
var back_target := "main"
var exit_btn: Button  # top-left exit/back button, present on every menu panel
var awaiting_remap := false

# --- Controller calibration wizard (nonstandard pads, e.g. Raptor 8) ---
const CAL_STEPS := [
	["axis", "move_x", "Push the LEFT stick to the RIGHT and hold"],
	["axis", "move_y", "Push the LEFT stick DOWN and hold"],
	["axis", "look_x", "Push the RIGHT stick to the RIGHT and hold"],
	["axis", "look_y", "Push the RIGHT stick DOWN and hold"],
	["action", "fire", "Pull the RIGHT TRIGGER (RT) fully"],
	["action", "ads", "Pull the LEFT TRIGGER (LT) fully"],
	["action", "jump", "Press A (bottom face button)"],
	["action", "crouch", "Press B (right face button)"],
	["action", "reload", "Press X (left face button)"],
	["action", "weapon_next", "Press Y (top face button)"],
	["action", "tactical", "Press LEFT BUMPER (LB)"],
	["action", "ordnance", "Press RIGHT BUMPER (RB)"],
	["action", "sprint", "Click the LEFT stick in"],
	["action", "melee", "Click the RIGHT stick in"],
	["action", "interact", "Press D-pad UP"],
	["action", "special", "Press D-pad DOWN"],
	["action", "anti_titan", "Press D-pad LEFT"],
	["action", "gauntlet_reset", "Press D-pad RIGHT"],
	["action", "scoreboard", "Press BACK / SELECT"],
	["action", "pause", "Press START / MENU"],
]
var cal_active := false
var cal_step := 0
var cal_profile := {}
var cal_rest: Array = []
var cal_wait_release := true
var cal_label: Label
var cal_row: HBoxContainer
var cal_msg := ""

func _cal_start() -> void:
	if Input.get_connected_joypads().is_empty():
		cal_label.text = "No controller connected. Connect it first, then tap CALIBRATE CONTROLLER."
		return
	var dev: int = game.pad_device_id()
	cal_rest.clear()
	for a in range(10):
		cal_rest.append(Input.get_joy_axis(dev, a))
	cal_profile = {"name": Input.get_joy_name(dev), "axes": {}, "actions": {}}
	cal_step = 0
	cal_active = true
	cal_wait_release = true
	cal_msg = ""
	cal_row.visible = true
	_cal_prompt()

func _cal_prompt() -> void:
	if cal_step >= CAL_STEPS.size():
		return
	var st: Array = CAL_STEPS[cal_step]
	cal_label.text = "CALIBRATING %s  (%d/%d)\n%s\nRelease everything first, then do it. Tap SKIP for default, CANCEL to stop.%s" % [
		String(cal_profile.get("name", "controller")), cal_step + 1, CAL_STEPS.size(), String(st[2]),
		("\n" + cal_msg) if cal_msg != "" else ""]

func _cal_neutral() -> bool:
	var dev: int = game.pad_device_id()
	for b in range(32):
		if Input.is_joy_button_pressed(dev, b):
			return false
	for a in range(10):
		if absf(Input.get_joy_axis(dev, a) - float(cal_rest[a])) > 0.35:
			return false
	return true

func _cal_advance() -> void:
	cal_step += 1
	cal_wait_release = true
	if cal_step >= CAL_STEPS.size():
		cal_active = false
		cal_row.visible = false
		game.save_pad_profile(cal_profile)
		cal_label.text = "Calibration saved for %s. It applies automatically whenever this controller connects. Test it in game!" % String(cal_profile.get("name", "controller"))
		refresh_controls()
	else:
		_cal_prompt()

func _cal_capture_axis(axis: int, delta: float) -> void:
	var st: Array = CAL_STEPS[cal_step]
	var dir := 1.0 if delta > 0.0 else -1.0
	if String(st[0]) == "axis":
		for k in cal_profile["axes"].keys():
			if int(cal_profile["axes"][k][0]) == axis:
				cal_msg = "That axis was already captured for %s - push the correct stick, or SKIP." % k
				cal_wait_release = true
				_cal_prompt()
				return
		cal_profile["axes"][String(st[1])] = [axis, dir, float(cal_rest[axis])]
	else:
		for k in cal_profile["actions"].keys():
			var sp: Array = cal_profile["actions"][k]
			if String(sp[0]) == "a" and int(sp[1]) == axis and float(sp[2]) == dir:
				cal_msg = "Already used for %s - press a different control, or SKIP." % game.action_label(k)
				cal_wait_release = true
				_cal_prompt()
				return
		cal_profile["actions"][String(st[1])] = ["a", axis, dir, float(cal_rest[axis])]
	cal_msg = ""
	_cal_advance()

func _cal_capture_button(idx: int) -> void:
	var st: Array = CAL_STEPS[cal_step]
	if String(st[0]) != "action":
		return  # stick steps only accept axis movement
	for k in cal_profile["actions"].keys():
		var sp: Array = cal_profile["actions"][k]
		if String(sp[0]) == "b" and int(sp[1]) == idx:
			cal_msg = "Already used for %s - press a different button, or SKIP." % game.action_label(k)
			cal_wait_release = true
			_cal_prompt()
			return
	cal_profile["actions"][String(st[1])] = ["b", idx]
	cal_msg = ""
	_cal_advance()

func _cal_skip() -> void:
	if not cal_active:
		return
	var st: Array = CAL_STEPS[cal_step]
	if String(st[0]) == "axis":
		var defs := {"move_x": [0, 1.0, 0.0], "move_y": [1, 1.0, 0.0], "look_x": [2, 1.0, 0.0], "look_y": [3, 1.0, 0.0]}
		cal_profile["axes"][String(st[1])] = defs[String(st[1])]
	else:
		var code := int(game.DEFAULT_PAD_MAP[String(st[1])])
		if code >= game.TRIGGER:
			cal_profile["actions"][String(st[1])] = ["a", code - game.TRIGGER, 1.0, 0.0]
		else:
			cal_profile["actions"][String(st[1])] = ["b", code]
	cal_msg = ""
	_cal_advance()

func _cal_cancel() -> void:
	cal_active = false
	cal_row.visible = false
	cal_label.text = "Calibration cancelled - nothing saved. Defaults / previous profile still apply."

func _cal_tick() -> void:
	if not cal_active:
		return
	if cal_wait_release:
		if _cal_neutral():
			cal_wait_release = false
			_cal_prompt()
		return
	var dev: int = game.pad_device_id()
	var best_axis := -1
	var best_delta := 0.55
	for a in range(10):
		var d := Input.get_joy_axis(dev, a) - float(cal_rest[a])
		if absf(d) > best_delta:
			best_delta = absf(d)
			best_axis = a
	if best_axis >= 0:
		_cal_capture_axis(best_axis, Input.get_joy_axis(dev, best_axis) - float(cal_rest[best_axis]))

var controls_list: VBoxContainer
var value_labels := {}
var sliders := {}
var invert_check: CheckBox
var quality_opt: OptionButton
var difficulty_btn: Button
const DIFFICULTY_NAMES := ["EASY", "NORMAL", "HARD", "NO ENEMIES"]
const GAMEMODE_DESCRIPTIONS := [
	"Survive scaling waves of enemy pilots. No timer — how long can you last?",
	"Blue vs Red. First team to 25 kills wins (5:00). Bots fill Red solo; teams in multiplayer.",
	"Steal the enemy flag and bring it home. First to 3 captures wins (7:00). Tie = sudden death.",
	"Hold the zone to score — it moves every 60s. First team to 100 wins (5:00).",
	"Bounty Hunt: kills earn $, bank it at your pad. Die and lose half your carried $. First to $500.",
	"Amped Hardpoint: hold the zone uncontested with 2+ pilots to score double.",
	"Live Fire: 60s rounds, no respawn, carry the neutral flag to the enemy base. First to 5 rounds.",
	"Marked for Death: one pilot per team is marked. Kill their marked pilot to score.",
	"Free For All: everyone vs everyone. First to 20 kills.",
	"Frontier Defense: defend the Harvester through 5 waves of Crimson AI.",
	"Practice vs AI: TDM rules vs bots, earn progression at a relaxed pace.",
	"One Life: no respawns. Last team standing scores."]
var aim_assist_opt: OptionButton
var aim_assist_check: CheckBox
var slide_release_jump_check: CheckBox
var flick_strafe_check: CheckBox
var speedometer_check: CheckBox
var speed_unit_opt: OptionButton
var ads_hold_check: CheckBox
var profile_name_edit: LineEdit
var profile_email_edit: LineEdit
var profile_stats_label: Label
var profile_gauntlet_label: Label
var gauntlet_btn: Button
var respawn_btn: Button
var burn_header_label: Label
var burn_slots_box: VBoxContainer
var burn_slot_btns: Array = []
var _burn_flying := false
var burn_deck_box: VBoxContainer
var burn_pack_label: Label
var burn_sel_slot := 0
var burn_status_msg := ""
var burn_pending_msg := ""
var burn_pickers: Array = []
var burn_carousels: Array = []  # animated card carousels (deck + pickers)
var burn_deck_car := {}
var burn_deck_ids: Array = []
var burn_deck_action_label: Label
var burn_deck_slot_btn: Button
var burn_deck_sell_btn: Button
var _burn_anim_t := 0.0
var profile_player_lb_label: Label
var lb_xp_label: Label
var lb_gauntlet_final_label: Label
var lb_gauntlet_raw_label: Label
var profile_ach_label: Label
var profile_account_label: Label
var profile_code_edit: LineEdit
var _burn_cat_script = null
var lo_title_label: Label
var pad_debug_label: Label
var mp_name_edit: LineEdit
var mp_ip_edit: LineEdit
var mp_code_edit: LineEdit
var mp_browse_box: VBoxContainer
var mp_status_label: Label
var mp_nearby_box: VBoxContainer
var mp_cancel_btn: Button
var lobby_copy_btn: Button
var lobby_copy_code_btn: Button
var lobby_info_label: Label
var lobby_roster_label: Label
var lobby_wait_label: Label
var lobby_start_btn: Button
var lobby_map_btn: Button
var lobby_mode_btn: Button
var lobby_team_btn: Button
var main_map_btn: Button
var main_mode_btn: Button
var main_mode_desc: Label
var menu_bg: ColorRect
var play_preview_name: Label
var play_preview_desc: Label
var mp_map_btn: Button
var preview_chrome := {}  # panel name -> [shade, name_label, desc_label]
const MAP_DESCRIPTIONS := [
	"Greybox rooftops and kick-walls — the movement playground.",
	"Verticality: towers, bridges and long wall-run lines.",
	"Homestead: barn, farmhouse and silo in open fields.",
	"Dev range.",
	"Gauntlet: time-trial course with 15 targets. Misses add 2s.",
	"Angel City: streets, rooftops and window lanes.",
	"Glitch: symmetrical sim arena, team-tinted halves."]
var radio_player: AudioStreamPlayer  # sci-fi radio chatter ambience (start menu only)
var loadout_buttons := {}
# Menu pilot: REAL 3D pilot (per-skin GLB) in a SubViewport, seated
# pose driven procedurally on the skeleton every frame (breathing,
# head glance, slight pistol inspection over a slow 15s cycle).
# Replaces the pre-rendered frame crossfade, which still looked
# choppy on device. Bone pose is computed from delta time, so motion
# interpolates smoothly at display refresh rate.
const MENU_CYCLE := 15.0
const MENU_PILOT_SCENES := [
	preload("res://assets/models/pilot_olive_animated.glb"),
	preload("res://assets/models/pilot_coat_animated.glb"),
	preload("res://assets/models/pilot_robot_animated.glb"),
	preload("res://assets/models/pilot_fur_animated.glb")]
const MENU_PISTOL_SCENE := preload("res://assets/models/weapon_pistol.glb")
var menu_anim_t := 0.0
var menu_viewport: SubViewport
var menu_pilot_holder: Node3D
var menu_skel: Skeleton3D
var menu_skin_i := -1
var menu_gun_r: Node3D
var menu_gun_attach := {}  # side -> BoneAttachment3D holding the pistol
var attach_buttons := {}  # sight/muzzle/mag toggle buttons  # item key -> Button (current item list)
var lo_scroll: ScrollContainer
var lo_cat_view: VBoxContainer
var lo_item_view: VBoxContainer
var lo_item_title: Label
var lo_items_box: VBoxContainer
var lo_cat_buttons := {}  # category -> Button
var lo_attach_view: VBoxContainer
var lo_attach_box: VBoxContainer
var lo_attach_title: Label
var lo_attach_cat := "primary"
var lo_attach_open := false
var lo_current_cat := ""
const LO_CATS := [["primary", "PRIMARY WEAPON"], ["secondary", "SECONDARY"], ["lethal", "LETHAL"], ["tactical", "TACTICAL"], ["passive", "KIT 1"], ["passive2", "KIT 2"]]
const LETHAL_INFO := {0: ["THROWING AXE", "x2 · hold RB, release to throw"], 1: ["FRAG GRENADE", "hold RB, release to throw"], 2: ["MOLOTOV", "fire pool · area denial · hold RB"], 3: ["ARC STAR", "sticks + 0.75s fuse tell · big blast"], 4: ["GRAVITY STAR", "sticks, pulls enemies in, then expires (no explosion)"]}
const TACTICAL_INFO := {0: ["CLOAK", "invisible · breaks Smart lock + AI sight"], 1: ["STIM", "heal + speed + FOV · LB"], 2: ["GRAPPLE HOOK", "zip to aim point · LB · 10s cooldown"], 3: ["SMOKE GRENADE", "blocks enemy sight · LB"], 4: ["PULSE BLADE", "sonar reveals enemies through walls · 25s"], 5: ["HOLO PILOT", "decoy pilot runs forward"], 6: ["PHASE SHIFT", "2s invulnerable + invisible"], 7: ["A-WALL", "energy wall: blocks enemy fire, amps your shots x1.5 · 25s"]}
const PASSIVE_INFO := {0: ["SLIDE BOOSTERS", "much stronger slide boost"], 1: ["JUMP BOOSTERS", "higher jump + double jump"], 2: ["WALL HANGS", "hang 3s at wall-run end - jump/release drops"], 3: ["BOOSTER PACK", "double jump = forward boost, 5s recharge"]}
const PASSIVE2_INFO := {0: ["POWER CELL", "tactical cooldown -25%"], 1: ["FAST REGEN", "health regen starts sooner + faster"], 2: ["KILL REPORT", "kills ping enemies on minimap"], 3: ["LOW PROFILE", "no minimap firing ping"]}
const SPECIAL_INFO := {0: ["SMART PISTOL", "lock-on · 3 shots to kill a pilot · 2 mags"], 1: ["M2 BROWNING HMG", "deployable tripod gun · hold Y to mount"], 2: ["BALLISTIC SHIELD", "shield + secondary · works with any primary"]}
const PILOT_INFO := {0: ["FRONTIER PILOT", "standard issue"], 1: ["FREELANCER", "long yellow coat"], 2: ["ROBO PILOT", "medic unit · blade legs"], 3: ["MERCENARY", "heavy mantle · blue X"]}
const LOADOUT_INFO := {0: ["ASSAULT RIFLE", "30 rd · auto"], 1: ["SMG", "36 rd · fast"], 2: ["GRENADE LAUNCHER", "6 rd · explosive"], 4: ["LMG", "100 rd · sustained"], 6: ["SHOTGUN", "6 rd · pump"], 8: ["DOUBLE-BARREL SNIPER", "twin barrels · 2 shots · scope"], 11: ["AK RIFLE", "30 rd · slow, hard-hitting"], 12: ["HIGH-POWERED REVOLVER", "5 rd · huge damage"], 15: ["DMR", "12 rd · semi · scoped"], 3: ["PISTOL", "12 rd · semi"], 5: ["REVOLVER", "5 rd · heavy"], 9: ["TRIPLE ACTION THUNDER", ".50 BMG · single-shot breech pistol"], 10: ["BURST PISTOL", "20 rd · 3-round burst"], 13: ["RPG-7", "big warhead · front-loaded rocket"], 14: ["AUTO GRENADE LAUNCHER", "full-auto · small blasts"]}
# Manual gamepad navigation: Godot's built-in ui_accept/ui_cancel actions have
# NO joypad bindings, so a focused Button never activates with A and B does
# nothing unless handled explicitly (the reported bug). We handle A/B/D-pad/
# stick ourselves and consume the events before the GUI sees them.
var focusables: Array = []
var sel := 0
var current_panel := "main"
var stick_dir := 0
var stick_t := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 10
	add_to_group("menu")
	game = get_tree().get_first_node_in_group("game")
	# Synthesized sci-fi radio chatter (audible soft static bed +
	# crackle, formant voice-like transmissions, no tone beeps;
	# static added 2026-12-18) looping quietly
	# behind the start menu; stops the moment gameplay starts.
	radio_player = AudioStreamPlayer.new()
	radio_player.process_mode = Node.PROCESS_MODE_ALWAYS
	var radio_stream := (preload("res://assets/audio/menu_radio.wav") as AudioStreamWAV).duplicate() as AudioStreamWAV
	radio_stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	radio_stream.loop_begin = 0
	radio_stream.loop_end = int(radio_stream.get_length() * radio_stream.mix_rate)
	radio_player.stream = radio_stream
	add_child(radio_player)
	_build()
	EosService.browse_updated.connect(_mp_browse_updated)
	show_panel("main")


# Big touch targets (Logan): wide, easy-to-grab menu scrollbar.
func _style_scroll(sc: ScrollContainer) -> void:
	var bar := sc.get_v_scroll_bar()
	bar.custom_minimum_size.x = 36
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.08, 0.1, 0.14, 0.9)
	track.set_corner_radius_all(10)
	var grab := StyleBoxFlat.new()
	grab.bg_color = Color(0.95, 0.55, 0.15, 0.95)
	grab.set_corner_radius_all(10)
	grab.content_margin_left = 6
	grab.content_margin_right = 6
	var grab_hi := grab.duplicate() as StyleBoxFlat
	grab_hi.bg_color = Color(1.0, 0.68, 0.25, 1.0)
	bar.add_theme_stylebox_override("scroll", track)
	bar.add_theme_stylebox_override("grabber", grab)
	bar.add_theme_stylebox_override("grabber_highlight", grab_hi)
	bar.add_theme_stylebox_override("grabber_pressed", grab_hi)

func _style_btn(b: Button) -> Button:
	b.custom_minimum_size = Vector2(360, 72)
	b.add_theme_font_size_override("font_size", 30)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.08, 0.1, 0.14, 0.85)
	normal.border_color = Color(0.95, 0.55, 0.15, 0.9)
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(8)
	normal.content_margin_left = 24
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.2, 0.26, 0.34, 0.95)
	var focus := normal.duplicate() as StyleBoxFlat
	focus.bg_color = Color(0.85, 0.45, 0.1, 0.95)
	focus.border_color = Color(1, 1, 1)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", focus)
	b.add_theme_stylebox_override("focus", focus)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	return b

# Titanfall-style loadout row: dark translucent angular panel,
# thick orange left bar, white/orange focus fill. No rounded card look.
func _style_loadout_btn(b: Button) -> Button:
	b.custom_minimum_size = Vector2(760, 74)
	b.add_theme_font_size_override("font_size", 23)
	b.add_theme_color_override("font_color", Color(0.88, 0.90, 0.93))
	b.add_theme_color_override("font_hover_color", Color(1, 1, 1))
	b.add_theme_color_override("font_focus_color", Color(1, 1, 1))
	b.add_theme_color_override("font_pressed_color", Color(1, 1, 1))
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.05, 0.07, 0.10, 0.88)
	normal.border_color = Color(0.95, 0.55, 0.15, 0.95)
	normal.border_width_left = 6
	normal.border_width_top = 1
	normal.border_width_right = 1
	normal.border_width_bottom = 1
	normal.set_corner_radius_all(2)
	normal.content_margin_left = 18
	normal.content_margin_right = 14
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.13, 0.18, 0.24, 0.95)
	var focus := normal.duplicate() as StyleBoxFlat
	focus.bg_color = Color(0.88, 0.47, 0.10, 0.97)
	focus.border_color = Color(1, 1, 1)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", focus)
	b.add_theme_stylebox_override("focus", focus)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	return b

func _open_discord() -> void:
	# Opens the community Discord in the browser/app; if the OS
	# refuses, copy the invite so it can be pasted anywhere.
	if OS.shell_open(DISCORD_URL) != OK:
		DisplayServer.clipboard_set(DISCORD_URL)

func _make_button(text: String, parent: Container) -> Button:
	var b := _style_btn(Button.new())
	b.text = text
	parent.add_child(b)
	return b

func _make_label(text: String, size_px: int, parent: Container) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	parent.add_child(l)
	return l

# Plain-language description under a setting (Logan): small grey text.
func _desc(parent: Container, text: String) -> Label:
	var l := _make_label(text, 17, parent)
	l.add_theme_color_override("font_color", Color(0.62, 0.68, 0.74))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(0, 0)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


func _style_menu_item(b: Button, primary: bool) -> Button:
	b.custom_minimum_size = Vector2(500, 44 if primary else 39)
	b.add_theme_font_size_override("font_size", 33 if primary else 25)
	b.add_theme_color_override("font_color", Color(0.78, 0.8, 0.84))
	b.add_theme_color_override("font_hover_color", Color(1, 1, 1))
	b.add_theme_color_override("font_focus_color", Color(1, 1, 1))
	b.add_theme_color_override("font_pressed_color", Color(1, 1, 1))
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0, 0, 0, 0)
	normal.content_margin_left = 22
	var focus := StyleBoxFlat.new()
	focus.bg_color = Color(1, 1, 1, 0.09)
	focus.border_color = Color(0.95, 0.55, 0.15)
	focus.border_width_left = 7
	focus.content_margin_left = 22
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", focus)
	b.add_theme_stylebox_override("pressed", focus)
	b.add_theme_stylebox_override("focus", focus)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	return b

func _make_menu_item(text: String, parent: Container, primary := false) -> Button:
	var b := _style_menu_item(Button.new(), primary)
	b.text = text
	parent.add_child(b)
	return b

func _panel_box(name: String, scrollable := false, centered := false) -> VBoxContainer:
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 70)
	# Top margin clears the top-left exit/back button (y16-76) with a gap,
	# so panel titles/rows never slide underneath it (Logan).
	margin.add_theme_constant_override("margin_top", 92)
	margin.add_theme_constant_override("margin_right", 70)
	margin.add_theme_constant_override("margin_bottom", 40)
	root.add_child(margin)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	if scrollable:
		var scroll := ScrollContainer.new()
		_style_scroll(scroll)
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.follow_focus = true  # pad/keyboard focus scrolls into view; touch drag + fat bar scroll
		if centered:
			# Settings (Logan): centered column ~62% of width, so rows
			# don't stretch edge-to-edge and the fat scrollbar sits in
			# a clear gutter, reachable and not under the value labels.
			var hrow := HBoxContainer.new()
			hrow.add_theme_constant_override("separation", 0)
			margin.add_child(hrow)
			for ratio in [0.19, 0.62, 0.19]:
				var cell := Control.new()
				cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				cell.size_flags_stretch_ratio = ratio
				cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
				hrow.add_child(cell)
				if ratio > 0.5:
					cell.add_child(scroll)
					scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
		else:
			margin.add_child(scroll)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var pad := MarginContainer.new()  # keep rows clear of the fat scrollbar
		pad.add_theme_constant_override("margin_right", 48)
		pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(pad)
		pad.add_child(v)
	else:
		margin.add_child(v)
	panels[name] = margin
	return v

# ---- Burn cards (menu side; main.gd owns deck/effects, all calls
# guarded so the menu works before/without that API) ----
func _gval(key: String):
	return game.get(key) if game else null

func _gint(key: String, def := 0) -> int:
	var v = _gval(key)
	return int(v) if v != null else def

func _gstr(key: String) -> String:
	var v = _gval(key)
	return String(v) if v != null else ""

func _burn_catalog():
	if _burn_cat_script != null:
		return _burn_cat_script
	if ResourceLoader.exists("res://scripts/burn_cards.gd"):
		_burn_cat_script = load("res://scripts/burn_cards.gd")
	return _burn_cat_script

func _burn_cards() -> Array:
	var bc = _burn_catalog()
	if bc == null:
		return []
	var cards = bc.get_script_constant_map().get("CARDS", [])
	return cards if cards is Array else []

func _burn_card(id: String) -> Dictionary:
	var bc = _burn_catalog()
	if bc != null and bc.has_method("by_id"):
		var c = bc.call("by_id", id)
		if c is Dictionary and not c.is_empty():
			return c
	for c in _burn_cards():
		if c is Dictionary and String(c.get("id", "")) == id:
			return c
	return {}

func _burn_name(id: String) -> String:
	if id == "":
		return "— EMPTY —"
	var bc = _burn_catalog()
	if bc != null and bc.has_method("display_name"):
		var n := String(bc.call("display_name", id))
		if n != "":
			return n
	var c := _burn_card(id)
	if c.has("name"):
		return String(c["name"])
	return id.replace("_", " ").to_upper()

func _burn_rare(id: String) -> bool:
	var bc = _burn_catalog()
	if bc != null and bc.has_method("is_rare"):
		return bool(bc.call("is_rare", id))
	return bool(_burn_card(id).get("rare", false))

func _burn_deck() -> Dictionary:
	if game == null:
		return {}
	var d = game.settings.get("burn_deck", {})
	return d if d is Dictionary else {}

func _burn_count(id: String) -> int:
	if game and game.has_method("burn_count"):
		return int(game.call("burn_count", id))
	return int(_burn_deck().get(id, 0))

func _burn_total() -> int:
	if game and game.has_method("burn_total"):
		return int(game.call("burn_total"))
	var t := 0
	for id in _burn_deck().keys():
		t += maxi(0, int(_burn_deck()[id]))
	return t

func _burn_slots() -> Array:
	var out := ["", "", ""]
	if game:
		var s = game.settings.get("burn_slots", [])
		if s is Array:
			for i in mini(3, s.size()):
				out[i] = String(s[i]) if s[i] != null else ""
	return out

func _burn_level_info() -> Array:
	var level := int(game.settings.get("level", 1)) if game else 1
	var into := int(game.settings.get("xp", 0)) if game else 0
	var need := 0
	if game and game.has_method("level_progress"):
		var p = game.call("level_progress")
		if p is Array and p.size() >= 3:
			into = int(p[0])
			need = int(p[1])
			level = int(p[2])
	elif game and game.has_method("player_level"):
		level = int(game.call("player_level"))
	return [level, into, need]

func _xp_bar(into: int, need: int) -> String:
	var frac := 1.0 if need <= 0 else clampf(float(into) / float(need), 0.0, 1.0)
	var filled := int(round(frac * 20.0))
	return "█".repeat(filled) + "░".repeat(20 - filled)

func _clear_box(box: Container) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()

func _burn_btn(text: String, parent: Container, min_w := 0.0) -> Button:
	var b := _style_loadout_btn(Button.new())
	parent.add_child(b)
	b.custom_minimum_size = Vector2(min_w, 52)
	b.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	b.clip_text = true
	b.add_theme_font_size_override("font_size", 18)
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.text = text
	return b

func _keep_sel_focus() -> void:
	if not panels.has(current_panel):
		return
	var s := sel
	_refresh_focusables()
	if not focusables.is_empty():
		sel = clampi(s, 0, focusables.size() - 1)
		_apply_selection()


# --- Titanfall-style burn card visuals (researched 2026-12-19) ---
# TF1 cards are physical cards: icon top-left (yellow box = Rare),
# credit value top-right, name + effect text, three slotted cards
# shown large, deck as a grid of cards. We mirror that layout with
# our own art: dark charcoal card, orange/cyan category stripe,
# weapon/item silhouettes where we have them, glyph icon otherwise.
const BURN_CAT_COLORS := {
	"stealth": Color(0.35, 0.9, 1.0), "intel": Color(0.45, 0.85, 0.55),
	"ai": Color(0.85, 0.45, 0.95), "ordnance": Color(0.95, 0.45, 0.2),
	"respawn": Color(0.95, 0.75, 0.3), "economy": Color(0.55, 0.9, 0.45),
	"special": Color(0.95, 0.55, 0.15), "wild": Color(1.0, 0.4, 0.65),
	"amped": Color(0.95, 0.55, 0.15), "tactical": Color(0.35, 0.75, 0.95)}
const BURN_GLYPHS := {
	"stealth": "◐", "intel": "◎", "ai": "♟", "ordnance": "✸",
	"respawn": "↻", "economy": "⬢", "special": "★", "wild": "?",
	"amped": "▲", "tactical": "⬣"}
const BURN_WEAPON_ICON := {
	"amped_ar": 0, "amped_smg": 1, "amped_gl": 2, "amped_pistol": 3,
	"amped_lmg": 4, "amped_revolver": 5, "amped_shotgun": 6,
	"amped_sniper": 8, "amped_thunder": 9, "amped_burst": 10,
	"amped_ak": 11, "amped_hp_revolver": 12, "amped_rpg": 13,
	"amped_auto_gl": 14, "amped_dmr": 15}
const BURN_ITEM_ICON := {
	"active_camo": "cloak", "ghost_squad": "cloak",
	"smuggled_stimulant": "stim", "adrenaline": "stim",
	"bottomless_frags": "frag", "amped_smoke": "smoke",
	"atlas_hmg": "hmg", "ogre_shield": "shield",
	"stryder_smart": "smart", "amped_smart": "smart",
	"amped_shield": "shield", "prosthetic_legs": "slide_boost",
	"turbo_engine": "booster_pack"}

func _burn_card_style(rare: bool, cat: String, selected := false, dim := false) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.07, 0.08, 0.10, 0.97) if not dim else Color(0.05, 0.06, 0.07, 0.85)
	st.border_color = Color(1.0, 0.85, 0.25) if rare else BURN_CAT_COLORS.get(cat, Color(0.7, 0.75, 0.8))
	if selected:
		st.border_color = Color(1, 1, 1)
	st.set_border_width_all(3 if (rare or selected) else 2)
	st.border_width_top = 10  # category/rarity stripe across the top, TF-style
	st.set_corner_radius_all(4)
	st.content_margin_left = 12
	st.content_margin_right = 12
	st.content_margin_top = 8
	st.content_margin_bottom = 10
	return st

# One physical-looking burn card as a Button (tap = caller's action).
# compact = spawn picker size; full = slots/deck size with desc.
func _make_burn_card(parent: Node, id: String, count: int, compact := false, selected := false, card_size := Vector2.ZERO) -> Button:
	var card := _burn_card(id)
	var rare := _burn_rare(id)
	var cat := String(card.get("cat", "other"))
	var b := Button.new()
	b.custom_minimum_size = card_size if card_size != Vector2.ZERO else (Vector2(0, 138) if compact else Vector2(262, 236))
	if card_size != Vector2.ZERO:
		b.size = card_size
	b.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	b.clip_contents = true
	var normal := _burn_card_style(rare, cat, selected, id == "" or count <= 0)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.14, 0.16, 0.20, 0.98)
	var focus := normal.duplicate() as StyleBoxFlat
	focus.bg_color = Color(0.30, 0.20, 0.08, 0.98)
	focus.border_color = Color(1, 1, 1)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", focus)
	b.add_theme_stylebox_override("focus", focus)
	b.add_theme_stylebox_override("disabled", _burn_card_style(rare, cat, false, true))
	parent.add_child(b)
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 8 if compact else 12
	v.offset_right = -8 if compact else -12
	v.offset_top = 8 if compact else 14
	v.offset_bottom = -6 if compact else -8
	v.add_theme_constant_override("separation", 2 if compact else 3)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	# Top row: icon (yellow box = Rare, like TF1) + credit value right
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(top)
	var icon_box := PanelContainer.new()
	var ib := StyleBoxFlat.new()
	ib.bg_color = Color(1.0, 0.85, 0.25) if rare else Color(0.16, 0.19, 0.24)
	ib.set_corner_radius_all(3)
	ib.content_margin_left = 6
	ib.content_margin_right = 6
	ib.content_margin_top = 1
	ib.content_margin_bottom = 1
	icon_box.add_theme_stylebox_override("panel", ib)
	icon_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(icon_box)
	var glyph := Label.new()
	glyph.text = String(BURN_GLYPHS.get(cat, "◆"))
	glyph.add_theme_font_size_override("font_size", 16 if compact else 20)
	glyph.add_theme_color_override("font_color", Color(0.08, 0.08, 0.08) if rare else BURN_CAT_COLORS.get(cat, Color.WHITE))
	glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_box.add_child(glyph)
	var cat_l := Label.new()
	cat_l.text = "  " + cat.replace("_", " ").to_upper() + ("  ★ RARE" if rare and not compact else "")
	cat_l.add_theme_font_size_override("font_size", 12 if compact else 14)
	cat_l.add_theme_color_override("font_color", Color(1.0, 0.85, 0.25) if rare else Color(0.62, 0.68, 0.74))
	cat_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(cat_l)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(spacer)
	var val := Label.new()
	val.text = "%d cr" % (200 if rare else 50) if id != "" else ""
	val.add_theme_font_size_override("font_size", 12 if compact else 15)
	val.add_theme_color_override("font_color", Color(0.85, 0.88, 0.92))
	val.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(val)
	# Art strip: weapon/item silhouette when we have one
	if BURN_WEAPON_ICON.has(id) or BURN_ITEM_ICON.has(id):
		var art := TextureRect.new()
		art.texture = Icons.weapon_texture(int(BURN_WEAPON_ICON[id])) if BURN_WEAPON_ICON.has(id) else Icons.item_texture(String(BURN_ITEM_ICON[id]))
		art.custom_minimum_size = Vector2(0, 34 if compact else 54)
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(art)
	var name_l := Label.new()
	name_l.text = "NO CARD" if id == "__none__" else (_burn_name(id).to_upper() if id != "" else "— EMPTY SLOT —")
	name_l.add_theme_font_size_override("font_size", 16 if compact else 21)
	name_l.add_theme_color_override("font_color", Color(1.0, 0.88, 0.35) if rare else Color(0.96, 0.97, 0.98))
	name_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(name_l)
	if not compact:
		var desc_l := Label.new()
		desc_l.text = "Spawn without a burn card." if id == "__none__" else String(card.get("desc", ""))
		desc_l.add_theme_font_size_override("font_size", 15)
		desc_l.add_theme_color_override("font_color", Color(0.72, 0.77, 0.83))
		desc_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_l.size_flags_vertical = Control.SIZE_EXPAND_FILL
		desc_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(desc_l)
	var foot := Label.new()
	foot.text = ("spawn plain" if id == "__none__" else ("x%d in deck" % count if id != "" else "tap a deck card to slot it")) + ("  ·  BURN CARD" if compact else "   ·   BURN CARD")
	foot.add_theme_font_size_override("font_size", 10 if compact else 13)
	foot.add_theme_color_override("font_color", BURN_CAT_COLORS.get(cat, Color(0.6, 0.65, 0.7)))
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(foot)
	# Animated shine sweep (carousel tick moves it; hidden off-centre)
	var shine := ColorRect.new()
	shine.name = "Shine"
	shine.color = Color(1, 1, 1, 0.20)
	shine.size = Vector2(70, 900)
	shine.position = Vector2(-160, -220)
	shine.rotation = 0.42
	shine.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shine.visible = false
	b.add_child(shine)
	# Yellow focus outline (video: selected card gets yellow outline)
	var ring := Panel.new()
	ring.name = "FocusRing"
	var rs := StyleBoxFlat.new()
	rs.bg_color = Color(0, 0, 0, 0)
	rs.border_color = Color(1.0, 0.85, 0.15)
	rs.set_border_width_all(5)
	rs.set_corner_radius_all(5)
	ring.add_theme_stylebox_override("panel", rs)
	ring.set_anchors_preset(Control.PRESET_FULL_RECT)
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ring.visible = selected
	b.add_child(ring)
	return b


# ---- Animated burn-card carousel (Logan, 2026-12-19, after TF video:
# actual cards you scroll through). Horizontal swipe / drag / wheel /
# arrows / tap-a-side-card; centre card enlarged with idle tilt, bob,
# shine sweep and a flip squash when it becomes centre; side cards
# smaller, squashed (fake 3D turn), tilted and dimmed. Tap centre =
# caller's action (slot it / burn it). ----
func _make_carousel(parent: Container, height: float, card_size: Vector2, spacing: float) -> Dictionary:
	var root_c := Control.new()
	root_c.custom_minimum_size = Vector2(0, height)
	root_c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_c.clip_contents = true
	root_c.mouse_filter = Control.MOUSE_FILTER_STOP
	parent.add_child(root_c)
	var car := {"root": root_c, "ids": [], "btns": [], "pos": 0.0, "target": 0,
		"card_size": card_size, "spacing": spacing, "dragging": false,
		"drag_moved": 0.0, "last_x": 0.0, "vel": 0.0, "flip": 1.0,
		"on_tap": Callable(), "on_center": Callable(), "disabled_ids": {}}
	burn_carousels.append(car)
	root_c.gui_input.connect(func(ev: InputEvent) -> void: _car_input(car, ev))
	for side in [-1, 1]:
		var ab := Button.new()
		ab.text = "◀" if side < 0 else "▶"
		ab.custom_minimum_size = Vector2(58, 92)
		ab.size = Vector2(58, 92)
		ab.add_theme_font_size_override("font_size", 30)
		ab.add_theme_color_override("font_color", Color(1, 1, 1))
		var ast := StyleBoxFlat.new()
		ast.bg_color = Color(0.05, 0.06, 0.08, 0.72)
		ast.border_color = Color(0.95, 0.55, 0.15)
		ast.set_border_width_all(2)
		ast.set_corner_radius_all(8)
		ab.add_theme_stylebox_override("normal", ast)
		var ahov := ast.duplicate() as StyleBoxFlat
		ahov.bg_color = Color(0.30, 0.20, 0.08, 0.9)
		ab.add_theme_stylebox_override("hover", ahov)
		ab.add_theme_stylebox_override("pressed", ahov)
		ab.add_theme_stylebox_override("focus", ahov)
		ab.z_index = 300
		ab.set_meta("car_side", side)
		root_c.add_child(ab)
		var sd: int = side
		ab.pressed.connect(func() -> void: _car_step(car, sd))
	var idx_l := Label.new()
	idx_l.name = "CarIndex"
	idx_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	idx_l.add_theme_font_size_override("font_size", 17)
	idx_l.add_theme_color_override("font_color", Color(0.85, 0.88, 0.92))
	idx_l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	idx_l.add_theme_constant_override("shadow_offset_x", 2)
	idx_l.add_theme_constant_override("shadow_offset_y", 2)
	idx_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	idx_l.z_index = 300
	root_c.add_child(idx_l)
	car["index_label"] = idx_l
	return car

func _car_center_id(car: Dictionary) -> String:
	var ids: Array = car["ids"]
	if ids.is_empty():
		return ""
	return String(ids[clampi(int(car["target"]), 0, ids.size() - 1)])

func _car_set(car: Dictionary, ids: Array, keep_id: String, on_tap: Callable, on_center: Callable, disabled_ids := {}) -> void:
	var root_c: Control = car["root"]
	for b in car["btns"]:
		root_c.remove_child(b)
		(b as Node).queue_free()
	car["btns"] = []
	car["ids"] = ids.duplicate()
	car["on_tap"] = on_tap
	car["on_center"] = on_center
	car["disabled_ids"] = disabled_ids
	var start := 0
	if keep_id != "" and ids.has(keep_id):
		start = ids.find(keep_id)
	elif int(car["target"]) < ids.size():
		start = maxi(0, int(car["target"]))
	car["target"] = start
	car["pos"] = float(start)
	car["flip"] = 0.0
	for i in ids.size():
		var id := String(ids[i])
		var cnt := _burn_count(id) if id != "__none__" else 0
		var b := _make_burn_card(root_c, id, cnt, (car["card_size"] as Vector2).y <= 170.0, false, car["card_size"])
		b.disabled = bool(disabled_ids.get(id, false))
		b.focus_mode = Control.FOCUS_ALL
		var idx: int = i
		b.pressed.connect(func() -> void: _car_tap(car, idx))
		b.gui_input.connect(func(ev: InputEvent) -> void: _car_input(car, ev))
		car["btns"].append(b)
	_car_layout(car)
	_car_notify_center(car)

func _car_notify_center(car: Dictionary) -> void:
	var cb: Callable = car["on_center"]
	if cb.is_valid():
		cb.call(_car_center_id(car))

func _car_go(car: Dictionary, idx: int) -> void:
	var ids: Array = car["ids"]
	if ids.is_empty():
		return
	var t := clampi(idx, 0, ids.size() - 1)
	if t != int(car["target"]):
		car["target"] = t
		car["flip"] = 0.0
		_car_notify_center(car)

func _car_step(car: Dictionary, d: int) -> void:
	_car_go(car, int(car["target"]) + d)

func _car_tap(car: Dictionary, idx: int) -> void:
	if float(car["drag_moved"]) > 14.0:
		return  # that was a swipe, not a tap
	if idx != int(car["target"]):
		_car_go(car, idx)  # tap a side card: scroll it to centre
		return
	var cb: Callable = car["on_tap"]
	if cb.is_valid():
		cb.call(_car_center_id(car))

func _car_input(car: Dictionary, ev: InputEvent) -> void:
	var ids: Array = car["ids"]
	if ids.is_empty():
		return
	if ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_car_step(car, -1)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_car_step(car, 1)
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				car["dragging"] = true
				car["drag_moved"] = 0.0
				car["last_x"] = mb.position.x
				car["vel"] = 0.0
			else:
				_car_release(car)
	elif ev is InputEventMouseMotion and bool(car["dragging"]):
		_car_drag(car, (ev as InputEventMouseMotion).position.x)
	elif ev is InputEventScreenTouch:
		var st := ev as InputEventScreenTouch
		if st.pressed:
			car["dragging"] = true
			car["drag_moved"] = 0.0
			car["last_x"] = st.position.x
			car["vel"] = 0.0
		else:
			_car_release(car)
	elif ev is InputEventScreenDrag and bool(car["dragging"]):
		_car_drag(car, (ev as InputEventScreenDrag).position.x)

func _car_drag(car: Dictionary, x: float) -> void:
	var dx := x - float(car["last_x"])
	car["last_x"] = x
	car["drag_moved"] = float(car["drag_moved"]) + absf(dx)
	var spacing := float(car["spacing"])
	car["pos"] = clampf(float(car["pos"]) - dx / spacing, -0.35, float(maxi(0, (car["ids"] as Array).size() - 1)) + 0.35)
	car["vel"] = -dx / spacing * 60.0

func _car_release(car: Dictionary) -> void:
	if not bool(car["dragging"]):
		return
	car["dragging"] = false
	var snap := int(round(float(car["pos"]) + clampf(float(car["vel"]) * 0.06, -1.2, 1.2)))
	_car_go(car, snap)
	# clear swipe flag after the tap signal would have fired
	var tw := create_tween()
	tw.tween_interval(0.05)
	tw.tween_callback(func() -> void: car["drag_moved"] = 0.0)

func _car_layout(car: Dictionary) -> void:
	# Video layout: selected card centre-right, larger, slight 3D tilt,
	# yellow outline; previous cards fan up-left behind it; upcoming
	# cards overlap in a stack to the right. Advancing shifts the fan
	# left as the next card slides/scales/rotates to face the viewer
	# and the previous one recedes up-left (all from continuous pos).
	var root_c: Control = car["root"]
	if root_c == null or not is_instance_valid(root_c):
		return
	var w := root_c.size.x
	var h := root_c.size.y
	if w < 50.0:
		w = 760.0
	if h < 50.0:
		h = root_c.custom_minimum_size.y
	var cs: Vector2 = car["card_size"]
	var spacing := float(car["spacing"])
	var pos := float(car["pos"])
	var btns: Array = car["btns"]
	var centre_x := w * 0.54
	var usable_h := maxf(60.0, h - 30.0)  # reserve index label strip
	var centre_sc := minf(1.14, maxf(0.5, (usable_h - 10.0) / maxf(1.0, cs.y)))
	var base_y := usable_h * 0.5
	for i in btns.size():
		var b: Button = btns[i]
		var off := float(i) - pos
		var ao := absf(off)
		b.visible = off > -4.2 and off < 4.2
		if not b.visible:
			continue
		var cx: float
		var cy: float
		var sc: float
		var squash: float
		var rot: float
		if off <= 0.0:
			# previous: fan up-left behind, receding + turning away
			cx = centre_x + off * spacing * 0.46
			cy = base_y + off * 14.0
			sc = clampf(centre_sc + off * 0.22, 0.52, centre_sc)
			squash = clampf(1.0 + off * 0.16, 0.55, 1.0)
			rot = off * 0.075
		else:
			# upcoming: overlapping stack to the right, turned toward us
			cx = centre_x + spacing * 0.78 * (1.0 - exp(-off * 1.25))
			cy = base_y + off * 8.0
			sc = clampf(centre_sc - off * 0.19, 0.55, centre_sc)
			squash = clampf(1.0 - off * 0.20, 0.5, 1.0)
			rot = off * 0.05
		var is_centre := i == int(car["target"])
		if is_centre:
			var fl := float(car["flip"])
			if fl < 1.0:
				squash *= 0.3 + 0.7 * absf(cos((1.0 - fl) * PI * 0.5))
			sc *= 1.0 + 0.014 * sin(_burn_anim_t * 2.2)  # focus breathing
			cy += sin(_burn_anim_t * 2.2) * 4.0
			rot += -0.028 + sin(_burn_anim_t * 1.7) * 0.010  # slight 3D tilt
			squash *= 0.97
		b.pivot_offset = cs * 0.5
		b.scale = Vector2(sc * squash, sc)
		b.position = Vector2(cx - cs.x * 0.5, cy - cs.y * 0.5)
		b.rotation = rot
		var bright := clampf(1.0 - 0.30 * clampf(ao, 0.0, 2.5), 0.30, 1.0)
		b.modulate = Color(bright, bright, bright, clampf(1.05 - 0.20 * ao, 0.22, 1.0))
		# centre on top; fan behind in order, stack behind centre
		b.z_index = 200 if is_centre else (150 + i if off < 0.0 else 160 - i)
		var ring := b.get_node_or_null("FocusRing") as Panel
		if ring:
			ring.visible = is_centre and ao < 0.5
		var shine := b.get_node_or_null("Shine") as ColorRect
		if shine:
			var show_shine := is_centre and ao < 0.5
			shine.visible = show_shine
			if show_shine:
				var sweep := fmod(_burn_anim_t * 0.45, 1.7) / 1.7
				shine.position.x = -180.0 + sweep * (cs.x + 360.0)
	for ch in root_c.get_children():
		if ch is Button and ch.has_meta("car_side"):
			var side := int(ch.get_meta("car_side"))
			(ch as Control).position = Vector2(2.0 if side < 0 else w - 60.0, maxf(0.0, (h - 30.0 - 92.0) * 0.5))
			(ch as Button).disabled = (car["ids"] as Array).size() < 2
	var idx_l: Label = car.get("index_label")
	if idx_l:
		var n := (car["ids"] as Array).size()
		idx_l.text = ("◀  swipe  ·  %d / %d  ·  tap centre card  ▶" % [int(car["target"]) + 1, n]) if n > 0 else "no cards yet"
		idx_l.size = Vector2(w, 26)
		idx_l.position = Vector2(0, h - 28.0)

func _burn_carousels_tick(delta: float) -> void:
	_burn_anim_t += delta
	for car in burn_carousels:
		var root_c: Control = car["root"]
		if root_c == null or not is_instance_valid(root_c) or not root_c.is_visible_in_tree():
			continue
		if not bool(car["dragging"]):
			var target := float(int(car["target"]))
			car["pos"] = lerpf(float(car["pos"]), target, clampf(delta * 9.0, 0.0, 1.0))
			if absf(float(car["pos"]) - target) < 0.001:
				car["pos"] = target
		if float(car["flip"]) < 1.0:
			car["flip"] = minf(1.0, float(car["flip"]) + delta * 2.4)
		_car_layout(car)

# Spawn picker row on PLAY (first spawn). Not in loadout (Logan). Tapping a card sets the pending burn for the
# next spawn via main.gd; NO CARD clears it.
func _build_burn_picker(compact := false) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	box.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var label := _make_label("", 17, box)
	label.add_theme_color_override("font_color", Color(0.95, 0.62, 0.18))
	var car := _make_carousel(box, 164.0 if compact else 250.0, Vector2(150, 128) if compact else Vector2(180, 220), 132.0 if compact else 158.0)
	var act := _burn_btn("BURN CENTRE CARD", box)
	act.custom_minimum_size = Vector2(0, 42 if compact else 54)
	burn_pickers.append({"label": label, "car": car, "act": act, "mode": "slots"})
	act.pressed.connect(func() -> void:
		var id := _car_center_id(car)
		if id == "__none__":
			_burn_pick_none()
		elif String(burn_pickers.filter(func(p): return p["car"] == car)[0].get("mode", "slots")) == "choice":
			_burn_pick_choice(id)
		else:
			_burn_pick(id))
	return box

func _refresh_burn_pickers() -> void:
	if burn_pickers.is_empty() or game == null:
		return
	var burned := _gint("burn_burned", 0)
	var choices = _gval("burn_select_choices")
	var choice_ids: Array = choices if choices is Array else []
	for p in burn_pickers:
		var label: Label = p["label"]
		var car: Dictionary = p["car"]
		var act: Button = p["act"]
		var keep := _car_center_id(car)
		if not choice_ids.is_empty():
			p["mode"] = "choice"
			label.text = "SELECT A BURN CARD — swipe, then tap the centre card (1 of 3)"
			var ids: Array = []
			var dis := {}
			for cid in choice_ids:
				ids.append(String(cid))
				dis[String(cid)] = burned >= 3
			_car_set(car, ids, keep, func(id: String) -> void: _burn_pick_choice(id), Callable(), dis)
		else:
			p["mode"] = "slots"
			label.text = "BURN A CARD  (%d/3 used this match)%s — swipe through your slotted cards" % [burned, ("  ·  " + burn_pending_msg) if burn_pending_msg != "" else ""]
			var ids: Array = []
			var dis := {}
			for sid_v in _burn_slots():
				var sid := String(sid_v)
				if sid == "":
					continue
				ids.append(sid)
				dis[sid] = _burn_count(sid) <= 0 or burned >= 3
			ids.append("__none__")
			_car_set(car, ids, keep, func(id: String) -> void:
				if id == "__none__":
					_burn_pick_none()
				else:
					_burn_pick(id), Callable(), dis)
		act.text = "BURN CENTRE CARD" if burned < 3 else "NO BURNS LEFT THIS MATCH"
		act.disabled = burned >= 3

func _refresh_burn_pickers_deferred() -> void:
	_refresh_burn_pickers()
	if current_panel == "play":
		_keep_sel_focus()

func _burn_pick(id: String) -> void:
	var ok := false
	if game and game.has_method("burn_pick"):
		ok = bool(game.call("burn_pick", id))
	burn_pending_msg = ("Burning %s next spawn" % _burn_name(id)) if ok else ("Couldn't burn %s" % _burn_name(id))
	_refresh_burn_pickers()
	_keep_sel_focus()

func _burn_pick_choice(id: String) -> void:
	var ok := false
	if game and game.has_method("burn_pick_choice"):
		ok = bool(game.call("burn_pick_choice", id))
	burn_pending_msg = ("Burning %s next spawn" % _burn_name(id)) if ok else ("Couldn't burn %s" % _burn_name(id))
	_refresh_burn_pickers()
	_keep_sel_focus()

func _burn_pick_none() -> void:
	if game and game.has_method("burn_pick_none"):
		game.call("burn_pick_none")
	burn_pending_msg = "No card next spawn"
	_refresh_burn_pickers()
	_keep_sel_focus()

# Equip animation (video): centre card flies down-left, tilting,
# and docks into the selected (yellow) slot, which flashes.
func _burn_assign_animated(id: String) -> void:
	if _burn_flying or id == "" or burn_deck_car.is_empty():
		return
	var btns: Array = burn_deck_car["btns"]
	var t := int(burn_deck_car["target"])
	if t < 0 or t >= btns.size() or burn_sel_slot >= burn_slot_btns.size():
		_burn_assign(id)
		return
	var src: Button = btns[t]
	var dst: Button = burn_slot_btns[burn_sel_slot]
	if not is_instance_valid(src) or not is_instance_valid(dst):
		_burn_assign(id)
		return
	_burn_flying = true
	var clone := _make_burn_card(root, id, _burn_count(id), false, true, burn_deck_car["card_size"])
	clone.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clone.z_index = 600
	clone.pivot_offset = (burn_deck_car["card_size"] as Vector2) * 0.5
	clone.global_position = src.global_position
	clone.scale = src.scale
	clone.rotation = src.rotation
	var dst_centre := dst.global_position + dst.size * 0.5
	var dst_scale := Vector2(dst.size.x / (burn_deck_car["card_size"] as Vector2).x, dst.size.y / (burn_deck_car["card_size"] as Vector2).y)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(clone, "global_position", dst_centre - (burn_deck_car["card_size"] as Vector2) * 0.5, 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(clone, "scale", dst_scale, 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(clone, "rotation", -0.16, 0.3).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.chain().tween_property(clone, "rotation", 0.0, 0.25).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.chain().tween_callback(func() -> void:
		clone.queue_free()
		_burn_flying = false
		_burn_assign(id)
		if burn_sel_slot < burn_slot_btns.size() and is_instance_valid(burn_slot_btns[burn_sel_slot]):
			var sb: Button = burn_slot_btns[burn_sel_slot]
			sb.modulate = Color(1.6, 1.45, 0.7)
			var ftw := create_tween()
			ftw.tween_property(sb, "modulate", Color.WHITE, 0.45))

func _burn_assign(id: String) -> void:
	if game and game.has_method("burn_set_slot"):
		game.call("burn_set_slot", burn_sel_slot, id)
	elif game:
		var slots := _burn_slots()
		slots[burn_sel_slot] = id
		game.settings["burn_slots"] = slots
		game.save_settings()
	burn_status_msg = "%s → Slot %d" % [_burn_name(id), burn_sel_slot + 1]
	refresh_burncards()
	_keep_sel_focus()

func _burn_sell(id: String) -> void:
	var price := 200 if _burn_rare(id) else 50
	var ok := false
	if game and game.has_method("burn_sell"):
		ok = bool(game.call("burn_sell", id))
	elif game and _burn_count(id) > 0:
		var deck := _burn_deck().duplicate()
		deck[id] = int(deck.get(id, 0)) - 1
		if int(deck[id]) <= 0:
			deck.erase(id)
		game.settings["burn_deck"] = deck
		game.settings["credits"] = int(game.settings.get("credits", 0)) + price
		game.save_settings()
		ok = true
	burn_status_msg = ("Sold %s (+%d cr)" % [_burn_name(id), price]) if ok else ("Couldn't sell %s" % _burn_name(id))
	refresh_burncards()
	_keep_sel_focus()

func _burn_buy(kind: String) -> void:
	if game == null or not game.has_method("burn_buy_pack"):
		burn_status_msg = "Packs aren't available yet."
	else:
		var got = game.call("burn_buy_pack", kind)
		if got is Array and not got.is_empty():
			var names: Array = []
			for id in got:
				names.append(_burn_name(String(id)))
			burn_status_msg = "Pack opened: " + ", ".join(PackedStringArray(names))
		else:
			burn_status_msg = "Couldn't buy pack — need %d credits and deck space (46 max)." % (500 if kind == "standard" else 2500)
	refresh_burncards()
	_keep_sel_focus()

func _burn_deck_row(id: String, card: Dictionary, grid: Container = null) -> void:
	var parent: Container = grid if grid != null else burn_deck_box
	var cell := VBoxContainer.new()
	cell.add_theme_constant_override("separation", 6)
	parent.add_child(cell)
	var rare := bool(card.get("rare", false)) if not card.is_empty() else _burn_rare(id)
	var b := _make_burn_card(cell, id, _burn_count(id))
	b.tooltip_text = "Tap to put in Slot %d" % (burn_sel_slot + 1)
	b.pressed.connect(func() -> void: _burn_assign(id))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	cell.add_child(row)
	var slot_b := _burn_btn("SLOT %d" % (burn_sel_slot + 1), row, 120)
	slot_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slot_b.pressed.connect(func() -> void: _burn_assign(id))
	var sell_b := _burn_btn("SELL %d" % (200 if rare else 50), row, 120)
	sell_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sell_b.pressed.connect(func() -> void: _burn_sell(id))

func _burn_deck_center_changed(id: String) -> void:
	if burn_deck_slot_btn:
		burn_deck_slot_btn.text = "SLOT %d  ◂  %s" % [burn_sel_slot + 1, _burn_name(id)] if id != "" else "NO CARDS"
		burn_deck_slot_btn.disabled = id == ""
	if burn_deck_sell_btn:
		burn_deck_sell_btn.text = "SELL %d cr" % (200 if _burn_rare(id) else 50) if id != "" else "SELL"
		burn_deck_sell_btn.disabled = id == ""

func refresh_burncards() -> void:
	if burn_header_label == null or game == null:
		return
	var info := _burn_level_info()
	var burned := _gint("burn_burned", 0)
	var active := _gstr("burn_active")
	burn_header_label.text = "LEVEL %d   [%s]  %d/%d XP\nCredits %d   ·   Deck %d/46   ·   Burns left this match: %d/3%s" % [int(info[0]), _xp_bar(int(info[1]), int(info[2])), int(info[1]), int(info[2]), int(game.settings.get("credits", 0)), _burn_total(), maxi(0, 3 - burned), ("   ·   Active: " + _burn_name(active)) if active != "" else ""]
	if burn_pack_label:
		burn_pack_label.text = burn_status_msg
	_clear_box(burn_slots_box)
	burn_slot_btns = []
	var slots := _burn_slots()
	for i in 3:
		var sid := String(slots[i])
		var cell := VBoxContainer.new()
		cell.add_theme_constant_override("separation", 4)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		burn_slots_box.add_child(cell)
		var slot_l := _make_label("%sSLOT %d" % ["▸ " if burn_sel_slot == i else "", i + 1], 18, cell)
		slot_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		slot_l.add_theme_color_override("font_color", Color(0.95, 0.62, 0.18) if burn_sel_slot == i else Color(0.62, 0.68, 0.74))
		var b := _make_burn_card(cell, sid, _burn_count(sid) if sid != "" else 0, true, burn_sel_slot == i)
		b.custom_minimum_size = Vector2(0, 88)
		# mini slot card: icon row + name only (art/footer hidden)
		var _sv := b.get_child(0) as VBoxContainer
		if _sv and _sv.get_child_count() >= 4:
			(_sv.get_child(1) as Control).visible = false
			(_sv.get_child(_sv.get_child_count() - 1) as Control).visible = false
		burn_slot_btns.append(b)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var idx: int = i
		b.pressed.connect(func() -> void:
			burn_sel_slot = idx
			refresh_burncards()
			_keep_sel_focus())
	# Deck = animated carousel of owned cards (swipe through them);
	# SLOT/SELL act on the centre card.
	burn_deck_ids = []
	for c in _burn_cards():
		if c is Dictionary and _burn_count(String(c.get("id", ""))) > 0:
			burn_deck_ids.append(String(c.get("id", "")))
	for id in _burn_deck().keys():
		if int(_burn_deck()[id]) > 0 and String(id) not in burn_deck_ids:
			burn_deck_ids.append(String(id))
	var unowned := _burn_cards().size() - burn_deck_ids.size()
	if burn_deck_action_label:
		burn_deck_action_label.text = "YOUR DECK (%d owned · %d locked) — swipe, tap centre to equip in Slot %d." % [burn_deck_ids.size(), maxi(0, unowned), burn_sel_slot + 1]
	if not burn_deck_car.is_empty():
		_car_set(burn_deck_car, burn_deck_ids, _car_center_id(burn_deck_car),
			func(id: String) -> void: _burn_assign_animated(id),
			func(id: String) -> void: _burn_deck_center_changed(id))
		_burn_deck_center_changed(_car_center_id(burn_deck_car))

func _build() -> void:
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)
	var bg := ColorRect.new()
	menu_bg = bg
	bg.color = Color(0.015, 0.03, 0.05, 0.96)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bg)

	# ---- Main (Titanfall-style: big title left, pilot panel right) ----
	var main_root := Control.new()
	main_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	main_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(main_root)
	panels["main"] = main_root
	# teal glow wash on the right, behind the pilot
	var glow := ColorRect.new()
	glow.color = Color(0.05, 0.35, 0.42, 0.16)
	glow.anchor_left = 0.52
	glow.anchor_right = 1.0
	glow.anchor_bottom = 1.0
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main_root.add_child(glow)
	# left column: title + menu items
	var left := VBoxContainer.new()
	left.anchor_left = 0.0
	left.anchor_top = 0.0
	left.offset_left = 86
	left.offset_top = 88  # below the top-left exit button (safe area)
	left.offset_right = 760
	left.offset_bottom = 820
	left.add_theme_constant_override("separation", 1)
	main_root.add_child(left)
	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 16)
	left.add_child(title_row)
	var title := _make_label("FRONTIER", 58, title_row)
	title.add_theme_color_override("font_color", Color(0.96, 0.97, 0.98))
	var bar := ColorRect.new()
	bar.color = Color(0.2, 0.75, 0.9)
	bar.custom_minimum_size = Vector2(6, 66)
	title_row.add_child(bar)
	var title2 := _make_label("PILOT", 58, title_row)
	title2.add_theme_color_override("font_color", Color(0.96, 0.97, 0.98))
	var sub := _make_label("M O V E M E N T   P R O T O T Y P E   ·   " + game.game_version(), 19, left)
	sub.add_theme_color_override("font_color", Color(0.62, 0.68, 0.74))
	var early := _make_label("E A R L Y   A C C E S S   ·   " + game.game_version(), 21, left)
	early.add_theme_color_override("font_color", Color(0.95, 0.55, 0.15))
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(1, 2)
	left.add_child(spacer)
	_make_menu_item("PLAY", left, true).pressed.connect(func() -> void: back_target = "main"; show_panel("play"))
	_make_menu_item("MULTIPLAYER", left).pressed.connect(func() -> void: back_target = "main"; show_panel("multiplayer"))
	var skin_btn := _make_menu_item("SKIN:  " + PILOT_INFO[clampi(int(game.settings.get("loadout_pilot", 0)), 0, 3)][0] + "  >", left)
	skin_btn.pressed.connect(func() -> void:
		var cur := (int(game.settings.get("loadout_pilot", 0)) + 1) % 4
		game.settings["loadout_pilot"] = cur
		game.save_settings()
		skin_btn.text = "SKIN:  " + PILOT_INFO[cur][0] + "  >"
		_reset_menu_animation())
	_make_menu_item("LOADOUT", left).pressed.connect(func() -> void: back_target = "main"; show_panel("loadout"))
	_make_menu_item("BURN CARDS", left).pressed.connect(func() -> void: back_target = "main"; show_panel("burncards"))
	_make_menu_item("PROFILE", left).pressed.connect(func() -> void: back_target = "main"; show_panel("profile"))
	_make_menu_item("LEADERBOARDS", left).pressed.connect(func() -> void: back_target = "main"; show_panel("leaderboards"))
	_make_menu_item("SETTINGS", left).pressed.connect(func() -> void: back_target = "main"; show_panel("settings"))
	_make_menu_item("CONTROLS", left).pressed.connect(func() -> void: back_target = "main"; show_panel("controls"))
	gauntlet_btn = _make_menu_item("GAUNTLET (time trial)", left)
	gauntlet_btn.pressed.connect(func() -> void: game.start_gauntlet())
	_refresh_gauntlet_btn()
	_make_menu_item("QUIT", left).pressed.connect(func() -> void: get_tree().quit())
	# right side: real 3D seated pilot in a transparent SubViewport
	var vp_container := SubViewportContainer.new()
	vp_container.anchor_left = 0.50
	vp_container.anchor_top = 0.0
	vp_container.anchor_right = 0.99
	vp_container.anchor_bottom = 1.0
	vp_container.stretch = true
	vp_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main_root.add_child(vp_container)
	menu_viewport = SubViewport.new()
	menu_viewport.transparent_bg = true
	menu_viewport.own_world_3d = true
	# MSAA in a transparent SubViewport crashes on Logan's PowerVR
	# phone in the start menu -- keep it off.
	menu_viewport.msaa_3d = Viewport.MSAA_DISABLED
	menu_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp_container.add_child(menu_viewport)
	_build_menu_stage()
	_reset_menu_animation()
	# bottom hints
	var hint := Label.new()
	hint.text = "A  Select        B  Back        Start  Pause"
	hint.add_theme_font_size_override("font_size", 19)
	hint.add_theme_color_override("font_color", Color(0.8, 0.83, 0.87))
	hint.anchor_top = 1.0
	hint.anchor_bottom = 1.0
	hint.offset_left = 86
	hint.offset_top = -48
	hint.offset_right = 700
	hint.offset_bottom = -14
	main_root.add_child(hint)
	var ver := Label.new()
	ver.text = "FRONTIER PILOT · Early Access · " + game.game_version()
	ver.add_theme_font_size_override("font_size", 17)
	ver.add_theme_color_override("font_color", Color(0.55, 0.6, 0.66))
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ver.anchor_left = 1.0
	ver.anchor_top = 1.0
	ver.anchor_right = 1.0
	ver.anchor_bottom = 1.0
	ver.offset_left = -420
	ver.offset_top = -44
	ver.offset_right = -40
	ver.offset_bottom = -14
	main_root.add_child(ver)
	# Discord community icon, top-right corner (no menu tab).
	var discord_icon := TextureButton.new()
	discord_icon.texture_normal = Icons.discord_texture()
	discord_icon.custom_minimum_size = Vector2(76, 76)
	discord_icon.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	discord_icon.tooltip_text = "Join our Discord"
	discord_icon.anchor_left = 1.0
	discord_icon.anchor_right = 1.0
	discord_icon.offset_left = -108
	discord_icon.offset_top = 28
	discord_icon.offset_right = -32
	discord_icon.offset_bottom = 104
	discord_icon.pressed.connect(func() -> void: _open_discord())
	main_root.add_child(discord_icon)

	# ---- Play submenu: choose map / gamemode / enemy difficulty.
	# The selected map itself is the background: menu_bg goes
	# translucent and the orbiting menu camera renders the built
	# map live behind the panel (rebuilt on every MAP tap).
	var play_root := Control.new()
	play_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	play_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(play_root)
	panels["play"] = play_root
	var play_shade := ColorRect.new()
	play_shade.color = Color(0.015, 0.03, 0.05, 0.74)
	play_shade.anchor_right = 0.47
	play_shade.anchor_bottom = 1.0
	play_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	play_root.add_child(play_shade)
	var play_left := VBoxContainer.new()
	play_left.offset_left = 86
	play_left.offset_top = 88  # below the top-left exit/back button (safe area)
	play_left.offset_right = 780
	play_left.offset_bottom = 820
	play_left.add_theme_constant_override("separation", 6)
	play_root.add_child(play_left)
	var play_title := _make_label("PLAY", 44, play_left)
	play_title.add_theme_color_override("font_color", Color(0.96, 0.97, 0.98))
	# (subtitle dropped so PLAY fits under the exit button with START on screen)
	var play_spacer := Control.new()
	play_spacer.custom_minimum_size = Vector2(1, 4)
	play_left.add_child(play_spacer)
	main_map_btn = _make_menu_item("MAP:  " + game.MAP_NAMES[clampi(int(game.settings.get("map", 0)), 0, 6)] + "  >", play_left, true)
	main_map_btn.pressed.connect(func() -> void:
		var order := [0, 1, 2, 5, 6, 4]
		var cur: int = order[(order.find(int(game.settings.get("map", 0))) + 1) % order.size()]
		game.settings["map"] = cur
		game.save_settings()
		game.show_menu_map(cur)
		_refresh_play_panel())
	main_mode_btn = _make_menu_item("GAMEMODE:  " + game.GAMEMODE_NAMES[clampi(int(game.settings.get("gamemode", 0)), 0, 11)] + "  >", play_left, true)
	main_mode_desc = _make_label(GAMEMODE_DESCRIPTIONS[clampi(int(game.settings.get("gamemode", 0)), 0, 11)], 17, play_left)
	main_mode_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	main_mode_desc.custom_minimum_size = Vector2(600, 0)
	main_mode_desc.add_theme_color_override("font_color", Color(0.62, 0.72, 0.78))
	main_mode_btn.pressed.connect(func() -> void:
		var cur := (int(game.settings.get("gamemode", 0)) + 1) % 12
		game.settings["gamemode"] = cur
		game.save_settings()
		_refresh_play_panel())
	difficulty_btn = _make_menu_item("ENEMY DIFFICULTY:  " + DIFFICULTY_NAMES[clampi(int(game.settings.get("difficulty", 1)), 0, 3)] + "  >", play_left, true)
	difficulty_btn.pressed.connect(func() -> void:
		var cur := (int(game.settings.get("difficulty", 1)) + 1) % 4
		game.settings["difficulty"] = cur
		game.save_settings()
		_refresh_play_panel())
	for pb in [main_map_btn, main_mode_btn, difficulty_btn]:
		pb.custom_minimum_size.y = 38  # PLAY column must fit under the exit button
	play_left.add_child(_build_burn_picker(true))  # compact picker, same reason
	var play_spacer2 := Control.new()
	play_spacer2.custom_minimum_size = Vector2(1, 6)
	play_left.add_child(play_spacer2)
	_make_menu_item("▶  START MATCH", play_left, true).pressed.connect(func() -> void: game.start_game())
	# No bottom BACK item: the top-left exit/back button replaces it (and START stays on screen).
	# Preview caption over the live map render, bottom-right.
	play_preview_name = Label.new()
	play_preview_name.add_theme_font_size_override("font_size", 44)
	play_preview_name.add_theme_color_override("font_color", Color(0.96, 0.97, 0.98))
	play_preview_name.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	play_preview_name.add_theme_constant_override("shadow_offset_x", 2)
	play_preview_name.add_theme_constant_override("shadow_offset_y", 2)
	play_preview_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	play_preview_name.anchor_left = 1.0
	play_preview_name.anchor_top = 1.0
	play_preview_name.anchor_right = 1.0
	play_preview_name.anchor_bottom = 1.0
	play_preview_name.offset_left = -760
	play_preview_name.offset_top = -150
	play_preview_name.offset_right = -46
	play_preview_name.offset_bottom = -96
	play_root.add_child(play_preview_name)
	play_preview_desc = Label.new()
	play_preview_desc.add_theme_font_size_override("font_size", 20)
	play_preview_desc.add_theme_color_override("font_color", Color(0.85, 0.9, 0.94))
	play_preview_desc.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	play_preview_desc.add_theme_constant_override("shadow_offset_x", 2)
	play_preview_desc.add_theme_constant_override("shadow_offset_y", 2)
	play_preview_desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	play_preview_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	play_preview_desc.anchor_left = 1.0
	play_preview_desc.anchor_top = 1.0
	play_preview_desc.anchor_right = 1.0
	play_preview_desc.anchor_bottom = 1.0
	play_preview_desc.offset_left = -940
	play_preview_desc.offset_top = -92
	play_preview_desc.offset_right = -46
	play_preview_desc.offset_bottom = -40
	play_root.add_child(play_preview_desc)

	# ---- Loadout: category screen first (Primaries / Secondaries /
	# Tactical / Special), selecting a category opens its item list;
	# B / Back returns to the category menu. Compact card, small
	# text, silhouette/icon on every row. ----
	var lo_margin := MarginContainer.new()
	lo_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	# Bounded to the screen (Logan: bottom was unreachable): the card
	# fills the height and its contents scroll inside it, instead of
	# a centred card taller than the display clipping both ends.
	lo_margin.add_theme_constant_override("margin_left", 12)
	lo_margin.add_theme_constant_override("margin_top", 10)
	lo_margin.add_theme_constant_override("margin_right", 12)
	lo_margin.add_theme_constant_override("margin_bottom", 10)
	root.add_child(lo_margin)
	panels["loadout"] = lo_margin
	# Spacer row, not CenterContainer: centre containers ignore
	# expand-fill, which collapsed the card to title height.
	var lo_center := HBoxContainer.new()
	lo_center.add_theme_constant_override("separation", 0)
	lo_margin.add_child(lo_center)
	var lo_sp_l := Control.new()
	lo_sp_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lo_sp_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lo_center.add_child(lo_sp_l)
	var lo_card := PanelContainer.new()
	var card_style := StyleBoxFlat.new()
	card_style.bg_color = Color(0.03, 0.05, 0.08, 0.94)
	card_style.border_color = Color(0.95, 0.55, 0.15, 0.9)
	card_style.border_width_left = 8
	card_style.border_width_top = 2
	card_style.border_width_right = 2
	card_style.border_width_bottom = 2
	card_style.set_corner_radius_all(3)
	card_style.content_margin_left = 22
	card_style.content_margin_right = 22
	card_style.content_margin_top = 12
	card_style.content_margin_bottom = 12
	lo_card.add_theme_stylebox_override("panel", card_style)
	lo_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lo_card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	lo_center.add_child(lo_card)
	var lo_sp_r := Control.new()
	lo_sp_r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lo_sp_r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lo_center.add_child(lo_sp_r)
	var lo := VBoxContainer.new()
	lo.add_theme_constant_override("separation", 6)
	lo_card.add_child(lo)
	var lo_title := _make_label("PILOT LOADOUT", 32, lo)
	lo_title.add_theme_color_override("font_color", Color(0.96, 0.97, 0.98))
	# One scroll for every loadout view (slots / items / attachments):
	# fat always-visible bar, rows padded clear of it, controller
	# focus scrolls into view. Title stays fixed above the scroll.
	lo_scroll = ScrollContainer.new()
	_style_scroll(lo_scroll)
	lo_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	lo_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
	lo_scroll.follow_focus = true
	lo_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lo_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lo.add_child(lo_scroll)
	var lo_pad := MarginContainer.new()
	lo_pad.add_theme_constant_override("margin_right", 48)
	lo_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lo_scroll.add_child(lo_pad)
	var lo_views := VBoxContainer.new()
	lo_views.add_theme_constant_override("separation", 0)
	lo_views.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lo_pad.add_child(lo_views)
	# Category view
	lo_cat_view = VBoxContainer.new()
	lo_cat_view.add_theme_constant_override("separation", 8)
	lo_views.add_child(lo_cat_view)
	_make_label("Select a slot.  Y = attachments for the highlighted gun.  B = back.", 15, lo_cat_view)
	for cat in LO_CATS:
		var cb := _style_loadout_btn(Button.new())
		lo_cat_view.add_child(cb)
		cb.custom_minimum_size = Vector2(760, 64)
		cb.add_theme_font_size_override("font_size", 22)
		lo_cat_buttons[cat[0]] = cb
		var cat_key: String = cat[0]
		cb.pressed.connect(func() -> void: _open_loadout_category(cat_key))
	respawn_btn = _style_loadout_btn(Button.new())
	respawn_btn.text = "▶  RESPAWN  (with this loadout)"
	respawn_btn.visible = false
	lo_cat_view.add_child(respawn_btn)
	respawn_btn.custom_minimum_size = Vector2(760, 64)
	respawn_btn.add_theme_font_size_override("font_size", 22)
	respawn_btn.pressed.connect(func() -> void: game.finish_respawn())
	var lo_back := _style_loadout_btn(Button.new())
	lo_back.text = "← BACK"
	lo_cat_view.add_child(lo_back)
	lo_back.custom_minimum_size = Vector2(220, 56)
	lo_back.add_theme_font_size_override("font_size", 20)
	lo_back.pressed.connect(func() -> void: _go_back())
	# Item view (filled per category)
	lo_item_view = VBoxContainer.new()
	lo_item_view.add_theme_constant_override("separation", 6)
	lo_item_view.visible = false
	lo_views.add_child(lo_item_view)
	lo_item_title = _make_label("", 20, lo_item_view)
	lo_item_title.add_theme_color_override("font_color", Color(0.2, 0.75, 0.9))
	lo_items_box = VBoxContainer.new()
	lo_items_box.add_theme_constant_override("separation", 6)
	lo_item_view.add_child(lo_items_box)
	var lo_item_back := _style_loadout_btn(Button.new())
	lo_item_back.text = "← SLOTS"
	lo_item_view.add_child(lo_item_back)
	lo_item_back.custom_minimum_size = Vector2(220, 52)
	lo_item_back.add_theme_font_size_override("font_size", 20)
	lo_item_back.pressed.connect(func() -> void: _go_back())
	# Attachments view (Y / tap ATTACHMENTS in loadout)
	lo_attach_view = VBoxContainer.new()
	lo_attach_view.add_theme_constant_override("separation", 6)
	lo_attach_view.visible = false
	lo_views.add_child(lo_attach_view)
	lo_attach_title = _make_label("ATTACHMENTS", 20, lo_attach_view)
	lo_attach_title.add_theme_color_override("font_color", Color(0.2, 0.75, 0.9))
	lo_attach_box = VBoxContainer.new()
	lo_attach_box.add_theme_constant_override("separation", 6)
	lo_attach_view.add_child(lo_attach_box)
	var lo_attach_back := _style_loadout_btn(Button.new())
	lo_attach_back.text = "← BACK"
	lo_attach_view.add_child(lo_attach_back)
	lo_attach_back.custom_minimum_size = Vector2(220, 52)
	lo_attach_back.add_theme_font_size_override("font_size", 20)
	lo_attach_back.pressed.connect(func() -> void: _go_back())

	# ---- Burn cards: deck, 3 slots, packs (scrollable, centered
	# like Settings). Specials are burn cards now, not loadout. ----
	var bcv := _panel_box("burncards", true, true)
	_make_label("BURN CARDS", 44, bcv)
	burn_header_label = _make_label("", 21, bcv)
	burn_header_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# Video layout: 3 slots down the LEFT, card fan centre-right.
	var burn_row := HBoxContainer.new()
	burn_row.add_theme_constant_override("separation", 16)
	bcv.add_child(burn_row)
	var slots_col := VBoxContainer.new()
	slots_col.custom_minimum_size = Vector2(196, 0)
	slots_col.add_theme_constant_override("separation", 8)
	burn_row.add_child(slots_col)
	var slots_l := _make_label("SLOTS\ntap to select", 18, slots_col)
	slots_l.add_theme_color_override("font_color", Color(0.95, 0.62, 0.18))
	burn_slots_box = VBoxContainer.new()
	burn_slots_box.add_theme_constant_override("separation", 10)
	slots_col.add_child(burn_slots_box)
	var deck_col := VBoxContainer.new()
	deck_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	deck_col.add_theme_constant_override("separation", 8)
	burn_row.add_child(deck_col)
	burn_deck_action_label = _make_label("", 19, deck_col)
	burn_deck_action_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	burn_deck_action_label.add_theme_color_override("font_color", Color(0.95, 0.62, 0.18))
	burn_deck_car = _make_carousel(deck_col, 402.0, Vector2(230, 330), 200.0)
	var deck_act := HBoxContainer.new()
	deck_act.add_theme_constant_override("separation", 12)
	deck_col.add_child(deck_act)
	burn_deck_slot_btn = _burn_btn("SLOT 1", deck_act)
	burn_deck_slot_btn.custom_minimum_size = Vector2(0, 58)
	burn_deck_slot_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	burn_deck_slot_btn.pressed.connect(func() -> void:
		var id := _car_center_id(burn_deck_car)
		if id != "":
			_burn_assign_animated(id))
	burn_deck_sell_btn = _burn_btn("SELL", deck_act)
	burn_deck_sell_btn.custom_minimum_size = Vector2(0, 58)
	burn_deck_sell_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	burn_deck_sell_btn.pressed.connect(func() -> void:
		var id := _car_center_id(burn_deck_car)
		if id != "":
			_burn_sell(id))
	var pack_row := HBoxContainer.new()
	pack_row.add_theme_constant_override("separation", 12)
	bcv.add_child(pack_row)
	var std_b := _burn_btn("STANDARD PACK\n6 cards · 500 cr", pack_row)
	std_b.custom_minimum_size = Vector2(0, 72)
	std_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	std_b.pressed.connect(func() -> void: _burn_buy("standard"))
	var prem_b := _burn_btn("PREMIUM PACK\n4 rares · 2500 cr", pack_row)
	prem_b.custom_minimum_size = Vector2(0, 72)
	prem_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prem_b.pressed.connect(func() -> void: _burn_buy("premium"))
	burn_pack_label = _make_label("", 19, bcv)
	burn_pack_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	burn_pack_label.add_theme_color_override("font_color", Color(0.35, 0.9, 1.0))
	var bc_back := _make_button("Back", bcv)
	bc_back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	bc_back.pressed.connect(func() -> void: show_panel(back_target))

	# ---- Leaderboards: pilot XP + Gauntlet final/raw sections,
	# player names on every row (EOS display names). ----
	var lbv := _panel_box("leaderboards", true, true)
	_make_label("LEADERBOARDS", 44, lbv)
	_desc(lbv, "Global boards from Epic Online Services. Gauntlet FINAL time includes the +2s per missed target; RAW time is the clock only. Your pilot name (Profile) is what other players see.")
	lb_xp_label = _make_label("PILOT XP\nLoading…", 21, lbv)
	lb_xp_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lb_gauntlet_final_label = _make_label("GAUNTLET — FINAL TIME (with penalties)\nLoading…", 21, lbv)
	lb_gauntlet_final_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lb_gauntlet_raw_label = _make_label("GAUNTLET — RAW TIME (clock only)\nLoading…", 21, lbv)
	lb_gauntlet_raw_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var lb_refresh := _make_button("REFRESH", lbv)
	lb_refresh.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	lb_refresh.pressed.connect(func() -> void: _refresh_leaderboards())
	var lb_back := _make_button("Back", lbv)
	lb_back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	lb_back.pressed.connect(func() -> void: show_panel(back_target))

	# ---- Multiplayer: EOS online lobbies + LAN/IP fallback ----
	var mpv := _panel_box("multiplayer", true)
	mpv.add_theme_constant_override("separation", 8)
	_make_label("MULTIPLAYER", 38, mpv)
	_make_label("Your pilot name", 22, mpv)
	mp_name_edit = LineEdit.new()
	mp_name_edit.custom_minimum_size = Vector2(520, 64)
	mp_name_edit.add_theme_font_size_override("font_size", 26)
	mp_name_edit.max_length = 16
	mp_name_edit.placeholder_text = "Pilot"
	mpv.add_child(mp_name_edit)
	mp_map_btn = _make_button("MAP (if you host):  GREYBOX  >", mpv)
	mp_map_btn.custom_minimum_size = Vector2(640, 64)
	mp_map_btn.add_theme_font_size_override("font_size", 23)
	mp_map_btn.pressed.connect(func() -> void:
		var cur := (int(game.settings.get("map", 0)) + 1) % 7
		game.settings["map"] = cur
		game.save_settings()
		game.show_menu_map(cur)
		_refresh_mp_preview())
	_make_label("ONLINE — EPIC LOBBIES (play from anywhere, no IP needed)", 22, mpv)
	var eos_row := HBoxContainer.new()
	eos_row.add_theme_constant_override("separation", 16)
	mpv.add_child(eos_row)
	_make_button("CREATE ONLINE LOBBY", eos_row).pressed.connect(func() -> void:
		_mp_save_fields()
		mp_joining_changed(true)
		game.mp_host_eos())
	_make_button("BROWSE LOBBIES", eos_row).pressed.connect(func() -> void:
		_mp_save_fields()
		mp_joining_changed(true)
		game.mp_browse_eos())
	var code_row := HBoxContainer.new()
	code_row.add_theme_constant_override("separation", 16)
	mpv.add_child(code_row)
	mp_code_edit = LineEdit.new()
	mp_code_edit.custom_minimum_size = Vector2(340, 64)
	mp_code_edit.add_theme_font_size_override("font_size", 28)
	mp_code_edit.max_length = 6
	mp_code_edit.placeholder_text = "JOIN CODE"
	code_row.add_child(mp_code_edit)
	_make_button("JOIN BY CODE", code_row).pressed.connect(func() -> void:
		_mp_save_fields()
		mp_joining_changed(true)
		game.mp_join_eos_code(mp_code_edit.text))
	_make_button("PASTE CODE", code_row).pressed.connect(func() -> void:
		mp_code_edit.text = DisplayServer.clipboard_get().strip_edges().to_upper().substr(0, 6))
	mp_browse_box = VBoxContainer.new()
	mp_browse_box.add_theme_constant_override("separation", 8)
	mpv.add_child(mp_browse_box)
	mp_status_label = _make_label("", 20, mpv)
	mp_status_label.add_theme_color_override("font_color", Color(0.75, 0.95, 1.0))
	mp_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mp_status_label.custom_minimum_size = Vector2(900, 64)
	_make_label("NEARBY LAN LOBBIES (same Wi-Fi)", 22, mpv)
	mp_nearby_box = VBoxContainer.new()
	mp_nearby_box.add_theme_constant_override("separation", 8)
	mpv.add_child(mp_nearby_box)
	_make_label("LAN / DIRECT IP — same Wi-Fi (internet needs UDP 24565 forwarded)", 22, mpv)
	mp_ip_edit = LineEdit.new()
	mp_ip_edit.custom_minimum_size = Vector2(520, 64)
	mp_ip_edit.add_theme_font_size_override("font_size", 26)
	mp_ip_edit.placeholder_text = "192.168.1.20, 192.168.1.20:24565, or FP-XXXXXXX"
	mp_ip_edit.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	mpv.add_child(mp_ip_edit)
	var mp_row := HBoxContainer.new()
	mp_row.add_theme_constant_override("separation", 16)
	mpv.add_child(mp_row)
	_make_button("HOST LAN LOBBY", mp_row).pressed.connect(func() -> void:
		_mp_save_fields()
		game.mp_host())
	_make_button("JOIN LAN LOBBY", mp_row).pressed.connect(func() -> void:
		_mp_save_fields()
		game.mp_join(mp_ip_edit.text))
	_make_button("PASTE ADDRESS", mp_row).pressed.connect(func() -> void:
		mp_ip_edit.text = DisplayServer.clipboard_get().strip_edges())
	mp_cancel_btn = _make_button("CANCEL JOIN", mp_row)
	mp_cancel_btn.visible = false
	mp_cancel_btn.pressed.connect(func() -> void: game.mp_cancel_join())
	_make_label("Host picks map + gamemode in the lobby. NPC enemies are off; pause does not stop the match.", 17, mpv)
	for btn in mpv.find_children("*", "Button", true, false):
		(btn as Button).custom_minimum_size.y = 64
		(btn as Button).add_theme_font_size_override("font_size", 23)
	var mp_back := _make_button("Back", mpv)
	mp_back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	mp_back.pressed.connect(func() -> void: show_panel(back_target))

	# ---- Multiplayer lobby: host waits here, joiners see the
	# roster, host presses START MATCH when everyone is in. ----
	var lob := _panel_box("lobby", true)  # scrollable: roster + buttons overflow small screens
	lob.add_theme_constant_override("separation", 8)
	_make_label("LOBBY", 38, lob)
	lobby_info_label = _make_label("", 20, lob)
	lobby_info_label.add_theme_color_override("font_color", Color(0.75, 0.95, 1.0))
	lobby_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lobby_info_label.custom_minimum_size = Vector2(1000, 64)
	var lob_copy_row := HBoxContainer.new()
	lob_copy_row.add_theme_constant_override("separation", 16)
	lob.add_child(lob_copy_row)
	lobby_copy_btn = _make_button("COPY ADDRESS", lob_copy_row)
	lobby_copy_btn.custom_minimum_size = Vector2(380, 64)
	lobby_copy_btn.pressed.connect(func() -> void:
		if String(game.get("mp_transport")) == "eos":
			_mp_copy(String(game.get("mp_join_code")), "join code")
		else:
			_mp_copy(game.mp_lan_address_text(), "LAN address"))
	lobby_copy_code_btn = _make_button("COPY SHARE CODE", lob_copy_row)
	lobby_copy_code_btn.custom_minimum_size = Vector2(380, 64)
	lobby_copy_code_btn.pressed.connect(func() -> void: _mp_copy(game.mp_lan_share_code(), "share code"))
	var lob_opts := HBoxContainer.new()
	lob_opts.add_theme_constant_override("separation", 16)
	lob.add_child(lob_opts)
	lobby_map_btn = _make_button("MAP:  GREYBOX  >", lob_opts)
	lobby_map_btn.custom_minimum_size = Vector2(380, 64)
	lobby_map_btn.add_theme_font_size_override("font_size", 22)
	lobby_map_btn.pressed.connect(func() -> void: game.mp_lobby_cycle_map())
	lobby_mode_btn = _make_button("GAMEMODE:  ATTRITION  >", lob_opts)
	lobby_mode_btn.custom_minimum_size = Vector2(520, 64)
	lobby_mode_btn.add_theme_font_size_override("font_size", 22)
	lobby_mode_btn.pressed.connect(func() -> void: game.mp_lobby_cycle_gamemode())
	var lob_team_row := HBoxContainer.new()
	lob_team_row.add_theme_constant_override("separation", 16)
	lob.add_child(lob_team_row)
	lobby_team_btn = _make_button("YOUR TEAM:  AUTO  >", lob_team_row)
	lobby_team_btn.custom_minimum_size = Vector2(460, 64)
	lobby_team_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	lobby_team_btn.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	lobby_team_btn.add_theme_font_size_override("font_size", 22)
	lobby_team_btn.pressed.connect(func() -> void: game.mp_cycle_team_pref())
	var team_hint := _make_label("AUTO balances teams. Picking BLUE or RED is always respected.", 18, lob_team_row)
	team_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	team_hint.custom_minimum_size = Vector2(480, 64)
	team_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_make_label("PILOTS IN LOBBY", 20, lob)
	lobby_roster_label = _make_label("", 22, lob)
	lobby_roster_label.custom_minimum_size = Vector2(900, 218)
	lobby_wait_label = _make_label("", 20, lob)
	lobby_wait_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.5))
	var lob_row := HBoxContainer.new()
	lob_row.add_theme_constant_override("separation", 16)
	lob.add_child(lob_row)
	lobby_start_btn = _make_button("▶  START MATCH", lob_row)
	lobby_start_btn.custom_minimum_size = Vector2(380, 64)
	lobby_start_btn.pressed.connect(func() -> void: game.mp_start_match())
	var lob_leave := _make_button("LEAVE LOBBY", lob_row)
	lob_leave.custom_minimum_size = Vector2(320, 64)
	lob_leave.pressed.connect(func() -> void:
		game.mp_leave_lobby()
		show_panel("multiplayer"))
	# Live map preview behind multiplayer + lobby, like PLAY:
	# shade for readability + map caption over the orbiting render.
	_add_preview_chrome("multiplayer")
	_add_preview_chrome("lobby")

	# ---- Profile (local save: name, email label, stats) ----
	var prof := _panel_box("profile", true)
	_make_label("PLAYER PROFILE", 44, prof)
	_make_label("Pilot name (shown in multiplayer)", 22, prof)
	profile_name_edit = LineEdit.new()
	profile_name_edit.custom_minimum_size = Vector2(520, 64)
	profile_name_edit.add_theme_font_size_override("font_size", 26)
	profile_name_edit.max_length = 16
	profile_name_edit.placeholder_text = "Pilot"
	prof.add_child(profile_name_edit)
	_make_label("Email address", 22, prof)
	profile_email_edit = LineEdit.new()
	profile_email_edit.custom_minimum_size = Vector2(520, 64)
	profile_email_edit.add_theme_font_size_override("font_size", 26)
	profile_email_edit.placeholder_text = "you@example.com"
	profile_email_edit.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_EMAIL_ADDRESS
	prof.add_child(profile_email_edit)
	_make_label("Email is just a label here — recovery is below: Epic account link (online build) or a recovery code you email to yourself.", 17, prof)
	var prof_save := _make_button("Save profile", prof)
	prof_save.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	prof_save.pressed.connect(func() -> void:
		game.settings["player_name"] = profile_name_edit.text.strip_edges()
		game.settings["player_email"] = profile_email_edit.text.strip_edges()
		game.save_settings()
		_refresh_profile())
	var discord_btn := _make_button("JOIN OUR DISCORD", prof)
	discord_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	discord_btn.pressed.connect(func() -> void: _open_discord())
	_make_label(DISCORD_URL, 17, prof)
	profile_gauntlet_label = _make_label("", 21, prof)
	profile_gauntlet_label.add_theme_color_override("font_color", Color(0.85, 0.9, 0.95))
	profile_player_lb_label = _make_label("", 21, prof)
	profile_player_lb_label.add_theme_color_override("font_color", Color(0.85, 0.9, 0.95))
	profile_stats_label = _make_label("", 22, prof)
	_make_label("ACCOUNT RECOVERY", 30, prof)
	_make_label("Link an Epic account (sign in with your email) so a new phone can recover this pilot: leaderboards, achievements and cloud profile. Or copy a recovery code and email it to yourself — anyone with the code can import your profile, treat it like a password.", 17, prof)
	profile_account_label = _make_label("", 19, prof)
	profile_account_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	profile_account_label.custom_minimum_size = Vector2(900, 0)
	var acc_row := HBoxContainer.new()
	acc_row.add_theme_constant_override("separation", 12)
	prof.add_child(acc_row)
	_make_button("LINK EPIC ACCOUNT", acc_row).pressed.connect(func() -> void: _account_action("link"))
	_make_button("SIGN IN WITH EPIC", acc_row).pressed.connect(func() -> void: _account_action("signin"))
	var acc_row2 := HBoxContainer.new()
	acc_row2.add_theme_constant_override("separation", 12)
	prof.add_child(acc_row2)
	_make_button("CLOUD BACKUP", acc_row2).pressed.connect(func() -> void: _account_action("backup"))
	_make_button("CLOUD RESTORE", acc_row2).pressed.connect(func() -> void: _account_action("restore"))
	_make_button("COPY RECOVERY CODE", acc_row2).pressed.connect(func() -> void:
		DisplayServer.clipboard_set(game.profile_export_code())
		profile_account_label.text = "Recovery code copied — email it to yourself somewhere safe. It restores name, level/XP, credits, burn deck, achievements and Gauntlet PB.")
	profile_code_edit = LineEdit.new()
	profile_code_edit.custom_minimum_size = Vector2(900, 64)
	profile_code_edit.add_theme_font_size_override("font_size", 20)
	profile_code_edit.placeholder_text = "Paste recovery code (FP1.…)"
	prof.add_child(profile_code_edit)
	var acc_row3 := HBoxContainer.new()
	acc_row3.add_theme_constant_override("separation", 12)
	prof.add_child(acc_row3)
	_make_button("PASTE CODE", acc_row3).pressed.connect(func() -> void:
		profile_code_edit.text = DisplayServer.clipboard_get().strip_edges())
	_make_button("IMPORT CODE", acc_row3).pressed.connect(func() -> void:
		profile_account_label.text = game.profile_import_code(profile_code_edit.text)
		_refresh_profile())
	profile_ach_label = _make_label("", 20, prof)
	profile_ach_label.add_theme_color_override("font_color", Color(0.95, 0.88, 0.6))
	var prof_back := _make_button("Back", prof)
	prof_back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	prof_back.pressed.connect(func() -> void: show_panel(back_target))

	# ---- Pause ----
	var pause := _panel_box("pause")
	_make_label("PAUSED", 52, pause)
	_make_button("▶  Resume", pause).pressed.connect(func() -> void: game.resume_game())
	_make_button("Settings", pause).pressed.connect(func() -> void: back_target = "pause"; show_panel("settings"))
	_make_button("Controls", pause).pressed.connect(func() -> void: back_target = "pause"; show_panel("controls"))
	_make_button("Quit to Menu", pause).pressed.connect(func() -> void: game.quit_to_menu())

	# ---- Settings ----
	var setv := _panel_box("settings", true, true)
	_make_label("SETTINGS", 44, setv)
	_add_slider(setv, "touch_sens", "Touch look sensitivity", 0.3, 2.5, 0.05, "How fast your view turns when you drag on the screen. Higher = faster.")
	_add_slider(setv, "pad_sens", "Controller look sensitivity", 0.3, 2.5, 0.05, "How fast your view turns with the controller right stick. Higher = faster.")
	_add_slider(setv, "fov", "Field of view", 70.0, 110.0, 1.0, "How wide your view is. Higher shows more on the sides but makes things look farther away.")
	_add_slider(setv, "menu_radio_vol", "Menu radio chatter volume", 0.0, 1.0, 0.05, "Volume of the radio chatter in the main menu. 0 turns it off.")
	invert_check = CheckBox.new()
	invert_check.text = "Invert Y look"
	invert_check.custom_minimum_size = Vector2(340, 64)
	invert_check.add_theme_font_size_override("font_size", 24)
	invert_check.toggled.connect(func(on: bool) -> void:
		game.settings["invert_y"] = on
		game.save_settings())
	setv.add_child(invert_check)
	_desc(setv, "Flips up/down look, so pushing up looks down (flight-stick style).")
	var qrow := HBoxContainer.new()
	qrow.add_theme_constant_override("separation", 16)
	setv.add_child(qrow)
	_make_label("Graphics quality", 24, qrow)
	quality_opt = OptionButton.new()
	quality_opt.custom_minimum_size = Vector2(220, 64)
	quality_opt.add_theme_font_size_override("font_size", 24)
	for q in ["Performance", "Balanced", "Max"]:
		quality_opt.add_item(q)
	quality_opt.item_selected.connect(func(idx: int) -> void:
		game.settings["quality"] = idx
		game.apply_settings()
		game.save_settings())
	qrow.add_child(quality_opt)
	_desc(setv, "Lower quality runs smoother on weaker phones. It only changes shadow distance, never screen size.")
	var arow := HBoxContainer.new()
	arow.add_theme_constant_override("separation", 16)
	setv.add_child(arow)
	_make_label("Aim assist", 24, arow)
	aim_assist_opt = OptionButton.new()
	aim_assist_opt.custom_minimum_size = Vector2(220, 64)
	aim_assist_opt.add_theme_font_size_override("font_size", 24)
	for a in ["Off", "Expert", "Standard", "Beginner"]:
		aim_assist_opt.add_item(a)
	aim_assist_opt.item_selected.connect(func(idx: int) -> void:
		game.settings["aim_assist"] = idx
		game.save_settings())
	arow.add_child(aim_assist_opt)
	_desc(setv, "How much the game helps your aim stick to enemies. Higher pulls your aim more.")
	aim_assist_check = CheckBox.new()
	aim_assist_check.text = "Aim assist enabled"
	aim_assist_check.custom_minimum_size = Vector2(340, 64)
	aim_assist_check.add_theme_font_size_override("font_size", 24)
	aim_assist_check.toggled.connect(func(on: bool) -> void:
		game.settings["aim_assist_on"] = on
		game.save_settings())
	setv.add_child(aim_assist_check)
	_desc(setv, "Master switch for aim help. Off means no help at any strength above.")
	ads_hold_check = CheckBox.new()
	ads_hold_check.text = "Hold to ADS (touch button; off = toggle)"
	ads_hold_check.custom_minimum_size = Vector2(0, 64)
	ads_hold_check.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ads_hold_check.add_theme_font_size_override("font_size", 24)
	ads_hold_check.toggled.connect(func(on: bool) -> void:
		game.settings["ads_hold"] = on
		game.save_settings()
		get_tree().call_group("hud", "reset_ads_button"))
	setv.add_child(ads_hold_check)
	_desc(setv, "On: aim only while you hold the ADS button. Off: tap ADS once to aim, tap again to stop.")
	slide_release_jump_check = CheckBox.new()
	slide_release_jump_check.text = "Jump when releasing slide button"
	slide_release_jump_check.custom_minimum_size = Vector2(0, 64)
	slide_release_jump_check.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	slide_release_jump_check.add_theme_font_size_override("font_size", 24)
	slide_release_jump_check.toggled.connect(func(on: bool) -> void:
		game.settings["slide_release_jump"] = on
		game.save_settings())
	setv.add_child(slide_release_jump_check)
	_desc(setv, "Letting go of crouch during a slide makes you jump, for slide-hopping. Off: releasing just stands you up.")
	flick_strafe_check = CheckBox.new()
	flick_strafe_check.text = "Stick-flick air redirect (tap-strafe)"
	flick_strafe_check.custom_minimum_size = Vector2(0, 64)
	flick_strafe_check.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	flick_strafe_check.add_theme_font_size_override("font_size", 24)
	flick_strafe_check.toggled.connect(func(on: bool) -> void:
		game.settings["flick_strafe_on"] = on
		game.save_settings())
	setv.add_child(flick_strafe_check)
	_desc(setv, "Flicking the move stick sideways in mid-air quickly redirects your flight. Off keeps normal air steering only.")
	speedometer_check = CheckBox.new()
	speedometer_check.text = "Speedometer"
	speedometer_check.custom_minimum_size = Vector2(480, 64)
	speedometer_check.add_theme_font_size_override("font_size", 24)
	speedometer_check.toggled.connect(func(on: bool) -> void:
		game.settings["speedometer_on"] = on
		game.save_settings())
	setv.add_child(speedometer_check)
	_desc(setv, "Shows your speed at the bottom of the screen. It turns orange at high speed.")
	var surow := HBoxContainer.new()
	surow.add_theme_constant_override("separation", 16)
	setv.add_child(surow)
	_make_label("Speed unit", 24, surow)
	speed_unit_opt = OptionButton.new()
	speed_unit_opt.custom_minimum_size = Vector2(220, 64)
	speed_unit_opt.add_theme_font_size_override("font_size", 24)
	for u in ["km/h", "mph"]:
		speed_unit_opt.add_item(u)
	speed_unit_opt.item_selected.connect(func(idx: int) -> void:
		game.settings["speed_unit"] = idx
		game.save_settings())
	surow.add_child(speed_unit_opt)
	_desc(setv, "Unit for the speedometer: kilometers per hour (km/h) or miles per hour (mph).")
	_make_label("Look / movement (round 3)", 26, setv)
	_add_slider(setv, "alc_deadzone", "Controller look deadzone", 0.0, 0.2, 0.01, "How far the right stick must move before your view starts turning. Raise it if your view drifts on its own.")
	_add_slider(setv, "alc_curve", "Look curve 0=Linear 1=Classic 2=Steady", 0.0, 2.0, 1.0, "How the right stick speeds up as you push it farther. Linear is even, Classic is gentle then fast, Steady is extra gentle for fine aim.")
	_add_slider(setv, "alc_yaw", "Max yaw deg/s", 180.0, 450.0, 10.0, "Fastest left-right turn speed with the controller, in degrees per second.")
	_add_slider(setv, "alc_pitch", "Max pitch deg/s", 150.0, 360.0, 10.0, "Fastest up-down turn speed with the controller, in degrees per second.")
	_add_slider(setv, "alc_outer", "Look outer threshold", 0.85, 1.0, 0.01, "How far you must push the right stick to reach full turn speed. Lower = full speed sooner.")
	_add_slider(setv, "alc_ads_mult", "ADS look multiplier", 0.5, 1.0, 0.05, "Turn speed while aiming down sights, compared to normal. Lower = slower, steadier aim.")
	_add_slider(setv, "gyro_mode", "Gyro 0=Off 1=ADS 2=Always", 0.0, 2.0, 1.0, "Aim by tilting your phone. Off, only while aiming down sights, or always on.")
	_add_slider(setv, "gyro_sens", "Gyro sensitivity", 0.5, 3.0, 0.1, "How much tilting your phone turns your view. Higher = more turn for the same tilt.")
	_add_slider(setv, "fov_kick", "Speed FOV kick strength", 0.0, 1.5, 0.1, "How much your view widens as you go faster, for a sense of speed. 0 turns it off.")
	_add_slider(setv, "camera_fx", "Camera effects strength", 0.0, 1.0, 0.1, "Strength of camera lean, landing dip and similar effects. 0 turns them off.")
	_add_slider(setv, "move_audio_vol", "Movement audio volume", 0.0, 1.0, 0.05, "Volume of slide, wall-run and wind sounds.")
	_add_slider(setv, "hitmarker_vol", "Hitmarker volume", 0.0, 1.0, 0.05, "Volume of the tick sound when your shots hit. Kill and headshot ticks are louder.")
	_add_slider(setv, "haptics_strength", "Haptics strength", 0.0, 1.5, 0.1, "How strong the vibration feedback is.")
	_add_slider(setv, "timing_forgiveness", "Timing forgiveness", 0.7, 1.5, 0.1, "How forgiving jump/slide timing windows are. Higher makes chained moves easier to land.")
	_add_slider(setv, "sprint_mode", "Sprint 0=Auto 1=Hold 2=Toggle", 0.0, 2.0, 1.0, "Auto sprints when you push forward. Hold needs the sprint button held. Toggle flips sprint on/off with the button.")
	for spec in [["touch_look_accel", "Touch look acceleration", "Fast screen drags turn extra fast, slow drags stay precise for aiming."], ["gyro_invert", "Invert gyro", "Flips the tilt direction for gyro aim."], ["speed_lines_on", "Speed lines", "Streaks at the screen edges when you move very fast."], ["haptics_on", "Haptics (vibration)", "Vibration for hits, landings, slides and other feedback."], ["wall_assist", "Wall-run attach assist", "Makes wall-runs start more easily when you touch a wall in mid-air."], ["slide_assist", "Slide assist (lower speed gate)", "Lets you start a slide at a slower speed than normal."], ["crouch_toggle", "Crouch toggle (off = hold)", "Tap crouch once to stay crouched, tap again to stand. Off: crouch only while held."], ["tech_button_on", "Contextual TECH touch button", "Shows one extra touch button that does the right move for the moment (wall-kick, air jump, slide)."], ["fire_on_ads", "Fire on ADS (holding touch ADS also fires)", "Holding the touch ADS button also shoots. Touch only; it does nothing with a controller."]]:
		var chk := CheckBox.new()
		chk.text = spec[1]
		chk.custom_minimum_size = Vector2(0, 64)
		chk.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		chk.add_theme_font_size_override("font_size", 24)
		chk.set_pressed_no_signal(bool(game.settings.get(spec[0], false)))
		var k: String = spec[0]
		chk.toggled.connect(func(on: bool) -> void:
			game.settings[k] = on
			game.save_settings())
		setv.add_child(chk)
		_desc(setv, spec[2])
	_make_label("Touch buttons", 26, setv)
	_add_slider(setv, "btn_scale", "Button size", 0.6, 1.6, 0.05, "Size of all on-screen touch buttons. You can also resize single buttons in Edit button positions.")
	_add_slider(setv, "btn_alpha", "Button opacity", 0.15, 1.0, 0.05, "How see-through the on-screen touch buttons are. Lower = more see-through.")
	_make_button("Edit button positions (drag)", setv).pressed.connect(func() -> void: game.edit_touch_buttons())
	_desc(setv, "Drag each on-screen button where you want it. Tap a button there to resize it, fade it, or hide it (the settings gear can't be hidden).")
	_make_button("Reset touch buttons", setv).pressed.connect(func() -> void:
		game.settings["btn_scale"] = 1.0
		game.settings["btn_alpha"] = 1.0
		game.settings["btn_pos"] = {}
		game.settings["btn_scale_map"] = {}
		game.settings["btn_alpha_map"] = {}
		game.settings["btn_hidden"] = {}
		game.save_settings()
		game.apply_settings()
		_sync_settings())
	_desc(setv, "Puts every touch button back to its default place, size and opacity, and un-hides hidden buttons.")
	_make_label("Performance / announcer / touch", 26, setv)
	_add_slider(setv, "fps_cap", "FPS cap 0=30 1=60 2=90 3=120", 0.0, 3.0, 1.0, "Frame rate cap. Default 60. Screen size never changes.")
	_add_slider(setv, "touch_preset", "Touch preset 0=Default 1=Claw 2=Thumbs 3=Compact", 0.0, 3.0, 1.0, "Layout presets. Your custom layout is kept until you apply one in Edit buttons.")
	_add_slider(setv, "sens_fire_mult", "Sensitivity while firing", 0.4, 1.4, 0.05, "Look speed multiplier while shooting.")
	_add_slider(setv, "sens_vert_mult", "Vertical sensitivity", 0.4, 1.4, 0.05, "Up/down look compared to left/right.")
	for spec2 in [["dyn_scale_on", "Dynamic render scaling (opt-in, sharpness only)", "Lowers internal sharpness to hold FPS. Screen size, aspect and HUD never change."], ["watchdog_on", "Frame-time watchdog", "Auto steps quality down if frame times spike. Never steps up mid-match."], ["announcer_on", "Announcer voice (real human, CC0 Kenney)", "Real recorded announcer lines for objectives, wins and warnings."], ["subtitles_on", "Announcer subtitles", "Shows announcer lines as text."], ["sound_icons_on", "Gunfire direction icons", "Shows direction + distance of enemy gunfire."], ["bot_backfill", "Bot backfill in multiplayer", "Crimson AI bots fill empty slots (host simulates)."], ["mixtape_on", "Mixtape auto-advance (host)", "After a match, host auto-advances to next mode/map."]]:
		var chk2 := CheckBox.new()
		chk2.text = spec2[1]
		chk2.custom_minimum_size = Vector2(0, 64)
		chk2.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		chk2.add_theme_font_size_override("font_size", 24)
		chk2.set_pressed_no_signal(bool(game.settings.get(spec2[0], false)))
		var k2: String = spec2[0]
		chk2.toggled.connect(func(on: bool) -> void:
			game.settings[k2] = on
			game.apply_settings()
			game.save_settings())
		setv.add_child(chk2)
		_desc(setv, spec2[2])
	var whats_label := _make_label("What's that? — every setting above has a plain-English description under it. Burn cards live in BURN CARDS on the main menu: slot 3, pick one before each spawn, and it lasts one life. The Smart Pistol / HMG / Shield specials only come from their burn cards. A-Wall blocks enemy fire and amps your shots through it.", 18, setv)
	whats_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_make_button("Back", setv).pressed.connect(func() -> void: show_panel(back_target))

	# ---- Controls ----
	var ctrl := _panel_box("controls")
	_make_label("CONTROLS — Titanfall layout", 40, ctrl)
	_make_label("Tap an action, then press a controller button or trigger to remap.", 19, ctrl)
	_make_button("CALIBRATE CONTROLLER (fix weird / nonstandard pads)", ctrl).pressed.connect(func() -> void: _cal_start())
	cal_label = _make_label("Wrong buttons / trigger moves you? Calibrate: it asks you to press each control once and saves it for this controller.", 19, ctrl)
	cal_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cal_row = HBoxContainer.new()
	cal_row.add_theme_constant_override("separation", 16)
	cal_row.visible = false
	ctrl.add_child(cal_row)
	_make_button("SKIP (use default)", cal_row).pressed.connect(func() -> void: _cal_skip())
	_make_button("CANCEL calibration", cal_row).pressed.connect(func() -> void: _cal_cancel())
	var scroll := ScrollContainer.new()
	_style_scroll(scroll)
	scroll.custom_minimum_size = Vector2(620, 180)  # expands to fill; 330 pushed RESET/Back off screen under exit safe area
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ctrl.add_child(scroll)
	controls_list = VBoxContainer.new()
	controls_list.add_theme_constant_override("separation", 8)
	controls_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var cpad := MarginContainer.new()
	cpad.add_theme_constant_override("margin_right", 48)
	cpad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(cpad)
	cpad.add_child(controls_list)
	var brow := HBoxContainer.new()
	brow.add_theme_constant_override("separation", 16)
	ctrl.add_child(brow)
	_make_button("RESET CONTROLLER TO DEFAULTS", brow).pressed.connect(func() -> void:
		game.reset_pad_map()
		refresh_controls())
	_make_button("Back", brow).pressed.connect(func() -> void: show_panel(back_target))
	_desc(ctrl, "RESET puts every controller button back to the Titanfall layout and clears this controller's calibration. Remapping: tap an action above, then press the new button.")
	pad_debug_label = _make_label("", 17, ctrl)
	pad_debug_label.add_theme_color_override("font_color", Color(0.65, 1.0, 0.75))

	# ---- Exit/back button: top-left of EVERY menu (Logan). One
	# persistent large touch target; label/action adapt per panel
	# (EXIT quits on main, BACK/LEAVE/RESUME/RESPAWN elsewhere).
	# All panel content is shifted into the safe area below it
	# (panel margin_top 92, main/play columns start at y88, the
	# loadout card is centred clear of x200), so it overlaps
	# nothing. z150: above panels, below the YOU DIED overlay.
	exit_btn = Button.new()
	exit_btn.name = "ExitButton"
	exit_btn.text = "✕  EXIT"
	exit_btn.tooltip_text = "Exit / back"
	exit_btn.custom_minimum_size = Vector2(176, 60)
	exit_btn.set_anchors_preset(Control.PRESET_TOP_LEFT)
	exit_btn.offset_left = 24
	exit_btn.offset_top = 16
	exit_btn.offset_right = 200
	exit_btn.offset_bottom = 76
	exit_btn.z_index = 150
	exit_btn.focus_mode = Control.FOCUS_NONE  # controller B already goes back; don't steal nav focus
	exit_btn.add_theme_font_size_override("font_size", 26)
	for col_name in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
		exit_btn.add_theme_color_override(col_name, Color(1, 1, 1))
	var exit_normal := StyleBoxFlat.new()
	exit_normal.bg_color = Color(0.05, 0.07, 0.10, 0.94)
	exit_normal.border_color = Color(0.95, 0.55, 0.15, 0.95)
	exit_normal.set_border_width_all(3)
	exit_normal.set_corner_radius_all(10)
	var exit_hot := exit_normal.duplicate() as StyleBoxFlat
	exit_hot.bg_color = Color(0.88, 0.47, 0.10, 0.97)
	exit_hot.border_color = Color(1, 1, 1)
	exit_btn.add_theme_stylebox_override("normal", exit_normal)
	exit_btn.add_theme_stylebox_override("hover", exit_hot)
	exit_btn.add_theme_stylebox_override("pressed", exit_hot)
	exit_btn.add_theme_stylebox_override("focus", exit_hot)
	exit_btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
	exit_btn.pressed.connect(func() -> void: _on_exit_btn_pressed())
	root.add_child(exit_btn)
	_refresh_exit_btn()

# Detailed side-profile silhouettes (shared with the HUD, icons.gd).
func _weapon_silhouette(wi: int) -> ImageTexture:
	return Icons.weapon_texture(wi)

func _item_icon(kind: String) -> ImageTexture:
	return Icons.item_texture(kind)

func _lo_selected(cat: String) -> int:
	var v := int(game.settings.get("loadout_" + cat, 0))
	if cat == "primary" and v not in [0, 1, 2, 4, 6, 8, 11, 12, 13, 14, 15]:
		v = 0
	if cat == "secondary" and v not in [3, 5, 9, 10]:
		v = 3
	return v

func _lo_item_name(cat: String, idx: int) -> String:
	match cat:
		"lethal":
			return LETHAL_INFO[idx][0]
		"tactical":
			return TACTICAL_INFO[idx][0]
		"passive":
			return PASSIVE_INFO[idx][0]
		"passive2":
			return PASSIVE2_INFO[idx][0]
		"pilot":
			return PILOT_INFO[idx][0]
		_:
			return LOADOUT_INFO[idx][0]

func _open_loadout_category(cat: String) -> void:
	lo_current_cat = cat
	for c in lo_items_box.get_children():
		c.queue_free()
	loadout_buttons.clear()
	var items: Array = []
	match cat:
		"primary":
			items = [0, 1, 2, 4, 6, 8, 11, 12, 15, 13, 14]
		"secondary":  # second slot (Charge/RPG/Auto GL are primaries now)
			items = [3, 5, 10, 9]
		"lethal":
			items = [0, 1, 2, 3, 4]
		"tactical":
			items = [0, 1, 2, 3, 4, 5, 6, 7]
		"passive":
			items = [0, 1, 2, 3]
		"passive2":
			items = [0, 1, 2, 3]
		"pilot":
			items = [0, 1, 2, 3]  # Olive / Coat / Robot / Fur pilot skin
	for cat_def in LO_CATS:
		if cat_def[0] == cat:
			lo_item_title.text = cat_def[1]
	var icons := {"lethal": ["axe", "frag", "molotov", "arc", "gravity"], "tactical": ["cloak", "stim", "grapple", "smoke", "pulse", "holo", "phase", "awall"], "passive": ["slide_boost", "jump_boost", "wall_hang", "booster_pack"], "passive2": ["stim", "cloak", "pulse", "smoke"], "pilot": ["cloak", "stim", "grapple", "cloak"]}
	if cat in ["primary", "secondary"]:
		var abtn := _style_loadout_btn(Button.new())
		lo_items_box.add_child(abtn)
		abtn.custom_minimum_size = Vector2(760, 64)
		abtn.add_theme_font_size_override("font_size", 18)
		abtn.text = "⚙ ATTACHMENTS  (Y / tap)  —  %s" % _lo_item_name(cat, _lo_selected(cat))
		var acat: String = cat
		abtn.pressed.connect(func() -> void: _open_attachments(acat))
	for idx in items:
		var b := _style_loadout_btn(Button.new())
		lo_items_box.add_child(b)
		b.custom_minimum_size = Vector2(760, 64)
		b.add_theme_font_size_override("font_size", 20)
		b.icon = _weapon_silhouette(idx) if cat in ["primary", "secondary"] else _item_icon(icons[cat][idx])
		b.expand_icon = false
		b.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
		loadout_buttons[idx] = b
		var item_idx: int = idx
		b.pressed.connect(func() -> void:
			game.settings["loadout_" + lo_current_cat] = item_idx
			game.save_settings()
			refresh_loadout()
			if lo_current_cat in ["primary", "secondary"] and game.player_node:
				game.player_node.apply_loadout()
			if lo_current_cat == "pilot":
				_reset_menu_animation()
				if game.player_node:
					game.player_node.apply_loadout())
	attach_buttons.clear()
	lo_cat_view.visible = false
	lo_item_view.visible = true
	refresh_loadout()
	_refresh_exit_btn()
	_refresh_focusables()
	if lo_scroll:
		lo_scroll.set_deferred("scroll_vertical", 0)

func _open_attachments(cat: String) -> void:
	lo_attach_cat = cat if cat in ["primary", "secondary"] else "primary"
	lo_attach_open = true
	lo_cat_view.visible = false
	lo_item_view.visible = false
	lo_attach_view.visible = true
	_refresh_attachments()
	_refresh_exit_btn()
	_refresh_focusables()
	if lo_scroll:
		lo_scroll.set_deferred("scroll_vertical", 0)

func _close_attachments() -> void:
	lo_attach_open = false
	lo_attach_view.visible = false
	if lo_current_cat != "":
		lo_item_view.visible = true
	else:
		lo_cat_view.visible = true
	refresh_loadout()
	_refresh_exit_btn()
	_refresh_focusables()
	if lo_scroll:
		lo_scroll.set_deferred("scroll_vertical", 0)

func _refresh_attachments() -> void:
	if lo_attach_box == null:
		return
	for c in lo_attach_box.get_children():
		c.queue_free()
	attach_buttons.clear()
	var w := _lo_selected(lo_attach_cat)
	lo_attach_title.text = "ATTACHMENTS — %s" % _lo_item_name(lo_attach_cat, w)
	var alt := {0: "EXTENDED MAG (45)", 1: "EXTENDED MAG (54)", 3: "EXTENDED MAG (20)",
		4: "DECREASED MAG (50, faster reload)", 6: "TUBE EXTENSION (8 shells)",
		10: "EXTENDED MAG (32)", 11: "EXTENDED MAG (45)", 15: "EXTENDED MAG (20)"}
	var rows := []  # [key, button text, description of current pick]
	if w != 8 and w != 15:  # scoped guns keep built-in scope
		var sight_on := int(game.settings.get("sight_%d" % w, 0)) == 1
		rows.append(["sight", "SIGHT:  %s" % ("RED DOT" if sight_on else "IRON SIGHTS"),
			"Red dot sight: clean dot in the middle of your view when aiming." if sight_on else "Iron sights: the gun's built-in posts. Tap to fit a red dot."])
	if w not in [2, 6, 8, 9, 13, 14]:
		var supp_on := int(game.settings.get("supp_%d" % w, 0)) == 1
		rows.append(["muzzle", "MUZZLE:  %s" % ("SUPPRESSOR" if supp_on else "NONE"),
			"Suppressor: much quieter shots and a smaller muzzle flash, so enemies spot you less." if supp_on else "No muzzle attachment. Tap to fit a suppressor (quieter, smaller flash)."])
	if w in [0, 1, 3, 4, 6, 10, 11, 15]:
		var mag_on := int(game.settings.get("mag_%d" % w, 0)) == 1
		rows.append(["mag", "MAGAZINE:  %s" % (alt.get(w, "") if mag_on else "STANDARD"),
			("Smaller 50-round box: reloads much faster, but you reload more often." if w == 4 else "Bigger magazine: more shots before reloading.") if mag_on else "Standard magazine. Tap for the alternate magazine for this gun."])
	var mod_names := ["NONE", "GUNRUNNER", "GUN READY", "SPEEDLOADER", "TACTIKILL", "THREAT SCOPE"]
	var mod_descs := [
		"No mod fitted. Tap to cycle through the 5 gun mods.",
		"Gunrunner: move much faster while aiming down sights, and hip-fire stays tight while sprinting.",
		"Gun Ready: aim down sights faster and draw/swap to this gun faster.",
		"Speedloader: reload this gun 28% faster.",
		"Tactikill: every kill with this gun cuts your tactical cooldown by 4 seconds.",
		"Threat Scope: while aiming down sights, enemies are outlined in red — even through walls."]
	var mod_i := clampi(int(game.settings.get("mod_%d" % w, 0)), 0, 5)
	rows.append(["mod", "MOD:  %s" % mod_names[mod_i], mod_descs[mod_i]])
	if rows.is_empty():
		_make_label("No attachments for this weapon.", 16, lo_attach_box)
	for row in rows:
		var ab := _style_loadout_btn(Button.new())
		lo_attach_box.add_child(ab)
		ab.custom_minimum_size = Vector2(760, 64)
		ab.add_theme_font_size_override("font_size", 18)
		ab.text = row[1] + "   (tap / A to change)"
		if row.size() > 2 and String(row[2]) != "":
			var dl := _make_label(String(row[2]), 16, lo_attach_box)
			dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			dl.custom_minimum_size = Vector2(760, 0)
			dl.add_theme_color_override("font_color", Color(0.72, 0.78, 0.85))
		attach_buttons[row[0]] = ab
		var att_key: String = row[0]
		ab.pressed.connect(func() -> void:
			var ww := _lo_selected(lo_attach_cat)
			var key: String = {"sight": "sight_%d", "muzzle": "supp_%d", "mag": "mag_%d", "mod": "mod_%d"}[att_key] % ww
			game.settings[key] = (int(game.settings.get(key, 0)) + 1) % 6 if att_key == "mod" else 1 - int(game.settings.get(key, 0))
			game.save_settings()
			_refresh_attachments()
			_refresh_focusables()
			if game.player_node:
				game.player_node.apply_loadout())

func _close_loadout_category() -> void:
	lo_current_cat = ""
	lo_item_view.visible = false
	lo_cat_view.visible = true
	refresh_loadout()
	_refresh_exit_btn()
	_refresh_focusables()
	if lo_scroll:
		lo_scroll.set_deferred("scroll_vertical", 0)

func refresh_loadout() -> void:
	if game == null:
		return
	for cat_def in LO_CATS:
		var cat: String = cat_def[0]
		if lo_cat_buttons.has(cat):
			var cb2 := lo_cat_buttons[cat] as Button
			cb2.text = "%s:  %s" % [cat_def[1], _lo_item_name(cat, _lo_selected(cat))]
			var sel2 := _lo_selected(cat)
			var cat_icons := {"lethal": ["axe", "frag", "molotov", "arc", "gravity"], "tactical": ["cloak", "stim", "grapple", "smoke", "pulse", "holo", "phase", "awall"], "passive": ["slide_boost", "jump_boost", "wall_hang", "booster_pack"], "passive2": ["stim", "cloak", "pulse", "smoke"], "pilot": ["cloak", "stim", "grapple"]}
			cb2.icon = _weapon_silhouette(sel2) if cat in ["primary", "secondary"] else _item_icon(cat_icons[cat][sel2])
			cb2.expand_icon = true
			cb2.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_refresh_burn_pickers()
	if current_panel == "loadout":
		_keep_sel_focus()
	if lo_current_cat == "":
		return
	var sel_idx := _lo_selected(lo_current_cat)
	for idx in loadout_buttons.keys():
		var info: Array
		match lo_current_cat:
			"lethal":
				info = LETHAL_INFO[idx]
			"tactical":
				info = TACTICAL_INFO[idx]
			"passive":
				info = PASSIVE_INFO[idx]
			"passive2":
				info = PASSIVE2_INFO[idx]
			"pilot":
				info = PILOT_INFO[idx]
			_:
				info = LOADOUT_INFO[idx]
		var selected: bool = idx == sel_idx
		(loadout_buttons[idx] as Button).text = "%s %s  —  %s" % ["▸" if selected else " ", info[0], info[1]]
		(loadout_buttons[idx] as Button).add_theme_color_override("font_color",
			Color(0.95, 0.62, 0.18) if selected else Color(0.78, 0.8, 0.84))
	if lo_attach_open:
		_refresh_attachments()
func _add_slider(parent: Container, key: String, label: String, mn: float, mx: float, step: float, desc := "") -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	parent.add_child(row)
	var l := _make_label(label, 24, row)
	l.custom_minimum_size = Vector2(290, 64)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var s := HSlider.new()
	s.min_value = mn
	s.max_value = mx
	s.step = step
	s.custom_minimum_size = Vector2(220, 64)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(s)
	var val := _make_label("", 24, row)
	val.custom_minimum_size = Vector2(70, 64)
	sliders[key] = s
	value_labels[key] = val
	if desc != "":
		_desc(parent, desc)
	s.value_changed.connect(func(v: float) -> void:
		game.settings[key] = v
		val.text = "%.2f" % v if key != "fov" else "%d" % int(v)
		game.apply_settings()
		game.save_settings())

func _sync_settings() -> void:
	for key in sliders.keys():
		var v: float = float(game.settings[key])
		sliders[key].set_value_no_signal(v)
		value_labels[key].text = "%.2f" % v if key != "fov" else "%d" % int(v)
	invert_check.set_pressed_no_signal(bool(game.settings["invert_y"]))
	quality_opt.select(int(game.settings["quality"]))
	aim_assist_opt.select(clampi(int(game.settings.get("aim_assist", 2)), 0, 3))
	aim_assist_check.set_pressed_no_signal(bool(game.settings.get("aim_assist_on", true)))
	slide_release_jump_check.set_pressed_no_signal(bool(game.settings.get("slide_release_jump", true)))
	if flick_strafe_check:
		flick_strafe_check.set_pressed_no_signal(bool(game.settings.get("flick_strafe_on", true)))
	if speedometer_check:
		speedometer_check.set_pressed_no_signal(bool(game.settings.get("speedometer_on", true)))
	if speed_unit_opt:
		speed_unit_opt.select(clampi(int(game.settings.get("speed_unit", 0)), 0, 1))
	if ads_hold_check:
		ads_hold_check.set_pressed_no_signal(bool(game.settings.get("ads_hold", false)))

func refresh_controls() -> void:
	for c in controls_list.get_children():
		c.queue_free()
	for action in game.pad_map.keys():
		var b := _style_btn(Button.new())
		b.custom_minimum_size = Vector2(600, 64)
		b.add_theme_font_size_override("font_size", 23)
		b.text = "%s  —  %s" % [game.action_label(action), game.pad_action_display(action)]
		var act: String = action
		b.pressed.connect(func() -> void:
			game.remap_action = act
			game.remap_armed = false
			awaiting_remap = true
			b.text = "%s  —  press a button…" % game.action_label(act))
		controls_list.add_child(b)
		var act_desc: String = {
			"fire": "Shoot your current weapon.",
			"ads": "Aim down sights for accuracy. Sniper/DMR get a scope view.",
			"tactical": "Use your tactical gear (cloak, stim, grapple or smoke).",
			"ordnance": "Throw your lethal (frag, molotov or axe). Hold to aim the throw, release to throw.",
			"jump": "Jump, press again in mid-air to double jump.",
			"crouch": "Crouch, or slide when moving fast. Release during a slide to hop (if that setting is on).",
			"reload": "Reload your weapon. Hold near things to use them.",
			"weapon_next": "Swap between your primary and secondary weapon.",
			"sprint": "Sprint button for Hold/Toggle sprint modes. Auto mode sprints by pushing forward.",
			"melee": "Melee attack up close.",
			"interact": "Use / interact, like mounting the HMG.",
			"special": "Use your burn-card special (Smart/HMG/Shield card) when burned.",
			"anti_titan": "Second special / anti-Titan slot.",
			"scoreboard": "Hold to see the scoreboard.",
			"pause": "Open the pause menu.",
			"gauntlet_reset": "Instantly restart the Gauntlet run (Gauntlet only).",
		}.get(action, "")
		if act_desc != "":
			_desc(controls_list, act_desc)
	var note := Label.new()
	note.text = "Left stick move (auto-sprint forward; click: sprint) · Right stick look (click: melee)\nKeyboard/mouse: WASD (auto-sprint), Ctrl slide, Space jump, F melee,\nR reload, 1/2/Q swap weapons, RMB ADS, LMB fire, Esc pause."
	note.add_theme_font_size_override("font_size", 18)
	controls_list.add_child(note)

func _refresh_gauntlet_btn() -> void:
	if gauntlet_btn == null:
		return
	var best := float(game.settings.get("gauntlet_best_v3", 0.0))
	gauntlet_btn.text = "GAUNTLET (time trial)" + ("   PB %.2fs" % best if best > 0.0 else "")


func _refresh_leaderboards() -> void:
	if lb_xp_label == null or game == null:
		return
	var cached_xp := _gstr("player_lb_text")
	lb_xp_label.text = cached_xp if cached_xp != "" else "PILOT XP\nLoading…"
	var cached_final := String(game.settings.get("gauntlet_lb_cache", ""))
	lb_gauntlet_final_label.text = cached_final if cached_final != "" else "GAUNTLET — FINAL TIME (with penalties)\nLoading…"
	var cached_raw := String(game.settings.get("gauntlet_raw_lb_cache", ""))
	lb_gauntlet_raw_label.text = cached_raw if cached_raw != "" else "GAUNTLET — RAW TIME (clock only)\nLoading…"
	_leaderboards_async()

func _leaderboards_async() -> void:
	var xp_txt: String = await game.fetch_player_leaderboard(false)
	if is_inside_tree() and lb_xp_label and xp_txt != "":
		lb_xp_label.text = xp_txt
	var final_txt: String = await game.fetch_gauntlet_leaderboard()
	if is_inside_tree() and lb_gauntlet_final_label and final_txt != "":
		lb_gauntlet_final_label.text = final_txt
	if game.has_method("fetch_gauntlet_raw_leaderboard"):
		var raw_txt: String = await game.fetch_gauntlet_raw_leaderboard()
		if is_inside_tree() and lb_gauntlet_raw_label and raw_txt != "":
			lb_gauntlet_raw_label.text = raw_txt

func _profile_leaderboard_async() -> void:
	var txt: String = await game.fetch_gauntlet_leaderboard()
	if is_inside_tree() and profile_gauntlet_label:
		profile_gauntlet_label.text = "\n" + game.gauntlet_pb_summary() + "\n" + txt

func _player_leaderboard_async() -> void:
	if game == null or not game.has_method("fetch_player_leaderboard"):
		if profile_player_lb_label:
			profile_player_lb_label.text = "\nPLAYER LEADERBOARD (level / XP)\n(unavailable offline)"
		return
	var txt := String(await game.fetch_player_leaderboard(false))
	if is_inside_tree() and profile_player_lb_label and txt != "":
		profile_player_lb_label.text = "\nPLAYER LEADERBOARD (level / XP)\n" + txt
func _account_action(kind: String) -> void:
	if profile_account_label:
		profile_account_label.text = "Working… (Epic sign-in opens your browser)"
	var msg := ""
	match kind:
		"link":
			msg = await game.account_link_epic()
		"signin":
			msg = await game.account_sign_in_epic()
		"backup":
			msg = await game.account_backup_cloud()
		"restore":
			msg = await game.account_restore_cloud()
	if profile_account_label:
		profile_account_label.text = msg
	_refresh_profile()
	if profile_account_label and msg != "":
		profile_account_label.text = msg

func _refresh_profile() -> void:
	if profile_name_edit == null:
		return
	profile_name_edit.text = String(game.settings.get("player_name", "Pilot"))
	profile_email_edit.text = String(game.settings.get("player_email", ""))
	var t := int(float(game.settings.get("profile_time", 0.0)))
	var kills_n := int(game.settings.get("profile_kills", 0))
	var deaths_n := int(game.settings.get("profile_deaths", 0))
	var kdr := float(kills_n) / float(maxi(deaths_n, 1))
	var wk: Dictionary = game.settings.get("weapon_kills", {})
	var rows: Array = []
	for k in wk.keys():
		rows.append([String(k), int(wk[k])])
	rows.sort_custom(func(a, b): return int(a[1]) > int(b[1]))
	var fav := "—"
	if not rows.is_empty() and int(rows[0][1]) > 0:
		fav = "%s (%d kills)" % [game.profile_weapon_name(String(rows[0][0])), int(rows[0][1])]
	var txt := "Time played:  %dh %02dm %02ds\nKills:  %d      Deaths:  %d      KDR:  %.2f\n(multiplayer players only — NPC bots don't count)\nFavorite weapon:  %s\n\nKills with weapon:" % [t / 3600, (t % 3600) / 60, t % 60, kills_n, deaths_n, kdr, fav]
	if rows.is_empty():
		txt += "\n  (no kills yet)"
	for r in rows:
		txt += "\n  %s — %d" % [game.profile_weapon_name(String(r[0])), int(r[1])]
	var lvl := _burn_level_info()
	var slot_txt := ""
	for sid_v in _burn_slots():
		slot_txt += ((" / " if slot_txt != "" else "") + _burn_name(String(sid_v)))
	txt += "\n\nLevel %d  [%s] %d/%d XP · Credits %d\nBurn deck: %d/46 cards · Slots: %s\nCalling card #%d · Camo #%d" % [int(lvl[0]), _xp_bar(int(lvl[1]), int(lvl[2])), int(lvl[1]), int(lvl[2]), int(game.settings.get("credits", 0)), _burn_total(), slot_txt, int(game.settings.get("calling_card", 0)), int(game.settings.get("camo", 0))]
	profile_stats_label.text = txt
	if profile_ach_label:
		profile_ach_label.text = "\n" + game.achievements_summary()
	if profile_account_label and profile_account_label.text == "":
		profile_account_label.text = "Epic account: LINKED — sign in with Epic on a new phone to recover." if bool(game.settings.get("epic_linked", false)) else "Epic account: not linked yet."
	_refresh_gauntlet_btn()
	if profile_gauntlet_label:
		var cached := String(game.settings.get("gauntlet_lb_cache", ""))
		profile_gauntlet_label.text = "\n" + game.gauntlet_pb_summary() + "\n" + (cached if cached != "" else "GLOBAL LEADERBOARD\nLoading…")
		_profile_leaderboard_async()
	if profile_player_lb_label:
		var plb_cached := _gstr("player_lb_text")
		profile_player_lb_label.text = "\nPLAYER LEADERBOARD (level / XP)\n" + (plb_cached if plb_cached != "" else "Loading…")
		_player_leaderboard_async()
	var sc := profile_stats_label.get_parent().get_parent()
	if sc is ScrollContainer:
		(sc as ScrollContainer).scroll_vertical = 0


func _mp_copy(text: String, what: String) -> void:
	if text == "":
		mp_status_changed("Nothing to copy yet — check you're on Wi-Fi.")
		return
	DisplayServer.clipboard_set(text)
	mp_status_changed("Copied %s: %s" % [what, text])

func mp_joining_changed(joining: bool) -> void:
	if mp_cancel_btn:
		mp_cancel_btn.visible = joining

# Nearby LAN lobbies (UDP discovery in main.gd), tap to join.
func mp_nearby_updated() -> void:
	if mp_nearby_box == null or game == null:
		return
	for child in mp_nearby_box.get_children():
		child.queue_free()
	var lobbies: Array = game.mp_nearby_lobbies()
	if lobbies.is_empty():
		_make_label("Searching… host must have a LAN lobby open on the same Wi-Fi.", 18, mp_nearby_box)
	for entry in lobbies:
		var e: Dictionary = entry
		var label := "%s  ·  %s  ·  %s  ·  %d/%d pilots  ·  %s" % [
			String(e["name"]), game.MAP_NAMES[int(e["map_id"])],
			game.GAMEMODE_NAMES[int(e["gamemode_id"])],
			int(e["players"]), int(e["max_players"]), String(e["ip"])]
		if not bool(e["version_ok"]):
			label += "  (different version %s — update to join)" % String(e["version"])
		var btn := _make_button("JOIN  " + label, mp_nearby_box)
		btn.custom_minimum_size = Vector2(980, 64)
		btn.add_theme_font_size_override("font_size", 21)
		btn.disabled = not bool(e["version_ok"]) or int(e["players"]) >= int(e["max_players"])
		var addr := "%s:%d" % [String(e["ip"]), int(e["port"])]
		btn.pressed.connect(func() -> void:
			_mp_save_fields()
			if mp_ip_edit:
				mp_ip_edit.text = addr
			game.mp_join(addr))
	if current_panel == "multiplayer":
		_refresh_focusables()

func _mp_save_fields() -> void:
	if mp_name_edit:
		game.settings["player_name"] = mp_name_edit.text.strip_edges()
	if mp_ip_edit:
		game.settings["join_ip"] = mp_ip_edit.text.strip_edges()
	game.save_settings()

func _mp_browse_updated(results: Array) -> void:
	if mp_browse_box == null:
		return
	for child in mp_browse_box.get_children():
		child.queue_free()
	if results.is_empty():
		_make_label("No online lobbies found — create one and share the code.", 19, mp_browse_box)
	for r in results:
		var info: Dictionary = r
		var label := "%s  ·  %s  ·  %s  ·  %d/%d pilots  ·  code %s" % [
			String(info.get("host_name", "Pilot")),
			game.MAP_NAMES[clampi(int(info.get("map_id", 0)), 0, 3)],
			game.GAMEMODE_NAMES[clampi(int(info.get("gamemode_id", 0)), 0, 3)],
			int(info.get("players", 0)), int(info.get("max_players", 8)),
			String(info.get("join_code", ""))]
		if not bool(info.get("version_ok", true)):
			label += "  (different version %s — update to join)" % String(info.get("version", "?"))
		var idx := int(info.get("index", 0))
		var btn := _make_button("JOIN  " + label, mp_browse_box)
		btn.custom_minimum_size = Vector2(980, 64)
		btn.add_theme_font_size_override("font_size", 21)
		btn.disabled = not bool(info.get("version_ok", true))
		btn.pressed.connect(func() -> void:
			_mp_save_fields()
			game.mp_join_eos_browse(idx))
	if current_panel == "multiplayer":
		_refresh_focusables()

func mp_status_changed(text: String) -> void:
	if mp_status_label:
		mp_status_label.text = text
	if mp_cancel_btn and game and not bool(game.mp_is_joining()) and not EosService.busy:
		mp_cancel_btn.visible = false

# Called by main.gd whenever lobby membership/settings change.
func refresh_lobby() -> void:
	if lobby_roster_label == null or game == null:
		return
	var is_host: bool = bool(game.get("mp_is_host"))
	var map_id := clampi(int(game.settings.get("map", 0)), 0, 6)
	var mode_id := clampi(int(game.settings.get("gamemode", 0)), 0, 11)
	lobby_map_btn.text = "MAP:  " + game.MAP_NAMES[map_id] + "  >"
	lobby_mode_btn.text = "GAMEMODE:  " + game.GAMEMODE_NAMES[mode_id] + "  >"
	lobby_map_btn.disabled = not is_host
	lobby_mode_btn.disabled = not is_host
	if lobby_team_btn:
		var pref := clampi(int(game.settings.get("mp_team_pref", -1)), -1, 1)
		var counts := [0, 0]
		for pid2 in game.mp_peers.keys():
			counts[int(game.mp_peers[pid2].get("team", 0))] += 1
		if mode_id == 8:
			lobby_team_btn.text = "FREE FOR ALL — NO TEAMS"
			lobby_team_btn.disabled = true
		else:
			lobby_team_btn.text = "YOUR TEAM:  %s  (%dv%d)  >" % [["AUTO", "BLUE", "RED"][pref + 1], counts[0], counts[1]]
			lobby_team_btn.disabled = false
		lobby_team_btn.add_theme_color_override("font_color", [Color(0.9, 0.9, 0.9), Color(0.45, 0.7, 1.0), Color(1.0, 0.45, 0.38)][pref + 1] if mode_id != 8 else Color(0.6, 0.6, 0.6))
	lobby_start_btn.visible = is_host
	var info := "%s  ·  %s" % [game.MAP_NAMES[map_id], game.GAMEMODE_NAMES[mode_id]]
	if String(game.get("mp_transport")) == "eos":
		info += "\nOnline join code:  %s" % String(game.get("mp_join_code"))
		if not is_host:
			info += "\nHost picks the map and starts the match."
	elif is_host:
		var ips: Array = game.mp_local_ips()
		info += "\nLAN address:  %s      Share code:  %s\nNearby pilots see this lobby automatically; or copy the address/code and send it." % [game.mp_lan_address_text() if not ips.is_empty() else "(no Wi-Fi IP found — check Wi-Fi)", game.mp_lan_share_code()]
	else:
		info += "\nHost picks the map and starts the match."
	lobby_info_label.text = info
	if lobby_copy_btn:
		lobby_copy_btn.visible = is_host
		lobby_copy_btn.text = "COPY JOIN CODE" if String(game.get("mp_transport")) == "eos" else "COPY ADDRESS"
	if lobby_copy_code_btn:
		lobby_copy_code_btn.visible = is_host and String(game.get("mp_transport")) != "eos"
	var peers: Dictionary = game.get("mp_peers")
	var ids: Array = peers.keys()
	ids.sort()
	var my_id: int = game.multiplayer.get_unique_id()
	var lines: Array = []
	for i in ids.size():
		var pid := int(ids[i])
		var e: Dictionary = peers[pid]
		var line := "%d.  %s" % [i + 1, String(e.get("name", "Pilot"))]
		line += "   ·   " + String(PILOT_INFO[clampi(int(e.get("skin", 0)), 0, 3)][0])
		if mode_id != 8:
			line += "   ·   " + ("BLUE" if int(e.get("team", 0)) == 0 else "RED")
			if int(e.get("team_pref", -1)) >= 0:
				line += " ★"
		if pid == 1:
			line += "   (HOST) · %s" % ("🎮" if not Input.get_connected_joypads().is_empty() else "👆")
		if pid == my_id:
			line += "   (YOU)"
		lines.append(line)
	for i in range(ids.size(), game.MP_MAX_PLAYERS):
		lines.append("%d.  —  waiting —" % (i + 1))
	lobby_roster_label.text = "\n".join(lines)
	lobby_wait_label.text = ("Ping: %d ms · " % int(game.get("_mp_rtt_ms"))) +  ("Waiting for pilots… press START MATCH when everyone is in.  (%d/%d)" % [ids.size(), game.MP_MAX_PLAYERS]) if is_host else ("Waiting for the host to start the match…  (%d/%d)" % [ids.size(), game.MP_MAX_PLAYERS])
	_refresh_mp_preview()
	if current_panel == "lobby":
		_refresh_focusables()

# Shade + caption overlay for a _panel_box panel so the live map
# preview can show through behind it (multiplayer / lobby).
func _add_preview_chrome(panel_name: String) -> void:
	var panel: Control = panels[panel_name]
	var shade := ColorRect.new()
	shade.color = Color(0.015, 0.03, 0.05, 0.68)
	shade.anchor_right = 0.72
	shade.anchor_bottom = 1.0
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(shade)
	root.move_child(shade, panel.get_index())
	# Backing card so the caption stays readable over scrolling rows.
	var backing := ColorRect.new()
	backing.color = Color(0.015, 0.03, 0.05, 0.82)
	backing.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backing.anchor_left = 1.0
	backing.anchor_top = 1.0
	backing.anchor_right = 1.0
	backing.anchor_bottom = 1.0
	backing.offset_left = -760
	backing.offset_top = -164
	backing.offset_right = -64
	backing.offset_bottom = -28
	root.add_child(backing)
	root.move_child(backing, panel.get_index() + 1)
	var name_l := Label.new()
	name_l.add_theme_font_size_override("font_size", 40)
	name_l.add_theme_color_override("font_color", Color(0.96, 0.97, 0.98))
	name_l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	name_l.add_theme_constant_override("shadow_offset_x", 2)
	name_l.add_theme_constant_override("shadow_offset_y", 2)
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_l.anchor_left = 1.0
	name_l.anchor_top = 1.0
	name_l.anchor_right = 1.0
	name_l.anchor_bottom = 1.0
	name_l.offset_left = -740
	name_l.offset_top = -150
	name_l.offset_right = -76
	name_l.offset_bottom = -96
	root.add_child(name_l)
	root.move_child(name_l, panel.get_index() + 2)
	var desc_l := Label.new()
	desc_l.add_theme_font_size_override("font_size", 19)
	desc_l.add_theme_color_override("font_color", Color(0.85, 0.9, 0.94))
	desc_l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	desc_l.add_theme_constant_override("shadow_offset_x", 2)
	desc_l.add_theme_constant_override("shadow_offset_y", 2)
	desc_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	desc_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	desc_l.anchor_left = 1.0
	desc_l.anchor_top = 1.0
	desc_l.anchor_right = 1.0
	desc_l.anchor_bottom = 1.0
	desc_l.offset_left = -740
	desc_l.offset_top = -92
	desc_l.offset_right = -76
	desc_l.offset_bottom = -40
	root.add_child(desc_l)
	root.move_child(desc_l, panel.get_index() + 3)
	preview_chrome[panel_name] = [shade, backing, name_l, desc_l]
	for c in preview_chrome[panel_name]:
		(c as Control).visible = false

func _refresh_mp_preview() -> void:
	if game == null:
		return
	var map_id := clampi(int(game.settings.get("map", 0)), 0, 6)
	if mp_map_btn:
		mp_map_btn.text = "MAP (if you host):  " + game.MAP_NAMES[map_id] + "  >"
	for panel_name in preview_chrome.keys():
		var chrome: Array = preview_chrome[panel_name]
		(chrome[2] as Label).text = game.MAP_NAMES[map_id]
		(chrome[3] as Label).text = MAP_DESCRIPTIONS[map_id] + "  (live preview)"

func _refresh_play_panel() -> void:
	if game == null:
		return
	var map_id := clampi(int(game.settings.get("map", 0)), 0, 6)
	if main_map_btn:
		main_map_btn.text = "MAP:  " + game.MAP_NAMES[map_id] + "  >"
	if main_mode_btn:
		var gm := clampi(int(game.settings.get("gamemode", 0)), 0, 11)
		main_mode_btn.text = "GAMEMODE:  " + game.GAMEMODE_NAMES[gm] + "  >"
		main_mode_desc.text = GAMEMODE_DESCRIPTIONS[gm]
	if difficulty_btn:
		difficulty_btn.text = "ENEMY DIFFICULTY:  " + DIFFICULTY_NAMES[clampi(int(game.settings.get("difficulty", 1)), 0, 3)] + "  >"
	if play_preview_name:
		play_preview_name.text = game.MAP_NAMES[map_id]
		play_preview_desc.text = MAP_DESCRIPTIONS[map_id] + "  (live preview)"
	_refresh_burn_pickers_deferred.call_deferred()

func show_panel(name: String) -> void:
	visible = true
	if radio_player:
		if name == "pause":
			if radio_player.playing:
				radio_player.stop()
		elif not radio_player.playing:
			radio_player.play()
	current_panel = name
	if game:
		if name == "multiplayer" or name == "lobby":
			game.mp_discovery_start()
		else:
			game.mp_discovery_stop()
	if menu_bg:
		# Play / multiplayer / lobby: let the live map preview show through.
		menu_bg.color.a = 0.22 if name in ["play", "multiplayer", "lobby"] else 0.96
	if name == "main":
		_reset_menu_animation()
	if name == "play" and game:
		game.show_menu_map(clampi(int(game.settings.get("map", 0)), 0, 6))
		_refresh_play_panel()
	if name in ["multiplayer", "lobby"] and game:
		game.show_menu_map(clampi(int(game.settings.get("map", 0)), 0, 6))
		_refresh_mp_preview()
	for k in panels.keys():
		panels[k].visible = k == name
	for k in preview_chrome.keys():
		for c in preview_chrome[k]:
			(c as Control).visible = k == name
	if name == "settings":
		_sync_settings()
	if respawn_btn:
		respawn_btn.visible = bool(game.get("awaiting_respawn"))
	if name == "loadout":
		lo_current_cat = ""
		lo_attach_open = false
		if lo_attach_view:
			lo_attach_view.visible = false
		lo_item_view.visible = false
		lo_cat_view.visible = true
		refresh_loadout()
	if name == "controls":
		refresh_controls()
	if name == "profile":
		_refresh_profile()
	if name == "burncards":
		refresh_burncards()
	if name == "leaderboards":
		_refresh_leaderboards()
	if name == "lobby":
		refresh_lobby()
	if name == "multiplayer":
		var mp_scroll := panels[name].get_child(0) as ScrollContainer
		if mp_scroll:
			mp_scroll.scroll_vertical = 0
		if mp_name_edit:
			mp_name_edit.text = String(game.settings.get("player_name", "Pilot"))
		if mp_ip_edit:
			mp_ip_edit.text = String(game.settings.get("join_ip", ""))
		if mp_status_label:
			mp_status_label.text = String(game.get("mp_status"))
		mp_nearby_updated()
		mp_joining_changed(bool(game.mp_is_joining()))
	_refresh_focusables()
	if name in ["settings", "burncards", "leaderboards", "multiplayer", "lobby", "profile", "loadout"]:  # open at top, title visible below exit button (focus-follow would scroll rows under it)
		for sc in panels[name].find_children("*", "ScrollContainer", true, false):
			(sc as ScrollContainer).set_deferred("scroll_vertical", 0)
			break
	_refresh_exit_btn()

func _refresh_focusables() -> void:
	# Collect navigable (visible) controls, select first for controller
	focusables.clear()
	_collect_focusables(panels[current_panel])
	sel = 0
	_apply_selection()

func _collect_focusables(n: Node) -> void:
	if n is Control and not (n as Control).visible:
		return
	if (n is BaseButton and not (n as BaseButton).disabled) or n is HSlider:
		(n as Control).focus_mode = Control.FOCUS_ALL
		focusables.append(n)
	for c in n.get_children():
		_collect_focusables(c)

func _apply_selection() -> void:
	if focusables.is_empty():
		return
	sel = clampi(sel, 0, focusables.size() - 1)
	var c: Control = focusables[sel]
	c.grab_focus()
	var p := c.get_parent()
	while p:
		if p is ScrollContainer:
			(p as ScrollContainer).ensure_control_visible(c)
			break
		p = p.get_parent()

func _move_sel(d: int) -> void:
	if focusables.is_empty():
		return
	sel = wrapi(sel + d, 0, focusables.size())
	_apply_selection()

func _activate_selected() -> void:
	if focusables.is_empty():
		return
	var c: Control = focusables[sel]
	if c is CheckBox:
		(c as CheckBox).button_pressed = not (c as CheckBox).button_pressed
	elif c is OptionButton:
		var o := c as OptionButton
		o.select(wrapi(o.selected + 1, 0, o.item_count))
		o.item_selected.emit(o.selected)
	elif c is Button:
		(c as Button).pressed.emit()

func _adjust_selected(d: int) -> void:
	if focusables.is_empty():
		return
	var c: Control = focusables[sel]
	if c is HSlider:
		var sl := c as HSlider
		sl.value = clampf(sl.value + d * sl.step * 2.0, sl.min_value, sl.max_value)
	elif c is OptionButton:
		var o := c as OptionButton
		o.select(wrapi(o.selected + d, 0, o.item_count))
		o.item_selected.emit(o.selected)
	else:
		# D-pad left/right scrolls a focused burn-card carousel
		var stepped := false
		for car in burn_carousels:
			if c in car["btns"] or (c.get_parent() == car["root"] and c.has_meta("car_side")):
				_car_step(car, d)
				stepped = true
				break
		if not stepped:
			_move_sel(d)

var _you_died_overlay: Control
func show_death_loadout() -> void:
	back_target = "main"
	# YOU DIED overlay first (~1.8s), then the loadout screen.
	visible = true
	if _you_died_overlay == null:
		_you_died_overlay = Control.new()
		_you_died_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
		_you_died_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
		_you_died_overlay.z_index = 200
		var dim := ColorRect.new()
		dim.color = Color(0.05, 0.0, 0.0, 0.72)
		dim.set_anchors_preset(Control.PRESET_FULL_RECT)
		_you_died_overlay.add_child(dim)
		var vb := VBoxContainer.new()
		vb.set_anchors_preset(Control.PRESET_CENTER)
		vb.alignment = BoxContainer.ALIGNMENT_CENTER
		vb.add_theme_constant_override("separation", 10)
		_you_died_overlay.add_child(vb)
		var title := _make_label("YOU DIED", 92, vb)
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.add_theme_color_override("font_color", Color(0.92, 0.16, 0.1))
		var sub := _make_label("", 30, vb)
		sub.name = "YouDiedSub"
		sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		root.add_child(_you_died_overlay)
	var killer := String(game.get("death_killer_name")) if game else ""
	var sub_lbl := _you_died_overlay.find_child("YouDiedSub") as Label
	if sub_lbl:
		sub_lbl.text = ("Taken down by %s" % killer) if killer != "" else "Pick your loadout and get back in"
	_you_died_overlay.visible = true
	_you_died_overlay.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_interval(1.45)
	tw.tween_property(_you_died_overlay, "modulate:a", 0.0, 0.35)
	tw.tween_callback(func() -> void:
		_you_died_overlay.visible = false
		if bool(game.get("awaiting_respawn")):
			show_panel("loadout"))

# Top-left exit/back button label per panel. Main menu exits the
# game (same as QUIT); every other panel steps back one level via
# _go_back, so lobby leaves, pause resumes, death loadout respawns.
func _refresh_exit_btn() -> void:
	if exit_btn == null:
		return
	exit_btn.visible = true
	match current_panel:
		"main":
			exit_btn.text = "✕  EXIT"
		"lobby":
			exit_btn.text = "←  LEAVE"
		"pause":
			exit_btn.text = "←  RESUME"
		"loadout":
			if game != null and bool(game.get("awaiting_respawn")) and lo_current_cat == "" and not lo_attach_open:
				exit_btn.text = "▶  RESPAWN"
			else:
				exit_btn.text = "←  BACK"
		_:
			exit_btn.text = "←  BACK"

func _on_exit_btn_pressed() -> void:
	if current_panel == "main":
		get_tree().quit()
	else:
		_go_back()

func _go_back() -> void:
	if cal_active and current_panel == "controls":
		_cal_cancel()  # leaving mid-calibration cancels it, nothing saved
	if bool(game.get("awaiting_respawn")) and current_panel == "loadout" and lo_current_cat == "" and not lo_attach_open:
		game.finish_respawn()
	elif current_panel == "loadout" and lo_attach_open:
		_close_attachments()
	elif current_panel == "loadout" and lo_current_cat != "":
		_close_loadout_category()
	elif current_panel == "lobby":
		game.mp_leave_lobby()
		show_panel("multiplayer")
	elif current_panel in ["settings", "controls", "loadout", "multiplayer", "profile", "play", "burncards", "leaderboards"]:
		show_panel(back_target)
	elif current_panel == "pause":
		game.resume_game()

func hide_menu() -> void:
	visible = false
	if radio_player and radio_player.playing:
		radio_player.stop()

func _menu_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.85
	return m

func _menu_box(parent: Node, size: Vector3, pos: Vector3, c: Color, rot := Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = _menu_mat(c)
	mi.mesh = bm
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)

# Stage inside the SubViewport: environment, lights, camera, seat.
# The pilot model itself is (re)built per skin in _build_menu_pilot.
func _build_menu_stage() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.62, 0.72)
	env.ambient_light_energy = 0.85
	we.environment = env
	menu_viewport.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, -32, 0)
	sun.light_energy = 1.25
	sun.shadow_enabled = false  # shadow pass in SubViewport: risky on PowerVR, unneeded here
	menu_viewport.add_child(sun)
	var fill := OmniLight3D.new()
	fill.position = Vector3(-1.6, 1.5, 2.2)
	fill.light_color = Color(0.45, 0.8, 0.95)
	fill.light_energy = 0.55
	fill.omni_range = 7.0
	menu_viewport.add_child(fill)
	var cam := Camera3D.new()
	cam.position = Vector3(0.24, 0.84, 2.72)
	cam.fov = 37.0
	menu_viewport.add_child(cam)
	cam.look_at(Vector3(0.0, 0.66, 0.0), Vector3.UP)
	menu_pilot_holder = Node3D.new()
	menu_pilot_holder.rotation.y = deg_to_rad(6.0)
	menu_viewport.add_child(menu_pilot_holder)

func _build_menu_pilot(skin: int) -> void:
	menu_skin_i = skin
	for c in menu_pilot_holder.get_children():
		c.queue_free()
	var robot := skin == 2
	# seat block he sits on (grey box, like the old menu render)
	var seat := Node3D.new()
	menu_pilot_holder.add_child(seat)
	_menu_box(seat, Vector3(0.72, 0.46, 0.54) if robot else Vector3(0.80, 0.46, 0.60),
		Vector3(0, 0.23, -0.10 if robot else -0.08), Color(0.29, 0.31, 0.33))
	_menu_box(seat, Vector3(0.74, 0.022, 0.56) if robot else Vector3(0.82, 0.022, 0.62),
		Vector3(0, 0.468, -0.10 if robot else -0.08), Color(0.20, 0.22, 0.24))
	if skin == 1:  # coat tails draped over the seat sides
		for sd in [1.0, -1.0]:
			_menu_box(seat, Vector3(0.22, 0.42, 0.04), Vector3(sd * 0.24, 0.34, 0.24),
				Color(0.85, 0.58, 0.13), Vector3(deg_to_rad(8), 0, deg_to_rad(sd * -6)))
			_menu_box(seat, Vector3(0.04, 0.40, 0.34), Vector3(sd * 0.36, 0.36, 0.06),
				Color(0.79, 0.56, 0.13), Vector3(0, 0, deg_to_rad(sd * -4)))
	var pilot: Node3D = MENU_PILOT_SCENES[skin].instantiate()
	menu_pilot_holder.add_child(pilot)
	# GPU-skinned mesh is invisible (and crashes the menu) on Logan's
	# PowerVR/GLES3 phone; rigid per-bone parts render safely and the
	# procedural pose below still animates them via the skeleton.
	PilotRigid.make_rigid(pilot, false)
	var anim: AnimationPlayer = pilot.find_child("AnimationPlayer", true, false)
	if anim:
		anim.stop()
		anim.active = false
	menu_skel = pilot.find_child("Skeleton3D", true, false)
	if skin == 0 and menu_skel and menu_skel.find_bone("Head") >= 0:
		# Frontier Pilot only (Logan: Freelancer stays as-is): the
		# model's own visor sits tucked under the helmet brow in the
		# seated pose and reads as missing, so add an explicit glowing
		# wrap-around visor band proud of the face, driven by Head.
		var vattach := BoneAttachment3D.new()
		vattach.name = "FrontierVisor"
		vattach.bone_name = "Head"
		menu_skel.add_child(vattach)
		var vmat := StandardMaterial3D.new()
		vmat.albedo_color = Color(0.25, 0.75, 0.85)
		vmat.emission_enabled = true
		vmat.emission = Color(0.30, 0.85, 0.95)
		vmat.emission_energy_multiplier = 1.1
		vmat.roughness = 0.25
		# Head-local: head origin is at world y=1.67, z=0.06; the
		# visor band sits at eye height on the face front (+Z).
		var segs := [
			[Vector3(0.175, 0.040, 0.022), Vector3(0, 0.128, 0.145), 0.0],
			[Vector3(0.09, 0.038, 0.020), Vector3(-0.112, 0.126, 0.112), 38.0],
			[Vector3(0.09, 0.038, 0.020), Vector3(0.112, 0.126, 0.112), -38.0]]
		for seg in segs:
			var vmi := MeshInstance3D.new()
			var vbm := BoxMesh.new()
			vbm.size = seg[0]
			vbm.material = vmat
			vmi.mesh = vbm
			vmi.position = seg[1]
			vmi.rotation_degrees = Vector3(-8, seg[2], 0)
			vmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			vmi.extra_cull_margin = 1.0
			vattach.add_child(vmi)
	if skin == 3 and menu_skel:
		# Mercenary arms: the fur mantle swallows the upper-arm
		# triangles into the Chest part in rigid conversion, and the
		# surviving forearm part is a torn slab -- together they read
		# as disconnected grey blobs. Hide BOTH torn rigid arm parts
		# and build segmented arms like the other skins wear: fur
		# shoulder pad, tapered charcoal upper-arm armour with an
		# orange band, elbow pad, tapered forearm armour, fur cuff
		# at the wrist. (FP arms are procedural already.)
		for n in menu_skel.get_children():
			if n.name.begins_with("Rigid_UpperArm_") or n.name.begins_with("Rigid_Forearm_"):
				for c in n.get_children():
					if c is MeshInstance3D:
						(c as MeshInstance3D).visible = false
		var armour := StandardMaterial3D.new()
		armour.albedo_color = Color(0.17, 0.18, 0.20)
		armour.roughness = 0.8
		var fur := StandardMaterial3D.new()
		fur.albedo_color = Color(0.24, 0.22, 0.20)
		fur.roughness = 1.0
		var orange := StandardMaterial3D.new()
		orange.albedo_color = Color(0.85, 0.45, 0.12)
		orange.roughness = 0.85
		for side in ["L", "R"]:
			# [bone, next bone, radius shoulder-end, radius far-end]
			for seg in [["UpperArm_" + side, "Forearm_" + side, 0.058, 0.046],
					["Forearm_" + side, "Hand_" + side, 0.050, 0.040]]:
				var bi := menu_skel.find_bone(seg[0])
				var ni := menu_skel.find_bone(seg[1])
				if bi < 0 or ni < 0:
					continue
				var attach := BoneAttachment3D.new()
				attach.name = "MercArm_" + seg[0]
				attach.bone_name = seg[0]
				menu_skel.add_child(attach)
				var end: Vector3 = menu_skel.get_bone_rest(ni).origin
				var dir := end.normalized()
				var basis := Basis(Quaternion(Vector3.UP, dir))
				var seg_len := end.length()
				var add_part := func(mesh: Mesh, pos: Vector3, scl := Vector3.ONE) -> void:
					var mi := MeshInstance3D.new()
					mi.mesh = mesh
					mi.transform = Transform3D(basis.scaled(scl), pos)
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					mi.extra_cull_margin = 1.0
					attach.add_child(mi)
				# Angular tapered armour plate along the bone:
				# 4-sided prism (rotated 45 deg), not a round tube
				var sleeve := CylinderMesh.new()
				sleeve.top_radius = seg[3] * 1.25
				sleeve.bottom_radius = seg[2] * 1.25
				sleeve.height = seg_len * 1.04
				sleeve.radial_segments = 4
				sleeve.material = armour
				add_part.call(sleeve, end * 0.5, Vector3(1.15, 1.0, 0.85))
				if seg[0].begins_with("UpperArm"):
					# Angular fur shoulder pad merging into the mantle
					var pad := BoxMesh.new()
					pad.size = Vector3(0.19, 0.12, 0.19)
					pad.material = fur
					add_part.call(pad, end * 0.06, Vector3(1.0, 1.0, 1.0))
					# Orange band + elbow pad
					var band := CylinderMesh.new()
					band.top_radius = 0.066
					band.bottom_radius = 0.070
					band.height = 0.035
					band.radial_segments = 4
					band.material = orange
					add_part.call(band, end * 0.72)
					var elbow_pad := BoxMesh.new()
					elbow_pad.size = Vector3(0.11, 0.11, 0.11)
					elbow_pad.material = armour
					add_part.call(elbow_pad, end)
				else:
					# Fur cuff at the wrist, orange trim ring
					var cuff := CylinderMesh.new()
					cuff.top_radius = 0.073
					cuff.bottom_radius = 0.066
					cuff.height = 0.085
					cuff.radial_segments = 4
					cuff.material = fur
					add_part.call(cuff, end * 0.88)
					var trim := CylinderMesh.new()
					trim.top_radius = 0.068
					trim.bottom_radius = 0.068
					trim.height = 0.022
					trim.radial_segments = 4
					trim.material = orange
					add_part.call(trim, end * 0.74)
	menu_gun_r = null
	menu_gun_attach = {}
	if menu_skel:
		menu_skel.reset_bone_poses()
		# a pistol in each hand, muzzles down between the knees
		for side in ["Hand_L", "Hand_R"]:
			if menu_skel.find_bone(side) < 0:
				continue
			var attach := BoneAttachment3D.new()
			attach.name = "GunAttach_" + side
			attach.bone_name = side
			menu_skel.add_child(attach)
			menu_gun_attach[side] = attach
			var gun: Node3D = MENU_PISTOL_SCENE.instantiate()
			attach.add_child(gun)
			_add_menu_grip_fingers(gun, skin)
			if side == "Hand_R":
				menu_gun_r = gun
	_apply_menu_pose(0.0)

func _smooth01(a: float, b: float, x: float) -> float:
	var u := clampf((x - a) / (b - a), 0.0, 1.0)
	return u * u * (3.0 - 2.0 * u)

func _pose_bone(bone_name: String, deg: Vector3) -> void:
	var i := menu_skel.find_bone(bone_name)
	if i >= 0:
		var e := Vector3(deg_to_rad(deg.x), deg_to_rad(deg.y), deg_to_rad(deg.z))
		menu_skel.set_bone_pose_rotation(i,
			Quaternion(Basis.from_euler(e, EULER_ORDER_ZYX)))

# Procedural fingers wrapped around the menu pistol's grip, in gun
# local space (muzzle +Z, grip runs down -Y at z~-0.06). The pilot
# models' hands are mitten blocks with no finger bones, so without
# these the grip just pokes out beside the hand. Four fingers curl
# across the front strap with fingertips on the far side, thumb
# along the near side, palm heel behind the back strap. Mirroring
# comes free: the two guns' bases are already mirrored.
func _add_menu_grip_fingers(gun: Node3D, skin: int) -> void:
	var glove_cols := [Color(0.80, 0.42, 0.14), Color(0.20, 0.18, 0.16),
		Color(0.62, 0.66, 0.62), Color(0.30, 0.30, 0.31)]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = glove_cols[clampi(skin, 0, 3)]
	mat.roughness = 0.85
	var wrap := Node3D.new()
	wrap.name = "GripFingers"
	gun.add_child(wrap)
	var box := func(size: Vector3, pos: Vector3, rot: Vector3) -> void:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = size
		bm.material = mat
		mi.mesh = bm
		mi.position = pos
		mi.rotation_degrees = rot
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 1.0
		wrap.add_child(mi)
	# palm heel behind the back strap, merging into the hand block
	box.call(Vector3(0.062, 0.125, 0.045), Vector3(0, -0.085, -0.112), Vector3(6, 0, 0))
	# four fingers across the front strap, stacked down the grip
	for i in 4:
		var y := -0.038 - i * 0.027
		box.call(Vector3(0.064, 0.024, 0.036), Vector3(0, y, -0.020), Vector3(-4, 0, 0))
		# fingertip curling round the far side
		box.call(Vector3(0.026, 0.021, 0.052), Vector3(-0.040, y, -0.045), Vector3(0, 18, 0))
	# knuckle bridge up into the hand block so fingers connect
	box.call(Vector3(0.066, 0.045, 0.075), Vector3(0, -0.022, -0.055), Vector3(0, 0, 0))
	# thumb along the near side, angled up toward the slide
	box.call(Vector3(0.022, 0.075, 0.028), Vector3(0.038, -0.050, -0.058), Vector3(14, 0, -8))

# Seated pose, same joint angles as the old frame renderer, computed
# fresh every frame from the cycle time so it flows at refresh rate.
func _apply_menu_pose(t: float) -> void:
	if menu_skel == null:
		return
	var robot := menu_skin_i == 2
	# 0.00-0.35 idle, 0.35-0.55 slight raise, 0.55-0.70 inspect hold,
	# 0.70-0.85 lower, 0.85-1.00 idle
	var inspect := _smooth01(0.35, 0.55, t) * (1.0 - _smooth01(0.70, 0.85, t))
	var look := sin(TAU * t) * (1.0 - inspect)
	var breathe := sin(3.0 * TAU * t) * 0.8
	var wide := 48.0 if robot else 44.0
	var hips := menu_skel.find_bone("Hips")
	if hips >= 0:
		menu_skel.set_bone_pose_position(hips, menu_skel.get_bone_rest(hips).origin
			+ Vector3(0, -0.50 if robot else -0.52, 0.02 if robot else -0.05))
	# BO3 cover: leaning FORWARD over the knees, head up looking
	# at the viewer (neck/head counter the torso lean).
	_pose_bone("Hips", Vector3(10, 0, 0))
	_pose_bone("Spine", Vector3(19 + breathe * 0.4 + inspect * 2, look * 2 - inspect * 2, 0))
	_pose_bone("Chest", Vector3(17 + breathe * 0.6 + inspect * 3, look * 3 - inspect * 4, 0))
	_pose_bone("Neck", Vector3(-22 + inspect * 6, look * 6 - inspect * 6, look - inspect))
	_pose_bone("Head", Vector3(-18 + inspect * 16, look * 8 - inspect * 10, -inspect * 2))
	_pose_bone("Thigh_L", Vector3(-96 if robot else -102, wide, 0))
	_pose_bone("Shin_L", Vector3(88 if robot else 98, 0, 0))
	_pose_bone("Foot_L", Vector3(8 if robot else 4, -20 if robot else -14, 0))
	_pose_bone("Thigh_R", Vector3(-96 if robot else -102, -wide, 0))
	_pose_bone("Shin_R", Vector3(88 if robot else 98, 0, 0))
	_pose_bone("Foot_R", Vector3(8 if robot else 4, 20 if robot else 14, 0))
	# BO3 cover arms: upper arms reach forward/down so the
	# ELBOWS rest ON the knees, forearms HANG down inside the
	# knees, pistols dangling between them. Natural human pose.
	_pose_bone("UpperArm_L", Vector3(-48, -16, 52))
	_pose_bone("Forearm_L", Vector3(8, -4, -56))
	_pose_bone("Hand_L", Vector3.ZERO)
	# slight raise only, wrist stays neutral/natural
	_pose_bone("UpperArm_R", Vector3(-48 - inspect * 8, 16 - inspect * 3, -52 + inspect * 6))
	_pose_bone("Forearm_R", Vector3(8 - inspect * 24, 4, 56 - inspect * 8))
	_pose_bone("Hand_R", Vector3(inspect * -5, inspect * 4, 0))
	# Pistols held by the grip, muzzles down between the knees.
	# Align in world space from the hand bone's actual global pose:
	# the old bone-local guess left the slide diagonal across the
	# thigh with the grip floating beside the hand. Pistol local
	# axes: muzzle +Z, slide top +Y, grip centre ~(0,-0.08,-0.06).
	for side in ["Hand_L", "Hand_R"]:
		var attach: Node = menu_gun_attach.get(side)
		if attach == null or attach.get_child_count() == 0:
			continue
		var bi := menu_skel.find_bone(side)
		if bi < 0:
			continue
		var gun := attach.get_child(0) as Node3D
		var insp := inspect if side == "Hand_R" else 0.0
		var sgn := 1.0 if side == "Hand_L" else -1.0
		var hand_global: Transform3D = menu_skel.global_transform * menu_skel.get_bone_global_pose(bi)
		# BO3 cover: grip in the hand resting on the knee, pistol
		# hanging down along the INNER knee, muzzle down and
		# angled slightly inward/toward the viewer, full SIDE
		# profile visible (slide flat to camera, not edge-on).
		# Tipping forward a touch while inspecting.
		var muzzle := Vector3(sgn * -0.20, -1.0 + insp * 0.45, 0.24 + insp * 0.35).normalized()
		var z_axis := muzzle
		# Thickness axis (+X local) points at the viewer on the
		# left hand and away on the right, so the two pistols are
		# MIRRORED to match the circled-good left pistol: each
		# grip angles outward and each slide sits on the inner
		# side. (Same hint for both left the right pistol
		# backwards.) Either way a slide flat faces the camera.
		var x_hint := Vector3(sgn * 0.30, 0.05, sgn * 1.0)
		var x_axis := (x_hint - z_axis * x_hint.dot(z_axis)).normalized()
		var y_axis := z_axis.cross(x_axis).normalized()
		var basis := Basis(x_axis, y_axis, z_axis).scaled(Vector3.ONE * 1.18)
		var grip_local := Vector3(0, -0.08, -0.06)
		# Hand bone origin is the wrist; the hand mesh centre sits
		# ~5cm below it. Put the grip centre inside the palm so the
		# hand block + finger wrap actually enclose the grip
		# (previously the grip floated at the hand's top-front edge
		# and he read as not holding the guns at all).
		var grip_pos := hand_global.origin + Vector3(sgn * -0.034, -0.030, -0.002)
		var desired := Transform3D(basis, grip_pos - basis * grip_local)
		gun.transform = hand_global.affine_inverse() * desired

# Restart the pilot animation from the idle pose. Called whenever the
# character/skin changes so the new pilot never appears mid-inspection.
func _reset_menu_animation() -> void:
	menu_anim_t = 0.0
	if game == null or menu_pilot_holder == null:
		return
	var skin := clampi(int(game.settings.get("loadout_pilot", 0)), 0, 3)
	if skin != menu_skin_i:
		_build_menu_pilot(skin)
	else:
		_apply_menu_pose(0.0)

func _process(delta: float) -> void:
	_burn_carousels_tick(delta)
	if radio_player and game:
		var rv := clampf(float(game.settings.get("menu_radio_vol", 0.7)), 0.0, 1.0)
		radio_player.volume_db = linear_to_db(maxf(rv * 0.45, 0.0001))
		if visible and current_panel != "pause" and not radio_player.playing and rv > 0.0:
			radio_player.play()
	if menu_viewport:
		var show_pilot := visible and current_panel == "main"
		menu_viewport.render_target_update_mode = \
			SubViewport.UPDATE_ALWAYS if show_pilot else SubViewport.UPDATE_DISABLED
		if show_pilot and game:
			menu_anim_t = fmod(menu_anim_t + delta, MENU_CYCLE)
			_apply_menu_pose(menu_anim_t / MENU_CYCLE)
	if visible and current_panel == "controls" and pad_debug_label and game:
		pad_debug_label.text = game.pad_debug_text()
	_cal_tick()
	if not visible or awaiting_remap or cal_active:
		return
	# Left-stick navigation with initial delay + repeat
	var y: float = game.pad_move_vector().y if game else 0.0
	var dir := 0
	if y > 0.55:
		dir = 1
	elif y < -0.55:
		dir = -1
	if dir == 0:
		stick_dir = 0
		stick_t = 0.0
	elif dir != stick_dir:
		stick_dir = dir
		stick_t = 0.38
		_move_sel(dir)
	else:
		stick_t -= delta
		if stick_t <= 0.0:
			stick_t = 0.16
			_move_sel(dir)

func _input(event: InputEvent) -> void:
	if cal_active:
		if event is InputEventJoypadButton and event.pressed and not cal_wait_release:
			_cal_capture_button(event.button_index)
			get_viewport().set_input_as_handled()
		return
	if not visible:
		return
	if awaiting_remap:
		# main.gd captures the remap input; menu must not also act on it.
		# Only finish awaiting once the pad has been released and pressed
		# again (main.gd sets remap_armed), mirroring its capture rule.
		if game and game.remap_action == "":
			awaiting_remap = false
			refresh_controls()
			focusables.clear()
			_collect_focusables(panels[current_panel])
			_apply_selection()
		return
	if event is InputEventJoypadButton and event.pressed:
		match event.button_index:
			JOY_BUTTON_A:
				_activate_selected()
				get_viewport().set_input_as_handled()
			JOY_BUTTON_Y:
				if current_panel == "loadout" and not lo_attach_open:
					_open_attachments(lo_current_cat if lo_current_cat in ["primary", "secondary"] else "primary")
				get_viewport().set_input_as_handled()
			JOY_BUTTON_B:
				_go_back()
				get_viewport().set_input_as_handled()
			JOY_BUTTON_DPAD_DOWN:
				_move_sel(1)
				get_viewport().set_input_as_handled()
			JOY_BUTTON_DPAD_UP:
				_move_sel(-1)
				get_viewport().set_input_as_handled()
			JOY_BUTTON_DPAD_RIGHT:
				_adjust_selected(1)
				get_viewport().set_input_as_handled()
			JOY_BUTTON_DPAD_LEFT:
				_adjust_selected(-1)
				get_viewport().set_input_as_handled()
	elif event is InputEventJoypadMotion and event.axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
		# Stick nav is polled in _process; stop built-in ui_* focus moves
		# from also firing and double-stepping the selection.
		get_viewport().set_input_as_handled()
