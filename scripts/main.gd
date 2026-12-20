extends Node3D
# Frontier Pilot prototype: greybox map inspired by Titanfall 2 "Rise",
# low-poly boxes only, Compatibility renderer for low-end phones.

# Titanfall 2 default controller layout (Xbox-style). Triggers are axes in
# Godot, encoded as 100 + axis index.
const TRIGGER := 100
var DEFAULT_PAD_MAP := {
	"fire": TRIGGER + JOY_AXIS_TRIGGER_RIGHT,      # RT
	"ads": TRIGGER + JOY_AXIS_TRIGGER_LEFT,        # LT
	"tactical": JOY_BUTTON_LEFT_SHOULDER,          # LB = Tactical
	"ordnance": JOY_BUTTON_RIGHT_SHOULDER,         # RB = Lethal
	"jump": JOY_BUTTON_A,
	"crouch": JOY_BUTTON_B,
	"reload": JOY_BUTTON_X,
	"weapon_next": JOY_BUTTON_Y,
	"sprint": JOY_BUTTON_LEFT_STICK,
	"melee": JOY_BUTTON_RIGHT_STICK,
	"interact": JOY_BUTTON_DPAD_UP,                # call / embark Titan
	"special": JOY_BUTTON_DPAD_DOWN,  # Smart Pistol
	"anti_titan": JOY_BUTTON_DPAD_LEFT,
	"gauntlet_reset": JOY_BUTTON_DPAD_RIGHT,  # Gauntlet instant restart (only free D-pad dir)
	"scoreboard": JOY_BUTTON_BACK,
	"pause": JOY_BUTTON_START,
}
var pad_map := {}
var remap_action := ""
var remap_armed := false  # remap input only accepted after pad fully released once
# Trigger handling (rewritten after two sticking reports). The previous
# "lowest raw value seen = resting baseline" calibration was itself a latch:
# if the axis ever reported -1 (uninitialised/spurious frame at startup)
# while actually resting at 0, normalised rest became 0.5 -- above the press
# threshold and never below release, so aim/fire stuck on forever.
# Now: no baseline. Godot trigger axes are 0..1 for SDL-mapped pads; a pad
# reporting -1..1 is only believed after the axis sits below -0.5 sustained
# (0.4 s), which a spurious startup frame cannot fake. Pressed state is
# recomputed from the CURRENT polled axis value on every query (purely
# level-based, no edge latching), with hysteresis only choosing the
# threshold. A second, button path runs in parallel: if the pad also sends
# L2/R2 as (non-standard) joypad buttons, the button is correlated with the
# trigger axis that rose with it and then becomes authoritative for that
# trigger, so a stuck/stale axis value can never hold fire/ADS on.
var _trig_state := {}      # axis -> bool (last computed pressed, for hysteresis)
var _trig_neg_range := {}  # axis -> bool (axis proven to rest at -1)
var _trig_neg_time := {}   # axis -> float (sustained time below -0.5)
var _trig_btn := {}        # axis -> int (correlated L2/R2 button index, if any)
var _trig_prev := {}       # axis -> float (normalized value last frame)
var _trig_suppress := {}   # axis -> bool (fast-drop release: ignore partial hold)
var _btn_event_state := {} # button index -> bool (from InputEventJoypadButton)
var _pad_last_used_ms := -100000  # last frame any pad button/axis was active
var _pad_mode_was := false
var _trig_low_time := {}   # axis -> sustained time below release (watchdog)
var _trig_settle_time := {} # axis -> time settled in hysteresis band
var _trig_peak := {}       # axis -> highest value since press (fast-drop)
var _pad_active_device := -1  # most recently used joypad (any pad; no name gating)
var _last_btn_event := "none"
var _last_axis_event := "none"
# Logan's debug screenshots (EasySMX X05 as Xbox One Controller): rest 0.00,
# full pull 1.00, but LT sat at +0.50 while RT was pulled -- triggers return
# slowly / rest partially after a pull. With press 0.35 / release 0.20, a
# trigger settling anywhere in 0.20..0.35 after release stayed "pressed"
# forever (hysteresis), sticking ADS/fire in gameplay even though the
# Controls readout looked correct at rest. Press/release are now higher and
# closer together, plus a fast-drop release (below) so letting go always
# registers even if the trigger only returns partway.
# Half-pull fix (Logan: pull halfway + release sometimes sticks): a ~0.5
# pull sat inside the old 0.50/0.35 hysteresis band. Now press is 0.60 so a
# half pull never engages at all, release is 0.45 (narrow band), and the
# watchdogs below force-release any sustained non-rising value below the
# press threshold within ~0.08 s, plus fast-drop on any sharp fall from peak.
# Deliberate full pull (1.0) still engages instantly.
const TRIG_PRESS := 0.60
const TRIG_RELEASE := 0.45
var settings := {"touch_sens": 1.0, "pad_sens": 1.0, "invert_y": false, "fov": 82.0, "quality": 1, "aim_assist": 2, "aim_assist_on": true, "slide_release_jump": true, "flick_strafe_on": true, "speedometer_on": true, "speed_unit": 0, "alc_deadzone": 0.08, "alc_curve": 1, "alc_yaw": 300.0, "alc_pitch": 250.0, "alc_outer": 0.95, "alc_ads_mult": 0.75, "touch_look_accel": false, "gyro_mode": 0, "gyro_sens": 1.4, "gyro_invert": false, "fov_kick": 1.0, "camera_fx": 1.0, "speed_lines_on": true, "haptics_on": true, "haptics_strength": 1.0, "move_audio_vol": 0.7, "hitmarker_vol": 0.85, "wall_assist": false, "slide_assist": false, "crouch_toggle": false, "sprint_mode": 0, "timing_forgiveness": 1.0, "tech_button_on": false, "fire_on_ads": false, "gauntlet_best": 0.0, "gauntlet_runs": 0, "gauntlet_last": 0.0, "gauntlet_splits": [], "gauntlet_lb_cache": "",
	"btn_scale": 1.0, "btn_alpha": 1.0, "btn_pos": {}, "btn_scale_map": {}, "btn_alpha_map": {}, "btn_hidden": {}, "loadout_primary": 0, "loadout_secondary": 3, "loadout_lethal": 1, "loadout_tactical": 0, "loadout_special": 0, "loadout_passive": 0, "loadout_pilot": 0, "difficulty": 1, "menu_radio_vol": 0.7, "weapon_index_v": 3, "map": 0, "player_name": "Pilot", "join_ip": "", "ads_hold": false, "gamemode": 0, "mp_team_pref": -1, "player_email": "", "profile_time": 0.0, "profile_kills": 0, "profile_deaths": 0, "weapon_kills": {}, "profile_pvp_v": 1, "pad_profiles": {}, "pad_map_v": 1,
	"loadout_passive2": 0, "burn_card_armed": false, "cards_smart": 3, "cards_hmg": 2, "cards_shield": 2,
	"burn_deck": {}, "burn_slots": ["", "", ""], "burn_v": 0, "player_lb_cache": "", "burn_next_rare": false, "burn_kill_counter": 0,
	"xp": 0, "level": 1, "credits": 0, "calling_card": 0, "camo": 0, "weapon_mastery": {}, "challenge_progress": {}, "challenge_day": "",
	"fps_cap": 1, "dyn_scale_on": false, "watchdog_on": true, "announcer_on": true, "subtitles_on": true, "sound_icons_on": true,
	"touch_preset": 0, "sens_fire_mult": 0.85, "sens_ads_mult": 0.75, "sens_vert_mult": 0.8, "sens_shape": 0, "gyro_mode_v2": 0,
	"custom_health": 100, "custom_respawn": 3, "custom_score_mult": 1.0, "custom_time_mult": 1.0, "custom_tacticals": true,
	"custom_nitro": false, "everyone_tactical": -1, "mixtape_on": false, "bot_backfill": true, "telemetry_on": true,
	"gauntlet_best_v2": 0.0, "gauntlet_splits_v2": [], "gauntlet_best_v3": 0.0, "gauntlet_splits_v3": [], "achievements": {}, "ach_stats": {}, "ach_pending_sync": [], "epic_linked": false, "stats_all": {}, "blocked_peers": [], "layout_code": ""}
var state := "menu"  # menu / playing / paused
var kills := 0
var wave := 1
# --- Gamemodes: 0 Attrition (waves) / 1 TDM / 2 CTF / 3 Hardpoint ---
# SP: player = BLUE vs red bots. MP: human teams (host BLUE, joiners
# alternate), host-authoritative objectives/scores, bots off.
const GAMEMODE_NAMES := ["ATTRITION", "TEAM DEATHMATCH", "CAPTURE THE FLAG", "HARDPOINT", "BOUNTY HUNT", "AMPED HARDPOINT", "LIVE FIRE", "MARKED FOR DEATH", "FREE FOR ALL", "FRONTIER DEFENSE", "PRACTICE VS AI", "ONE LIFE"]
var mode_score := [0, 0]  # [blue, red]
var score_bar_state: Array = []
var objective_arrow_text := ""
var sound_icon_text := ""
var _sound_icon_t := 0.0
var bounty_carried := 0
var bounty_banked := [0, 0]
var livefire_round := 0
var marked_team := [-1, -1]
var epilogue_t := -1.0
var defense_wave := 0
var harvester_hp := 1000.0
var pulse_reveal_t := 0.0
var holo_node: Node3D
var holo_t := 0.0
var spawn_protect_t := 0.0
var custom_settings := {}
var _frame_times: Array = []
var _watchdog_t := 0.0
var _dyn_scale := 1.0
var telemetry: Array = []
var death_weapon := ""
var death_damage := 0.0
var death_dir := ""
var _announce_queue: Array = []
var _smart_warn_cd := {}
var bot_proxies := {}
var mode_timer := 0.0
var mode_over_t := 0.0
var mode_root: Node3D
var mode_label: Label
var mode_bases := [Vector3.ZERO, Vector3.ZERO]
var flag_nodes := [null, null]
var flag_home := [Vector3.ZERO, Vector3.ZERO]
var flag_pos := [Vector3.ZERO, Vector3.ZERO]
var flag_state := ["home", "home"]  # home / carried / dropped
var flag_carrier := ["", ""]  # "" / "player" / "bot<idx>" / "peer<id>"
var flag_return_t := [0.0, 0.0]
var hp_node: Node3D
var hp_points: Array = []
var hp_index := 0
var hp_rotate_t := 60.0
var hp_tick_t := 0.0
var _mode_rpc_t := 0.0
var _profile_save_t := 0.0
var awaiting_respawn := false  # death loadout menu open
var _mp_pending_respawn := Vector3.INF
var enemies: Array = []  # enemy pilot AI state dicts
var _enemy_shot_snd_t := 0.0
var _enemy_cull_t := 0.0
const PilotRigid = preload("res://scripts/pilot_rigid.gd")
const BurnCards = preload("res://scripts/burn_cards.gd")
const ENEMY_PILOT_SCENE := preload("res://assets/models/pilot_enemy_red_animated.glb")
const ENEMY_RIFLE_SCENE := preload("res://assets/models/weapon_assault_rifle.glb")
var needs_reset := false
# SFX: CC0 recordings (see CREDITS.md), Logan-supplied pistol samples,
# plus synthesized titan/explosion/dry/hit/kill.
const SFX := {
	"ar": preload("res://assets/audio/ar.wav"),
	"smg": preload("res://assets/audio/smg.wav"),
	"gl": preload("res://assets/audio/gl_fire.wav"),
	"pistol": preload("res://assets/audio/pistol_fire.wav"),
	"lmg": preload("res://assets/audio/lmg.wav"),
	"lmg_reload": preload("res://assets/audio/lmg_reload.wav"),
	"revolver": preload("res://assets/audio/revolver.wav"),
	"revolver_reload": preload("res://assets/audio/revolver_reload.wav"),
	"shotgun": preload("res://assets/audio/shotgun.wav"),
	"shotgun_pump": preload("res://assets/audio/shotgun_pump.wav"),
	"shotgun_shell": preload("res://assets/audio/shotgun_shell.wav"),
	"titan": preload("res://assets/audio/titan.wav"),
	"explosion": preload("res://assets/audio/explosion.wav"),
	"reload": preload("res://assets/audio/reload.wav"),
	"ar_reload": preload("res://assets/audio/ar_reload.wav"),
	"smg_mag_out": preload("res://assets/audio/smg_mag_out.wav"),
	"smg_mag_in": preload("res://assets/audio/smg_mag_in.wav"),
	"smg_rack": preload("res://assets/audio/smg_rack.wav"),
	"gl_insert": preload("res://assets/audio/gl_insert.wav"),
	"gl_charge": preload("res://assets/audio/gl_charge.wav"),
	"pistol_mag": preload("res://assets/audio/pistol_mag.wav"),
	"pistol_mag_out": preload("res://assets/audio/smg_mag_out.wav"),  # recorded mag-release, quiet
	"pistol_rack": preload("res://assets/audio/pistol_rack.wav"),
	"dry": preload("res://assets/audio/dry.wav"),
	"hit": preload("res://assets/audio/hit.wav"),
	"headshot": preload("res://assets/audio/headshot.wav"),
	"kill": preload("res://assets/audio/kill.wav"),
	"smart_lock": preload("res://assets/audio/smart_lock.wav"),
	"smart_fire": preload("res://assets/audio/smart_fire.wav"),
	"axe_throw": preload("res://assets/audio/axe_throw.wav"),
	"hmg": preload("res://assets/audio/hmg.wav"),
	"sniper": preload("res://assets/audio/sniper.wav"),
	"sniper_mag_out": preload("res://assets/audio/sniper_mag_out.wav"),
	"sniper_mag_in": preload("res://assets/audio/sniper_mag_in.wav"),
	"sniper_chamber": preload("res://assets/audio/sniper_chamber.wav"),
	"rpg_launch": preload("res://assets/audio/rpg_launch.wav"),
	"agl_fire": preload("res://assets/audio/agl_fire.wav"),
}
const SFX_DB := {"ar": -6.0, "smg": -2.0, "gl": -6.0, "pistol": -5.0, "lmg": -7.0, "lmg_reload": -5.0, "revolver": -5.0, "revolver_reload": -2.0, "shotgun": -4.0, "shotgun_pump": -4.0, "shotgun_shell": 2.0,
	"titan": -3.0, "explosion": -4.0, "reload": -10.0, "ar_reload": -2.0,
	"smg_mag_out": -2.0, "smg_mag_in": -2.0, "smg_rack": -2.0,
	"gl_insert": 2.0, "gl_charge": -4.0, "pistol_mag": -6.0, "pistol_mag_out": -9.0,
	"pistol_rack": -6.0, "dry": -8.0,
	"hit": -9.0, "headshot": -8.0, "kill": -7.0, "smart_lock": -10.0, "smart_fire": -6.0, "axe_throw": -6.0, "hmg": -2.0, "sniper": -1.0, "sniper_mag_out": -3.0, "sniper_mag_in": -3.0, "sniper_chamber": -4.0}
var _sfx_pool: Array[AudioStreamPlayer] = []
var _sfx_idx := 0
var menu_cam: Camera3D
# Maps: 0 Greybox / 1 Verticality / 2 Homestead / 3 Dev range
const MAP_NAMES := ["GREYBOX", "VERTICALITY", "HOMESTEAD", "DEV RANGE", "GAUNTLET", "ANGEL CITY", "GLITCH"]
var map_root: Node3D
var built_map := -1
var dev_mode := false
var player_spawn := Vector3(-78, 2, 0)
var player_yaw := -PI / 2.0
var enemy_spawns: Array = []
var cover_points: Array = []
var menu_angle := 0.0
var player_node: Node3D
var titan_node: Node3D
var minimap_rects: Array = []  # captured pre-merge for the HUD minimap

# --- Multiplayer (ENet host/join by IP, LAN + direct IP) ---
const MP_PORT := 24565
const MP_DISCOVERY_PORT := 24566
const MP_JOIN_TIMEOUT := 12.0
const MP_VERSION_GATE := "fp-eos-13"  # same gate as EOS build; LAN rejects other builds
const MP_CODE_ALPHABET := "0123456789ABCDEFGHJKMNPQRSTVWXYZ"
const MP_MAX_PLAYERS := 8
const PVP_DAMAGE_SCALE := 0.85  # Faster PvP TTK (Logan video 2026-12-19); NPC damage unchanged
const SMART_PVP_DAMAGE := 34.0  # Smart Pistol vs players: exactly 3 hits (host-fixed, unscaled)
# Direct-hit instant kill vs players, host-validated by weapon id:
# 2 = Grenade Launcher, 13 = RPG-7, 8 = Double-Barrel Sniper,
# 9 = Triple Action Thunder.
# Splash/blast and every other weapon take PVP_DAMAGE_SCALE.
const MP_PILOT_SCENES := [
	preload("res://assets/models/pilot_olive_animated.glb"),
	preload("res://assets/models/pilot_coat_animated.glb"),
	preload("res://assets/models/pilot_robot_animated.glb"),
	preload("res://assets/models/pilot_fur_animated.glb")]
var mp_active := false
var mp_is_host := false
var mp_started := false  # in the match (vs connecting / waiting in lobby)
var mp_in_lobby := false
var _mp_hosting := false  # LAN create in flight (bind retry)  # host created / joiner entered the pre-match lobby
var _mp_join_ip := ""
var mp_transport := ""  # "" / "lan" (ENet IP) / "eos" (online lobby)
var mp_join_code := ""  # EOS lobby join code, host + joiners
var mp_peers := {}  # peer_id -> {name, skin, weapon, hp, alive, kills, deaths, node, label, anim, anim_state, target_pos, target_yaw, seen}
var mp_status := ""
var mp_status_label: Label
var mp_feed_label: Label
var mp_feed_t := 0.0
var _mp_send_t := 0.0
var _mp_nametag_t := 0.0
var _mp_regen_sync_t := 0.0
var _mp_respawn_t := 0.0
var _mp_dead := false
var _mp_test := ""  # "host" / "join" from --mp-*-test user args
var _mp_test_t := 0.0
var _mp_test_stage := 0
var _mp_joining := false
var _mp_join_t := 0.0
var _mp_join_target := ""
var _mp_disc_listen: PacketPeerUDP
var _mp_disc_send: PacketPeerUDP
var _mp_nearby := {}
var _mp_nearby_sig := ""
var _mp_beacon_t := 0.0
# --- Gauntlet time trial ---
var gauntlet_active := false
var _gauntlet_reset_prev := false  # edge-detect R / D-pad Right reset
var gauntlet_t := 0.0
var gauntlet_started := false
var gauntlet_finished := false
var gauntlet_label: Label
var gauntlet_ghost: Node3D
var gauntlet_record: Array = []
var gauntlet_ghost_data: Array = []
var gauntlet_rec_t := 0.0
var gauntlet_checkpoint := Vector3(51.7, 2, -5.4)
var gauntlet_checkpoint_yaw := PI
var gauntlet_prev_angle := 0.0
var gauntlet_progress := 0.0
var gauntlet_results: PanelContainer
var gauntlet_results_label: Label
var gauntlet_cp_idx := 0
var gauntlet_splits_run: Array = []
var gauntlet_flash_text := ""
var gauntlet_flash_t := 0.0
var gauntlet_prev_best := 0.0
var gauntlet_new_pb := false
var gauntlet_lb_text := ""  # formatted global leaderboard / fallback
var gauntlet_raw_lb_text := ""
var gauntlet_raw_lb_busy := false
var gauntlet_lb_busy := false
# Burn cards (catalogue scripts/burn_cards.gd; deck/slots in settings)
var burn_active: String = ""       # card burning this life
var burn_pending: String = ""      # picked on death screen, burns on respawn
var burn_burned: int = 0           # burns this match (max 3)
var burn_last_death_pos: Vector3 = Vector3.ZERO
var burn_select_choices: Array = []  # Select a Burn Card wild choices
var burn_dice_effect: String = ""  # Roll the Dice current sub-effect
var player_lb_text: String = ""    # formatted pilot XP leaderboard / fallback
var player_lb_busy := false
var _burn_has_death_pos := false
var _burn_dead_flag := false
var _burn_intel_t := 0.0
var _burn_spider_t := 0.0
var _burn_dice_t := 0.0
var _burn_mines: Array = []
var _burn_satchel: Node3D = null
# TF2-style target scoring: 18 hologram targets around the
# circle loop, +2.0 s per missed target. PB / medals /
# leaderboard use the FINAL (raw + penalty) time. PB versioned
# gauntlet_best_v3 (circle, Logan 2026-12-19); v2 stays saved.
var gauntlet_targets: Array = []
var gauntlet_targets_hit := 0
var gauntlet_final_t := 0.0
var gauntlet_speed_sum := 0.0
var gauntlet_speed_max := 0.0
var gauntlet_high_t := 0.0
var gauntlet_high_kills := 0
const GAUNTLET_TARGET_TOTAL := 18
const GAUNTLET_MISS_PENALTY := 2.0
const GAUNTLET_HIGH_SPEED := 9.72
# Medals for ~327 m circle (design call, needs playtest).
const GAUNTLET_MEDALS := [34.0, 44.0, 58.0]
const GAUNTLET_TARGET_SPOTS := [
	[24.0, 49.6, 1.3], [24.0, 52.0, 1.3], [24.0, 54.4, 1.3],
	[66.0, 54.2, 2.6], [84.0, 49.8, 2.6],
	[120.0, 48.8, 4.7], [120.0, 52.0, 4.7], [120.0, 55.2, 4.7],
	[150.0, 55.0, 2.0], [172.0, 48.0, 4.3],
	[196.0, 55.2, 1.6], [210.0, 48.8, 3.4],
	[252.0, 54.2, 3.0], [272.0, 49.8, 3.0],
	[300.0, 49.6, 1.3], [300.0, 54.4, 1.3],
	[322.0, 52.0, 2.0], [345.0, 52.0, 2.6],
]
const GAUNTLET_CPS := [
	[50.0, "wall chain"], [100.0, "slant"], [140.0, "crouch kick"],
	[190.0, "slide gate"], [230.0, "wall chain 2"], [290.0, "boost pad"],
]
var _mp_rtt_ms := 0.0
var _mp_ping_t := 0.0
var _remote_noise: AudioStreamWAV

const ACTION_LABELS := {
	"fire": "Fire", "ads": "Aim / ADS", "tactical": "Tactical (LB)",
	"ordnance": "Lethal / throw — hold, release (RB)", "jump": "Jump / double jump",
	"crouch": "Crouch / slide", "reload": "Reload / use (hold: embark)",
	"weapon_next": "Switch weapon", "sprint": "Sprint", "melee": "Melee",
	"interact": "Interact", "special": "Special ability",
	"anti_titan": "Special / Anti-Titan", "scoreboard": "Scoreboard", "pause": "Pause",
	"gauntlet_reset": "Gauntlet reset",
}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("game")
	pad_map = DEFAULT_PAD_MAP.duplicate()
	_load_settings()
	settings["loadout_special"] = clampi(int(settings.get("loadout_special", 0)), 0, 2)  # 0 Smart Pistol, 1 M2 HMG, 2 shield (legacy Boost/Phase -> 0)
	settings["loadout_passive"] = clampi(int(settings.get("loadout_passive", 0)), 0, 3)  # 3 = Booster Pack
	_build_environment()
	map_root = Node3D.new()
	map_root.name = "MapRoot"
	add_child(map_root)
	_build_map()
	_spawn_dummies()
	var player := CharacterBody3D.new()
	player.name = "Player"
	player.set_script(load("res://scripts/player.gd"))
	player.position = player_spawn
	player.rotation.y = player_yaw
	player.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(player)
	player_node = player
	# Titans disabled for now (Logan): titan.gd/assets kept in the
	# project, but no Titan is spawned/called/embarked in gameplay.
	titan_node = null
	var hud := CanvasLayer.new()
	hud.name = "HUD"
	hud.set_script(load("res://scripts/hud.gd"))
	hud.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(hud)
	menu_cam = Camera3D.new()
	menu_cam.fov = 60.0
	add_child(menu_cam)
	menu_cam.current = true
	var menu := CanvasLayer.new()
	menu.name = "Menu"
	menu.set_script(load("res://scripts/menu.gd"))
	add_child(menu)
	for i in 12:
		var ap := AudioStreamPlayer.new()
		ap.bus = "Master"
		add_child(ap)
		_sfx_pool.append(ap)
	_build_mp_overlay()
	multiplayer.peer_connected.connect(_mp_peer_connected)
	multiplayer.peer_disconnected.connect(_mp_peer_disconnected)
	multiplayer.connected_to_server.connect(_mp_connected_to_server)
	multiplayer.connection_failed.connect(_mp_connection_failed)
	multiplayer.server_disconnected.connect(_mp_server_disconnected)
	EosService.status_changed.connect(mp_set_status)
	EosService.lobby_lost.connect(_mp_eos_lobby_lost)
	apply_settings()
	get_tree().paused = true
	for a in OS.get_cmdline_user_args():
		if a == "--mp-host-test":
			_mp_test = "host"
		elif a == "--mp-join-test":
			_mp_test = "join"
	if _mp_test != "":
		_mp_test_t = 0.5
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _physics_process(delta: float) -> void:
	if _mp_test != "":
		_mp_test_tick(delta)
	_mp_join_tick(delta)
	if mp_active:
		_mp_tick(delta)
	if state == "playing":
		settings["profile_time"] = float(settings.get("profile_time", 0.0)) + delta
		_profile_save_t -= delta
		if _profile_save_t <= 0.0:
			_profile_save_t = 15.0
			save_settings()
		_mode_tick(delta)
		if gauntlet_active:
			_gauntlet_tick(delta)
		if player_node and player_node.position.y < -20.0:
			player_node.teleport_to(gauntlet_checkpoint if gauntlet_active else player_spawn)
			get_tree().call_group("hud", "show_oob")
		_oob_check()
		pulse_reveal_t = maxf(pulse_reveal_t - delta, 0.0)
		_burn_tick(delta)
		spawn_protect_t = maxf(spawn_protect_t - delta, 0.0)
		_sound_icon_t -= delta
		if _sound_icon_t <= 0.0: sound_icon_text = ""
		if holo_node and is_instance_valid(holo_node):
			holo_t -= delta; holo_node.position += -holo_node.transform.basis.z * delta * 7.0
			if holo_t <= 0.0: holo_node.queue_free(); holo_node = null
		if (not mp_active or (mp_is_host and bool(settings.get("bot_backfill", true)))) and not gauntlet_active and (dev_mode or int(settings.get("difficulty", 1)) < 3):
			_update_enemies(delta)
			if mp_active and mp_is_host: _replicate_bots(delta)
			# Distance-cull enemy visuals/animation (body + AI keep
			# running; only the ~20 rigid parts per pilot stop
			# drawing beyond fog range).
			_enemy_cull_t -= delta
			if _enemy_cull_t <= 0.0 and player_node:
				_enemy_cull_t = 0.5
				for e in enemies:
					var d: Node3D = e["body"]
					var near: bool = d.global_position.distance_to(player_node.global_position) < 90.0
					(e["visual"] as Node3D).visible = near and not bool(e["dead"])
					if e["anim"]:
						(e["anim"] as AnimationPlayer).active = near

func _process(delta: float) -> void:
	if state == "playing" and delta > 0.0:
		_frame_times.append(delta)
		if _frame_times.size() > 180: _frame_times.pop_front()
		_watchdog_t -= delta
		if _watchdog_t <= 0.0:
			_watchdog_t = 2.0
			var sorted := _frame_times.duplicate(); sorted.sort()
			var p95: float = sorted[int(sorted.size() * 0.95)] if sorted.size() > 20 else 0.016
			if bool(settings.get("watchdog_on", true)) and p95 > 0.022 and int(settings.get("quality", 1)) > 0:
				settings["quality"] = int(settings["quality"]) - 1; apply_settings(); announce("Performance adjusted")
			if bool(settings.get("dyn_scale_on", false)):
				_dyn_scale = clampf(_dyn_scale + (0.05 if p95 < 0.015 else -0.08), 0.55, 1.0)
				get_viewport().scaling_3d_scale = 0.75 * _dyn_scale  # sharpness only; screen/aspect/HUD unchanged
	for i in range(smoke_zones.size() - 1, -1, -1):
		smoke_zones[i]["t"] = float(smoke_zones[i]["t"]) - delta
		if float(smoke_zones[i]["t"]) <= 0.0:
			smoke_zones.remove_at(i)
	_update_triggers(delta)
	if remap_action != "" and not remap_armed and _pad_fully_released():
		remap_armed = true
	if state == "menu":
		_clear_match_hud()
	if state == "menu" and menu_cam:
		menu_angle += delta * 0.045
		menu_cam.position = Vector3(cos(menu_angle) * 58.0, 30.0, sin(menu_angle) * 58.0)
		menu_cam.look_at(Vector3(0, 4, 0), Vector3.UP)

func start_game(dev := false) -> void:
	dev_mode = dev
	var want_map := 3 if dev else (clampi(int(settings.get("map", 0)), 0, 6))
	if want_map == 3 and not dev:
		want_map = 0
	gauntlet_active = want_map == 4 and not mp_active
	if want_map != built_map:
		_build_map()
		needs_reset = true
	if needs_reset:
		_reset_run()
	elif player_node:
		player_node.apply_loadout()  # start with picked primary + secondary
	needs_reset = false
	_set_enemies_visible((not mp_active or bool(settings.get("bot_backfill", true))) and not gauntlet_active and (dev_mode or int(settings.get("difficulty", 1)) < 3))
	if gauntlet_active:
		_gauntlet_reset()
	_setup_gamemode()
	burn_match_start()  # reset burn cap; burn pre-picked card (off in Gauntlet)
	state = "playing"
	clear_input_state()
	get_tree().paused = false
	get_tree().call_group("menu", "hide_menu")
	if player_node and player_node.cam:
		player_node.cam.current = true
	if not DisplayServer.is_touchscreen_available():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func resume_game() -> void:
	state = "playing"
	clear_input_state()
	if not mp_active:
		get_tree().paused = false
	get_tree().call_group("menu", "hide_menu")
	if not DisplayServer.is_touchscreen_available():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func pause_game() -> void:
	if state != "playing":
		return
	state = "paused"
	clear_input_state()
	if not mp_active:
		get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().call_group("menu", "show_panel", "pause")

# Hide every main-owned match overlay (mode score/timer bar, MP
# status/feed, Gauntlet label/results). Called on quit and enforced
# every frame in the menu, so no exit path can leak match stats
# over the main menu (Logan screenshot 2026-12-19).
func _clear_match_hud() -> void:
	if mode_label:
		mode_label.text = ""
		mode_label.visible = false
	if mp_feed_label:
		mp_feed_label.text = ""
		mp_feed_label.visible = false
	mp_feed_t = 0.0
	if mp_status_label:
		mp_status_label.visible = false
	if gauntlet_label:
		gauntlet_label.text = ""
	if gauntlet_results:
		gauntlet_results.visible = false
	score_bar_state = []
	objective_arrow_text = ""
	sound_icon_text = ""

func quit_to_menu() -> void:
	awaiting_respawn = false
	burn_reset_match()
	_mp_pending_respawn = Vector3.INF
	save_settings()  # persist profile time/stats
	if mp_active:
		mp_disconnect()
	dev_mode = false
	gauntlet_active = false
	state = "menu"
	_clear_match_hud()
	clear_input_state()
	needs_reset = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	menu_cam.current = true
	get_tree().call_group("menu", "show_panel", "main")

func _reset_run() -> void:
	kills = 0
	wave = 1
	for i in enemies.size():
		if i < enemy_spawns.size():
			enemies[i]["dev_pos"] = enemy_spawns[i]
		_respawn_enemy(enemies[i], true)
	if player_node:
		player_node.teleport_to(player_spawn)
		player_node.yaw = player_yaw
		player_node.pitch = 0.0
		player_node.embarked = false
		player_node.visible = true
		for i in player_node.weapons.size():
			player_node.ammo[i] = player_node._mag_cap(i)
			player_node.reserve[i] = player_node.weapons[i]["reserve"]
		player_node.apply_loadout()
	if titan_node:
		# Back to absent: Titan only returns when the pilot calls it.
		titan_node.position = Vector3(-72, 1, 14)
		titan_node.velocity = Vector3.ZERO
		titan_node.embarked = false
		titan_node.dropping = false
		titan_node._set_deployed(false)

func apply_settings() -> void:
	# Logan's standing rule: the screen never changes size/aspect/render
	# resolution for any reason. Quality must NOT touch scaling_3d_scale
	# (fixed at project.godot 0.75); it only changes shadow distance.
	var q := clampi(int(settings["quality"]), 0, 2)
	if _sun:
		# Shadow map is the priciest pass on low-end GPUs: shorter
		# shadow distance on Low/Balanced, full on High.
		_sun.directional_shadow_max_distance = [55.0, 85.0, 120.0][q]
		_sun.shadow_enabled = true
	Engine.max_fps = [30, 60, 90, 120][clampi(int(settings.get("fps_cap", 1)), 0, 3)]
	if not bool(settings.get("dyn_scale_on", false)):
		get_viewport().scaling_3d_scale = 0.75; _dyn_scale = 1.0
	get_tree().call_group("hud", "apply_button_settings")

# Touch-button position edit mode (from Settings): menu hides, HUD
# buttons become draggable over the paused game; Done returns.
func show_menu_map(map_id: int) -> void:
	if state != "menu" or (mp_active and not mp_in_lobby):
		return
	settings["map"] = clampi(map_id, 0, 6)
	dev_mode = false
	if built_map != int(settings["map"]):
		_build_map()
		needs_reset = true

func _set_enemies_visible(v: bool) -> void:
	for e in enemies:
		var d: Node3D = e["body"]
		d.visible = v
		d.set_physics_process(v)
		# Hidden NPCs must not block bullets / smart locks in MP.
		d.collision_layer = 1 if v else 0
		d.collision_mask = 1 if v else 0

func edit_touch_buttons() -> void:
	get_tree().call_group("menu", "hide_menu")
	get_tree().call_group("hud", "begin_button_edit")

func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load("user://settings.cfg") == OK:
		for k in pad_map.keys():
			pad_map[k] = int(cfg.get_value("pad", k, pad_map[k]))
		for k in settings.keys():
			settings[k] = cfg.get_value("settings", k, settings[k])
		# Pad map validation: old/corrupt/duplicated remaps (e.g. axis
		# capture binding a stick axis to an action, or two actions on one
		# code leaving no shoot button) reset to sane defaults.
		if not _pad_map_valid():
			pad_map = DEFAULT_PAD_MAP.duplicate()
		settings["pad_map_v"] = 1
		# Weapon index migration v1: Triad (12) and EPG-1 (17) removed,
		# later weapons shifted down. Old saves pointing at removed guns
		# fall back to AR / Pistol; shifted picks keep the same gun.
		if int(cfg.get_value("settings", "weapon_index_v", 0)) < 1:
			var prim_map := {12: 0, 13: 12, 18: 16}
			var sec_map := {14: 13, 15: 14, 16: 15, 17: 3}
			settings["loadout_primary"] = prim_map.get(int(settings["loadout_primary"]), int(settings["loadout_primary"]))
			settings["loadout_secondary"] = sec_map.get(int(settings["loadout_secondary"]), int(settings["loadout_secondary"]))
			for prefix in ["sight_", "supp_", "mag_"]:
				for old_i in [13, 14, 15, 16, 18]:
					if cfg.has_section_key("settings", prefix + str(old_i)):
						var new_i: int = {13: 12, 14: 13, 15: 14, 16: 15, 18: 16}[old_i]
						settings[prefix + str(new_i)] = cfg.get_value("settings", prefix + str(old_i))
		# Migration v2: Charge Rifle (13), RPG-7 (14) and Auto GL
		# (15) moved from second slot to PRIMARY. A save carrying one
		# in the second slot keeps that gun as its primary and gets
		# the Pistol as secondary.
		if int(cfg.get_value("settings", "weapon_index_v", 0)) < 2:
			if int(settings["loadout_secondary"]) in [13, 14, 15]:
				settings["loadout_primary"] = int(settings["loadout_secondary"])
				settings["loadout_secondary"] = 3
		# Migration v3: Charge Rifle removed completely (Logan).
		# RPG 14->13, Auto GL 15->14, DMR 16->15; Charge (13) -> AR.
		if int(cfg.get_value("settings", "weapon_index_v", 0)) < 3:
			var v3 := {13: 0, 14: 13, 15: 14, 16: 15}
			settings["loadout_primary"] = v3.get(int(settings["loadout_primary"]), int(settings["loadout_primary"]))
			settings["loadout_secondary"] = v3.get(int(settings["loadout_secondary"]), int(settings["loadout_secondary"]))
			for prefix in ["sight_", "supp_", "mag_", "mod_"]:
				for old_i in [14, 15, 16]:
					if cfg.has_section_key("settings", prefix + str(old_i)):
						settings[prefix + str(old_i - 1)] = cfg.get_value("settings", prefix + str(old_i))
			var wk3: Dictionary = settings.get("weapon_kills", {})
			var wk_new := {}
			for k in wk3.keys():
				if str(k) == "13": continue
				wk_new[str(int(k) - 1) if str(k).is_valid_int() and int(k) > 13 else str(k)] = wk3[k]
			settings["weapon_kills"] = wk_new
		settings["weapon_index_v"] = 3
		# Profile migration: kills/deaths/KDR (and kills with
		# weapon) count actual multiplayer players only, not NPC
		# bots (Logan). Old totals mixed bot stats in and can't be
		# separated, so reset them once; time played is kept.
		if int(cfg.get_value("settings", "profile_pvp_v", 0)) < 1:
			settings["profile_kills"] = 0
			settings["profile_deaths"] = 0
			settings["weapon_kills"] = {}
		settings["profile_pvp_v"] = 1
	_burn_migrate()
	ach_check_all(true)

func _save_all() -> void:
	var cfg := ConfigFile.new()
	cfg.load("user://settings.cfg")
	for k in pad_map.keys():
		cfg.set_value("pad", k, pad_map[k])
	for k in settings.keys():
		cfg.set_value("settings", k, settings[k])
	cfg.save("user://settings.cfg")

func save_pad_map() -> void:
	_save_all()

func save_settings() -> void:
	_save_all()

func reset_pad_map() -> void:
	pad_map = DEFAULT_PAD_MAP.duplicate()
	# Also drop any calibrated profile for the connected pad, so
	# RESET CONTROLLER TO DEFAULTS truly returns to standard mapping.
	var profiles: Dictionary = settings.get("pad_profiles", {})
	var pads := Input.get_connected_joypads()
	if not pads.is_empty():
		profiles.erase(Input.get_joy_guid(pads[0]))
		profiles.erase("name:" + Input.get_joy_name(pads[0]))
	settings["pad_profiles"] = profiles
	_save_all()

func _pad_map_valid() -> bool:
	var seen := {}
	for action in DEFAULT_PAD_MAP.keys():
		if not pad_map.has(action):
			return false
		var code := int(pad_map[action])
		var ok := (code >= 0 and code <= 31) or (code >= TRIGGER + 4 and code <= TRIGGER + 9)
		if not ok or seen.has(code):
			return false
		seen[code] = action
	return true

# --- Calibrated per-device profiles (nonstandard pads, e.g. Raptor 8) ---
# profile = {"name": String,
#   "axes": {move_x/move_y/look_x/look_y: [axis, sign, rest]},
#   "actions": {action: ["b", button] or ["a", axis, dir, rest]}}
func active_pad_profile() -> Dictionary:
	var pads := Input.get_connected_joypads()
	if pads.is_empty():
		return {}
	var profiles: Dictionary = settings.get("pad_profiles", {})
	var dev := pad_device_id()
	if profiles.has(Input.get_joy_guid(dev)):
		return profiles[Input.get_joy_guid(dev)]
	if profiles.has("name:" + Input.get_joy_name(dev)):
		return profiles["name:" + Input.get_joy_name(dev)]
	return {}

func save_pad_profile(profile: Dictionary) -> void:
	var pads := Input.get_connected_joypads()
	if pads.is_empty():
		return
	var dev := pad_device_id()
	var profiles: Dictionary = settings.get("pad_profiles", {})
	profiles[Input.get_joy_guid(dev)] = profile
	profiles["name:" + Input.get_joy_name(dev)] = profile
	settings["pad_profiles"] = profiles
	_save_all()

func _profile_axis_value(spec: Array) -> float:
	var raw := Input.get_joy_axis(pad_device_id(), int(spec[0]))
	return clampf(float(spec[1]) * (raw - float(spec[2])), -1.0, 1.0)

func pad_action_display(action: String) -> String:
	var prof := active_pad_profile()
	var acts: Dictionary = prof.get("actions", {})
	if acts.has(action):
		var spec: Array = acts[action]
		if String(spec[0]) == "b":
			return "Button %d (calibrated)" % int(spec[1])
		return "Axis %d %s (calibrated)" % [int(spec[1]), "+" if float(spec[2]) > 0.0 else "-"]
	return pad_button_name(int(pad_map.get(action, 0)))

func pad_device_id() -> int:
	var pads := Input.get_connected_joypads()
	if _pad_active_device in pads:
		return _pad_active_device
	return pads[0] if pads.size() > 0 else 0

# Controller mode: pad connected AND used in the last 6 s. While in pad
# mode, on-screen FIRE/ADS are ignored entirely -- Logan holds the phone
# with the pad, and palm/finger contact on the huge FIRE button (hold, not
# toggle) re-latched touch fire AFTER the clear-on-trigger-edge, with no
# further RT edge to clear it. That is why FIRE kept sticking while ADS
# (toggle, smaller buttons) mostly cleared.
func pad_mode() -> bool:
	return not Input.get_connected_joypads().is_empty() \
		and Time.get_ticks_msec() - _pad_last_used_ms < 6000

func _normalized_trigger(axis: int) -> float:
	var raw := Input.get_joy_axis(pad_device_id(), axis)
	if bool(_trig_neg_range.get(axis, false)):
		return clampf((raw + 1.0) * 0.5, 0.0, 1.0)
	return clampf(raw, 0.0, 1.0)

# Pure level test from the current polled value. Release ALWAYS clears:
# below TRIG_RELEASE the result is false no matter what happened before.
func _trigger_pressed(axis: int) -> bool:
	var v := _normalized_trigger(axis)
	if _trig_btn.has(axis):
		# Button path must ALSO see the axis up: correlation only happened
		# while the axis was pulled, so a stale/missed button release can
		# never hold the trigger on once the axis returns.
		var b: int = int(_trig_btn[axis])
		var btn := Input.is_joy_button_pressed(pad_device_id(), b) \
			or bool(_btn_event_state.get(b, false))
		var btn_now := btn and v >= TRIG_RELEASE \
			and not bool(_trig_suppress.get(axis, false))
		_trig_state[axis] = btn_now
		return btn_now
	if bool(_trig_suppress.get(axis, false)):
		# Fast-drop release latched off: stays off until the trigger either
		# returns near rest (re-arm) or is pulled decisively again.
		if v < TRIG_RELEASE or v > TRIG_PRESS + 0.10:
			_trig_suppress[axis] = false
		else:
			_trig_state[axis] = false
			return false
	var was := bool(_trig_state.get(axis, false))
	var now := v > TRIG_PRESS or (was and v >= TRIG_RELEASE)
	_trig_state[axis] = now
	return now

func _update_triggers(delta: float) -> void:
	# Track pad activity for controller mode.
	for dev in Input.get_connected_joypads():
		var active := false
		for b in range(32):
			if Input.is_joy_button_pressed(dev, b):
				active = true
				break
		if not active:
			for a in range(10):
				if absf(Input.get_joy_axis(dev, a)) > 0.30:
					active = true
					break
		if active:
			_pad_active_device = dev
			_pad_last_used_ms = Time.get_ticks_msec()
	var pm := pad_mode()
	if pm and not _pad_mode_was:
		get_tree().call_group("hud", "clear_touch_key", "fire")
		get_tree().call_group("hud", "clear_touch_key", "ads")
	_pad_mode_was = pm
	for b in _btn_event_state.keys():
		if bool(_btn_event_state[b]) \
				and not Input.is_joy_button_pressed(pad_device_id(), int(b)):
			_btn_event_state[b] = false
	for axis in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]:
		var raw := Input.get_joy_axis(pad_device_id(), axis)
		if raw < -0.5 and not bool(_trig_neg_range.get(axis, false)):
			var t: float = float(_trig_neg_time.get(axis, 0.0)) + delta
			_trig_neg_time[axis] = t
			if t > 0.4:
				_trig_neg_range[axis] = true
		else:
			_trig_neg_time[axis] = 0.0
		var v := _normalized_trigger(axis)
		var prev_v := float(_trig_prev.get(axis, v))
		var was_pressed := bool(_trig_state.get(axis, false))
		# Track peak since press for cumulative fast-drop detection.
		if was_pressed:
			_trig_peak[axis] = maxf(float(_trig_peak.get(axis, v)), v)
		else:
			_trig_peak[axis] = v
		var peak := float(_trig_peak.get(axis, v))
		# Fast-drop release: any sharp fall, or a cumulative fall from peak,
		# = finger let go, even if it settles partway (~0.5 half-pull).
		# Suppress the partial hold so ADS/fire exit immediately; re-arm
		# needs near-rest or a decisive re-pull past press+0.10.
		if was_pressed and v < 0.75 and (prev_v - v > 0.08 or peak - v > 0.15):
			_trig_suppress[axis] = true
		_trig_prev[axis] = v
		# Keep hysteresis state fresh even outside gameplay; the value is
		# recomputed from the live axis, never latched.
		var now_pressed := _trigger_pressed(axis)
		if pm and was_pressed != now_pressed:
			# Controller press AND release both clear the matching touch
			# state: touch ADS is a TOGGLE or'd into gameplay ADS, and the
			# big on-screen ADS/FIRE buttons can be palm-tapped while using
			# a pad. Without this, LT release left touch-ADS holding aim on
			# forever -- the downstream latch behind the sticking reports.
			var key := "ads" if axis == JOY_AXIS_TRIGGER_LEFT else "fire"
			get_tree().call_group("hud", "clear_touch_key", key)
		# Watchdogs (run every frame, not just on edges):
		var wkey := "ads" if axis == JOY_AXIS_TRIGGER_LEFT else "fire"
		if v < TRIG_RELEASE:
			_trig_settle_time[axis] = 0.0
			var lt: float = float(_trig_low_time.get(axis, 0.0)) + delta
			_trig_low_time[axis] = lt
			if lt > 0.10:
				# Trigger physically released: nothing may hold fire/ADS.
				# Only in pad mode -- with no controller in use this watchdog
				# was clearing touch ADS/fire every frame, so the on-screen
				# ADS toggle could never engage at all.
				_trig_state[axis] = false
				if pm:
					get_tree().call_group("hud", "clear_touch_key", wkey)
		elif v < TRIG_PRESS and was_pressed and v <= prev_v + 0.005:
			# Below press threshold and not rising (e.g. half-pull released
			# and settling ~0.5): not a deliberate hold. Force off fast.
			_trig_low_time[axis] = 0.0
			var st: float = float(_trig_settle_time.get(axis, 0.0)) + delta
			_trig_settle_time[axis] = st
			if st > 0.08:
				_trig_suppress[axis] = true
				_trig_state[axis] = false
				if pm:
					get_tree().call_group("hud", "clear_touch_key", wkey)
		else:
			_trig_low_time[axis] = 0.0
			_trig_settle_time[axis] = 0.0

# Correlate a non-standard button (pad sending L2/R2 as buttons) with the
# trigger axis that is currently pulled, so the button path can take over.
func _correlate_trigger_button(button_index: int) -> void:
	if button_index in _trig_btn.values():
		return
	var lt := _normalized_trigger(JOY_AXIS_TRIGGER_LEFT)
	var rt := _normalized_trigger(JOY_AXIS_TRIGGER_RIGHT)
	if lt > TRIG_PRESS and lt >= rt and not _trig_btn.has(JOY_AXIS_TRIGGER_LEFT):
		_trig_btn[JOY_AXIS_TRIGGER_LEFT] = button_index
	elif rt > TRIG_PRESS and not _trig_btn.has(JOY_AXIS_TRIGGER_RIGHT):
		_trig_btn[JOY_AXIS_TRIGGER_RIGHT] = button_index

func pad_debug_text() -> String:
	var dev := pad_device_id()
	var pads := Input.get_connected_joypads()
	var lines: Array[String] = []
	if pads.is_empty():
		lines.append("PAD DEBUG: no controller connected")
	else:
		for d in pads:
			lines.append("PAD DEBUG: %s  device %d%s" % [Input.get_joy_name(d), d, "  (active)" if d == dev else ""])
		lines.append("GUID %s" % Input.get_joy_guid(dev))
	var axis_names := ["LX0", "LY1", "RX2", "RY3", "LT4", "RT5", "ax6", "ax7", "ax8", "ax9"]
	var parts: Array[String] = []
	for a in range(10):
		parts.append("%s %+.2f" % [axis_names[a], Input.get_joy_axis(dev, a)])
	lines.append("Axes: " + "  ".join(parts))
	lines.append("LT norm %.2f pressed %s neg-range %s btn %s" % [
		_normalized_trigger(JOY_AXIS_TRIGGER_LEFT),
		str(_trigger_pressed(JOY_AXIS_TRIGGER_LEFT)),
		str(bool(_trig_neg_range.get(JOY_AXIS_TRIGGER_LEFT, false))),
		str(_trig_btn.get(JOY_AXIS_TRIGGER_LEFT, "-"))])
	lines.append("RT norm %.2f pressed %s neg-range %s btn %s" % [
		_normalized_trigger(JOY_AXIS_TRIGGER_RIGHT),
		str(_trigger_pressed(JOY_AXIS_TRIGGER_RIGHT)),
		str(bool(_trig_neg_range.get(JOY_AXIS_TRIGGER_RIGHT, false))),
		str(_trig_btn.get(JOY_AXIS_TRIGGER_RIGHT, "-"))])
	var pressed: Array[String] = []
	for b in range(32):
		if Input.is_joy_button_pressed(dev, b) or bool(_btn_event_state.get(b, false)):
			pressed.append(str(b))
	lines.append("Buttons down: " + (", ".join(pressed) if not pressed.is_empty() else "none"))
	var hud := get_tree().get_first_node_in_group("hud")
	if hud:
		lines.append("Touch state: ads %s fire %s sprint %s" % [
			str(bool(hud.touch_state.get("ads", false))),
			str(bool(hud.touch_state.get("fire", false))),
			str(bool(hud.touch_state.get("sprint", false)))])
	lines.append("Mouse: L %s R %s mode %d" % [
		str(Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)),
		str(Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)),
		Input.mouse_mode])
	lines.append("Calibrated profile: %s" % ("YES (" + String(active_pad_profile().get("name", "?")) + ")" if not active_pad_profile().is_empty() else "none - defaults"))
	lines.append("Pad mode (touch FIRE/ADS ignored): %s" % str(pad_mode()))
	lines.append("Last button event: %s" % _last_btn_event)
	lines.append("Last trigger axis event: %s" % _last_axis_event)
	lines.append("Screenshot this while holding the button that does not work.")
	return "\n".join(lines)

func _pad_fully_released() -> bool:
	for b in range(32):
		if Input.is_joy_button_pressed(pad_device_id(), b):
			return false
	return _normalized_trigger(JOY_AXIS_TRIGGER_LEFT) < TRIG_RELEASE \
		and _normalized_trigger(JOY_AXIS_TRIGGER_RIGHT) < TRIG_RELEASE

# Drop every latched held-state (triggers, touch buttons/toggles, edge flags)
# so nothing can stick across menu/pause transitions or a missed release.
func clear_input_state() -> void:
	for axis in _trig_state.keys():
		_trig_state[axis] = false
		_trig_suppress[axis] = false
		_trig_peak[axis] = 0.0
		_trig_settle_time[axis] = 0.0
		_trig_low_time[axis] = 0.0
	for b in _btn_event_state.keys():
		_btn_event_state[b] = false
	get_tree().call_group("hud", "clear_touch_state")
	if player_node:
		player_node.prev_fire = false
		player_node.prev_jump = false
		player_node.prev_crouch = false
		player_node.slide_recent = 0.0
		player_node.sliding = 0.0
		player_node.slide_cooldown = 0.0
		player_node.slide_boost_timer = 0.0
		player_node.slide_input_consumed = false
		player_node.slide_hop_armed = false
		player_node.crouch_held = false
		player_node.ads = false
		player_node.interact_hold = 0.0

func pad_pressed(action: String) -> bool:
	var prof := active_pad_profile()
	var acts: Dictionary = prof.get("actions", {})
	if acts.has(action):
		var spec: Array = acts[action]
		if String(spec[0]) == "b":
			return Input.is_joy_button_pressed(pad_device_id(), int(spec[1])) \
				or bool(_btn_event_state.get(int(spec[1]), false))
		var raw := Input.get_joy_axis(pad_device_id(), int(spec[1]))
		return float(spec[2]) * (raw - float(spec[3])) > 0.5
	if not pad_map.has(action):
		return false
	var code: int = int(pad_map[action])
	var dev := pad_device_id()
	if code >= TRIGGER:
		var axis := code - TRIGGER
		if axis in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]:
			if _trigger_pressed(axis):
				return true
			# Button-only trigger fallback (some pads send LT/RT as
			# buttons 6/7 with no axis): only when that button is not
			# assigned to another action, so Start/LS-click defaults
			# on standard pads (EasySMX) are never double-read.
			var fb := 6 if axis == JOY_AXIS_TRIGGER_LEFT else 7
			if fb not in pad_map.values():
				return Input.is_joy_button_pressed(dev, fb) or bool(_btn_event_state.get(fb, false))
			return false
		# Remapped to a non-trigger axis (hat/stick variant): threshold it.
		return absf(Input.get_joy_axis(dev, axis)) > 0.6
	if Input.is_joy_button_pressed(dev, code) or bool(_btn_event_state.get(code, false)):
		return true
	# D-pad-as-hat-axes fallback (axes 6/7 on some Android pads).
	if code == JOY_BUTTON_DPAD_LEFT and Input.get_joy_axis(dev, 6) < -0.6:
		return true
	if code == JOY_BUTTON_DPAD_RIGHT and Input.get_joy_axis(dev, 6) > 0.6:
		return true
	if code == JOY_BUTTON_DPAD_UP and Input.get_joy_axis(dev, 7) < -0.6:
		return true
	if code == JOY_BUTTON_DPAD_DOWN and Input.get_joy_axis(dev, 7) > 0.6:
		return true
	return false

func pad_button_name(code: int) -> String:
	if code >= TRIGGER:
		if code - TRIGGER == JOY_AXIS_TRIGGER_LEFT:
			return "LT"
		if code - TRIGGER == JOY_AXIS_TRIGGER_RIGHT:
			return "RT"
		return "Axis %d" % (code - TRIGGER)
	var names := {
		JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y",
		JOY_BUTTON_BACK: "Back", JOY_BUTTON_START: "Start",
		JOY_BUTTON_LEFT_STICK: "LS click", JOY_BUTTON_RIGHT_STICK: "RS click",
		JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB",
		JOY_BUTTON_DPAD_UP: "D-pad Up", JOY_BUTTON_DPAD_DOWN: "D-pad Down",
		JOY_BUTTON_DPAD_LEFT: "D-pad Left", JOY_BUTTON_DPAD_RIGHT: "D-pad Right",
	}
	return names.get(code, "Button %d" % code)

func action_label(action: String) -> String:
	return ACTION_LABELS.get(action, action)

# Analog sticks: radial deadzone + response curve (finer aim near center)
func _curve(v: Vector2, deadzone: float, exponent: float, outer := 1.0) -> Vector2:
	var len := v.length()
	if len < deadzone:
		return Vector2.ZERO
	var scaled := clampf((len - deadzone) / maxf(outer - deadzone, 0.01), 0.0, 1.0)
	return v.normalized() * pow(scaled, exponent)

func pad_move_vector() -> Vector2:
	var axes: Dictionary = active_pad_profile().get("axes", {})
	if axes.has("move_x") and axes.has("move_y"):
		return _curve(Vector2(_profile_axis_value(axes["move_x"]),
			_profile_axis_value(axes["move_y"])), 0.12, 1.15, 0.92)
	return _curve(Vector2(Input.get_joy_axis(pad_device_id(), JOY_AXIS_LEFT_X),
		Input.get_joy_axis(pad_device_id(), JOY_AXIS_LEFT_Y)), 0.12, 1.15, 0.92)

func pad_look_vector() -> Vector2:
	var dz := clampf(float(settings.get("alc_deadzone", 0.08)), 0.0, 0.2)
	var outer := clampf(float(settings.get("alc_outer", 0.95)), 0.85, 1.0)
	var exp: float = [1.0, 1.6, 2.2][clampi(int(settings.get("alc_curve", 1)), 0, 2)]
	var axes: Dictionary = active_pad_profile().get("axes", {})
	if axes.has("look_x") and axes.has("look_y"):
		return _curve(Vector2(_profile_axis_value(axes["look_x"]),
			_profile_axis_value(axes["look_y"])), dz, exp, outer)
	return _curve(Vector2(Input.get_joy_axis(pad_device_id(), JOY_AXIS_RIGHT_X),
		Input.get_joy_axis(pad_device_id(), JOY_AXIS_RIGHT_Y)), dz, exp, outer)

func _assign_pad_code(action: String, code: int) -> void:
	# Swap instead of duplicate: the action that held this code gets the
	# old code, so no action (e.g. fire) is ever left unbound/duplicated.
	var old := int(pad_map.get(action, code))
	for other in pad_map.keys():
		if other != action and int(pad_map[other]) == code:
			pad_map[other] = old
	pad_map[action] = code

func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton:
		_pad_active_device = event.device
		_btn_event_state[event.button_index] = event.pressed
		_last_btn_event = "device %d button %d %s" % [event.device, event.button_index, "down" if event.pressed else "up"]
		if event.pressed:
			# Anything unassigned may be L2/R2 sent as a button --
			# correlate it with a pulled trigger axis.
			var assigned: Array = pad_map.values()
			if event.button_index not in assigned:
				_correlate_trigger_button(event.button_index)
	elif event is InputEventJoypadMotion:
		_pad_active_device = event.device
		_last_axis_event = "device %d axis %d = %+.2f" % [event.device, event.axis, event.axis_value]
		if event.axis in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT] and event.axis_value > TRIG_PRESS:
			for b in _btn_event_state.keys():
				if bool(_btn_event_state[b]) and int(b) not in pad_map.values():
					_correlate_trigger_button(int(b))
	if remap_action != "":
		if not remap_armed:
			return
		if event is InputEventJoypadButton and event.pressed:
			_assign_pad_code(remap_action, event.button_index)
			remap_action = ""
			remap_armed = false
			_save_all()
			get_tree().call_group("hud", "refresh_settings")
			return
		if event is InputEventJoypadMotion and absf(event.axis_value) > 0.6 \
				and event.axis >= JOY_AXIS_TRIGGER_LEFT:
			# Stick axes 0-3 can never bind to a button action (that is
			# how a trigger-as-stick-axis pad steals movement/fire).
			_assign_pad_code(remap_action, TRIGGER + event.axis)
			remap_action = ""
			remap_armed = false
			_save_all()
			get_tree().call_group("hud", "refresh_settings")
			return
	var pause_pressed: bool = (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE) \
		or (event is InputEventJoypadButton and event.pressed and int(pad_map.get("pause", JOY_BUTTON_START)) == event.button_index)
	if pause_pressed:
		if state == "playing":
			pause_game()
		elif state == "paused":
			resume_game()
		return
	if state == "playing":
		var score: bool = (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_TAB) \
			or (event is InputEventJoypadButton and event.pressed and int(pad_map.get("scoreboard", JOY_BUTTON_BACK)) == event.button_index)
		if score:
			get_tree().call_group("hud", "toggle_scoreboard", kills)

var _mat_cache := {}
var _tex_cache := {}
var nav_extra_points: Array = []
var _sun: DirectionalLight3D
var _env: Environment

# --- Procedural map textures (Logan: add textures to the maps) ---
# Generated in code (no downloads / no asset bloat): 256px tileable
# patterns, mostly greyscale so the existing per-part albedo colour
# still tints them. World-triplanar UVs mean the pattern keeps a
# constant world scale on every face instead of stretching over a
# whole 180 m ground plane or tower wall.
func _hash2(x: int, y: int, seed: int) -> float:
	var n := x * 374761393 + y * 668265263 + seed * 974634211
	n = (n ^ (n >> 13)) * 1274126177
	return float(absi(n) % 1024) / 1023.0

func _vnoise(x: float, y: float, seed: int) -> float:
	var xi := int(floor(x))
	var yi := int(floor(y))
	var xf := x - float(xi)
	var yf := y - float(yi)
	var u := xf * xf * (3.0 - 2.0 * xf)
	var v := yf * yf * (3.0 - 2.0 * yf)
	var a := _hash2(xi & 255, yi & 255, seed)
	var b := _hash2((xi + 1) & 255, yi & 255, seed)
	var c := _hash2(xi & 255, (yi + 1) & 255, seed)
	var d := _hash2((xi + 1) & 255, (yi + 1) & 255, seed)
	return lerpf(lerpf(a, b, u), lerpf(c, d, u), v)

func _proc_tex(kind: String) -> Texture2D:
	if _tex_cache.has(kind):
		return _tex_cache[kind]
	# 128px + precomputed noise grid: generation must stay fast on a
	# phone at first map load (a 256px per-pixel-noise version took
	# far too long in GDScript).
	var s := 128
	var img := Image.create(s, s, false, Image.FORMAT_RGB8)
	var seed := kind.hash() % 97
	var grid: Array = []
	for gy in 9:
		var row: Array = []
		for gx in 9:
			row.append(_hash2(gx & 7, gy & 7, seed))
		grid.append(row)
	var rng := seed * 7919 + 13
	for y in s:
		var gyf := float(y) / 16.0
		var gy := int(gyf)
		var fy := gyf - float(gy)
		for x in s:
			rng = (rng * 1103515245 + 12345) & 0x7fffffff
			var grain := float(rng % 1024) / 1023.0
			var gxf := float(x) / 16.0
			var gx := int(gxf)
			var fx := gxf - float(gx)
			var blotch := lerpf(
				lerpf(grid[gy][gx], grid[gy][gx + 1], fx),
				lerpf(grid[gy + 1][gx], grid[gy + 1][gx + 1], fx), fy)
			var v := 0.84 + blotch * 0.15 + (grain - 0.5) * 0.10
			var col := Color(v, v, v)
			match kind:
				"concrete":
					if x % 32 < 1 or y % 32 < 1:
						v *= 0.62
					if (x % 32 == 4 or x % 32 == 28) and (y % 32 == 4 or y % 32 == 28):
						v *= 0.55
					col = Color(v, v, v * 1.01)
				"metal":
					v *= 0.88 + 0.12 * sin(float(x) / 16.0 * TAU)
					if y % 64 < 1:
						v *= 0.6
					col = Color(v * 0.98, v, v * 1.03)
				"wood", "barn":
					var along := y if kind == "wood" else x
					var across := x if kind == "wood" else y
					v *= 0.9 + 0.1 * sin(float(across) * 1.1 + blotch * 7.0)
					if along % 21 < 1:
						v *= 0.5
					col = Color(v, v * 0.96, v * 0.9)
				"siding":
					if y % 13 < 2:
						v *= 0.62
					col = Color(v, v, v * 0.99)
				"shingle":
					var row_i := y / 16
					var off := 16 if row_i % 2 == 0 else 0
					if y % 16 < 2 or (x + off) % 32 < 1:
						v *= 0.55
					col = Color(v, v * 0.98, v * 0.96)
				"grass":
					v = 0.74 + blotch * 0.28 + grain * 0.14
					col = Color(v * 0.82, v, v * 0.72)
				"dirt":
					v = 0.78 + blotch * 0.24 + (grain - 0.5) * 0.16
					if grain > 0.965:
						v *= 1.25
					col = Color(v, v * 0.93, v * 0.82)
				"asphalt":
					v = 0.8 + blotch * 0.16 + (grain - 0.5) * 0.18
					col = Color(v, v, v * 1.02)
				"floor":
					var tile := (x / 32 + y / 32) % 2
					v *= 0.86 if tile == 0 else 1.02
					if x % 32 < 1 or y % 32 < 1:
						v *= 0.55
					col = Color(v, v * 0.99, v * 0.96)
				"crate":
					if x < 9 or x > s - 10 or y < 9 or y > s - 10:
						v *= 0.68
					elif absi(x - y) < 7 or absi(x + y - s) < 7:
						v *= 0.78
					col = Color(v, v * 0.95, v * 0.88)
				"straw":
					v = 0.82 + 0.18 * sin(float(y) * 3.4 + blotch * 9.0)
					col = Color(v, v * 0.94, v * 0.74)
				"foliage":
					v = 0.72 + blotch * 0.38 + (grain - 0.5) * 0.14
					col = Color(v * 0.8, v, v * 0.76)
			img.set_pixel(x, y, col)
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_tex_cache[kind] = tex
	return tex

func _tex_kind(name: String, color: Color, size: Vector3) -> String:
	if maxf(size.x, maxf(size.y, size.z)) < 1.4:
		return ""
	var n := name.to_lower()
	if n.contains("roof"):
		return "shingle"
	if n.contains("ground"):
		if color.g > color.r + 0.07:
			return "grass"
		return "dirt" if color.r > color.b + 0.06 else "asphalt"
	if n.contains("dirtroad") or n.contains("road"):
		return "dirt"
	if n.contains("barn") or n.contains("coop"):
		return "barn"
	if n.contains("farmhouse"):
		return "siding"
	if n.contains("silo") or n.contains("pipe") or n.contains("bridge") or n.contains("ledge") \
			or n.contains("platform") or n.contains("backstop") or n.contains("bollard"):
		return "metal"
	if n.contains("hay"):
		return "straw"
	if n.contains("crate"):
		return "crate"
	if n.contains("floor"):
		return "floor"
	if n.contains("fence") or n.contains("porch") or n.contains("shed") or n.contains("stall") \
			or n.contains("shelf") or n.contains("bench") or n.contains("table") or n.contains("door"):
		return "wood"
	if n.contains("wall") or n.contains("perimeter") or n.contains("tower") or n.contains("bldg") \
			or n.contains("storage") or n.contains("cage") or n.contains("cover") or n.contains("stairs") \
			or n.contains("hut") or n.contains("house"):
		return "concrete"
	if color.g > color.r + 0.1 and color.g > color.b + 0.1:
		return "grass"
	if color.r > color.g + 0.08 and color.g > color.b:
		return "wood"
	if absf(color.r - color.g) < 0.06 and absf(color.g - color.b) < 0.08:
		return "concrete"
	return ""

func _mat(c: Color, kind := "") -> StandardMaterial3D:
	# Cached/shared: map detail adds many same-colour parts, and a
	# fresh material per part costs draw state on low-end phones.
	var key := kind + "|" + c.to_html()
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.9
	if c.a < 0.99:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if kind != "":
		m.albedo_texture = _proc_tex(kind)
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		var sc := 0.22
		match kind:
			"grass", "dirt", "asphalt": sc = 0.16
			"wood", "barn", "siding", "shingle", "crate", "straw": sc = 0.3
			"floor": sc = 0.25
		m.uv1_scale = Vector3(sc, sc, sc)
	_mat_cache[key] = m
	return m

func _glow_mat(c: Color) -> StandardMaterial3D:
	var key := "glow|" + c.to_html()
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = 1.6
	_mat_cache[key] = m
	return m

func _box(parent: Node, pos: Vector3, size: Vector3, color: Color, name := "Box") -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = name
	body.position = pos
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = _mat(color, _tex_kind(name, color, size))
	mesh.mesh = bm
	body.add_child(mesh)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	parent.add_child(body)
	return body

# --- Enterable buildings (Logan: go in all the buildings) ---
# A building is a hollow shell: four walls built from segments around
# real door/window openings (no fake dark doorway boxes), a flush
# roof, interior floor, ceiling lights, and nav/cover points inside
# and at each door so enemy pathing can route in and out.
func _wall(cx: float, cz: float, length: float, height: float, thick: float,
		axis_x: bool, color: Color, name: String, openings: Array, base_y := 0.0) -> void:
	openings.sort_custom(func(a, b): return float(a[0]) < float(b[0]))
	var cursor := -length * 0.5
	var spans: Array = []
	for op in openings:
		var off := float(op[0])
		var w := float(op[1])
		var y0 := float(op[2])
		var y1 := float(op[3])
		var left := off - w * 0.5
		var right := off + w * 0.5
		if left > cursor + 0.05:
			spans.append([cursor, left, 0.0, height])
		if y0 > 0.05:
			spans.append([left, right, 0.0, y0])
		if y1 < height - 0.05:
			spans.append([left, right, y1, height])
		cursor = maxf(cursor, right)
		# Frame + glass/door trim around the opening
		var is_door: bool = y0 <= 0.05
		var frame_c := Color(0.2, 0.21, 0.24)
		var fh := y1 - y0
		for sgn in [-1.0, 1.0]:
			var fo: float = off + sgn * (w * 0.5 + 0.09)
			var fp: Vector3 = Vector3(cx + fo, base_y + y0 + fh * 0.5, cz) if axis_x \
				else Vector3(cx, base_y + y0 + fh * 0.5, cz + fo)
			var fs: Vector3 = Vector3(0.18, fh, thick + 0.14) if axis_x else Vector3(thick + 0.14, fh, 0.18)
			_detail(fp, fs, frame_c)
		var hp: Vector3 = Vector3(cx + off, base_y + y1 + 0.09, cz) if axis_x \
			else Vector3(cx, base_y + y1 + 0.09, cz + off)
		var hs: Vector3 = Vector3(w + 0.36, 0.18, thick + 0.14) if axis_x else Vector3(thick + 0.14, 0.18, w + 0.36)
		_detail(hp, hs, frame_c)
		if not is_door:
			# Glass pane: visual only, so you can see/shoot/jump through
			var gp: Vector3 = Vector3(cx + off, base_y + y0 + fh * 0.5, cz) if axis_x \
				else Vector3(cx, base_y + y0 + fh * 0.5, cz + off)
			var gs: Vector3 = Vector3(w, fh, 0.06) if axis_x else Vector3(0.06, fh, w)
			_detail(gp, gs, Color(0.55, 0.75, 0.85, 0.55))
			var mp := gp
			var ms := Vector3(0.1, fh, 0.1) if axis_x else Vector3(0.1, fh, 0.1)
			_detail(mp, ms, frame_c)
	if cursor < length * 0.5 - 0.05:
		spans.append([cursor, length * 0.5, 0.0, height])
	for sp in spans:
		var seg_len := float(sp[1]) - float(sp[0])
		var seg_h := float(sp[3]) - float(sp[2])
		if seg_len < 0.05 or seg_h < 0.05:
			continue
		var mid := (float(sp[0]) + float(sp[1])) * 0.5
		var cy := base_y + (float(sp[2]) + float(sp[3])) * 0.5
		if axis_x:
			_box(map_root, Vector3(cx + mid, cy, cz), Vector3(seg_len, seg_h, thick), color, name)
		else:
			_box(map_root, Vector3(cx, cy, cz + mid), Vector3(thick, seg_h, seg_len), color, name)

# doors: array of "N"/"S"/"E"/"W" or [side, offset, width, height]
func _building(cx: float, cz: float, w: float, h: float, d: float, color: Color,
		name: String, doors: Array, roof_color := Color(0.4, 0.4, 0.42),
		with_roof := true, windows := true, base_y := 0.0) -> void:
	var thick := 0.45
	var door_specs := {}
	for dr in doors:
		if dr is String:
			door_specs[dr] = [0.0, 3.0, minf(3.2, h - 0.7)]
		else:
			door_specs[dr[0]] = [float(dr[1]), float(dr[2]), float(dr[3])]
	# side -> [wall centre x, z, length, axis_x, outward normal]
	var sides := {
		"N": [cx, cz - d * 0.5 + thick * 0.5, w, true, Vector3(0, 0, -1)],
		"S": [cx, cz + d * 0.5 - thick * 0.5, w, true, Vector3(0, 0, 1)],
		"W": [cx - w * 0.5 + thick * 0.5, cz, d, false, Vector3(-1, 0, 0)],
		"E": [cx + w * 0.5 - thick * 0.5, cz, d, false, Vector3(1, 0, 0)],
	}
	for side in sides:
		var sd: Array = sides[side]
		var length := float(sd[2])
		var openings: Array = []
		if door_specs.has(side):
			var ds: Array = door_specs[side]
			openings.append([ds[0], ds[1], 0.0, ds[2]])
			var nrm: Vector3 = sd[4]
			var door_pos := Vector3(cx, 1, cz) + nrm * ((d if side in ["N", "S"] else w) * 0.5)
			if side in ["N", "S"]:
				door_pos.x += float(ds[0])
			else:
				door_pos.z += float(ds[0])
			nav_extra_points.append(door_pos + nrm * 2.2)
			nav_extra_points.append(door_pos - nrm * 2.2)
			cover_points.append(door_pos - nrm * 3.2 + Vector3(0, 0, 0))
		if windows and h >= 3.6:
			var wy0 := 1.7 if h >= 4.5 else 1.45
			var wy1 := 3.3 if h >= 4.5 else 2.65
			var offs: Array = [-length * 0.3, length * 0.3] if length >= 11.0 else [length * 0.26]
			for off in offs:
				var blocked := false
				for op in openings:
					if absf(float(off) - float(op[0])) < (float(op[1]) + 2.4) * 0.5 + 0.5:
						blocked = true
				if not blocked and absf(float(off)) + 1.4 < length * 0.5:
					openings.append([off, 2.3, wy0, wy1])
		_wall(float(sd[0]), float(sd[1]), length, h, thick, bool(sd[3]), color, name, openings, base_y)
	# Interior floor + ceiling lights
	_detail(Vector3(cx, base_y + 0.05, cz), Vector3(w - 0.7, 0.1, d - 0.7),
		color.darkened(0.45), 0.0, "floor")
	if h <= 13.0:
		var lx := int(maxf(1.0, w / 9.0))
		var lz := int(maxf(1.0, d / 9.0))
		for i in lx:
			for j in lz:
				var px := cx + (float(i) + 0.5) / float(lx) * w - w * 0.5
				var pz := cz + (float(j) + 0.5) / float(lz) * d - d * 0.5
				_glow_box(Vector3(px, base_y + h - 1.0, pz), Vector3(1.6, 0.14, 0.5),
					Color(1.0, 0.92, 0.75))
	if with_roof:
		# Roof top flush with the wall top: no raised lip around the
		# sides of the building top (Logan, 2026-12-18).
		_box(map_root, Vector3(cx, base_y + h - 0.3, cz), Vector3(w, 0.6, d), roof_color, name + "Roof")
	nav_extra_points.append(Vector3(cx, base_y + 1, cz))
	cover_points.append(Vector3(cx - w * 0.5 + 1.6, base_y + 1, cz - d * 0.5 + 1.6))
	cover_points.append(Vector3(cx + w * 0.5 - 1.6, base_y + 1, cz + d * 0.5 - 1.6))

func _glow_box(pos: Vector3, size: Vector3, color: Color) -> void:
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = _glow_mat(color)
	mesh.mesh = bm
	mesh.position = pos
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	map_root.add_child(mesh)

# Roof slab with a hatch opening (interior climb exit)
func _roof_hatch(cx: float, cz: float, w: float, d: float, y: float, thick: float,
		color: Color, name: String, hx: float, hz: float, hs := 3.2) -> void:
	var x0 := cx - w * 0.5
	var x1 := cx + w * 0.5
	var z0 := cz - d * 0.5
	var z1 := cz + d * 0.5
	var hx0 := hx - hs * 0.5
	var hx1 := hx + hs * 0.5
	var hz0 := hz - hs * 0.5
	var hz1 := hz + hs * 0.5
	# West/east full-depth slabs + north/south slabs between them
	if hx0 > x0:
		_box(map_root, Vector3((x0 + hx0) * 0.5, y, cz), Vector3(hx0 - x0, thick, d), color, name)
	if hx1 < x1:
		_box(map_root, Vector3((hx1 + x1) * 0.5, y, cz), Vector3(x1 - hx1, thick, d), color, name)
	if hz0 > z0:
		_box(map_root, Vector3(hx, y, (z0 + hz0) * 0.5), Vector3(hs, thick, hz0 - z0), color, name)
	if hz1 < z1:
		_box(map_root, Vector3(hx, y, (hz1 + z1) * 0.5), Vector3(hs, thick, z1 - hz1), color, name)
	# No hatch rim trim: no lips on building tops (Logan).

# Interior dressing per building style; props hug the walls so door
# paths and the centre stay clear for movement/nav.
func _interior_props(cx: float, cz: float, w: float, d: float, style: String) -> void:
	var crate_c := Color(0.72, 0.5, 0.28)
	var metal_c := Color(0.42, 0.46, 0.5)
	var wood_c := Color(0.52, 0.38, 0.24)
	var ix := w * 0.5 - 1.7
	var iz := d * 0.5 - 1.7
	match style:
		"console":
			for sgn in [-1.0, 1.0]:
				_box(map_root, Vector3(cx + sgn * ix, 0.65, cz - iz * 0.4), Vector3(1.6, 1.3, 4.6), metal_c, "Console")
				_glow_box(Vector3(cx + sgn * (ix - 0.85), 1.75, cz - iz * 0.4), Vector3(0.12, 1.1, 3.8),
					Color(0.3, 0.85, 0.9))
				_box(map_root, Vector3(cx + sgn * ix, 1.0, cz + iz * 0.55), Vector3(1.4, 2.0, 2.6), metal_c, "Locker")
			_box(map_root, Vector3(cx - ix * 0.5, 0.8, cz + iz), Vector3(3.4, 1.6, 1.6), crate_c, "Crate")
			_box(map_root, Vector3(cx - ix * 0.5, 2.2, cz + iz), Vector3(2.4, 1.2, 1.4), crate_c, "Crate")
			_barrels(Vector3(cx + ix * 0.55, 0, cz + iz))
		"storage":
			for i in 3:
				var px := cx - ix + float(i) * ix
				_box(map_root, Vector3(px, 1.1, cz - iz), Vector3(3.2, 2.2, 1.5), wood_c, "Shelf")
				_detail(Vector3(px, 1.55, cz - iz + 0.85), Vector3(2.8, 0.7, 0.3), Color(0.65, 0.4, 0.2))
				_detail(Vector3(px, 0.75, cz - iz + 0.85), Vector3(2.8, 0.7, 0.3), Color(0.3, 0.5, 0.55))
			_box(map_root, Vector3(cx + ix, 0.9, cz + iz * 0.4), Vector3(1.8, 1.8, 3.6), crate_c, "Crate")
			_box(map_root, Vector3(cx - ix, 0.9, cz + iz * 0.4), Vector3(1.8, 1.8, 3.6), crate_c, "Crate")
			_barrels(Vector3(cx - 1.2, 0, cz + iz))
		"lobby":
			for i in 3:
				_box(map_root, Vector3(cx - ix, 1.05, cz - iz + float(i) * 1.7), Vector3(1.1, 2.1, 1.5), metal_c, "Locker")
			_box(map_root, Vector3(cx + ix * 0.6, 0.55, cz + iz), Vector3(3.6, 1.1, 1.5), wood_c, "Bench")
			_box(map_root, Vector3(cx + ix, 0.8, cz - iz), Vector3(1.7, 1.6, 1.7), crate_c, "Crate")
			_glow_box(Vector3(cx, 2.9, cz - d * 0.5 + 0.55), Vector3(3.2, 0.5, 0.12), Color(0.95, 0.55, 0.15))
		"barn":
			for i in 3:
				var px := cx - w * 0.32 + float(i) * w * 0.32
				_box(map_root, Vector3(px, 1.1, cz - iz - 0.6), Vector3(0.35, 2.2, 4.6), wood_c, "Stall")
				_detail(Vector3(px + w * 0.16, 0.35, cz - iz - 0.6), Vector3(w * 0.28, 0.7, 4.2),
					Color(0.82, 0.68, 0.32), 0.0, "straw")
			_cyl(Vector3(cx + ix - 1.0, 1.5, cz + iz - 1.2), 1.6, 3.0, Color(0.82, 0.68, 0.32), "HayBale")
			_cyl(Vector3(cx - ix + 1.0, 1.5, cz + iz - 1.2), 1.6, 3.0, Color(0.82, 0.68, 0.32), "HayBale")
			_box(map_root, Vector3(cx + ix, 0.8, cz), Vector3(1.7, 1.6, 4.2), crate_c, "Crate")
		"house":
			_box(map_root, Vector3(cx - ix * 0.7, 0.55, cz - iz * 0.5), Vector3(4.2, 1.1, 1.8), Color(0.45, 0.3, 0.35), "Sofa")
			_box(map_root, Vector3(cx - ix * 0.7, 1.25, cz - iz * 0.5 - 0.75), Vector3(4.2, 0.9, 0.4), Color(0.4, 0.27, 0.32), "SofaBack")
			_box(map_root, Vector3(cx + ix * 0.65, 0.5, cz + iz * 0.6), Vector3(3.4, 1.0, 2.2), wood_c, "Table")
			for sgn in [-1.0, 1.0]:
				_box(map_root, Vector3(cx + ix * 0.65 + sgn * 2.2, 0.5, cz + iz * 0.6), Vector3(0.9, 1.0, 0.9), wood_c, "Chair")
			_box(map_root, Vector3(cx + ix, 1.1, cz - iz), Vector3(1.5, 2.2, 3.4), wood_c, "Shelf")
			_glow_box(Vector3(cx - ix * 0.7, 1.5, cz - d * 0.5 + 0.55), Vector3(3.4, 1.9, 0.12), Color(0.35, 0.7, 0.85))
		"shed":
			_box(map_root, Vector3(cx, 0.55, cz - iz), Vector3(w * 0.62, 1.1, 1.6), wood_c, "Bench")
			_detail(Vector3(cx, 1.7, cz - d * 0.5 + 0.55), Vector3(w * 0.55, 1.2, 0.15), Color(0.5, 0.36, 0.22))
			for i in 4:
				_detail(Vector3(cx - w * 0.22 + float(i) * w * 0.15, 1.7, cz - d * 0.5 + 0.7),
					Vector3(0.16, 1.0, 0.16), metal_c)
			_box(map_root, Vector3(cx - ix, 0.9, cz + iz * 0.4), Vector3(1.8, 1.8, 3.2), crate_c, "Crate")
			_barrels(Vector3(cx + ix - 1.4, 0, cz + iz))
		"coop":
			for i in 3:
				var px := cx - ix + float(i) * ix
				_box(map_root, Vector3(px, 0.7, cz - iz), Vector3(2.4, 1.4, 1.4), wood_c, "NestBox")
				_detail(Vector3(px, 0.45, cz - iz + 0.8), Vector3(1.8, 0.5, 0.3), Color(0.82, 0.68, 0.32), 0.0, "straw")
			for py in [1.2, 2.0]:
				_detail(Vector3(cx, py, cz + iz * 0.5), Vector3(w * 0.7, 0.16, 0.16), wood_c)
			_detail(Vector3(cx, 0.3, cz + iz * 0.5), Vector3(w * 0.7, 0.6, 2.2),
				Color(0.82, 0.68, 0.32), 0.0, "straw")
		_:
			_box(map_root, Vector3(cx - ix, 0.8, cz - iz), Vector3(1.7, 1.6, 1.7), crate_c, "Crate")
			_box(map_root, Vector3(cx + ix, 0.8, cz + iz), Vector3(1.7, 1.6, 1.7), crate_c, "Crate")
			_barrels(Vector3(cx + ix - 1.2, 0, cz - iz))


# Invisible border walls: tall collision-only boxes aligned with each map's
# visible perimeter, so wall-runs / grapples / jumps from the
# tallest structures (silo, towers) can never carry the player (or enemies)
# over the edge and off the map. No mesh is created, so nothing renders.
# x_wall/z_wall = centre distance of the visible perimeter walls;
# x_len/z_len = their lengths. Height spans y -5..115, well above every
# reachable point on every map.
func _add_invisible_borders(x_wall: float, z_wall: float, x_len: float, z_len: float) -> void:
	var height := 120.0
	var cy := 55.0
	for sgn in [-1.0, 1.0]:
		for spec in [
			[Vector3(sgn * x_wall, cy, 0), Vector3(2, height, x_len)],
			[Vector3(0, cy, sgn * z_wall), Vector3(z_len, height, 2)],
		]:
			var body := StaticBody3D.new()
			body.name = "InvisibleBorder"
			body.position = spec[0]
			var col := CollisionShape3D.new()
			var shape := BoxShape3D.new()
			shape.size = spec[1]
			col.shape = shape
			body.add_child(col)
			map_root.add_child(body)

func _build_environment() -> void:
	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-50, -30, 0)
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 85.0
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	add_child(_sun)
	var we := WorldEnvironment.new()
	_env = Environment.new()
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color(0.7, 0.75, 0.8)
	_env.ambient_light_energy = 0.65
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	_env.fog_enabled = true
	_env.fog_density = 0.0035
	we.environment = _env
	add_child(we)
	_apply_sky(0)

# Per-map skyboxes (Logan): procedural sky + sun disc, matched fog /
# ambient / sun angle per map, plus low-poly clouds and a distant
# mountain ring outside the borders for depth. Clouds/mountains live
# in map_root so they rebuild with the map.
func _apply_sky(map_id: int) -> void:
	if _env == null:
		return
	# [top, horizon, ground, fog, sun colour, sun rotation]
	var skies := [
		[Color(0.32, 0.52, 0.72), Color(0.85, 0.72, 0.55), Color(0.42, 0.36, 0.28), Color(0.78, 0.7, 0.58), Color(1.0, 0.9, 0.78), Vector3(-48, -35, 0)],
		[Color(0.16, 0.42, 0.78), Color(0.72, 0.84, 0.95), Color(0.3, 0.34, 0.4), Color(0.68, 0.8, 0.92), Color(1.0, 0.97, 0.9), Vector3(-58, 25, 0)],
		[Color(0.3, 0.5, 0.78), Color(0.98, 0.76, 0.5), Color(0.36, 0.42, 0.26), Color(0.9, 0.76, 0.6), Color(1.0, 0.82, 0.6), Vector3(-34, -115, 0)],
		[Color(0.12, 0.3, 0.42), Color(0.55, 0.72, 0.78), Color(0.24, 0.27, 0.3), Color(0.5, 0.66, 0.72), Color(0.95, 0.9, 0.82), Vector3(-52, 60, 0)],
		[Color(0.1, 0.22, 0.45), Color(0.95, 0.55, 0.3), Color(0.2, 0.22, 0.28), Color(0.55, 0.45, 0.5), Color(1.0, 0.85, 0.65), Vector3(-40, -70, 0)],
	]
	var sk: Array = skies[clampi(map_id, 0, 4)]  # city/glitch reuse skies
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = sk[0]
	sky_mat.sky_horizon_color = sk[1]
	sky_mat.sky_curve = 0.12
	sky_mat.sky_energy_multiplier = 1.15
	sky_mat.ground_bottom_color = sk[2]
	sky_mat.ground_horizon_color = sk[1]
	sky_mat.ground_curve = 0.08
	sky_mat.sun_angle_max = 18.0
	sky_mat.sun_curve = 0.06
	var sky := Sky.new()
	sky.sky_material = sky_mat
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.fog_light_color = sk[3]
	_env.ambient_light_color = (sk[1] as Color).lerp(Color.WHITE, 0.45)
	if _sun:
		_sun.light_color = sk[4]
		_sun.rotation_degrees = sk[5]

func _sky_props(radius: float, mountain_c: Color) -> void:
	# Distant mountain ring + drifting-look cloud puffs (visual only)
	for i in 14:
		var ang := float(i) / 14.0 * TAU + 0.22
		var dist := radius + 55.0 + _hash2(i, 3, 5) * 45.0
		var mh := 22.0 + _hash2(i, 7, 5) * 30.0
		var pos := Vector3(cos(ang) * dist, mh * 0.32, sin(ang) * dist)
		var mesh := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 1.5
		cm.bottom_radius = 34.0 + _hash2(i, 9, 5) * 26.0
		cm.height = mh
		cm.radial_segments = 7
		cm.material = _mat(mountain_c, "foliage")
		mesh.mesh = cm
		mesh.position = pos
		mesh.rotation.y = ang
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh.extra_cull_margin = 80.0
		map_root.add_child(mesh)
	for i in 10:
		var ang2 := float(i) / 10.0 * TAU + 0.6
		var dist2 := radius * (0.55 + _hash2(i, 13, 5) * 0.7)
		var base := Vector3(cos(ang2) * dist2, 62.0 + _hash2(i, 17, 5) * 26.0, sin(ang2) * dist2)
		for j in 3:
			var mesh2 := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 6.0 + _hash2(i, j, 5) * 5.0
			sm.height = sm.radius * 0.72
			sm.radial_segments = 10
			sm.rings = 5
			sm.material = _mat(Color(0.97, 0.98, 1.0, 0.92))
			mesh2.mesh = sm
			mesh2.position = base + Vector3(float(j - 1) * 7.0, _hash2(j, i, 5) * 1.6, _hash2(i, j + 4, 5) * 4.0)
			mesh2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mesh2.extra_cull_margin = 80.0
			map_root.add_child(mesh2)

func _build_map_rise() -> void:
	# Original greybox matching Rise's researched layout (reference descriptions
	# only, no game assets): a long, narrow abandoned reservoir. Two OPEN basins
	# at the far ends (spawns, hardpoint cage buildings), joined by two long
	# narrow parallel Titan corridors (north/south) separated by a central spine
	# of low control buildings (Water Pump / Irrigation / Storage / Pressure /
	# Central Control). Bridges cross OVER each corridor; a sky bridge runs
	# along the spine. No tall buildings: small ground rooms, low ceilings.
	# Towering sheer perimeter walls with a top wall-run ledge; lookout
	# towers at each end; big open pipes behind each spawn.
	var ground := Color(0.5, 0.44, 0.33)
	var concrete := Color(0.58, 0.57, 0.55)
	var dark := Color(0.32, 0.33, 0.36)
	var accent := Color(0.72, 0.42, 0.18)
	var roof := Color(0.44, 0.41, 0.38)
	var wall_c := Color(0.52, 0.48, 0.41)
	var pipe_c := Color(0.4, 0.44, 0.47)
	# Footprint 176 x 64: much longer than wide, like the reservoir
	_box(map_root, Vector3(0, -0.5, 0), Vector3(180, 1, 68), ground, "Ground")
	# Towering sheer walls (16 high) + top ledge route around the rim
	_box(map_root, Vector3(0, 8, -33), Vector3(180, 16, 2), wall_c, "WallN")
	_box(map_root, Vector3(0, 8, 33), Vector3(180, 16, 2), wall_c, "WallS")
	_box(map_root, Vector3(-89, 8, 0), Vector3(2, 16, 68), wall_c, "WallW")
	_box(map_root, Vector3(89, 8, 0), Vector3(2, 16, 68), wall_c, "WallE")
	# OOB borders removed (Logan #77): _oob_check respawns instead
	_box(map_root, Vector3(0, 12.5, -30.8), Vector3(176, 1, 2.6), roof, "TopLedgeN")
	_box(map_root, Vector3(0, 12.5, 30.8), Vector3(176, 1, 2.6), roof, "TopLedgeS")
	# Corridor outer walls: long sheer wall-run faces lining each Titan corridor
	# (corridors run x -58..58 at z = +/-19, about 13 wide: Titan-narrow)
	for sz in [-1, 1]:
		_box(map_root, Vector3(0, 4, sz * 26.5), Vector3(118, 8, 2), wall_c, "CorridorOuterWall")
	# --- Central spine of low control buildings (z -9..9) ---
	# Five named-style blocks with pilot gaps between them; roofs at y=6 form
	# the elevated pilot route. Storage (center) is lower/open with bollards.
	var spine_x := [-46, -23, 23, 46]
	for bx in spine_x:
		# Enterable control buildings: real doors on both corridor
		# faces, windows, console interior, roof hatch to the
		# elevated route (stairs/bridges reach the roofs).
		_building(bx, 0, 18, 6, 18, concrete, "ControlBldg", ["N", "S"], roof, false)
		_roof_hatch(bx, 0, 18, 18, 5.6, 0.8, roof, "ControlRoof", bx + 5, 5)
		_box(map_root, Vector3(bx - 4, 6.8, -4), Vector3(5, 1.6, 5), accent, "RoofUnit")
		_interior_props(bx, 0, 18, 18, "console")
	# Storage center: enterable, wide doors, shelved interior
	_building(0, 0, 16, 4.6, 14, concrete, "Storage",
		[["N", 0, 4.5, 3.4], ["S", 0, 4.5, 3.4]], roof, false)
	_roof_hatch(0, 0, 16, 14, 4.2, 0.8, roof, "StorageRoof", 4.5, 3.5)
	_interior_props(0, 0, 16, 14, "storage")
	for bx in [-6, -3, 0, 3, 6]:
		for sz in [-1, 1]:
			_box(map_root, Vector3(bx, 0.6, sz * 10.5), Vector3(0.8, 1.2, 0.8), accent, "Bollard")
	# Spine gaps between buildings get low pipework cover (pilot ambush spots)
	for gx in [-34.5, -11.5, 11.5, 34.5]:
		_box(map_root, Vector3(gx, 1.1, -3), Vector3(4, 2.2, 3), pipe_c, "Pipework")
		_box(map_root, Vector3(gx, 1.1, 3.5), Vector3(3, 2.2, 2.4), pipe_c, "Pipework2")
		_box(map_root, Vector3(gx, 2.6, 0), Vector3(2.2, 0.8, 8), pipe_c, "PipeRun")
	# --- Bridges over each corridor (main fight area) at x = -34, 0, 34 ---
	for bx in [-34, 0, 34]:
		for sz in [-1, 1]:
			_box(map_root, Vector3(bx, 6.2, sz * 19), Vector3(5, 0.8, 17), roof, "CorridorBridge")
			_box(map_root, Vector3(bx - 2.2, 7.1, sz * 19), Vector3(0.5, 1, 17), dark, "BridgeRail")
			_box(map_root, Vector3(bx + 2.2, 7.1, sz * 19), Vector3(0.5, 1, 17), dark, "BridgeRail2")
	# --- Sky bridge: elevated walkway along the spine roofs, end to end ---
	_box(map_root, Vector3(0, 8.6, 0), Vector3(104, 0.7, 3.6), roof, "SkyBridge")
	for bx in [-46, -23, 0, 23, 46]:
		_box(map_root, Vector3(bx, 7.1, 0), Vector3(2, 2.4, 2), dark, "SkyBridgePost")
	# Slopes from corridor floor to spine roof height beside each
	# control building (were steps; Logan 2026-12-18)
	for bx in spine_x:
		for sz in [-1, 1]:
			_slope(Vector3(bx + 9.5, 0, sz * 12), Vector3(bx + 17.5, 6.0, sz * 12), 4, concrete, "RoofSlope")
	# --- Open end basins (x beyond +/-58): spawns + hardpoint cage buildings ---
	for sx in [-1, 1]:
		# Cage building (hardpoints A/C): small room, Titan can't enter, openings
		var cx: float = sx * 72.0
		# Cage building: fully enterable hardpoint room, doors on the
		# centre-facing side plus both corridor sides
		_building(cx, 0, 14, 4.2, 12, concrete, "CageBldg",
			[["W" if sx > 0 else "E", 3.6, 3.0, 3.2], "N", "S"], roof, true)
		_interior_props(cx, 0, 14, 12, "storage")
		# Basin sheds: enterable, door toward the corridor, roof hatch
		_building(sx * 66, -22, 12, 4, 9, concrete, "BasinShed", ["S", "E" if sx < 0 else "W"], roof, false)
		_roof_hatch(sx * 66, -22, 12, 9, 3.7, 0.6, roof, "BasinShedRoof", sx * 66 + 3, -20)
		_interior_props(sx * 66, -22, 12, 9, "shed")
		_building(sx * 66, 22, 12, 4, 9, concrete, "BasinShed", ["N", "E" if sx < 0 else "W"], roof, false)
		_roof_hatch(sx * 66, 22, 12, 9, 3.7, 0.6, roof, "BasinShedRoof", sx * 66 + 3, 20)
		_interior_props(sx * 66, 22, 12, 9, "shed")
		_box(map_root, Vector3(sx * 60, 1.2, -12), Vector3(3, 2.4, 6), accent, "BasinCover")
		_box(map_root, Vector3(sx * 60, 1.2, 12), Vector3(3, 2.4, 6), accent, "BasinCover2")
		# Big open pipes behind spawn (elevated overview spots)
		for pz in [-14, 0, 14]:
			_box(map_root, Vector3(sx * 84, 7, pz), Vector3(8, 0.8, 5), pipe_c, "SpawnPipeFloor")
			_box(map_root, Vector3(sx * 84, 9.5, pz - 2.5), Vector3(8, 4.2, 0.7), pipe_c, "SpawnPipeSide")
			_box(map_root, Vector3(sx * 84, 9.5, pz + 2.5), Vector3(8, 4.2, 0.7), pipe_c, "SpawnPipeSide2")
			_box(map_root, Vector3(sx * 84, 11.8, pz), Vector3(8, 0.8, 5.7), pipe_c, "SpawnPipeTop")
		# Lookout tower in basin: hollow, door at the base, platform
		# hatch on top
		_building(sx * 62, 0, 3.8, 12, 3.8, dark, "LookoutTower",
			[["S", 0, 1.7, 3.0], ["N", 0, 1.7, 3.0]], roof, false, false)
		_roof_hatch(sx * 62, 0, 7, 7, 11.6, 0.8, roof, "LookoutPlatform", sx * 62, 0, 3.0)
		# Slopes up to basin shed roof height (were steps)
		for sz in [-1, 1]:
			_slope(Vector3(sx * 59.4, 0, sz * 22), Vector3(sx * 54.4, 4.0, sz * 22), 4, concrete, "ShedSlope")
	# Corridor Titan cover: sparse blocks down each long lane (long sightlines)
	for cx in [-50, -17, 17, 50]:
		for sz in [-1, 1]:
			_box(map_root, Vector3(cx, 1.6, sz * 19), Vector3(5, 3.2, 3.5), accent, "CorridorCover")
	# Wall-run kick walls inside corridors: short angled-feel blocks to bounce
	# between spine and outer wall without touching ground
	for cx in [-40, -6, 6, 40]:
		for sz in [-1, 1]:
			_box(map_root, Vector3(cx, 3.4, sz * 22.5), Vector3(10, 4.4, 1.2), dark, "KickWall")
			_detail(Vector3(cx, 5.75, sz * 22.5), Vector3(10.2, 0.3, 1.5), Color(0.95, 0.55, 0.15))
	# Crates
	var crates := [Vector3(-72, 1, -16), Vector3(72, 1, 16), Vector3(-28, 1, 19), Vector3(28, 1, -19),
		Vector3(-62, 1, 8), Vector3(62, 1, -8)]
	for c in crates:
		_box(map_root, c, Vector3(2.4, 2, 2.4), accent, "Crate")
	_detail_greybox()
	_sky_props(95.0, Color(0.45, 0.42, 0.4))


# --- Map dispatch / helpers ---
func _build_map() -> void:
	var want := 3 if dev_mode else clampi(int(settings.get("map", 0)), 0, 6)
	built_map = want
	nav_extra_points.clear()
	nav_built = false
	nav_nodes.clear()
	nav_edges.clear()
	for c in map_root.get_children():
		map_root.remove_child(c)
		c.queue_free()
	for t in gauntlet_targets:
		if is_instance_valid(t):
			t.queue_free()
	gauntlet_targets.clear()
	match want:
		1: _build_map_vertical()
		2: _build_map_homestead()
		3: _build_map_dev()
		4: _build_map_gauntlet()
		5: _build_map_city()
		6: _build_map_glitch()
		_:
			player_spawn = Vector3(-78, 2, 0)
			player_yaw = -PI / 2.0
			enemy_spawns = RISE_SPAWNS.duplicate()
			cover_points = []
			_build_map_rise()
	_apply_sky(want)
	_optimize_map()

# --- Performance: merge the static map into chunked meshes ---
# A detailed map is 600-1400 individual MeshInstance3D + 250-600
# StaticBody3D nodes: that many draw calls / scene-tree nodes is
# what makes low-end phones chug, not triangle count. After
# building, (1) capture minimap footprints, (2) merge every static
# mesh into one ArrayMesh per (36 m spatial chunk x material x
# shadow flag) so frustum culling still drops off-screen chunks,
# (3) move all collision shapes onto ONE StaticBody3D. Visuals,
# textures (world-triplanar), collision and nav are unchanged.
func _optimize_map() -> void:
	_capture_minimap_rects()
	var meshes: Array = []
	var stack: Array = [map_root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			meshes.append(n)
		for c in n.get_children():
			stack.append(c)
	var groups := {}  # key -> {tool, mat, shadow}
	for mi_v in meshes:
		var mi := mi_v as MeshInstance3D
		var aabb: AABB = mi.global_transform * mi.get_aabb()
		var centre := aabb.get_center()
		var big := maxf(aabb.size.x, maxf(aabb.size.y, aabb.size.z)) > 42.0
		# Tiny trim never needs to cast into the shadow map.
		var shadow: bool = mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF \
			and maxf(aabb.size.x, maxf(aabb.size.y, aabb.size.z)) >= 0.6
		# Shadow casters merge per 48 m chunk (frustum + shadow
		# culling); non-shadow detail merges per material only --
		# it is vertex-cheap and chunking it just multiplies draws.
		var chunk := "big" if big else ("%d,%d" % [int(floor(centre.x / 48.0)), int(floor(centre.z / 48.0))] if shadow else "detail")
		for surf in mi.mesh.get_surface_count():
			var mat: Material = mi.get_surface_override_material(surf)
			if mat == null:
				mat = mi.mesh.surface_get_material(surf)
			var key := chunk + "|" + str(mat.get_instance_id() if mat else 0) + "|" + str(shadow)
			if not groups.has(key):
				var tool := SurfaceTool.new()
				tool.begin(Mesh.PRIMITIVE_TRIANGLES)
				if mat:
					tool.set_material(mat)
				groups[key] = {"tool": tool, "shadow": shadow}
			(groups[key]["tool"] as SurfaceTool).append_from(mi.mesh, surf, mi.global_transform)
	for mi_v in meshes:
		(mi_v as Node).queue_free()
	var merged_root := Node3D.new()
	merged_root.name = "MergedMap"
	map_root.add_child(merged_root)
	for key in groups.keys():
		var tool: SurfaceTool = groups[key]["tool"]
		var committed := tool.commit()
		if committed == null:
			continue
		var out := MeshInstance3D.new()
		out.mesh = committed
		out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if groups[key]["shadow"] \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		merged_root.add_child(out)
	# One collision body for the whole map.
	var bodies: Array = []
	stack = [map_root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is StaticBody3D:
			bodies.append(n)
		for c in n.get_children():
			stack.append(c)
	if not bodies.is_empty():
		var col_body := StaticBody3D.new()
		col_body.name = "MapCollision"
		map_root.add_child(col_body)
		for b_v in bodies:
			var b := b_v as StaticBody3D
			for c in b.get_children():
				if c is CollisionShape3D:
					var gt: Transform3D = (c as Node3D).global_transform
					b.remove_child(c)
					col_body.add_child(c)
					(c as Node3D).transform = gt
			b.queue_free()

func _capture_minimap_rects() -> void:
	minimap_rects = []
	for n in map_root.get_children():
		if not (n is StaticBody3D) or n.get_child_count() == 0:
			continue
		if n.name in ["Ground", "Perimeter", "InvisibleBorder", "DirtRoad", "DirtRoad2"]:
			continue
		if n.has_meta("minimap_rect"):
			var mc: Color = n.get_meta("minimap_color")
			if (n.get_meta("minimap_rect") as Rect2).size.y >= 3.0 and mc.a > 0.5:
				mc = mc.lightened(0.12)
				mc.a = 0.95
				minimap_rects.append([n.get_meta("minimap_rect"), mc])
			continue
		var mi := n.get_child(0) as MeshInstance3D
		if mi == null or mi.mesh == null:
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
			minimap_rects.append([Rect2(pos.x - sz.x * 0.5, pos.z - sz.z * 0.5, sz.x, sz.z), col])
		elif mi.mesh is CylinderMesh:
			var r: float = (mi.mesh as CylinderMesh).bottom_radius
			if r < 1.0:
				continue
			minimap_rects.append([Rect2(pos.x - r, pos.z - r, r * 2, r * 2), col])

func _cyl(pos: Vector3, radius: float, height: float, color: Color, name := "Cyl") -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = name
	body.position = pos
	var mesh := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = 18
	cm.material = _mat(color, _tex_kind(name, color, Vector3(radius * 2, height, radius * 2)))
	mesh.mesh = cm
	body.add_child(mesh)
	var col := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	col.shape = shape
	body.add_child(col)
	map_root.add_child(body)
	return body

func _cone(pos: Vector3, radius: float, height: float, color: Color) -> void:
	var mesh := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.2
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = 18
	cm.material = _mat(color, "foliage" if color.g > color.r + 0.08 else "shingle")
	mesh.mesh = cm
	mesh.position = pos
	map_root.add_child(mesh)

func _beam(a: Vector3, b: Vector3, thick: float, color: Color) -> void:
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(thick, thick, a.distance_to(b))
	bm.material = _mat(color)
	mesh.mesh = bm
	mesh.position = (a + b) * 0.5
	map_root.add_child(mesh)
	var up := Vector3.RIGHT if absf((b - a).normalized().y) > 0.95 else Vector3.UP
	mesh.look_at(b, up)

func _visual_box(pos: Vector3, size: Vector3, color: Color) -> void:
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = _mat(color)
	mesh.mesh = bm
	mesh.position = pos
	map_root.add_child(mesh)

# Smooth slope/ramp between two top-surface centreline points
# (Logan 2026-12-18: stair shapes become slopes). Slab extends
# past the low end only, so the top end is flush, no step lip.
func _slope(from: Vector3, to: Vector3, width: float, color: Color,
		name := "Slope", ext := 1.2) -> void:
	var u := to - from
	var length := u.length()
	u = u / length
	var w := Vector3(-u.z, 0, u.x)
	if w.length() < 0.01:
		w = Vector3.RIGHT
	w = w.normalized()
	var n := w.cross(u).normalized()
	if n.y < 0.0:
		w = -w
		n = w.cross(u).normalized()
	var thick := 0.6
	var body := _box(map_root, Vector3.ZERO,
		Vector3(width, thick, length + ext), color, name)
	var b := Basis(w, n, u)
	if b.determinant() < 0.0:
		b = Basis(-w, n, u)
	body.transform = Transform3D(b,
		(from + to) * 0.5 - n * thick * 0.5 - u * ext * 0.5)

# Peaked/gabled roof (Logan 2026-12-18): ridge centred along X,
# slopes flush with the wall tops at the eaves, no raised rim
# or overhang past the walls (no-lips rule).
func _peaked_roof(cx: float, cz: float, w: float, d: float,
		wall_top: float, rise: float, roof_color: Color,
		wall_color: Color, name: String) -> void:
	for s in [-1.0, 1.0]:
		_slope(Vector3(cx, wall_top, cz + s * d * 0.5),
			Vector3(cx, wall_top + rise, cz), w, roof_color, name, 0.0)
	for s in [-1.0, 1.0]:
		_gable(cx + s * (w * 0.5 - 0.225), cz, d, wall_top, rise,
			wall_color, name + "Gable")

func _gable(x: float, cz: float, d: float, base: float, rise: float,
		color: Color, name: String) -> void:
	var pts: Array[Vector3] = []
	for dx in [-0.225, 0.225]:
		pts.append(Vector3(x + dx, base, cz - d * 0.5))
		pts.append(Vector3(x + dx, base, cz + d * 0.5))
		pts.append(Vector3(x + dx, base + rise, cz))
	var faces := [[0, 2, 1], [3, 4, 5], [0, 1, 4, 3], [1, 2, 5, 4],
		[2, 0, 3, 5]]
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_material(_mat(color, _tex_kind(name, color,
		Vector3(d, rise, 0.45))))
	for f in faces:
		tool.add_vertex(pts[f[0]])
		tool.add_vertex(pts[f[1]])
		tool.add_vertex(pts[f[2]])
		if f.size() == 4:
			tool.add_vertex(pts[f[0]])
			tool.add_vertex(pts[f[2]])
			tool.add_vertex(pts[f[3]])
	tool.generate_normals()
	var body := StaticBody3D.new()
	body.name = name
	var mesh := MeshInstance3D.new()
	mesh.mesh = tool.commit()
	body.add_child(mesh)
	var col := CollisionShape3D.new()
	var shape := ConvexPolygonShape3D.new()
	shape.points = PackedVector3Array(pts)
	col.shape = shape
	body.add_child(col)
	map_root.add_child(body)

func _stairs(base: Vector3, dir: Vector3, steps: int, width: float, color: Color) -> void:
	# Legacy call shape, now a smooth slope (Logan 2026-12-18).
	var top := 0.9 + float(steps - 1) * 1.8
	_slope(base - dir * 0.85, base + dir * (float(steps - 1) * 1.5 + 0.85) + Vector3(0, top, 0), width, color, "Slope")

# Verticality: towers of staggered heights, wall-run walls, bridges,
# wall-run walls and bridges. (Ziplines removed, Logan 2026-12-18.)
func _build_map_vertical() -> void:
	player_spawn = Vector3(-52, 2, 52)
	player_yaw = -PI / 4.0
	enemy_spawns = [Vector3(48, 1, -48), Vector3(-48, 1, -48), Vector3(48, 1, 48), Vector3(0, 1, -52),
		Vector3(-52, 1, 0), Vector3(52, 1, 0), Vector3(24, 1, 24), Vector3(-24, 1, -24)]
	cover_points = []
	var ground := Color(0.42, 0.46, 0.5)
	var concrete := Color(0.58, 0.57, 0.55)
	var dark := Color(0.3, 0.32, 0.36)
	var accent := Color(0.95, 0.55, 0.15)
	var roof := Color(0.4, 0.42, 0.46)
	_box(map_root, Vector3(0, -0.5, 0), Vector3(124, 1, 124), ground, "Ground")
	for s in [-1, 1]:
		_box(map_root, Vector3(0, 10, s * 61), Vector3(124, 20, 2), dark, "Perimeter")
		_box(map_root, Vector3(s * 61, 10, 0), Vector3(2, 20, 124), dark, "Perimeter")
	# OOB borders removed (Logan #77): _oob_check respawns instead
	# Towers: [x, z, height, footprint]
	var towers := [[-40, -40, 26, 14], [40, -40, 20, 14], [-40, 40, 20, 14], [40, 40, 26, 14],
		[0, 0, 32, 16], [-40, 0, 14, 12], [40, 0, 14, 12], [0, -40, 16, 12], [0, 40, 16, 12]]
	for tw in towers:
		var h := float(tw[2])
		var half0 := float(tw[3]) * 0.5
		# Enterable tower: hollow atrium, doors on the centre-facing
		# sides, lobby dressing; wall-climb the atrium up
		# through a roof hatch. Roof flush with walls (no overhangs).
		var door_x := "W" if float(tw[0]) > 0 else "E"
		var door_z := "N" if float(tw[1]) > 0 else "S"
		if float(tw[0]) == 0.0 and float(tw[1]) == 0.0:
			door_x = "E"
			door_z = "S"
		_building(float(tw[0]), float(tw[1]), float(tw[3]), h, float(tw[3]),
			concrete, "Tower", [door_x, door_z], roof, false)
		_roof_hatch(float(tw[0]), float(tw[1]), float(tw[3]), float(tw[3]),
			h - 0.4, 0.8, roof, "TowerRoof",
			float(tw[0]) + half0 - 2.6, float(tw[1]) + half0 - 2.6)
		_box(map_root, Vector3(tw[0], h + 0.8, tw[1]), Vector3(3, 1.6, 3), accent, "RoofUnit")
		_interior_props(float(tw[0]), float(tw[1]), float(tw[3]), float(tw[3]), "lobby")
		# Interior light strips up the atrium + balcony ledges
		for ly in range(7, int(h) - 2, 7):
			_glow_box(Vector3(float(tw[0]) - half0 + 0.55, float(ly), float(tw[1])),
				Vector3(0.14, 2.6, 0.5), Color(0.45, 0.85, 0.95))
		# Roofs reached by wall-running/climbing the tower walls
		# (ziplines removed entirely, Logan 2026-12-18).
	# Bridges between tower roofs
	_box(map_root, Vector3(-20, 19.65, -40), Vector3(28, 0.7, 4), roof, "Bridge")
	_box(map_root, Vector3(20, 19.65, 40), Vector3(28, 0.7, 4), roof, "Bridge")
	_box(map_root, Vector3(0, 15.65, -20), Vector3(4, 0.7, 28), roof, "Bridge")
	_box(map_root, Vector3(0, 15.65, 20), Vector3(4, 0.7, 28), roof, "Bridge")
	# Long parallel wall-run walls at ground level
	for s in [-1, 1]:
		_box(map_root, Vector3(s * 20, 4, -14), Vector3(1.2, 8, 44), dark, "WallRunWall")
		_box(map_root, Vector3(s * 20, 4, 20), Vector3(1.2, 8, 32), dark, "WallRunWall")
		_box(map_root, Vector3(-14, 4, s * 20), Vector3(32, 8, 1.2), dark, "WallRunWall")
		_box(map_root, Vector3(20, 4, s * 20), Vector3(32, 8, 1.2), dark, "WallRunWall")
	# Ground cover blocks
	for p in [Vector3(-24, 1.5, 24), Vector3(24, 1.5, -24), Vector3(-24, 1.5, -8), Vector3(24, 1.5, 8), Vector3(8, 1.5, 32), Vector3(-8, 1.5, -32)]:
		_box(map_root, p, Vector3(5, 3, 3), accent, "Cover")
		cover_points.append(p + Vector3(3.6, -0.5, 0))
		cover_points.append(p + Vector3(-3.6, -0.5, 0))
		cover_points.append(p + Vector3(0, -0.5, 2.8))
		cover_points.append(p + Vector3(0, -0.5, -2.8))
	# No ramps in Verticality (Logan, 2026-12-19): mid-tower
	# roofs are reached like every other tower -- enter the
	# atrium and wall-climb out the roof hatch, or wall-run/
	# climb the exterior walls.
	_detail_vertical()
	_sky_props(70.0, Color(0.36, 0.44, 0.55))

# Hollow silo: ring of tangent wall segments, base door on the south
# face, top opening on the south face onto the platform ring.
func _silo(cx: float, cz: float, color: Color, roof: Color) -> void:
	var radius := 6.0
	var segs := 16
	for band in [[0.0, 34.0], [34.0, 38.0]]:
		var y0 := float(band[0])
		var y1 := float(band[1])
		for i in segs:
			var ang := float(i) / float(segs) * TAU
			var dir := Vector3(sin(ang), 0, cos(ang))
			# South segment (dir +Z, i=0): door gap low, exit gap high
			if i == 0:
				if y0 == 0.0:
					# Lintel over the door + door frame
					_box(map_root, Vector3(cx, (3.4 + y1) * 0.5, cz + radius),
						Vector3(2.6, y1 - 3.4, 0.5), color, "Silo")
					_detail(Vector3(cx - 1.45, 1.7, cz + radius), Vector3(0.3, 3.4, 0.7), Color(0.2, 0.21, 0.24))
					_detail(Vector3(cx + 1.45, 1.7, cz + radius), Vector3(0.3, 3.4, 0.7), Color(0.2, 0.21, 0.24))
					_detail(Vector3(cx, 3.55, cz + radius), Vector3(3.2, 0.3, 0.7), Color(0.2, 0.21, 0.24))
				continue
			var seg_w := 2.0 * PI * radius / float(segs) + 0.25
			var body := _box(map_root, Vector3(cx, (y0 + y1) * 0.5, cz) + dir * radius,
				Vector3(seg_w, y1 - y0, 0.5), color, "Silo")
			body.rotation.y = ang
	_cone(Vector3(cx, 41, cz), 6.6, 6.0, roof)
	_cyl(Vector3(cx, 38.4, cz), 7.4, 0.8, roof, "SiloPlatform")
	# Exterior spiral climb to the top platform (replaces the
	# ziplines, Logan 2026-12-18): 14 platforms, +2.55 m each
	# (double-jumpable), two full turns, final step flush with
	# the platform disc top (38.8) on the south face.
	for i in 14:
		var ang := 0.5 + float(i) * TAU * 2.0 / 14.0
		var dir := Vector3(sin(ang), 0, cos(ang))
		var plat := _box(map_root, Vector3(cx, 2.8 + float(i) * 2.55, cz) + dir * 7.8,
			Vector3(3.4, 0.6, 2.8), roof, "SiloClimb")
		plat.rotation.y = ang
		_detail(Vector3(cx, 3.15 + float(i) * 2.55, cz) + dir * 9.1,
			Vector3(3.4, 0.12, 0.25), Color(0.95, 0.55, 0.15), ang)
	var top_step := _box(map_root, Vector3(cx, 38.5, cz + 7.8),
		Vector3(3.6, 0.6, 2.8), roof, "SiloClimbTop")
	top_step.rotation.y = 0.0
	_detail(Vector3(cx, 0.05, cz), Vector3(11, 0.1, 11), color.darkened(0.45), 0.0, "floor")
	# Grain piles + crates inside (climb is outside now)
	_cone(Vector3(cx - 2.5, 1.1, cz - 2.5), 2.6, 2.2, Color(0.82, 0.68, 0.32))
	_cone(Vector3(cx + 2.8, 0.9, cz - 1.5), 2.1, 1.8, Color(0.78, 0.62, 0.3))
	_box(map_root, Vector3(cx - 3.6, 0.8, cz + 2.6), Vector3(1.7, 1.6, 1.7),
		Color(0.72, 0.5, 0.28), "Crate")
	nav_extra_points.append(Vector3(cx, 1, cz))
	nav_extra_points.append(Vector3(cx, 1, cz + radius + 2.4))
	nav_extra_points.append(Vector3(cx, 1, cz + radius - 2.4))

# Homestead: large open farm, tall silo, barn, farmhouse, fences, hay.
func _build_map_homestead() -> void:
	player_spawn = Vector3(-78, 2, 54)
	player_yaw = -PI / 2.0
	enemy_spawns = [Vector3(70, 1, -50), Vector3(40, 1, 40), Vector3(-40, 1, -44), Vector3(72, 1, 30),
		Vector3(0, 1, -56), Vector3(-64, 1, -20), Vector3(24, 1, -24), Vector3(-16, 1, 28)]
	cover_points = []
	var grass := Color(0.36, 0.52, 0.28)
	var dirt := Color(0.55, 0.44, 0.3)
	var barn_c := Color(0.62, 0.24, 0.18)
	var wood := Color(0.52, 0.38, 0.24)
	var roof := Color(0.36, 0.34, 0.36)
	var white := Color(0.85, 0.83, 0.78)
	var silo_c := Color(0.72, 0.74, 0.76)
	_box(map_root, Vector3(0, -0.5, 0), Vector3(180, 1, 140), grass, "Ground")
	_box(map_root, Vector3(0, 0.02, 0), Vector3(180, 0.08, 9), dirt, "DirtRoad")
	_box(map_root, Vector3(-30, 0.02, 0), Vector3(9, 0.08, 140), dirt, "DirtRoad2")
	for s in [-1, 1]:
		_box(map_root, Vector3(0, 3, s * 69), Vector3(180, 6, 2), wood, "Perimeter")
		_box(map_root, Vector3(s * 89, 3, 0), Vector3(2, 6, 140), wood, "Perimeter")
	# OOB borders removed (Logan #77): _oob_check respawns instead
	# Tall silo: hollow ring, base door, exterior spiral climb
	# to the top platform, cone cap (no ziplines, Logan).
	_silo(34, -34, silo_c, roof)
	# Barn: enterable, big south doors, loft floor + interior stairs.
	# Roof slabs flush with the walls: no overhang (Logan).
	_building(-18, -34, 30, 10, 20, barn_c, "Barn",
		[["S", 0, 9, 6.5], "N", "E", "W"], roof, false)
	# Peaked roof: ridge y=17 centred, eaves flush with wall top
	# y=10, no rim/overhang (Logan, 2026-12-18).
	_peaked_roof(-18, -34, 30, 20, 10, 7.0, roof, barn_c, "BarnRoof")
	# Loft floor over the north half + stairs up inside the west wall
	_box(map_root, Vector3(-18, 6.1, -39), Vector3(29, 0.5, 9.5), wood, "BarnLoft")
	_slope(Vector3(-30, 0, -25.5), Vector3(-30, 6.35, -34.3), 3.5, wood, "LoftSlope")
	_detail(Vector3(-18, 7.0, -34.2), Vector3(29, 0.16, 0.16), wood)
	_interior_props(-18, -34, 30, 20, "barn")
	_cyl(Vector3(-26, 7.6, -40), 1.6, 3.0, Color(0.82, 0.68, 0.32), "HayBale")
	_cyl(Vector3(-10, 7.6, -40), 1.6, 3.0, Color(0.82, 0.68, 0.32), "HayBale")
	# Exterior slope to the barn south eave, then up the roof slope
	_slope(Vector3(-24, 0, -11), Vector3(-24, 10, -23.8), 5, wood, "BarnRoofSlope")
	# Farmhouse: enterable, rooms downstairs, upper floor + stairs
	_building(-52, 30, 22, 8, 16, white, "Farmhouse", ["S", "N"], roof, false)
	# Peaked roof: ridge y=13.6 centred, eaves flush with wall
	# top y=8, no rim/overhang (Logan, 2026-12-18).
	_peaked_roof(-52, 30, 22, 16, 8, 5.6, roof, white, "HouseRoof")
	# Interior partition with a doorway gap + upper floor (stairwell
	# opening over the east strip) + stairs
	_wall(-47, 30, 15, 4.2, 0.35, false, white.darkened(0.12), "HouseWall",
		[[2.5, 2.2, 0.0, 3.0]], 0.0)
	_box(map_root, Vector3(-55.5, 4.35, 30), Vector3(15, 0.5, 15.2), wood, "HouseFloor")
	_slope(Vector3(-44, 0, 37.5), Vector3(-44, 4.6, 30), 3.2, wood, "HouseSlope")
	_box(map_root, Vector3(-46.5, 4.35, 30), Vector3(5, 0.5, 3.2), wood, "HouseLanding")
	_box(map_root, Vector3(-58, 5.1, 26), Vector3(4.4, 1.0, 2.4), Color(0.55, 0.45, 0.6), "Bed")
	_box(map_root, Vector3(-58, 5.1, 34), Vector3(4.4, 1.0, 2.4), Color(0.4, 0.55, 0.5), "Bed")
	_box(map_root, Vector3(-50, 5.2, 30), Vector3(2.2, 1.2, 3.4), wood, "Shelf")
	_interior_props(-52, 30, 22, 16, "house")
	_box(map_root, Vector3(-52, 2.6, 40), Vector3(20, 0.7, 5), wood, "Porch")
	_box(map_root, Vector3(-52, 5.6, 40.5), Vector3(21, 0.5, 6), roof, "PorchRoof")
	for px in [-60, -44]:
		_box(map_root, Vector3(px, 1.3, 42), Vector3(0.6, 2.6, 0.6), wood, "PorchPost")
		_box(map_root, Vector3(px, 4.2, 42), Vector3(0.6, 2.6, 0.6), wood, "PorchPost")
	# Shed + coop: enterable, flush roofs, dressed interiors
	_building(58, 34, 16, 5, 12, wood, "Shed", ["S", "W"], roof, true)
	_interior_props(58, 34, 16, 12, "shed")
	_building(64, -8, 12, 4.5, 9, barn_c, "Coop", ["S", "E"], roof, true)
	_interior_props(64, -8, 12, 9, "coop")
	for lx in [-3.0, 3.0]:
		for lz in [-3.0, 3.0]:
			_box(map_root, Vector3(-64 + lx, 9, -44 + lz), Vector3(0.7, 18, 0.7), wood, "WindmillLeg")
	_box(map_root, Vector3(-64, 18.4, -44), Vector3(9, 0.8, 9), roof, "WindmillPlatform")
	# Fences (wall-run / cover lines) with gaps
	for fx in [-60, -36, 12, 36, 60]:
		_box(map_root, Vector3(fx, 1.1, 14), Vector3(18, 2.2, 0.5), wood, "Fence")
		_box(map_root, Vector3(fx, 1.1, -14), Vector3(18, 2.2, 0.5), wood, "Fence")
	for fz in [-44, -22, 22, 44]:
		_box(map_root, Vector3(8, 1.1, fz), Vector3(0.5, 2.2, 16), wood, "Fence")
	# Hay bales + crates + tractor-ish block
	for p in [Vector3(-8, 1.6, 34), Vector3(18, 1.6, 44), Vector3(48, 1.6, 8), Vector3(-44, 1.6, -12),
			Vector3(6, 1.6, -40), Vector3(70, 1.6, -34), Vector3(-70, 1.6, 8), Vector3(28, 1.6, 22)]:
		_cyl(p, 1.7, 3.2, Color(0.82, 0.68, 0.32), "HayBale")
		cover_points.append(p + Vector3(2.8, -0.6, 0))
		cover_points.append(p + Vector3(-2.8, -0.6, 0))
		cover_points.append(p + Vector3(0, -0.6, 2.8))
		cover_points.append(p + Vector3(0, -0.6, -2.8))
	_box(map_root, Vector3(44, 1.4, 52), Vector3(7, 2.8, 3.4), Color(0.25, 0.5, 0.25), "Tractor")
	_box(map_root, Vector3(42, 3.6, 52), Vector3(3, 2.2, 3), Color(0.2, 0.22, 0.24), "TractorCab")
	for p in [Vector3(-18, 1, -20), Vector3(34, 1, -24), Vector3(-52, 1, 20), Vector3(58, 1, 26)]:
		cover_points.append(p)
	_detail_homestead()
	_sky_props(100.0, Color(0.4, 0.5, 0.42))

# --- Map detail pass (Logan: more detailed maps, keep performance) ---
# All detail is visual-only (no collision bodies), materials are
# cached/shared via _mat, and node counts stay modest (~150/map),
# so nav, movement and frame cost are basically unchanged.
func _detail(pos: Vector3, size: Vector3, color: Color, rot_y := 0.0, kind := "") -> void:
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	if kind == "" and maxf(size.x, maxf(size.y, size.z)) >= 5.0 and color.a > 0.9:
		kind = _tex_kind("detail", color, size)
	bm.material = _mat(color, kind)
	mesh.mesh = bm
	mesh.position = pos
	mesh.rotation.y = rot_y
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.extra_cull_margin = 1.0
	map_root.add_child(mesh)

func _detail_rot(pos: Vector3, size: Vector3, color: Color, rot: Vector3) -> void:
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = _mat(color)
	mesh.mesh = bm
	mesh.position = pos
	mesh.rotation = rot
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.extra_cull_margin = 1.0
	map_root.add_child(mesh)

func _detail_cyl(pos: Vector3, radius: float, height: float, color: Color) -> void:
	var mesh := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = 12
	cm.material = _mat(color)
	mesh.mesh = cm
	mesh.position = pos
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.extra_cull_margin = 1.0
	map_root.add_child(mesh)

func _sign(text: String, pos: Vector3, rot_y: float, color: Color, font := 96) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = font
	l.pixel_size = 0.012
	l.modulate = color
	l.outline_size = 8
	l.outline_modulate = Color(0.08, 0.09, 0.1)
	l.position = pos
	l.rotation.y = rot_y
	l.no_depth_test = false
	map_root.add_child(l)

func _lamp(pos: Vector3, height := 5.0) -> void:
	_detail(pos + Vector3(0, height * 0.5, 0), Vector3(0.22, height, 0.22), Color(0.22, 0.24, 0.27))
	_detail(pos + Vector3(0, height + 0.15, 0), Vector3(0.7, 0.3, 0.7), Color(1.0, 0.85, 0.45))

func _tree(pos: Vector3, s := 1.0) -> void:
	_detail_cyl(pos + Vector3(0, 1.1 * s, 0), 0.28 * s, 2.2 * s, Color(0.4, 0.3, 0.2))
	_cone(pos + Vector3(0, 3.6 * s, 0), 1.9 * s, 3.6 * s, Color(0.22, 0.42, 0.24))
	_cone(pos + Vector3(0, 5.4 * s, 0), 1.3 * s, 2.6 * s, Color(0.27, 0.5, 0.28))

func _barrels(base: Vector3) -> void:
	var cols := [Color(0.2, 0.4, 0.65), Color(0.7, 0.35, 0.15), Color(0.35, 0.38, 0.4)]
	for i in 3:
		_detail_cyl(base + Vector3(float(i) * 1.05, 0.55, float(i % 2) * 0.7), 0.45, 1.1, cols[i])

func _detail_greybox() -> void:
	var glass := Color(0.16, 0.3, 0.38)
	var stripe := Color(0.9, 0.5, 0.16)
	var pale := Color(0.82, 0.8, 0.74)
	# Corridor centre dashes + edge lines
	for i in range(-5, 6):
		for sz in [-1, 1]:
			_detail(Vector3(float(i) * 10.0, 0.06, sz * 19), Vector3(5.5, 0.1, 0.55),
				stripe if i % 2 == 0 else pale)
	for sz in [-1, 1]:
		_detail(Vector3(0, 0.05, sz * 13.2), Vector3(118, 0.09, 0.4), pale)
		_detail(Vector3(0, 13.9, sz * 31.9), Vector3(176, 0.7, 0.2), stripe)
		for i in range(-5, 6):
			_detail(Vector3(float(i) * 16.0, 8, sz * 31.9), Vector3(0.7, 16, 0.2), Color(0.42, 0.39, 0.34))
	# Spine buildings: window strips, accent band, roof vents/antennas, signs
	var names := ["PUMP", "IRRIGATION", "PRESSURE", "CONTROL"]
	var spine_x := [-46, -23, 23, 46]
	for bi in spine_x.size():
		var bx: float = spine_x[bi]
		for sz in [-1, 1]:
			_detail(Vector3(bx, 4.4, sz * 9.06), Vector3(13, 1.5, 0.15), glass)
			_detail(Vector3(bx, 5.65, sz * 9.06), Vector3(18, 0.4, 0.15), stripe)
			_sign(names[bi], Vector3(bx, 3.85, sz * 9.25), 0.0 if sz > 0 else PI, pale, 80)
		_detail_cyl(Vector3(bx + 5, 6.5, 4), 0.9, 1.4, Color(0.45, 0.48, 0.5))
		_detail(Vector3(bx - 7, 8.2, -6), Vector3(0.16, 4.4, 0.16), Color(0.25, 0.27, 0.3))
		_detail(Vector3(bx - 7, 10.5, -6), Vector3(0.4, 0.4, 0.4), Color(0.9, 0.2, 0.15))
	for sz in [-1, 1]:
		_sign("STORAGE", Vector3(0, 4.05, sz * 7.25), 0.0 if sz > 0 else PI, pale, 72)
		_detail(Vector3(0, 4.25, sz * 7.56), Vector3(17, 0.35, 0.15), stripe)
	# Containers + barrels + lamps in basins/corridors
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			var cc := Color(0.15, 0.45, 0.5) if sz > 0 else Color(0.65, 0.32, 0.16)
			_box(map_root, Vector3(sx * 59, 1.3, sz * 29.6), Vector3(7, 2.6, 2.8), cc, "Container")
			for r in range(-2, 3):
				_detail(Vector3(sx * 59 + float(r) * 1.3, 1.3, sz * 29.6 - sz * 1.45), Vector3(0.28, 2.6, 0.12),
					cc.darkened(0.25))
			_barrels(Vector3(sx * 58, 0, sz * 8))
	for lx in [-45, -15, 15, 45]:
		for sz in [-1, 1]:
			_lamp(Vector3(lx, 0, sz * 24.6), 5.5)
	# Bridge hazard stripes
	for bx in [-34, 0, 34]:
		for sz in [-1, 1]:
			_detail(Vector3(bx, 6.65, sz * 19), Vector3(5.2, 0.12, 1.1), stripe)

func _detail_vertical() -> void:
	var glass := Color(0.2, 0.42, 0.55)
	var lit := Color(1.0, 0.8, 0.45)
	var stripe := Color(0.95, 0.55, 0.15)
	var towers := [[-40, -40, 26, 14], [40, -40, 20, 14], [-40, 40, 20, 14], [40, 40, 26, 14],
		[0, 0, 32, 16], [-40, 0, 14, 12], [40, 0, 14, 12], [0, -40, 16, 12], [0, 40, 16, 12]]
	for ti in towers.size():
		var tw: Array = towers[ti]
		var h := float(tw[2])
		var half := float(tw[3]) * 0.5
		# Window strips on two faces, some lit
		var floor_i := 0
		var fy := 5.0
		while fy < h - 1.5:
			var wc := lit if (floor_i + ti) % 3 == 0 else glass
			_detail(Vector3(tw[0], fy, tw[1] + half + 0.06), Vector3(float(tw[3]) * 0.62, 1.3, 0.14), wc)
			_detail(Vector3(tw[0] + half + 0.06, fy, tw[1]), Vector3(0.14, 1.3, float(tw[3]) * 0.62),
				glass if (floor_i + ti) % 3 == 0 else wc)
			fy += 6.0
			floor_i += 1
		# Corner accent + antenna on taller towers (no roof-edge
		# trim lip on building tops -- Logan, 2026-12-18)
		_detail(Vector3(tw[0] + half - 0.3, h * 0.5, tw[1] + half + 0.05), Vector3(0.6, h, 0.14), stripe)
		if h >= 20.0:
			_detail(Vector3(tw[0] - half + 1.5, h + 2.6, tw[1] - half + 1.5), Vector3(0.18, 5.2, 0.18), Color(0.25, 0.27, 0.3))
			_detail(Vector3(tw[0] - half + 1.5, h + 5.3, tw[1] - half + 1.5), Vector3(0.45, 0.45, 0.45), Color(0.9, 0.2, 0.15))
	# Plaza roads + centre dashes
	_detail(Vector3(0, 0.04, 0), Vector3(124, 0.08, 9), Color(0.32, 0.34, 0.38))
	_detail(Vector3(0, 0.05, 0), Vector3(9, 0.08, 124), Color(0.32, 0.34, 0.38))
	for i in range(-5, 6):
		if i == 0:
			continue
		_detail(Vector3(float(i) * 11.0, 0.1, 0), Vector3(5, 0.08, 0.5), Color(0.9, 0.85, 0.7))
		_detail(Vector3(0, 0.1, float(i) * 11.0), Vector3(0.5, 0.08, 5), Color(0.9, 0.85, 0.7))
	# Lamps, trees, planters around the plaza
	for p in [Vector3(-14, 0, -14), Vector3(14, 0, -14), Vector3(-14, 0, 14), Vector3(14, 0, 14),
			Vector3(-52, 0, 0), Vector3(52, 0, 0), Vector3(0, 0, -52), Vector3(0, 0, 52)]:
		_lamp(p, 6.0)
	for p in [Vector3(-26, 0, -26), Vector3(26, 0, -26), Vector3(-26, 0, 26), Vector3(26, 0, 26),
			Vector3(-52, 0, -20), Vector3(52, 0, 20), Vector3(-20, 0, 52), Vector3(20, 0, -52)]:
		_detail(p + Vector3(0, 0.5, 0), Vector3(3.4, 1.0, 3.4), Color(0.45, 0.42, 0.4))
		_tree(p + Vector3(0, 0.8, 0), 0.9)
	# Wall-run wall accent tops
	for s in [-1, 1]:
		_detail(Vector3(s * 20, 8.15, -14), Vector3(1.5, 0.3, 44), stripe)
		_detail(Vector3(s * 20, 8.15, 20), Vector3(1.5, 0.3, 32), stripe)
		_detail(Vector3(-14, 8.15, s * 20), Vector3(32, 0.3, 1.5), stripe)
		_detail(Vector3(20, 8.15, s * 20), Vector3(32, 0.3, 1.5), stripe)

func _detail_homestead() -> void:
	var white := Color(0.9, 0.88, 0.82)
	var warm := Color(1.0, 0.82, 0.5)
	# Crop field strips (south-east) + ploughed field (north-east)
	for i in 7:
		_detail(Vector3(52, 0.07, 18 + float(i) * 6.5), Vector3(58, 0.12, 3.6),
			Color(0.45, 0.62, 0.25) if i % 2 == 0 else Color(0.55, 0.45, 0.28),
			0.0, "grass" if i % 2 == 0 else "dirt")
	for i in 5:
		_detail(Vector3(56, 0.07, -58 + float(i) * 5.5), Vector3(52, 0.12, 3.0), Color(0.5, 0.4, 0.26), 0.0, "dirt")
	# Trees around edges and near buildings
	for p in [Vector3(-78, 0, -56), Vector3(-58, 0, -58), Vector3(76, 0, 56), Vector3(58, 0, 58),
			Vector3(-80, 0, 44), Vector3(80, 0, -52), Vector3(-36, 0, 52), Vector3(16, 0, -58),
			Vector3(-72, 0, -8), Vector3(78, 0, 18)]:
		_tree(p, 1.25)
	for p in [Vector3(-40, 0, 18), Vector3(24, 0, 34), Vector3(-8, 0, -52), Vector3(66, 0, -44)]:
		_cone(p + Vector3(0, 1.0, 0), 1.5, 2.0, Color(0.3, 0.52, 0.28))
	# Silo bands + ladder rails
	for by in [8.0, 16.0, 24.0, 32.0]:
		_detail_cyl(Vector3(34, by, -34), 6.12, 0.5, Color(0.55, 0.58, 0.62))
	_detail(Vector3(27.6, 19, -35.2), Vector3(0.18, 38, 0.18), Color(0.3, 0.32, 0.35))
	_detail(Vector3(27.6, 19, -32.8), Vector3(0.18, 38, 0.18), Color(0.3, 0.32, 0.35))
	_sign("HOMESTEAD", Vector3(34, 30, -27.7), 0.0, white, 110)
	# Barn trim: white frame around the big doorway, loft windows
	_detail(Vector3(-18, 6.85, -23.95), Vector3(10.2, 0.55, 0.2), white)
	for wx in [-23.1, -12.9]:
		_detail(Vector3(wx, 3.25, -23.95), Vector3(0.55, 6.5, 0.2), white)
	for wx in [-28, -8]:
		_detail(Vector3(wx, 8.2, -23.95), Vector3(2.6, 2.2, 0.2), warm)
	_sign("BARN", Vector3(-18, 8.6, -23.8), 0.0, white, 96)
	# Farmhouse windows, chimney, porch lamp
	for wx in [-58, -52, -46]:
		_detail(Vector3(wx, 6.2, 38.05), Vector3(2.4, 2.4, 0.2), warm)
	_detail(Vector3(-46, 14.2, 30), Vector3(2.2, 3.2, 2.2), Color(0.55, 0.32, 0.26))
	_lamp(Vector3(-52, 0, 46), 4.0)
	# Windmill blades
	for i in 4:
		var ang := float(i) * PI * 0.5 + 0.4
		_detail_rot(Vector3(-64 + cos(ang) * 3.4, 20.5 + sin(ang) * 3.4, -39.5),
			Vector3(1.1, 6.4, 0.15), Color(0.75, 0.77, 0.8), Vector3(0, 0, ang + PI * 0.5))
	_detail_cyl(Vector3(-64, 20.5, -39.5), 0.7, 0.6, Color(0.4, 0.42, 0.45))
	# Power poles along the dirt road, barrels/crates by the barn, trough
	for px in [-70, -35, 0, 35, 70]:
		_detail(Vector3(px, 4.5, 7.5), Vector3(0.4, 9, 0.4), Color(0.42, 0.33, 0.24))
		_detail(Vector3(px, 8.6, 7.5), Vector3(3.6, 0.3, 0.3), Color(0.42, 0.33, 0.24))
	_barrels(Vector3(-34, 0, -20))
	_box(map_root, Vector3(-2, 0.7, -20), Vector3(5, 1.4, 2), Color(0.35, 0.5, 0.6), "Trough")
	_detail(Vector3(-2, 1.45, -20), Vector3(4.6, 0.15, 1.6), Color(0.4, 0.65, 0.8))
	for i in range(-4, 5):
		_detail(Vector3(float(i) * 18.0, 0.1, 0), Vector3(7, 0.08, 0.6), Color(0.85, 0.8, 0.7))

func _detail_dev() -> void:
	_sign("PRACTICE: flick drill · tracking lane · slide-hop gate", Vector3(0, 6.0, 18), PI, Color(0.35, 0.9, 1.0), 64)
	var stripe := Color(0.95, 0.55, 0.15)
	var pale := Color(0.85, 0.87, 0.9)
	# Lane lines under each target + distance signs
	for i in 8:
		var x := -17.5 + float(i) * 5.0
		_detail(Vector3(x, 0.05, 4), Vector3(0.35, 0.09, 52), Color(0.55, 0.58, 0.62))
		_detail(Vector3(x, 3.4, -17.1), Vector3(3.2, 4.4, 0.2), Color(0.75, 0.78, 0.82))
		_detail(Vector3(x, 3.4, -16.95), Vector3(1.7, 2.4, 0.15), Color(0.8, 0.25, 0.2))
	for i in 6:
		var z := 20.0 - float(i) * 8.0
		_sign(str(8 + i * 8) + "m", Vector3(-27, 2.6, z), PI * 0.5, pale, 72)
	_sign("DEV RANGE", Vector3(0, 8.2, -17.2), 0.0, stripe, 120)
	# Side wall panel stripes + overhead light bars
	for s in [-1, 1]:
		for i in range(-4, 5):
			_detail(Vector3(s * 32.9, 5, float(i) * 9.0), Vector3(0.2, 10, 0.7), Color(0.36, 0.39, 0.44))
		_detail(Vector3(s * 32.9, 8.6, 0), Vector3(0.2, 0.6, 80), stripe)
	for i in 5:
		var z := 24.0 - float(i) * 14.0
		_detail(Vector3(0, 11.5, z), Vector3(40, 0.35, 1.2), Color(0.3, 0.32, 0.36))
		_detail(Vector3(0, 11.25, z), Vector3(38, 0.18, 0.8), Color(1.0, 0.92, 0.75))
	_barrels(Vector3(-29, 0, 30))
	_barrels(Vector3(27, 0, 30))
	_detail(Vector3(-29, 1.1, 18), Vector3(3, 2.2, 3), Color(0.6, 0.45, 0.25))
	_detail(Vector3(29, 1.1, 18), Vector3(3, 2.2, 3), Color(0.6, 0.45, 0.25))

# Dev range: flat lane, row of stationary enemy targets.
func _build_map_dev() -> void:
	player_spawn = Vector3(0, 2, 26)
	player_yaw = 0.0
	enemy_spawns = []
	for i in 8:
		enemy_spawns.append(Vector3(-17.5 + float(i) * 5.0, 1, -12))
	cover_points = []
	var ground := Color(0.4, 0.42, 0.45)
	var dark := Color(0.28, 0.3, 0.34)
	var accent := Color(0.95, 0.55, 0.15)
	_box(map_root, Vector3(0, -0.5, 0), Vector3(70, 1, 80), ground, "Ground")
	for s in [-1, 1]:
		_box(map_root, Vector3(0, 5, s * 39), Vector3(70, 10, 2), dark, "Perimeter")
		_box(map_root, Vector3(s * 34, 5, 0), Vector3(2, 10, 80), dark, "Perimeter")
	# OOB borders removed (Logan #77): _oob_check respawns instead
	# Distance markers down the lane
	for i in 6:
		var z := 20.0 - float(i) * 8.0
		_detail(Vector3(0, 0.06, z), Vector3(44, 0.1, 0.6), accent)
		_box(map_root, Vector3(-24, 1, z), Vector3(1, 2, 1), dark, "RangePost")
		_box(map_root, Vector3(24, 1, z), Vector3(1, 2, 1), dark, "RangePost")
	_box(map_root, Vector3(0, 3, -18), Vector3(48, 6, 1.5), dark, "Backstop")
	# Enterable range hut on the west side
	_building(-26, 24, 10, 4.5, 8, Color(0.5, 0.52, 0.55), "RangeHut",
		["E", "S"], Color(0.36, 0.38, 0.42), true)
	_interior_props(-26, 24, 10, 8, "shed")
	_sign("RANGE HUT", Vector3(-20.8, 3.6, 24), PI * 0.5, accent, 72)
	_detail_dev()
	_sky_props(55.0, Color(0.32, 0.4, 0.46))

# --- Enemy pilots (replace static dummies; still in group "dummy"
# so aim assist / Smart Pistol / damage routes keep working) ---
# Low-poly procedural pilot: helmet+visor, torso rig, arms holding a
# rifle, animated legs. AI: seek player, keep 11-19 m, strafe with
# direction changes, dash to cover when hurt/under fire, burst fire
# with reaction time + accuracy falloff. Waves scale HP/accuracy.
const RISE_SPAWNS := [Vector3(-30, 1, 19), Vector3(30, 1, -19), Vector3(-58, 1, -14),
	Vector3(58, 1, 14), Vector3(-14, 1, -19), Vector3(14, 1, 19), Vector3(0, 1, -19), Vector3(44, 1, -19)]

func _enemy_part(parent: Node, size: Vector3, pos: Vector3, color: Color, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = _mat(color)
	mi.mesh = bm
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

func _spawn_dummies() -> void:
	for i in enemy_spawns.size():
		var d := CharacterBody3D.new()
		d.name = "EnemyPilot"
		d.position = enemy_spawns[i]
		d.set_meta("hp", 100.0)
		d.add_to_group("dummy")
		d.floor_snap_length = 0.4
		var col := CollisionShape3D.new()
		var shape := CapsuleShape3D.new()
		shape.radius = 0.38
		shape.height = 1.8
		col.shape = shape
		d.add_child(col)
		var body := Node3D.new()
		body.name = "Body"
		d.add_child(body)
		# Animated pilot model (red clothing variant of Logan's pilot).
		# Model origin is at the feet, faces -Z, ~1.93 m tall: scale to
		# the 1.8 m capsule and drop so feet sit at capsule bottom.
		# Head/visor lands above +0.52, keeping the headshot zone valid.
		var pilot: Node3D = ENEMY_PILOT_SCENE.instantiate()
		pilot.name = "PilotModel"
		pilot.scale = Vector3.ONE * 0.93
		pilot.position = Vector3(0, -0.90, 0)
		pilot.rotation.y = PI  # model faces +Z; body look is -Z
		body.add_child(pilot)
		# GPU-skinned mesh is invisible on Logan's PowerVR/GLES3 phone;
		# rigid per-bone parts render like the (working) gun GLBs.
		PilotRigid.make_rigid(pilot, true)
		var anim: AnimationPlayer = pilot.find_child("AnimationPlayer", true, false)
		if anim:
			for a_name in anim.get_animation_list():
				anim.get_animation(a_name).loop_mode = Animation.LOOP_LINEAR
			anim.play("idle")
			anim.seek(randf() * 0.8, true)
		# Rifle in the right hand via bone attachment
		var skel: Skeleton3D = pilot.find_child("Skeleton3D", true, false)
		if skel and skel.find_bone("Hand_R") >= 0:
			var attach := BoneAttachment3D.new()
			attach.bone_name = "Hand_R"
			skel.add_child(attach)
			var rifle: Node3D = ENEMY_RIFLE_SCENE.instantiate()
			rifle.scale = Vector3.ONE * 0.9
			rifle.rotation = Vector3(0, PI, 0)
			attach.add_child(rifle)
		add_child(d)
		enemies.append({"idx": i, "body": d, "visual": body, "anim": anim, "anim_state": "idle", "dead": false, "dead_t": 0.0,
			"strafe_dir": 1.0 if i % 2 == 0 else -1.0, "strafe_t": randf_range(0.8, 2.2),
			"react_t": 0.0, "burst": 0, "shot_t": randf_range(0.5, 1.5), "cover_t": 0.0,
			"cover_pos": Vector3.ZERO, "hurt_t": 0.0, "anim_t": randf() * 6.0, "los_t": randf() * 0.2,
			"los": false, "stuck_t": 0.0, "last_pos": d.position, "mode": "", "mode_t": 0.0,
			"mode_cd": randf_range(2.0, 6.0), "mode_dir": Vector3.ZERO, "wall_side": 1.0, "wall_y": 0.0,
			"wall_normal": Vector3.ZERO, "wall_point": Vector3.ZERO,
			"path": [], "path_i": 0, "repath_t": randf() * 0.5, "goal": Vector3.ZERO,
			"last_known": d.position, "last_seen_t": 99.0, "state": "advance", "state_t": randf_range(3.0, 7.0),
			"reposition_t": 0.0, "search_goal": Vector3.ZERO, "pref_range": randf_range(11.0, 19.0),
			"aggression": randf(), "flank_side": 1.0 if i % 2 == 0 else -1.0,
			"peek_t": 0.0, "peek_out": false, "peek_side": 1.0, "progress_t": 0.0,
			"progress_pos": d.position, "stuck_level": 0, "sidestep_t": 0.0,
			"sidestep_dir": Vector3.ZERO, "hop": false, "seen_ever": false, "reposition_goal": Vector3.ZERO, "cover_cd": 0.0, "dev_pos": d.position, "tier": [0,0,0,1,1,2,0,1][i % 8], "hacked": false})

func _respawn_enemy(e: Dictionary, anywhere := false) -> void:
	var d: CharacterBody3D = e["body"]
	if dev_mode:
		d.position = e.get("dev_pos", Vector3(0, 1, 0))
		d.velocity = Vector3.ZERO
		d.rotation = Vector3(0, PI, 0)
		d.visible = true
		d.set_meta("hp", 100.0)
		e["dead"] = false
		e["burst"] = 0
		(e["visual"] as Node3D).rotation = Vector3.ZERO
		(e["visual"] as Node3D).position = Vector3.ZERO
		e["anim_state"] = ""
		e["mode"] = ""
		return
	if enemy_spawns.is_empty():  # Gauntlet: no enemies, hide leftovers
		d.visible = false
		return
	var best: Vector3 = enemy_spawns[0]
	var best_dist := -1.0
	for sp in enemy_spawns:
		var dist: float = sp.distance_to(player_node.global_position) if player_node else 99.0
		if anywhere:
			dist += randf() * 30.0
		if dist > best_dist:
			best_dist = dist
			best = sp
	d.position = best + Vector3(randf_range(-2, 2), 0.2, randf_range(-2, 2))
	d.velocity = Vector3.ZERO
	d.rotation = Vector3.ZERO
	d.visible = true
	var tier_hp: float = [80.0, 130.0, 320.0][int(e.get("tier", 0))]
	d.set_meta("hp", tier_hp + float(mini(wave - 1, 6)) * 12.0)
	d.scale = Vector3.ONE * (1.25 if int(e.get("tier", 0)) == 2 else 1.0)
	_drop_pod_telegraph(best)
	e["dead"] = false
	e["burst"] = 0
	e["react_t"] = 0.0
	e["cover_t"] = 0.0
	(e["visual"] as Node3D).rotation = Vector3.ZERO
	(e["visual"] as Node3D).position = Vector3.ZERO
	e["anim_state"] = ""
	e["mode"] = ""
	e["mode_t"] = 0.0
	e["mode_cd"] = randf_range(2.0, 6.0)
	e["path"] = []
	e["repath_t"] = 0.0
	e["last_seen_t"] = 99.0
	e["seen_ever"] = false
	e["stuck_level"] = 0
	e["sidestep_t"] = 0.0

# Difficulty: 0 Easy / 1 Normal (default) / 2 Hard. Normal is
# deliberately less accurate than the old fixed tuning.
func difficulty_params() -> Dictionary:
	match clampi(int(settings.get("difficulty", 1)), 0, 3):
		0: return {"acc": 0.28, "react": 0.95, "dmg_lo": 2.5, "dmg_hi": 4.5, "pause": 1.5}
		2: return {"acc": 0.58, "react": 0.45, "dmg_lo": 5.0, "dmg_hi": 8.0, "pause": 0.75}
		_: return {"acc": 0.42, "react": 0.75, "dmg_lo": 3.5, "dmg_hi": 6.0, "pause": 1.15}

var smoke_zones: Array = []  # {pos, radius, t} smoke clouds blocking LOS

func add_smoke(pos: Vector3, radius: float, dur: float) -> void:
	smoke_zones.append({"pos": pos, "radius": radius, "t": dur})

func _enemy_los(from: Vector3, to: Vector3, exclude: Array) -> bool:
	if player_node and float(player_node.get("cloak_t")) > 0.0 and to.distance_to(player_node.global_position) < 3.0:
		return false  # cloak breaks AI sight
	for aw in get_tree().get_nodes_in_group("awall"):
		var nrm: Vector3 = aw.get_meta("normal")
		var d0: float = (from - aw.global_position).dot(nrm)
		var d1: float = (to - aw.global_position).dot(nrm)
		if d0 * d1 < 0.0:
			var hitp := from.lerp(to, d0 / maxf(d0 - d1, 0.001))
			if absf(hitp.y - aw.global_position.y) < 1.6 and hitp.distance_to(aw.global_position) < 3.2:
				return false  # A-Wall blocks enemy sight/fire
	for z in smoke_zones:
		# Segment-sphere: closest point on the sight line to cloud centre
		var ab := to - from
		var tt := clampf((z["pos"] - from).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
		if from.lerp(to, tt).distance_to(z["pos"]) < float(z["radius"]):
			return false
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.exclude = exclude
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit.is_empty() or hit.collider == player_node


# --- Enemy navigation: waypoint graph over the greybox lanes ---
# Nodes sit in the two corridors, the spine gaps, and the end basins;
# edges exist only where a two-height ray sweep is clear, so paths
# route around buildings/cover instead of grinding into them.
var nav_nodes: Array = []
var nav_edges: Array = []
var nav_built := false

func _nav_exclude() -> Array:
	var ex: Array = []
	if player_node:
		ex.append(player_node.get_rid())
	for e in enemies:
		ex.append((e["body"] as CharacterBody3D).get_rid())
	return ex

func _segment_clear(a: Vector3, b: Vector3, exclude: Array) -> bool:
	var space := get_world_3d().direct_space_state
	for h in [0.55, 1.35]:
		var q := PhysicsRayQueryParameters3D.create(
			Vector3(a.x, h, a.z), Vector3(b.x, h, b.z))
		q.exclude = exclude
		if not space.intersect_ray(q).is_empty():
			return false
	return true

func _build_nav() -> void:
	nav_built = true
	nav_nodes.clear()
	if built_map == 1:
		for x in [-48.0, -32.0, -16.0, 0.0, 16.0, 32.0, 48.0]:
			for z in [-48.0, -32.0, -16.0, 0.0, 16.0, 32.0, 48.0]:
				nav_nodes.append(Vector3(x, 1, z))
	elif built_map == 2:
		for x in [-72.0, -54.0, -36.0, -18.0, 0.0, 18.0, 36.0, 54.0, 72.0]:
			for z in [-54.0, -36.0, -18.0, 0.0, 18.0, 36.0, 54.0]:
				nav_nodes.append(Vector3(x, 1, z))
	elif built_map in [5, 6]:
		for x in [-60.0, -40.0, -20.0, 0.0, 20.0, 40.0, 60.0]:
			for z in [-40.0, -20.0, 0.0, 20.0, 40.0]:
				nav_nodes.append(Vector3(x, 1, z))
	elif built_map == 3:
		for x in [-18.0, 0.0, 18.0]:
			for z in [-18.0, 0.0, 18.0]:
				nav_nodes.append(Vector3(x, 1, z))
	else:
		_build_nav_rise_nodes()
	for np in nav_extra_points:
		nav_nodes.append(np)
	var ex0 := _nav_exclude()
	nav_edges.resize(nav_nodes.size())
	for i in nav_nodes.size():
		nav_edges[i] = []
	for i in nav_nodes.size():
		for j in range(i + 1, nav_nodes.size()):
			var a: Vector3 = nav_nodes[i]
			var b: Vector3 = nav_nodes[j]
			if a.distance_to(b) <= 27.0 and _segment_clear(a, b, ex0):
				nav_edges[i].append(j)
				nav_edges[j].append(i)
	return

func _build_nav_rise_nodes() -> void:
	var xs := [-69.0, -58.0, -46.0, -34.0, -23.0, -11.0, 0.0, 11.0, 23.0, 34.0, 46.0, 58.0, 69.0]
	for x in xs:
		for sz in [-19.0, 19.0]:
			nav_nodes.append(Vector3(x, 1, sz))
	for x in [-57.0, -34.5, -11.5, 11.5, 34.5, 57.0]:
		nav_nodes.append(Vector3(x, 1, 0))
	for x in [-46.0, -23.0, 0.0, 23.0, 46.0]:
		for sz in [-12.0, 12.0]:
			nav_nodes.append(Vector3(x, 1, sz))
	for sx in [-1.0, 1.0]:
		for z in [-19.0, -10.0, 0.0, 10.0, 19.0]:
			nav_nodes.append(Vector3(sx * 76.0, 1, z))
		for z in [-19.0, 0.0, 19.0]:
			nav_nodes.append(Vector3(sx * 83.0, 1, z))

func _nearest_node(p: Vector3) -> int:
	var best := 0
	var bd := 1e18
	for i in nav_nodes.size():
		var n: Vector3 = nav_nodes[i]
		var dd := Vector2(n.x - p.x, n.z - p.z).length_squared()
		if dd < bd:
			bd = dd
			best = i
	return best

# A* over the waypoint graph; returns world-space waypoints ending
# at the exact goal when the last leg is clear.
func _find_path(from_p: Vector3, to_p: Vector3) -> Array:
	if not nav_built:
		_build_nav()
	var ex := _nav_exclude()
	if from_p.distance_to(to_p) < 30.0 and _segment_clear(from_p, to_p, ex):
		return [to_p]
	var start := _nearest_node(from_p)
	var goal := _nearest_node(to_p)
	var open_list: Array = [start]
	var came := {}
	var g_score := {start: 0.0}
	var f_score := {start: (nav_nodes[start] as Vector3).distance_to(nav_nodes[goal])}
	var closed := {}
	while not open_list.is_empty():
		var cur := int(open_list[0])
		for n in open_list:
			if float(f_score.get(n, 1e18)) < float(f_score.get(cur, 1e18)):
				cur = int(n)
		if cur == goal:
			var path: Array = []
			var c := cur
			while c != start:
				path.push_front(nav_nodes[c])
				c = int(came[c])
			if _segment_clear(nav_nodes[goal], to_p, ex):
				path.append(to_p)
			# Path smoothing: drop waypoints we can already see past
			var smooth: Array = []
			var anchor := from_p
			var idx := 0
			while idx < path.size():
				var furthest := idx
				for k in range(idx, path.size()):
					if _segment_clear(anchor, path[k], ex):
						furthest = k
				smooth.append(path[furthest])
				anchor = path[furthest]
				idx = furthest + 1
			return smooth
		open_list.erase(cur)
		closed[cur] = true
		for nb in nav_edges[cur]:
			if closed.has(nb):
				continue
			var tg := float(g_score.get(cur, 1e18)) + (nav_nodes[cur] as Vector3).distance_to(nav_nodes[nb])
			if tg < float(g_score.get(nb, 1e18)):
				came[nb] = cur
				g_score[nb] = tg
				f_score[nb] = tg + (nav_nodes[nb] as Vector3).distance_to(nav_nodes[goal])
				if not open_list.has(nb):
					open_list.append(nb)
	return [nav_nodes[goal]]

# Cover spots around real geometry, scored by whether they actually
# break the player's line of sight.
func _pick_cover(e: Dictionary, pp: Vector3) -> Vector3:
	var d: CharacterBody3D = e["body"]
	var candidates: Array = []
	if built_map != 0:
		candidates = cover_points.duplicate()
		var best2 := Vector3.ZERO
		var best_score2 := -1e18
		for cand in candidates:
			var to_e2: float = cand.distance_to(d.global_position)
			var to_p2: float = cand.distance_to(pp)
			if to_e2 < 2.5 or to_e2 > 34.0 or to_p2 < 8.0:
				continue
			if _enemy_los(pp + Vector3(0, 0.45, 0), cand + Vector3(0, 0.65, 0), [d.get_rid()]):
				continue
			var score2 := -to_e2 * 1.3 + minf(to_p2, 32.0) * 0.55 + randf() * 4.0
			if score2 > best_score2:
				best_score2 = score2
				best2 = cand
		return best2
	for cx in [-50.0, -17.0, 17.0, 50.0]:
		for sz in [-19.0, 19.0]:
			candidates.append(Vector3(cx - 3.6, 1, sz))
			candidates.append(Vector3(cx + 3.6, 1, sz))
			candidates.append(Vector3(cx, 1, sz + signf(sz) * 2.8))
			candidates.append(Vector3(cx, 1, sz - signf(sz) * 2.8))
	for gx in [-34.5, -11.5, 11.5, 34.5]:
		candidates.append(Vector3(gx, 1, -6.5))
		candidates.append(Vector3(gx, 1, 7.0))
	for c in [Vector3(-72, 1, -16), Vector3(72, 1, 16), Vector3(-62, 1, 8), Vector3(62, 1, -8),
			Vector3(-60, 1, -16), Vector3(60, 1, 16), Vector3(-60, 1, 16), Vector3(60, 1, -16)]:
		candidates.append(c + Vector3(2.2, 0, 0))
		candidates.append(c + Vector3(-2.2, 0, 0))
		candidates.append(c + Vector3(0, 0, 2.2))
		candidates.append(c + Vector3(0, 0, -2.2))
	var best := Vector3.ZERO
	var best_score := -1e18
	for cand in candidates:
		var to_e: float = cand.distance_to(d.global_position)
		var to_p: float = cand.distance_to(pp)
		if to_e < 2.5 or to_e > 30.0 or to_p < 8.0:
			continue
		# Must actually hide from the player
		if _enemy_los(pp + Vector3(0, 0.45, 0), cand + Vector3(0, 0.65, 0), [d.get_rid()]):
			continue
		var score := -to_e * 1.3 + minf(to_p, 32.0) * 0.55 + randf() * 4.0
		for other in enemies:
			if other != e and float(other.get("cover_t", 0.0)) > 0.0:
				if cand.distance_to(other["cover_pos"]) < 5.0:
					score -= 25.0  # don't stack on a teammate's cover
		if score > best_score:
			best_score = score
			best = cand
	return best


func _update_enemies(delta: float) -> void:
	if player_node == null:
		return
	_enemy_shot_snd_t = maxf(_enemy_shot_snd_t - delta, 0.0)
	var pp: Vector3 = player_node.global_position
	for e in enemies:
		var d: CharacterBody3D = e["body"]
		if e["dead"]:
			e["dead_t"] -= delta
			# Fall over, then respawn at a far spawn (wave pressure)
			var vis: Node3D = e["visual"]
			vis.rotation.x = lerpf(vis.rotation.x, -PI * 0.5, delta * 7.0)
			vis.position.y = lerpf(vis.position.y, -0.55, delta * 7.0)
			if e["dead_t"] <= 0.0:
				_respawn_enemy(e)
			continue
		if dev_mode:
			# Dev targets: lined up, stationary, never shoot.
			d.velocity = Vector3.ZERO
			d.position = e.get("dev_pos", d.position)
			var dp: Vector3 = player_node.global_position - d.global_position
			d.rotation.y = atan2(-dp.x, -dp.z)
			var ap2: AnimationPlayer = e["anim"]
			if ap2 and String(e["anim_state"]) != "idle":
				e["anim_state"] = "idle"
				if ap2.has_animation("idle"):
					ap2.play("idle")
			continue
		var to_p := pp - d.global_position
		to_p.y = 0.0
		var dist := to_p.length()
		var dir := to_p.normalized() if dist > 0.1 else Vector3.FORWARD
		d.rotation.y = lerp_angle(d.rotation.y, atan2(-dir.x, -dir.z), clampf(delta * 7.0, 0.0, 1.0))
		# Staggered LOS checks (perf on low-end phones)
		e["los_t"] -= delta
		if e["los_t"] <= 0.0:
			e["los_t"] = 0.18
			e["los"] = dist < 70.0 and _enemy_los(d.global_position + Vector3(0, 0.65, 0), pp + Vector3(0, 0.45, 0), [d.get_rid()])
		var los: bool = e["los"]
		if int(e.get("tier", 0)) == 1 and not bool(e.get("hacked", false)) and dist < 3.0 and Input.is_key_pressed(KEY_F):
			e["hacked"] = true; mp_feed("Stalker hacked — it fights for you!"); announce("Objective achieved", "objective")
		if bool(e.get("hacked", false)) or _burn_has("double_agent") or _burn_has("spectre_camo"):
			los = false
		e["hurt_t"] = maxf(float(e["hurt_t"]) - delta, 0.0)
		# --- Brain: memory, state, goal ---
		if los:
			e["last_known"] = pp
			e["last_seen_t"] = 0.0
			e["seen_ever"] = true
		else:
			e["last_seen_t"] = float(e["last_seen_t"]) + delta
		var hp: float = d.get_meta("hp")
		var perp := Vector3(-dir.z, 0, dir.x)
		# Cover: hurt/low HP -> pick a spot that truly breaks LOS
		e["cover_cd"] = maxf(float(e["cover_cd"]) - delta, 0.0)
		if e["cover_t"] <= 0.0 and float(e["cover_cd"]) <= 0.0 and los and (hp < 40.0 or float(e["hurt_t"]) > 0.55) and randf() < delta * 1.4:
			var cov := _pick_cover(e, pp)
			if cov != Vector3.ZERO:
				e["cover_pos"] = cov
				e["cover_t"] = randf_range(2.6, 4.2)
				e["cover_cd"] = randf_range(9.0, 14.0)
				e["peek_t"] = randf_range(0.5, 1.1)
				e["peek_out"] = false
				e["repath_t"] = 0.0
		e["state_t"] = float(e["state_t"]) - delta
		var state := "advance"
		var goal: Vector3 = e["last_known"] if bool(e["seen_ever"]) and float(e["last_seen_t"]) < 14.0 else pp - dir * float(e["pref_range"]) + perp * float(e["flank_side"]) * 6.0
		if float(e["cover_t"]) > 0.0:
			state = "cover"
			goal = e["cover_pos"]
		elif los and dist <= float(e["pref_range"]) + 3.0 and dist >= 5.5:
			state = "combat"
			# Periodically reposition to a fresh flank angle
			if float(e["state_t"]) <= 0.0 and randf() < delta * 0.22:
				e["flank_side"] = -float(e["flank_side"]) if randf() < 0.6 else float(e["flank_side"])
				e["reposition_t"] = randf_range(1.6, 2.6)
				e["reposition_goal"] = pp - dir * float(e["pref_range"]) + perp * float(e["flank_side"]) * randf_range(7.0, 11.0)
				e["state_t"] = randf_range(4.0, 8.0)
				e["repath_t"] = 0.0
			if float(e["reposition_t"]) > 0.0:
				e["reposition_t"] = float(e["reposition_t"]) - delta
				state = "reposition"
				goal = e["reposition_goal"]
		elif los:
			# Close to preferred range on a personal flank offset so
			# the squad spreads instead of conga-lining at the player
			goal = pp - dir * float(e["pref_range"]) + perp * float(e["flank_side"]) * 6.0
			if dist < 5.5:
				goal = d.global_position - dir * 8.0 + perp * float(e["strafe_dir"]) * 5.0
		elif bool(e["seen_ever"]) and float(e["last_seen_t"]) > 2.5 and float(e["last_seen_t"]) < 14.0 and d.global_position.distance_to(e["last_known"]) < 4.0:
			# Lost them: search around the last known position
			state = "search"
			if float(e["state_t"]) <= 0.0:
				e["state_t"] = randf_range(3.0, 5.0)
				var lk: Vector3 = e["last_known"]
				goal = lk + Vector3(randf_range(-22, 22), 0, randf_range(-14, 14))
				goal.x = clampf(goal.x, -84, 84)
				goal.z = clampf(goal.z, -29, 29)
				e["search_goal"] = goal
				e["repath_t"] = 0.0
			else:
				goal = e["search_goal"]
		e["state"] = state
		# Gamemode objectives for bots (SP): flag runners / defenders
		# in CTF, zone holders in Hardpoint. Combat/cover still wins
		# when they are in a fight at close range.
		var gm := int(settings.get("gamemode", 0))
		if gm == 2 and state != "cover":
			var eidx := int(e.get("idx", 0))
			if flag_carrier[0] == "bot%d" % eidx:
				goal = mode_bases[1]
				state = "advance"
			elif eidx < 2 and flag_state[0] != "carried":
				goal = flag_pos[0]
				state = "advance"
			elif eidx in [2, 3] and flag_state[1] == "carried":
				goal = pp
			elif eidx in [2, 3] and flag_state[1] == "dropped":
				goal = flag_pos[1]
				state = "advance"
		elif gm == 3 and state != "cover" and int(e.get("idx", 0)) < 4 and not hp_points.is_empty():
			var ang := float(int(e.get("idx", 0))) * TAU / 4.0
			goal = hp_points[hp_index] + Vector3(cos(ang) * 3.5, 0, sin(ang) * 3.5)
			if dist > 9.0:
				state = "advance"
		# Strafe rhythm (combat + peek), human-ish irregular timing
		e["strafe_t"] -= delta
		if e["strafe_t"] <= 0.0:
			e["strafe_t"] = randf_range(0.7, 2.2)
			e["strafe_dir"] = -float(e["strafe_dir"]) if randf() < 0.78 else float(e["strafe_dir"])
		# --- Steering ---
		var wish := Vector3.ZERO
		var speed := 4.6
		var nav_goal := goal
		if state == "combat":
			var radial := clampf((dist - float(e["pref_range"])) * 0.16, -0.85, 0.85)
			wish = perp * float(e["strafe_dir"]) + dir * radial
			speed = 3.6 + float(e["aggression"]) * 1.1
		elif state == "cover" and d.global_position.distance_to(goal) < 1.5:
			# At cover: hide, then peek out the side that can see
			e["cover_t"] = float(e["cover_t"]) - delta
			e["peek_t"] = float(e["peek_t"]) - delta
			if float(e["peek_t"]) <= 0.0:
				e["peek_out"] = not bool(e["peek_out"])
				e["peek_t"] = randf_range(0.7, 1.3) if bool(e["peek_out"]) else randf_range(0.6, 1.4)
				if bool(e["peek_out"]):
					var side := float(e["strafe_dir"])
					for sd in [side, -side]:
						var probe: Vector3 = d.global_position + perp * float(sd) * 1.7 + Vector3(0, 0.65, 0)
						if _enemy_los(probe, pp + Vector3(0, 0.45, 0), [d.get_rid()]):
							e["peek_side"] = float(sd)
							break
			if bool(e["peek_out"]):
				wish = perp * float(e["peek_side"]) * 0.9 + dir * 0.25
				speed = 2.7
			else:
				var to_c: Vector3 = goal - d.global_position
				to_c.y = 0.0
				wish = to_c.normalized() if to_c.length() > 0.25 else Vector3.ZERO
				speed = 1.8
		else:
			# Pathfind to the goal (staggered repaths, goal-move repath)
			e["repath_t"] = float(e["repath_t"]) - delta
			if float(e["repath_t"]) <= 0.0 or nav_goal.distance_to(e["goal"]) > 6.0 or (e["path"] as Array).is_empty():
				e["repath_t"] = randf_range(0.45, 0.8)
				e["goal"] = nav_goal
				e["path"] = _find_path(d.global_position, nav_goal)
				e["path_i"] = 0
			var path: Array = e["path"]
			while int(e["path_i"]) < path.size():
				var wp: Vector3 = path[int(e["path_i"])]
				if Vector2(wp.x - d.global_position.x, wp.z - d.global_position.z).length() < 1.35:
					e["path_i"] = int(e["path_i"]) + 1
				else:
					break
			if int(e["path_i"]) < path.size():
				var wp2: Vector3 = path[int(e["path_i"])]
				var to_wp := Vector3(wp2.x - d.global_position.x, 0, wp2.z - d.global_position.z)
				wish = to_wp.normalized()
				var remain := to_wp.length()
				for k in range(int(e["path_i"]) + 1, path.size()):
					remain += (path[k] as Vector3).distance_to(path[k - 1])
				speed = 6.3 if state == "cover" else (5.9 if remain > 26.0 else 5.0)
				if state == "reposition":
					speed = 6.1
			elif state == "cover" and d.global_position.distance_to(goal) < 2.2:
				e["cover_t"] = float(e["cover_t"]) - delta
			elif d.global_position.distance_to(goal) > 1.6:
				# Path ran out short of the goal (goal inside/near
				# geometry): steer direct, whiskers + stuck
				# recovery handle the rest instead of idling.
				var to_g := Vector3(goal.x - d.global_position.x, 0, goal.z - d.global_position.z)
				wish = to_g.normalized()
				speed = 5.2
		if wish.length() > 0.01:
			wish = wish.normalized()
		# Obstacle whiskers: veer around geometry instead of scraping it
		if wish.length() > 0.1 and String(e["mode"]) == "":
			var space2 := get_world_3d().direct_space_state
			for ang in [-0.7, 0.0, 0.7]:
				var probe_dir := wish.rotated(Vector3.UP, float(ang))
				var q2 := PhysicsRayQueryParameters3D.create(
					d.global_position + Vector3(0, 0.1, 0),
					d.global_position + Vector3(0, 0.1, 0) + probe_dir * 2.3)
				q2.exclude = [d.get_rid()]
				var hit2 := space2.intersect_ray(q2)
				if not hit2.is_empty() and hit2.collider is StaticBody3D:
					var n2: Vector3 = hit2.normal
					n2.y = 0.0
					if n2.length() > 0.1:
						var closeness := 1.0 - d.global_position.distance_to(hit2.position) / 2.3
						wish = (wish + n2.normalized() * closeness * 1.15).normalized()
		# Separation: don't stack on teammates
		for other in enemies:
			if other == e or bool(other["dead"]):
				continue
			var op: Vector3 = (other["body"] as CharacterBody3D).global_position
			var away := d.global_position - op
			away.y = 0.0
			var ad := away.length()
			if ad > 0.01 and ad < 2.3:
				wish = (wish + away.normalized() * (2.3 - ad) * 0.55).normalized() if wish.length() > 0.1 else away.normalized()
		# Stuck recovery: sidestep + hop, then repath, then (rare
		# failsafe) snap to the nearest nav node. Never grind forever.
		e["progress_t"] = float(e["progress_t"]) + delta
		if float(e["progress_t"]) > 0.7:
			var moved: float = d.global_position.distance_to(e["progress_pos"])
			if wish.length() > 0.1 and speed > 2.0 and moved < 0.35 and String(e["mode"]) == "":
				e["stuck_level"] = int(e["stuck_level"]) + 1
				if int(e["stuck_level"]) == 1:
					e["sidestep_t"] = 0.55
					e["sidestep_dir"] = perp * (1.0 if randf() < 0.5 else -1.0)
					e["hop"] = true
				elif int(e["stuck_level"]) == 2:
					e["repath_t"] = 0.0
					e["path"] = []
					e["sidestep_t"] = 0.7
					e["sidestep_dir"] = -wish
				else:
					if not nav_built:
						_build_nav()
					d.global_position = nav_nodes[_nearest_node(d.global_position)] + Vector3(0, 0.2, 0)
					e["stuck_level"] = 0
					e["repath_t"] = 0.0
					e["path"] = []
			else:
				e["stuck_level"] = 0
			e["progress_t"] = 0.0
			e["progress_pos"] = d.global_position
		if float(e["sidestep_t"]) > 0.0:
			e["sidestep_t"] = float(e["sidestep_t"]) - delta
			wish = e["sidestep_dir"]
			speed = maxf(speed, 5.2)
		var vy := d.velocity.y
		if d.is_on_floor():
			vy = -1.0
			if bool(e["hop"]):
				vy = 6.4
				e["hop"] = false
		else:
			vy -= 16.5 * delta
		e["last_pos"] = d.global_position
		# Face travel direction when hunting, the player in a fight
		var face_dir := dir
		if not los and wish.length() > 0.1 and String(e["mode"]) == "":
			face_dir = wish
		d.rotation.y = lerp_angle(d.rotation.y, atan2(-face_dir.x, -face_dir.z), clampf(delta * 6.5, 0.0, 1.0))
		# --- Slide bursts + wall-runs along the route ---
		e["mode_cd"] = maxf(float(e["mode_cd"]) - delta, 0.0)
		var route_dir := wish if wish.length() > 0.1 else dir
		if String(e["mode"]) == "" and float(e["mode_cd"]) <= 0.0 and dist < 45.0 and wish.length() > 0.1:
			var space := get_world_3d().direct_space_state
			var started := false
			# Wall-run when a long wall runs alongside the route
			for sd in [1.0, -1.0]:
				var side: Vector3 = Vector3(-route_dir.z, 0, route_dir.x) * float(sd)
				var q := PhysicsRayQueryParameters3D.create(
					d.global_position + Vector3(0, 0.4, 0),
					d.global_position + Vector3(0, 0.4, 0) + side * 3.4)
				q.exclude = [d.get_rid()]
				var hit := space.intersect_ray(q)
				if not hit.is_empty() and hit.collider is StaticBody3D and randf() < 0.8:
					var n: Vector3 = hit.normal
					n.y = 0.0
					if n.length() < 0.1:
						continue
					n = n.normalized()
					var tangent := Vector3(-n.z, 0, n.x)
					if tangent.dot(route_dir) < 0.0:
						tangent = -tangent
					if tangent.dot(route_dir) < 0.55:
						continue  # wall doesn't run our way
					e["mode"] = "wallrun"
					e["mode_t"] = randf_range(1.3, 2.1)
					e["mode_dir"] = tangent
					var run_right := Vector3(-tangent.z, 0, tangent.x)
					e["wall_side"] = 1.0 if (-n).dot(run_right) > 0.0 else -1.0
					e["wall_normal"] = n
					e["wall_point"] = hit.position
					e["wall_y"] = d.global_position.y + randf_range(0.9, 1.5)
					d.rotation.y = atan2(-tangent.x, -tangent.z)
					started = true
					break
			if not started and d.is_on_floor() and (state in ["combat", "reposition"] or (los and dist > 8.0 and dist < 26.0)):
				e["mode"] = "slide"
				e["mode_t"] = 0.75
				e["mode_dir"] = route_dir
		if String(e["mode"]) != "":
			e["mode_t"] = float(e["mode_t"]) - delta
			var md: Vector3 = e["mode_dir"]
			if String(e["mode"]) == "slide":
				wish = md
				speed = lerpf(6.0, 9.5, clampf(float(e["mode_t"]) / 0.75, 0.0, 1.0))
				vy = -1.0 if d.is_on_floor() else vy
			else:  # wallrun: along the wall, held at wall height
				var wn: Vector3 = e.get("wall_normal", Vector3.ZERO)
				var wp: Vector3 = e.get("wall_point", d.global_position)
				var wall_dist := (d.global_position - wp).dot(wn)
				wish = (md + wn * clampf((0.55 - wall_dist) * 1.6, -0.9, 0.9)).normalized()
				speed = 8.6
				vy = clampf((float(e["wall_y"]) - d.global_position.y) * 6.0, -2.0, 5.0)
				d.rotation.y = lerp_angle(d.rotation.y, atan2(-md.x, -md.z), clampf(delta * 10.0, 0.0, 1.0))
			if float(e["mode_t"]) <= 0.0:
				if String(e["mode"]) == "wallrun":
					vy = 5.2  # jump off the wall toward the route
					e["repath_t"] = 0.0
				elif randf() < 0.45:
					vy = 5.6  # slide-hop, keeps momentum like a player
				e["mode"] = ""
				e["mode_cd"] = randf_range(3.0, 7.0)
		# Visual lean for slide / wall-run
		var vis2: Node3D = e["visual"]
		var target_roll := 0.0
		var target_y := 0.0
		var target_pitch := 0.0
		if String(e["mode"]) == "wallrun":
			target_roll = 0.0  # clip already rolls the hips
			target_pitch = 0.06
		elif String(e["mode"]) == "slide":
			target_roll = 0.15
			target_y = -0.20
			target_pitch = -0.10
		var lean_k := clampf(delta * 6.5, 0.0, 1.0)
		vis2.rotation.z = lerpf(vis2.rotation.z, target_roll, lean_k)
		vis2.rotation.x = lerpf(vis2.rotation.x, target_pitch, lean_k)
		vis2.position.y = lerpf(vis2.position.y, target_y, lean_k)
		# Acceleration smoothing: weighty, human direction changes
		var target_h := Vector2(wish.x, wish.z) * speed
		var cur_h := Vector2(d.velocity.x, d.velocity.z)
		var accel := 9.0 if d.is_on_floor() else 2.6
		if String(e["mode"]) != "":
			accel = 14.0
		var new_h := cur_h.lerp(target_h, 1.0 - exp(-accel * delta))
		d.velocity = Vector3(new_h.x, vy, new_h.y)
		d.move_and_slide()
		# Pilot animation state: aim_run in combat, run seeking/cover,
		# aim when peeking/nearly still with LOS, idle otherwise.
		var want_anim := "idle"
		var h_speed := Vector2(d.velocity.x, d.velocity.z).length()
		if String(e["mode"]) == "wallrun":
			want_anim = "wallrun_right" if float(e["wall_side"]) > 0.0 else "wallrun_left"
		elif String(e["mode"]) == "slide":
			want_anim = "slide"
		elif not d.is_on_floor():
			want_anim = "fall" if d.velocity.y < 0.5 else "jump"
		elif h_speed > 1.0 or (h_speed > 0.55 and String(e["anim_state"]) in ["run", "sprint", "aim_run"]):
			var sprinting := speed > 5.6 or (speed > 4.8 and String(e["anim_state"]) == "sprint")
			want_anim = "aim_run" if los else ("sprint" if sprinting else "run")
		elif los:
			want_anim = "aim"
		var ap: AnimationPlayer = e["anim"]
		if ap and want_anim != String(e["anim_state"]):
			e["anim_state"] = want_anim
			var blend := 0.24
			if want_anim in ["slide", "jump"] or want_anim.begins_with("wallrun"):
				blend = 0.14
			elif want_anim == "fall":
				blend = 0.18
			ap.play(want_anim, blend)
		if ap:
			# Playback matched to actual ground speed (less foot-sliding), eased
			var target_scale := 1.0
			match want_anim:
				"run", "aim_run":
					target_scale = clampf(h_speed / 4.4, 0.8, 1.25)
				"sprint":
					target_scale = clampf(h_speed / 6.8, 0.85, 1.2)
				"slide":
					target_scale = 0.9
				_:
					if want_anim.begins_with("wallrun"):
						target_scale = clampf(h_speed / 8.0, 0.9, 1.12)
			ap.speed_scale = lerpf(ap.speed_scale, target_scale, clampf(delta * 5.0, 0.0, 1.0))
		# Shooting: reaction delay, then 3-round bursts with pauses.
		if los and dist < 55.0:
			e["react_t"] += delta
		else:
			e["react_t"] = 0.0
			e["burst"] = 0
		e["shot_t"] -= delta
		if los and float(e["react_t"]) > float(difficulty_params()["react"]) and e["shot_t"] <= 0.0 and dist < 55.0:
			if int(e["burst"]) >= 3:
				e["burst"] = 0
				e["shot_t"] = randf_range(0.9, 1.6) * float(difficulty_params()["pause"])
			else:
				e["burst"] = int(e["burst"]) + 1
				e["shot_t"] = 0.16
				_enemy_shoot(e, dist)

func _enemy_shoot(e: Dictionary, dist: float) -> void:
	var d: CharacterBody3D = e["body"]
	var from := d.global_position + Vector3(0, 0.35, 0) + (-d.global_transform.basis.z) * 0.7
	var pp: Vector3 = player_node.global_position + Vector3(0, 0.35, 0)
	# Accuracy: worse at range, vs fast/sliding player; better in later waves
	var p_speed := Vector2(player_node.velocity.x, player_node.velocity.z).length()
	var acc := clampf(float(difficulty_params()["acc"]) - dist * 0.008 - maxf(p_speed - 5.0, 0.0) * 0.035 + float(mini(wave - 1, 6)) * 0.03, 0.12, 0.68)
	var hit_player := randf() < acc
	var end := pp
	if not hit_player:
		end += Vector3(randf_range(-1.4, 1.4), randf_range(-0.7, 0.9), randf_range(-1.4, 1.4))
	_enemy_tracer(from, end)
	if _enemy_shot_snd_t <= 0.0:
		_enemy_shot_snd_t = 0.12
		play_sfx_3d("ar", from)
	if hit_player and player_node.has_method("take_damage"):
		player_node.take_damage(randf_range(float(difficulty_params()["dmg_lo"]), float(difficulty_params()["dmg_hi"])), d.global_position)

func _enemy_tracer(from: Vector3, to: Vector3) -> void:
	var m := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.02, 0.02, 1.0)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.45, 0.25)
	bm.material = mat
	m.mesh = bm
	add_child(m)
	m.global_position = (from + to) * 0.5
	m.scale = Vector3(1, 1, from.distance_to(to))
	m.look_at(to, Vector3.UP)
	var tw := create_tween()
	tw.tween_interval(0.06)
	tw.tween_callback(m.queue_free)

func play_sfx(name: String, pitch_var := 0.04, vol_add := 0.0, pitch_base := 1.0) -> void:
	if not SFX.has(name) or _sfx_pool.is_empty():
		return
	var ap := _sfx_pool[_sfx_idx]
	_sfx_idx = (_sfx_idx + 1) % _sfx_pool.size()
	ap.stream = SFX[name]
	ap.volume_db = float(SFX_DB.get(name, -6.0)) + vol_add
	ap.pitch_scale = pitch_base * randf_range(1.0 - pitch_var, 1.0 + pitch_var)
	ap.play()

var _hitmarker_snd_t := -1.0
# CoD-like hitmarker: body tick/thock, headshot sharper/higher,
# kill deeper double-tick. Throttled so rapid fire doesn't stack/clip.
func play_hitmarker(kill: bool, headshot: bool = false) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if not kill and now - _hitmarker_snd_t < 0.045:
		return
	_hitmarker_snd_t = now
	var vol := float(settings.get("hitmarker_vol", 0.85))
	if vol <= 0.01:
		return
	var vol_db := linear_to_db(maxf(vol, 0.0001))
	play_sfx("kill" if kill else ("headshot" if headshot else "hit"), 0.015, vol_db)

func play_sfx_3d(name: String, pos: Vector3, vol_add := 0.0, pitch_base := 1.0) -> void:
	if not SFX.has(name):
		return
	var ap := AudioStreamPlayer3D.new()
	ap.stream = SFX[name]
	ap.volume_db = float(SFX_DB.get(name, -6.0)) + 6.0 + vol_add
	ap.pitch_scale = pitch_base
	ap.max_distance = 90.0
	if player_node and not _enemy_los(player_node.global_position + Vector3(0, 0.5, 0), pos, [player_node.get_rid()]):
		ap.volume_db -= 9.0; ap.pitch_scale *= 0.72  # occlusion muffle through walls
	ap.unit_size = 6.0
	add_child(ap)
	ap.global_position = pos
	ap.play()
	ap.finished.connect(ap.queue_free)

func damage_dummy(d: Node, amount: float, headshot: bool = false, weapon_key := "", instant := false, hit_pos := Vector3.ZERO, shot_origin := Vector3.ZERO) -> void:
	if d.has_meta("gauntlet_target"):
		_gauntlet_target_down(d)
		return
	if mp_active and d.is_in_group("mp_player"):
		mp_request_damage(int(d.get_meta("peer_id")), amount, headshot, weapon_key, instant, hit_pos, shot_origin)
		return
	if float(d.get_meta("hp", 1.0)) <= 0.0:
		return  # corpse: no hitmarkers / smart-round damage on the dead
	var hp: float = d.get_meta("hp") - amount
	d.set_meta("hp", hp)
	get_tree().call_group("hud", "show_hitmarker", hp <= 0.0, headshot)
	play_hitmarker(hp <= 0.0, headshot)
	for e in enemies:
		if e["body"] == d:
			e["hurt_t"] = 1.0
			if hp <= 0.0 and not e["dead"]:
				e["dead"] = true
				e["dead_t"] = maxf(4.5 - float(wave) * 0.25, 2.2)
				kills += 1
				if kills % 8 == 0:
					wave += 1
				# NPC bot kill: wave/mode score only, never profile
				# stats (those count multiplayer players only).
				var gm2 := int(settings.get("gamemode", 0))
				if gm2 in [1, 8, 11] and not dev_mode:
					_mode_add_score(0, 1)
				elif gm2 == 4:
					bounty_carried += 25
				elif gm2 == 7:
					_mode_add_score(0, 1)
				_on_kill_reward(weapon_key, int(e.get("tier", 0)), false)
				if flag_carrier[0] == "bot%d" % int(e.get("idx", -1)):
					_flag_drop(0, d.global_position)
			break

# ================= Multiplayer =================
# ENet host/join by IP. Host is authoritative for health/death/
# respawn and map choice; movement is client-authoritative with
# 20 Hz unreliable state + interpolation (right tradeoff for a
# phone prototype: no input lag, simple, LAN-friendly). NPC
# enemies are disabled in MP; remote pilots are in the "dummy"
# group so hitscan/explosives/axe/smart-locks/minimap all treat
# them as targets, and damage_dummy routes their damage here.
func _build_mp_overlay() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 20
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(layer)
	mp_status_label = Label.new()
	mp_status_label.add_theme_font_size_override("font_size", 20)
	mp_status_label.add_theme_color_override("font_color", Color(0.75, 0.95, 1.0))
	mp_status_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	mp_status_label.add_theme_constant_override("shadow_offset_x", 2)
	mp_status_label.add_theme_constant_override("shadow_offset_y", 2)
	mp_status_label.position = Vector2(24, 64)
	layer.add_child(mp_status_label)
	mp_feed_label = Label.new()
	mp_feed_label.add_theme_font_size_override("font_size", 24)
	mp_feed_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.5))
	mp_feed_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	mp_feed_label.add_theme_constant_override("shadow_offset_x", 2)
	mp_feed_label.add_theme_constant_override("shadow_offset_y", 2)
	mp_feed_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	mp_feed_label.position = Vector2(-300, 90)
	mp_feed_label.size = Vector2(600, 40)
	mp_feed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layer.add_child(mp_feed_label)
	mode_label = Label.new()
	mode_label.add_theme_font_size_override("font_size", 26)
	mode_label.add_theme_color_override("font_color", Color(1, 1, 1))
	mode_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	mode_label.add_theme_constant_override("shadow_offset_x", 2)
	mode_label.add_theme_constant_override("shadow_offset_y", 2)
	mode_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	mode_label.position = Vector2(-400, 18)
	mode_label.size = Vector2(800, 40)
	mode_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layer.add_child(mode_label)

func mp_set_status(text: String) -> void:
	mp_status = text
	if mp_status_label:
		mp_status_label.text = text
		mp_status_label.visible = mp_started  # menu/lobby panels show status themselves
	get_tree().call_group("menu", "mp_status_changed", text)

func mp_feed(text: String) -> void:
	if mp_feed_label:
		mp_feed_label.text = text
		mp_feed_label.visible = mp_started
	mp_feed_t = 3.5

func _mp_local_name() -> String:
	var n := String(settings.get("player_name", "Pilot")).strip_edges()
	return n.substr(0, 16) if n != "" else "Pilot"

func _mp_local_skin() -> int:
	return clampi(int(settings.get("loadout_pilot", 0)), 0, 3)

func mp_local_ips() -> Array:
	var out: Array = []
	for a in IP.get_local_addresses():
		var s := String(a)
		if s.count(".") == 3 and not s.begins_with("127."):
			out.append(s)
	return out


# --- LAN address parsing / share codes / discovery ---
# Accepts "192.168.1.20", "192.168.1.20:24565", commas from the
# number keyboard, pasted text with spaces, and share codes
# "FP-XXXXXXX" (IPv4 packed base32, default port).
static func mp_parse_address(text: String) -> Dictionary:
	var t := text.strip_edges().replace(" ", "").replace("\t", "")
	if t == "":
		return {"ok": false, "error": "Enter the host's address first — or tap a nearby lobby above."}
	var up := t.to_upper()
	if up.begins_with("FP-") or up.begins_with("FP:"):
		var ip := mp_decode_share_code(up.substr(3))
		if ip == "":
			return {"ok": false, "error": "\"%s\" isn't a valid share code. Copy it again from the host." % text.strip_edges()}
		return {"ok": true, "ip": ip, "port": MP_PORT}
	t = t.replace(",", ".")
	if t.begins_with("[") and t.contains("]"):
		t = t.substr(1, t.find("]") - 1)
	var port := MP_PORT
	var host := t
	if t.count(":") == 1:
		var parts := t.split(":")
		host = parts[0]
		if not parts[1].is_valid_int():
			return {"ok": false, "error": "The port in \"%s\" isn't a number." % text.strip_edges()}
		port = int(parts[1])
		if port < 1 or port > 65535:
			return {"ok": false, "error": "Port %d is out of range (1-65535)." % port}
	if host == "":
		return {"ok": false, "error": "That address is missing the IP part."}
	var octets := host.split(".")
	var all_int := octets.size() > 0
	for o in octets:
		if not o.is_valid_int():
			all_int = false
	if octets.size() == 4 and all_int:
		for o in octets:
			if int(o) < 0 or int(o) > 255:
				return {"ok": false, "error": "\"%s\" isn't a valid IP — each number must be 0-255." % host}
		return {"ok": true, "ip": host, "port": port}
	if octets.size() > 1 and all_int:
		return {"ok": false, "error": "\"%s\" isn't a full IP — it needs 4 numbers, like 192.168.1.20." % host}
	# Hostname (letters/digits/dots/dashes).
	var valid := true
	for ch in host:
		if not (ch.is_valid_identifier() or ch in ".-0123456789"):
			valid = false
	if valid and host.length() >= 2:
		return {"ok": true, "ip": host, "port": port}
	return {"ok": false, "error": "\"%s\" doesn't look like an address. Use the host's IP (192.168.x.x), IP:port, or FP- share code." % text.strip_edges()}

static func mp_share_code(ip: String) -> String:
	var o := ip.split(".")
	if o.size() != 4:
		return ""
	var v := 0
	for part in o:
		if not part.is_valid_int() or int(part) < 0 or int(part) > 255:
			return ""
		v = v * 256 + int(part)
	var code := ""
	for i in 7:
		code = MP_CODE_ALPHABET[v % 32] + code
		v /= 32
	return "FP-" + code

static func mp_decode_share_code(code: String) -> String:
	code = code.strip_edges().to_upper().replace("-", "")
	if code.length() != 7:
		return ""
	var v := 0
	for ch in code:
		var idx := MP_CODE_ALPHABET.find(ch)
		if idx < 0:
			return ""
		v = v * 32 + idx
	if v > 4294967295:
		return ""
	return "%d.%d.%d.%d" % [(v >> 24) & 255, (v >> 16) & 255, (v >> 8) & 255, v & 255]

func mp_lan_address_text() -> String:
	var ips := mp_local_ips()
	return "%s:%d" % [ips[0], MP_PORT] if not ips.is_empty() else ""

func mp_lan_share_code() -> String:
	var ips := mp_local_ips()
	return mp_share_code(String(ips[0])) if not ips.is_empty() else ""

# Discovery: host beacons UDP broadcast while its LAN lobby is
# open; the multiplayer panel listens and lists nearby lobbies.
func mp_discovery_start() -> void:
	if _mp_disc_listen != null:
		return
	var sock := PacketPeerUDP.new()
	if sock.bind(MP_DISCOVERY_PORT) != OK:
		return  # port busy: manual entry still works
	_mp_disc_listen = sock

func mp_discovery_stop() -> void:
	if _mp_disc_listen != null:
		_mp_disc_listen.close()
		_mp_disc_listen = null
	_mp_nearby.clear()
	_mp_nearby_sig = ""

func mp_nearby_lobbies() -> Array:
	var out: Array = []
	var keys: Array = _mp_nearby.keys()
	keys.sort()
	for k in keys:
		out.append(_mp_nearby[k])
	return out

func _mp_discovery_tick(delta: float) -> void:
	# Beacon (host, LAN lobby open).
	if mp_active and mp_is_host and mp_in_lobby and _mp_transport_is_lan():
		_mp_beacon_t -= delta
		if _mp_beacon_t <= 0.0:
			_mp_beacon_t = 1.0
			_mp_send_beacon()
	# Listen.
	if _mp_disc_listen == null:
		return
	var changed := false
	while _mp_disc_listen.get_available_packet_count() > 0:
		var pkt := _mp_disc_listen.get_packet()
		var src := _mp_disc_listen.get_packet_ip()
		var parsed: Variant = JSON.parse_string(pkt.get_string_from_utf8())
		if not (parsed is Dictionary):
			continue
		var d: Dictionary = parsed
		if int(d.get("fp", 0)) != 1 or src == "" or src in mp_local_ips():
			continue
		var entry := {
			"ip": src, "port": clampi(int(d.get("port", MP_PORT)), 1, 65535),
			"name": String(d.get("name", "Pilot")).substr(0, 16),
			"map_id": clampi(int(d.get("map", 0)), 0, 6),
			"gamemode_id": clampi(int(d.get("mode", 0)), 0, 3),
			"players": clampi(int(d.get("players", 1)), 0, MP_MAX_PLAYERS),
			"max_players": clampi(int(d.get("max", MP_MAX_PLAYERS)), 1, MP_MAX_PLAYERS),
			"version": String(d.get("v", "")),
			"version_ok": String(d.get("gate", "")) == MP_VERSION_GATE,
			"seen": Time.get_ticks_msec() / 1000.0,
		}
		var key := src + ":" + str(entry["port"])
		if not _mp_nearby.has(key) or _mp_nearby[key]["players"] != entry["players"] \
				or _mp_nearby[key]["map_id"] != entry["map_id"]:
			changed = true
		_mp_nearby[key] = entry
	var now := Time.get_ticks_msec() / 1000.0
	for key in _mp_nearby.keys():
		if now - float(_mp_nearby[key]["seen"]) > 3.5:
			_mp_nearby.erase(key)
			changed = true
	if changed:
		get_tree().call_group("menu", "mp_nearby_updated")

func _mp_send_beacon() -> void:
	if _mp_disc_send == null:
		_mp_disc_send = PacketPeerUDP.new()
		_mp_disc_send.set_broadcast_enabled(true)
	var payload := JSON.stringify({
		"fp": 1, "v": game_version(), "gate": MP_VERSION_GATE,
		"name": _mp_local_name(),
		"map": clampi(int(settings.get("map", 0)), 0, 6),
		"mode": clampi(int(settings.get("gamemode", 0)), 0, 11),
		"players": mp_peers.size(), "max": MP_MAX_PLAYERS, "port": MP_PORT,
	}).to_utf8_buffer()
	_mp_disc_send.set_dest_address("255.255.255.255", MP_DISCOVERY_PORT)
	_mp_disc_send.put_packet(payload)
	for ip in mp_local_ips():
		var o := String(ip).split(".")
		if o.size() == 4:
			_mp_disc_send.set_dest_address("%s.%s.%s.255" % [o[0], o[1], o[2]], MP_DISCOVERY_PORT)
			_mp_disc_send.put_packet(payload)

func _mp_transport_is_lan() -> bool:
	return String(get("mp_transport")) == "lan" if "mp_transport" in self else true

# Join watchdog: ENet/EOS can hang forever on an unreachable host.
func _mp_begin_join(target: String) -> void:
	_mp_joining = true
	_mp_join_t = 0.0
	_mp_join_target = target
	get_tree().call_group("menu", "mp_joining_changed", true)

func _mp_end_join() -> void:
	if _mp_joining:
		_mp_joining = false
		get_tree().call_group("menu", "mp_joining_changed", false)

func mp_is_joining() -> bool:
	return _mp_joining

func mp_cancel_join() -> void:
	if EosService.busy:
		EosService.cancel_pending()
		get_tree().call_group("menu", "mp_joining_changed", false)
		return
	if not _mp_joining:
		return
	mp_disconnect()
	mp_set_status("Join cancelled.")
	get_tree().call_group("menu", "show_panel", "multiplayer")

func _mp_join_tick(delta: float) -> void:
	_mp_discovery_tick(delta)
	if not _mp_joining:
		return
	_mp_join_t += delta
	if _mp_join_t < MP_JOIN_TIMEOUT:
		return
	var eos := "mp_transport" in self and String(get("mp_transport")) == "eos"
	var msg := ("Couldn't reach the host in %ds. They may have left, or their connection blocks peer-to-peer. Ask them to re-create the lobby and try again." % int(MP_JOIN_TIMEOUT)) if eos else \
		("Couldn't reach %s in %ds. Check: same Wi-Fi, host lobby still open, address copied exactly, and both on the same game version (%s)." % [_mp_join_target, int(MP_JOIN_TIMEOUT), game_version()])
	mp_disconnect()
	mp_set_status(msg)
	get_tree().call_group("menu", "show_panel", "multiplayer")

@rpc("authority", "call_remote", "reliable")
func _rpc_join_rejected(reason: String) -> void:
	mp_disconnect()
	mp_set_status(reason)
	get_tree().call_group("menu", "show_panel", "multiplayer")

func mp_host() -> void:
	if _mp_hosting:
		mp_set_status("Already creating the LAN lobby...")
		return
	_mp_hosting = true
	if mp_active:
		mp_disconnect()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(MP_PORT, MP_MAX_PLAYERS - 1)
	for attempt in 3:
		if err == OK:
			break
		await get_tree().create_timer(0.4).timeout
		peer = ENetMultiplayerPeer.new()
		err = peer.create_server(MP_PORT, MP_MAX_PLAYERS - 1)
	_mp_hosting = false
	if err != OK:
		mp_set_status("Couldn't create the LAN lobby (error %d) — port %d is busy, usually another lobby still closing. Wait a few seconds and tap HOST LAN LOBBY again; if it persists, restart the game." % [err, MP_PORT])
		return
	multiplayer.multiplayer_peer = peer
	mp_active = true
	mp_is_host = true
	mp_started = false
	mp_in_lobby = true
	mp_transport = "lan"
	mp_join_code = ""
	_mp_join_ip = ""
	mp_peers = {1: _mp_entry(_mp_local_name(), _mp_local_skin())}
	_mp_apply_team_pref(1, _mp_local_team_pref())
	_mp_rebalance_teams()
	# Lobby first (Logan): wait here for pilots, host starts match.
	state = "menu"
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if menu_cam:
		menu_cam.current = true
	show_menu_map(int(settings.get("map", 0)))
	var ips := mp_local_ips()
	_mp_hosting = false
	mp_set_status("Lobby open — join IP: %s" % (", ".join(ips) if not ips.is_empty() else "(check Wi-Fi IP)"))
	get_tree().call_group("menu", "show_panel", "lobby")
	_mp_refresh_lobby()

func mp_join(ip: String) -> void:
	if mp_active:
		mp_disconnect()
	var parsed := mp_parse_address(ip)
	if not bool(parsed["ok"]):
		mp_set_status(String(parsed["error"]))
		return
	var host := String(parsed["ip"])
	var port := int(parsed["port"])
	if host in mp_local_ips() or host == "127.0.0.1":
		mp_set_status("That's this phone's own address — you need the HOST phone's address (or tap their lobby under Nearby).")
		return
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(host, port)
	if err != OK:
		mp_set_status("Couldn't start joining %s:%d (error %d). Check the address and your Wi-Fi." % [host, port, err])
		return
	multiplayer.multiplayer_peer = peer
	mp_active = true
	mp_is_host = false
	mp_started = false
	mp_in_lobby = false
	mp_transport = "lan"
	mp_join_code = ""
	_mp_join_ip = host
	mp_peers = {}
	_mp_begin_join("%s:%d" % [host, port])
	mp_set_status("Connecting to %s:%d ... (tap CANCEL to stop)" % [host, port])

# --- EOS online lobbies (Epic) ---
# EosService owns login + the EOS lobby; here we start the P2P peer
# (host is peer id 1, same as ENet) and reuse the roster/RPC flow.
func mp_host_eos() -> void:
	if EosService.busy:
		mp_set_status("Already working on it — wait for it to finish or tap CANCEL.")
		return
	if mp_active:
		mp_disconnect()
	var ok: bool = await EosService.host_lobby(_mp_local_name(),
		clampi(int(settings.get("map", 0)), 0, 6),
		clampi(int(settings.get("gamemode", 0)), 0, 11), MP_MAX_PLAYERS)
	if not ok:
		mp_set_status(EosService.status)
		return
	var peer := EOSGMultiplayerPeer.new()
	var err := peer.create_server(EosConfig.SOCKET_NAME)
	if err != OK:
		EosService.leave_lobby()
		mp_set_status("Online lobby created but hosting failed (error %d)." % err)
		return
	multiplayer.multiplayer_peer = peer
	mp_active = true
	mp_is_host = true
	mp_started = false
	mp_in_lobby = true
	mp_transport = "eos"
	mp_join_code = EosService.join_code
	_mp_join_ip = ""
	mp_peers = {1: _mp_entry(_mp_local_name(), _mp_local_skin())}
	_mp_apply_team_pref(1, _mp_local_team_pref())
	_mp_rebalance_teams()
	state = "menu"
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if menu_cam:
		menu_cam.current = true
	show_menu_map(int(settings.get("map", 0)))
	mp_set_status("Online lobby open — join code %s" % mp_join_code)
	get_tree().call_group("menu", "show_panel", "lobby")
	_mp_refresh_lobby()

func mp_join_eos_code(code: String) -> void:
	if EosService.busy:
		return
	if mp_active:
		mp_disconnect()
	if await EosService.join_by_code(code, _mp_local_name()):
		mp_join_eos(EosService.host_product_user_id())
	else:
		mp_set_status(EosService.status)

func mp_join_eos_browse(index: int) -> void:
	if EosService.busy:
		return
	if mp_active:
		mp_disconnect()
	if await EosService.join_browse(index, _mp_local_name()):
		mp_join_eos(EosService.host_product_user_id())
	else:
		mp_set_status(EosService.status)

func mp_browse_eos() -> void:
	if EosService.busy:
		return
	await EosService.browse(_mp_local_name())
	mp_set_status(EosService.status)

# P2P connect to the EOS lobby owner; roster/hello then run as LAN.
func mp_join_eos(host_product_user_id: String) -> void:
	var peer := EOSGMultiplayerPeer.new()
	var err := peer.create_client(EosConfig.SOCKET_NAME, host_product_user_id)
	if err != OK:
		EosService.leave_lobby()
		mp_set_status("Could not connect to the host (error %d). Try joining again." % err)
		return
	multiplayer.multiplayer_peer = peer
	mp_active = true
	mp_is_host = false
	mp_started = false
	mp_in_lobby = false
	mp_transport = "eos"
	mp_join_code = EosService.join_code
	_mp_join_ip = ""
	mp_peers = {}
	_mp_begin_join("online lobby " + mp_join_code)
	mp_set_status("Connecting to online lobby %s ... (tap CANCEL to stop)" % mp_join_code)

func _mp_eos_lobby_lost(text: String) -> void:
	# EOS lobby closed under us (host destroyed it / disconnect).
	# In the waiting lobby that ends the session; mid-match the P2P
	# peer decides, so only tear down pre-match.
	if mp_active and mp_transport == "eos" and not mp_started:
		mp_disconnect()
		get_tree().call_group("menu", "show_panel", "multiplayer")
		mp_set_status(text)

func mp_disconnect() -> void:
	_mp_end_join()
	for id in mp_peers.keys():
		_mp_remove_avatar(int(id))
	mp_peers.clear()
	if multiplayer.multiplayer_peer:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null
	if mp_transport == "eos":
		EosService.leave_lobby()  # host destroys the lobby
	mp_active = false
	mp_is_host = false
	mp_started = false
	mp_in_lobby = false
	mp_transport = ""
	mp_join_code = ""
	_mp_join_ip = ""
	_mp_dead = false
	_set_enemies_visible(true)
	mp_set_status("")


func mp_leave_lobby() -> void:
	var was_host := mp_is_host
	mp_disconnect()
	mp_set_status("Lobby closed." if was_host else "Left the lobby.")

func _mp_roster_dict() -> Dictionary:
	var roster := {}
	for pid in mp_peers.keys():
		var e: Dictionary = mp_peers[pid]
		roster[pid] = [e["name"], e["skin"], e["weapon"], e["hp"], e["alive"], e["kills"], e["deaths"], int(e.get("team", 0)), int(e.get("team_pref", -1))]
	return roster

func _mp_apply_roster(roster: Dictionary) -> void:
	var old := mp_peers
	mp_peers = {}
	for pid in roster.keys():
		var r: Array = roster[pid]
		var e := _mp_entry(String(r[0]), int(r[1]))
		e["weapon"] = int(r[2]); e["hp"] = float(r[3]); e["alive"] = bool(r[4])
		e["kills"] = int(r[5]); e["deaths"] = int(r[6])
		e["team"] = int(r[7]) if r.size() > 7 else 0
		e["team_pref"] = int(r[8]) if r.size() > 8 else -1
		if old.has(int(pid)):
			for k in ["node", "label", "anim", "anim_state", "visual", "target_pos", "target_yaw", "seen"]:
				if old[int(pid)].has(k):
					e[k] = old[int(pid)][k]
		mp_peers[int(pid)] = e

func _mp_refresh_lobby() -> void:
	get_tree().call_group("menu", "refresh_lobby")

func _mp_broadcast_lobby() -> void:
	_mp_refresh_lobby()
	if mp_is_host and mp_in_lobby:
		_rpc_lobby_update.rpc(_mp_roster_dict(), clampi(int(settings.get("map", 0)), 0, 6), clampi(int(settings.get("gamemode", 0)), 0, 11))

@rpc("authority", "call_remote", "reliable")
func _rpc_lobby_update(roster: Dictionary, map_id: int, gamemode: int) -> void:
	_mp_end_join()
	if mp_started:
		return
	settings["map"] = clampi(map_id, 0, 6)
	settings["gamemode"] = clampi(gamemode, 0, 11)
	_mp_apply_roster(roster)
	mp_in_lobby = true
	state = "menu"
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if menu_cam:
		menu_cam.current = true
	show_menu_map(int(settings["map"]))
	mp_set_status("In lobby — waiting for the host to start (%d/%d pilots)" % [mp_peers.size(), MP_MAX_PLAYERS])
	get_tree().call_group("menu", "show_panel", "lobby")
	_mp_refresh_lobby()

# Team choice (Logan): each pilot picks AUTO / BLUE / RED in the
# lobby. BLUE/RED is always respected, even if teams end up uneven;
# only AUTO pilots are moved to balance. FFA ignores teams entirely.
func _mp_local_team_pref() -> int:
	return clampi(int(settings.get("mp_team_pref", -1)), -1, 1)

func _mp_apply_team_pref(id: int, pref: int) -> void:
	if not mp_peers.has(id):
		return
	mp_peers[id]["team_pref"] = clampi(pref, -1, 1)
	if int(mp_peers[id]["team_pref"]) >= 0:
		mp_peers[id]["team"] = int(mp_peers[id]["team_pref"])

func _mp_rebalance_teams() -> void:
	var ids: Array = mp_peers.keys()
	ids.sort()
	var counts := [0, 0]
	for id in ids:
		var pref := int(mp_peers[id].get("team_pref", -1))
		if pref >= 0:
			mp_peers[id]["team"] = pref
			counts[pref] += 1
	for id in ids:
		if int(mp_peers[id].get("team_pref", -1)) < 0:
			var team := 0 if counts[0] <= counts[1] else 1
			mp_peers[id]["team"] = team
			counts[team] += 1

# Lobby YOUR TEAM button: AUTO -> BLUE -> RED -> AUTO. Host applies
# locally; joiners ask the host, who owns the roster and rebroadcasts.
func mp_cycle_team_pref() -> void:
	if not mp_in_lobby or int(settings.get("gamemode", 0)) == 8:
		return
	var next := _mp_local_team_pref() + 1
	if next > 1:
		next = -1
	settings["mp_team_pref"] = next
	save_settings()
	if mp_is_host:
		_mp_apply_team_pref(1, next)
		_mp_rebalance_teams()
		_mp_broadcast_lobby()
	else:
		_rpc_set_team_pref.rpc_id(1, next)
		_mp_refresh_lobby()

@rpc("any_peer", "call_remote", "reliable")
func _rpc_set_team_pref(pref: int) -> void:
	if not (mp_is_host and mp_in_lobby):
		return
	var id := multiplayer.get_remote_sender_id()
	if not mp_peers.has(id):
		return
	_mp_apply_team_pref(id, pref)
	_mp_rebalance_teams()
	_mp_broadcast_lobby()

func mp_lobby_cycle_map() -> void:
	if not (mp_is_host and mp_in_lobby):
		return
	settings["map"] = (int(settings.get("map", 0)) + 1) % 7
	save_settings()
	show_menu_map(int(settings["map"]))
	if mp_transport == "eos":
		EosService.update_lobby_settings(int(settings["map"]),
			clampi(int(settings.get("gamemode", 0)), 0, 11))
	_mp_broadcast_lobby()

func mp_lobby_cycle_gamemode() -> void:
	if not (mp_is_host and mp_in_lobby):
		return
	settings["gamemode"] = (int(settings.get("gamemode", 0)) + 1) % 12
	save_settings()
	if mp_transport == "eos":
		EosService.update_lobby_settings(clampi(int(settings.get("map", 0)), 0, 6),
			int(settings["gamemode"]))
	_mp_broadcast_lobby()

# Host presses START MATCH in the lobby: everyone spawns together.
func mp_start_match() -> void:
	if not (mp_is_host and mp_in_lobby):
		return
	_mp_rebalance_teams()
	for pid in mp_peers.keys():
		var e: Dictionary = mp_peers[pid]
		e["hp"] = 100.0; e["alive"] = true; e["kills"] = 0; e["deaths"] = 0
		e["regen_delay_t"] = 0.0; e["regen_dirty"] = false; e["seen"] = false; e["protect_t"] = 2.0
	var ids: Array = mp_peers.keys()
	ids.sort()
	var indices := {}
	for i in ids.size():
		indices[ids[i]] = i
	mp_in_lobby = false
	mp_started = true
	_rpc_start_match.rpc(clampi(int(settings.get("map", 0)), 0, 6), clampi(int(settings.get("gamemode", 0)), 0, 11), _mp_roster_dict(), indices)
	start_game()
	_mp_spawn_local(int(indices.get(1, 0)))
	for pid in mp_peers.keys():
		if int(pid) != 1:
			_mp_ensure_avatar(int(pid))
	mp_set_status("Hosting match — %d pilot(s) on %s" % [mp_peers.size(), MAP_NAMES[clampi(int(settings.get("map", 0)), 0, 6)]])
	mp_feed("Match started — %d pilots" % mp_peers.size())

@rpc("authority", "call_remote", "reliable")
func _rpc_start_match(map_id: int, gamemode: int, roster: Dictionary, indices: Dictionary) -> void:
	settings["map"] = clampi(map_id, 0, 6)
	settings["gamemode"] = clampi(gamemode, 0, 11)
	_mp_apply_roster(roster)
	mp_in_lobby = false
	mp_started = true
	start_game()
	var my_id := multiplayer.get_unique_id()
	_mp_spawn_local(int(indices.get(my_id, 0)))
	for pid in mp_peers.keys():
		if int(pid) != my_id:
			_mp_ensure_avatar(int(pid))
	mp_set_status("In match — %d pilot(s). Host map: %s" % [mp_peers.size(), MAP_NAMES[clampi(map_id, 0, 6)]])
	mp_feed("Match started")

func _mp_entry(pname: String, skin: int) -> Dictionary:
	return {"name": pname, "skin": skin, "weapon": 0, "hp": 100.0, "alive": true, "team": 0, "team_pref": -1,
		"regen_delay_t": 0.0, "regen_dirty": false,
		"kills": 0, "deaths": 0, "node": null, "label": null, "anim": null,
		"anim_state": "", "target_pos": Vector3.ZERO, "target_yaw": 0.0, "seen": false}

func _mp_spawn_points() -> Array:
	var pts: Array = [player_spawn]
	for sp in enemy_spawns:
		pts.append(sp + Vector3(0, 1, 0))
	return pts

func _mp_team_base(team: int) -> Vector3:
	if team == 0 or enemy_spawns.is_empty():
		return player_spawn + Vector3(0, 1, 0)
	var far: Vector3 = enemy_spawns[0]
	var fd := -1.0
	for sp in enemy_spawns:
		var dd: float = sp.distance_to(player_spawn)
		if dd > fd:
			fd = dd
			far = sp
	return far + Vector3(0, 1, 0)

func _mp_local_team() -> int:
	var my_id := multiplayer.get_unique_id()
	if mp_peers.has(my_id):
		return int(mp_peers[my_id].get("team", 0))
	return 0

func _mp_spawn_local(index: int) -> void:
	var pos: Vector3
	if int(settings.get("gamemode", 0)) > 0 and int(settings.get("gamemode", 0)) != 8:
		pos = _mp_team_base(_mp_local_team()) + Vector3(float(index % 3 - 1) * 2.5, 0, float(index % 2) * 2.5)
	else:
		var pts := _mp_spawn_points()
		pos = pts[absi(index) % pts.size()]
	if player_node:
		player_node.position = pos
		player_node.velocity = Vector3.ZERO
		player_node.yaw = player_yaw
		player_node.pitch = 0.0
		player_node.hp = 100.0
		player_node.visible = true
	_mp_dead = false

func _mp_connected_to_server() -> void:
	mp_set_status("Connected — entering lobby ...")
	_rpc_hello.rpc_id(1, _mp_local_name(), _mp_local_skin(),
		int(player_node.cur) if player_node else 0, MP_VERSION_GATE, _mp_local_team_pref())

func _mp_connection_failed() -> void:
	var msg := "Connection failed. The host may have left — try joining again." \
		if mp_transport == "eos" else \
		"Connection failed. Same Wi-Fi? Correct IP? Host running?"
	mp_set_status(msg)
	mp_disconnect()
	mp_set_status(msg)

func _mp_server_disconnected() -> void:
	var was_lobby := mp_in_lobby
	mp_disconnect()
	quit_to_menu()
	mp_set_status("Host closed the lobby." if was_lobby else "Host disconnected.")
	if was_lobby:
		get_tree().call_group("menu", "show_panel", "multiplayer")

func _mp_peer_connected(_id: int) -> void:
	pass  # registration happens in _rpc_hello

func _mp_peer_disconnected(id: int) -> void:
	if mp_peers.has(id):
		mp_feed("%s left" % String(mp_peers[id]["name"]))
		_mp_remove_avatar(id)
		mp_peers.erase(id)
	if mp_is_host and mp_in_lobby:
		_mp_rebalance_teams()
		_mp_broadcast_lobby()
	elif mp_is_host:
		_rpc_peer_left.rpc(id)

@rpc("any_peer", "call_remote", "reliable")
func _rpc_hello(pname: String, skin: int, weapon: int, gate: String = "", team_pref: int = -1) -> void:
	if not mp_is_host:
		return
	var id := multiplayer.get_remote_sender_id()
	if gate != MP_VERSION_GATE:
		_rpc_join_rejected.rpc_id(id, "Version mismatch — the host is on %s and you're on a different build. Everyone must update to the same version." % game_version())
		get_tree().create_timer(0.6).timeout.connect(func() -> void:
			if multiplayer.multiplayer_peer:
				multiplayer.multiplayer_peer.disconnect_peer(id))
		return
	var entry := _mp_entry(pname.substr(0, 16) if pname != "" else "Pilot", clampi(skin, 0, 3))
	entry["weapon"] = weapon
	entry["team_pref"] = clampi(team_pref, -1, 1)
	mp_peers[id] = entry
	if mp_in_lobby and not mp_started:
		# Wait in the lobby; host starts everyone together.
		_mp_rebalance_teams()
		mp_feed("%s joined the lobby" % entry["name"])
		_mp_broadcast_lobby()
		return
	# Late join into a running match: respect their pick, AUTO
	# fills the smaller team, nobody already playing moves.
	var counts := [0, 0]
	for pid in mp_peers.keys():
		if int(pid) != id:
			counts[int(mp_peers[pid].get("team", 0))] += 1
	entry["team"] = int(entry["team_pref"]) if int(entry["team_pref"]) >= 0 else (0 if counts[0] <= counts[1] else 1)
	_mp_ensure_avatar(id)
	var spawn_index := mp_peers.size() - 1
	_rpc_welcome.rpc_id(id, built_map, _mp_roster_dict(), spawn_index, int(settings.get("gamemode", 0)))
	_rpc_peer_joined.rpc(id, entry["name"], entry["skin"], weapon, int(entry["team"]))
	mp_feed("%s joined" % entry["name"])

@rpc("authority", "call_remote", "reliable")
func _rpc_welcome(map_id: int, roster: Dictionary, spawn_index: int, gamemode: int = 0) -> void:
	_mp_end_join()
	settings["map"] = clampi(map_id, 0, 6)
	settings["gamemode"] = clampi(gamemode, 0, 11)
	mp_peers = {}
	for pid in roster.keys():
		var r: Array = roster[pid]
		var e := _mp_entry(String(r[0]), int(r[1]))
		e["weapon"] = int(r[2]); e["hp"] = float(r[3]); e["alive"] = bool(r[4])
		e["kills"] = int(r[5]); e["deaths"] = int(r[6])
		e["team"] = int(r[7]) if r.size() > 7 else 0
		e["team_pref"] = int(r[8]) if r.size() > 8 else -1
		mp_peers[int(pid)] = e
	var my_id := multiplayer.get_unique_id()
	if not mp_peers.has(my_id):
		mp_peers[my_id] = _mp_entry(_mp_local_name(), _mp_local_skin())
	mp_started = true
	mp_in_lobby = false
	start_game()
	_mp_spawn_local(spawn_index)
	for pid in mp_peers.keys():
		if int(pid) != my_id:
			_mp_ensure_avatar(int(pid))
	mp_set_status("In match — %d pilot(s). Host map: %s" % [mp_peers.size(), MAP_NAMES[clampi(map_id, 0, 6)]])
	mp_feed("Joined match")

@rpc("authority", "call_remote", "reliable")
func _rpc_peer_joined(id: int, pname: String, skin: int, weapon: int, team: int = 0) -> void:
	if id == multiplayer.get_unique_id():
		return
	if not mp_peers.has(id):
		var e := _mp_entry(pname, skin)
		e["weapon"] = weapon
		e["team"] = team
		mp_peers[id] = e
	_mp_ensure_avatar(id)
	mp_feed("%s joined" % pname)

@rpc("authority", "call_remote", "reliable")
func _rpc_peer_left(id: int) -> void:
	if mp_peers.has(id):
		_mp_remove_avatar(id)
		mp_peers.erase(id)

func _mp_ensure_avatar(id: int) -> void:
	if not mp_peers.has(id) or id == multiplayer.get_unique_id():
		return
	var e: Dictionary = mp_peers[id]
	if e["node"] != null and is_instance_valid(e["node"]):
		return
	var body := CharacterBody3D.new()
	body.name = "RemotePilot_%d" % id
	body.set_meta("hp", float(e["hp"]))
	body.set_meta("peer_id", id)
	body.add_to_group("dummy")
	body.add_to_group("mp_player")
	var col := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.38
	shape.height = 1.8
	col.shape = shape
	body.add_child(col)
	var visual := Node3D.new()
	visual.name = "Body"
	body.add_child(visual)
	e["visual"] = visual
	_mp_build_avatar_model(e)
	var label := Label3D.new()
	label.text = String(e["name"])
	label.font_size = 64
	label.pixel_size = 0.006
	label.position = Vector3(0, 1.35, 0)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	# Nametags never show through obstacles (Logan): depth-tested,
	# plus a throttled LOS/distance check in _mp_update_nametags.
	label.no_depth_test = false
	label.visible = false
	label.modulate = Color(0.75, 0.95, 1.0)
	label.outline_size = 10
	label.outline_modulate = Color(0, 0, 0, 0.85)
	body.add_child(label)
	e["label"] = label
	var rap := AudioStreamPlayer3D.new()
	rap.stream = _remote_noise_stream()
	rap.volume_db = -60.0
	rap.max_distance = 25.0
	rap.unit_size = 3.0
	body.add_child(rap)
	rap.play()
	e["move_audio"] = rap
	body.set("physics_interpolation_mode", 0)  # manual snapshot interp
	body.position = e["target_pos"] if bool(e["seen"]) else player_spawn
	body.visible = bool(e["alive"])
	add_child(body)
	e["node"] = body

func _mp_build_avatar_model(e: Dictionary) -> void:
	var visual: Node3D = e.get("visual")
	if visual == null:
		return
	for c in visual.get_children():
		c.queue_free()
	var pilot: Node3D = MP_PILOT_SCENES[clampi(int(e["skin"]), 0, 3)].instantiate()
	pilot.name = "PilotModel"
	pilot.scale = Vector3.ONE * 0.93
	pilot.position = Vector3(0, -0.90, 0)
	pilot.rotation.y = PI  # model faces +Z; body look is -Z (Logan screenshot)
	visual.add_child(pilot)
	PilotRigid.make_rigid(pilot, true)
	var anim: AnimationPlayer = pilot.find_child("AnimationPlayer", true, false)
	if anim:
		for a_name in anim.get_animation_list():
			anim.get_animation(a_name).loop_mode = Animation.LOOP_LINEAR
		anim.play("idle")
	e["anim"] = anim
	e["anim_state"] = "idle"
	_mp_build_remote_weapon(e, visual)

# Third-person replicated weapon: distinct silhouette per current
# weapon id, built along body -Z (look direction) at chest height
# so it always points where the pilot aims, RPG included.
func _mp_build_remote_weapon(e: Dictionary, visual: Node3D) -> void:
	for c in visual.get_children():
		if c.name == "RemoteWeapon":
			c.queue_free()
	var w := clampi(int(e.get("weapon", 0)), 0, 15)
	var root := Node3D.new()
	root.name = "RemoteWeapon"
	root.position = Vector3(0.16, 0.28, -0.18)
	root.rotation.x = clampf(-float(e.get("target_pitch", 0.0)), -0.6, 0.6)
	visual.add_child(root)
	e["weapon_node"] = root
	var dk := Color(0.13, 0.14, 0.16)
	var gy := Color(0.35, 0.38, 0.40)
	var orng := Color(0.878, 0.482, 0.165)
	var olive := Color(0.35, 0.42, 0.25)
	var wood := Color(0.45, 0.28, 0.15)
	# lengths by class: pistol .28, SMG .55, rifle .8, sniper 1.15, RPG 1.05
	var lens := [0.82, 0.55, 0.72, 0.30, 0.95, 0.34, 0.88, 0.32, 1.18, 0.62, 0.34, 0.86, 0.40, 1.05, 0.80, 1.0]
	var L: float = lens[w]
	if w == 13:  # RPG-7: long tube on shoulder + orange warhead forward
		root.position = Vector3(0.20, 0.42, 0.05)
		_mp_wpart(root, Vector3(0.09, 0.09, L), Vector3(0, 0, -L * 0.28), olive)
		_mp_wpart(root, Vector3(0.13, 0.13, 0.22), Vector3(0, 0, -L * 0.82), orng)
		_mp_wpart(root, Vector3(0.05, 0.05, 0.16), Vector3(0, 0, -L * 1.0), dk)
		_mp_wpart(root, Vector3(0.04, 0.16, 0.05), Vector3(0, -0.12, -0.05), dk)
		_mp_wpart(root, Vector3(0.04, 0.14, 0.05), Vector3(0, -0.11, -0.38), dk)
		return
	_mp_wpart(root, Vector3(0.055, 0.09, L * 0.55), Vector3(0, 0, -L * 0.22), dk)  # receiver
	_mp_wpart(root, Vector3(0.035, 0.035, L * 0.55), Vector3(0, 0.015, -L * 0.72), gy)  # barrel
	_mp_wpart(root, Vector3(0.045, 0.14, 0.06), Vector3(0, -0.10, -L * 0.28), dk)  # mag/grip
	_mp_wpart(root, Vector3(0.04, 0.07, 0.16), Vector3(0, -0.01, 0.10), wood if w in [6, 11] else dk)  # stock
	if w in [2, 14]:  # GL / Auto GL drum
		_mp_wpart(root, Vector3(0.16, 0.16, 0.10), Vector3(0, -0.06, -L * 0.42), gy)
	if w in [8, 15]:  # scope
		_mp_wpart(root, Vector3(0.05, 0.05, 0.20), Vector3(0, 0.09, -L * 0.30), dk)
	if w == 4:  # LMG box
		_mp_wpart(root, Vector3(0.14, 0.16, 0.16), Vector3(0, -0.13, -L * 0.35), olive)
	if w in [5, 12, 9]:  # revolver cylinder
		_mp_wpart(root, Vector3(0.07, 0.07, 0.08), Vector3(0, 0, -L * 0.35), gy)
	if w == 7:  # smart pistol glow
		_mp_wpart(root, Vector3(0.03, 0.03, 0.10), Vector3(0, 0.05, -L * 0.45), Color(0.2, 0.9, 1.0))

func _mp_wpart(parent: Node3D, size: Vector3, pos: Vector3, color: Color) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = _mat(color)
	mi.mesh = bm
	mi.position = pos
	parent.add_child(mi)

func _mp_remove_avatar(id: int) -> void:
	if mp_peers.has(id):
		var n: Node = mp_peers[id].get("node")
		if n != null and is_instance_valid(n):
			n.queue_free()
		mp_peers[id]["node"] = null

func _mp_anim_code() -> int:
	if player_node == null:
		return 0
	if float(player_node.get("sliding")) > 0.0:
		return 3
	if float(player_node.get("wallrun_t")) > 0.0:
		# player wall_side < 0 means the wall is on the right; 6 = wallrun_left
		return 4 if float(player_node.get("wall_side")) < 0.0 else 6
	if not player_node.is_on_floor():
		return 5
	var sp := Vector2(player_node.velocity.x, player_node.velocity.z).length()
	if sp > 6.0:
		return 2
	if sp > 0.8:
		return 1
	return 0

# Player nametags: hidden when occluded or far away, for every
# remote pilot (teammates included). Depth testing alone would let
# a wide billboard peek around a corner, so also raycast LOS to
# head/chest at 10 Hz (max 7 remotes, cheap). Smoke blocks too,
# via _enemy_los. Fades out between 50 m and 75 m.
func _mp_update_nametags(delta: float) -> void:
	_mp_nametag_t -= delta
	if _mp_nametag_t > 0.0:
		return
	_mp_nametag_t = 0.1
	var eye := Vector3.ZERO
	var have_eye := false
	if player_node:
		eye = player_node.cam.global_position if player_node.cam else player_node.global_position + Vector3(0, 1.6, 0)
		have_eye = true
	for id in mp_peers.keys():
		if int(id) == multiplayer.get_unique_id():
			continue
		var e: Dictionary = mp_peers[id]
		var label: Label3D = e.get("label")
		if label == null or not is_instance_valid(label):
			continue
		var n: Node3D = e.get("node")
		if not have_eye or n == null or not is_instance_valid(n) or not bool(e.get("seen", false)) or not bool(e.get("alive", false)):
			label.visible = false
			continue
		var head := n.global_position + Vector3(0, 1.35, 0)
		var dist := eye.distance_to(head)
		if dist > 75.0:
			label.visible = false
			continue
		var exclude: Array = [n.get_rid()]
		if player_node:
			exclude.append(player_node.get_rid())
		var clear := _enemy_los(eye, head, exclude) or _enemy_los(eye, n.global_position + Vector3(0, 0.3, 0), exclude)
		label.visible = clear
		if clear:
			var alpha := clampf((75.0 - dist) / 25.0, 0.0, 1.0)
			label.modulate = Color(0.75, 0.95, 1.0, alpha)
			label.outline_modulate = Color(0, 0, 0, 0.85 * alpha)

func _mp_tick(delta: float) -> void:
	if mp_feed_t > 0.0:
		mp_feed_t -= delta
		if mp_feed_t <= 0.0 and mp_feed_label:
			mp_feed_label.text = ""
	if not mp_started or state != "playing" and state != "paused":
		return
	# Send local state at 20 Hz (pos+vel+flags for Hermite interp)
	_mp_send_t -= delta
	if _mp_send_t <= 0.0 and player_node:
		_mp_send_t = 0.05
		_rpc_state.rpc(player_node.global_position, player_node.velocity, float(player_node.yaw),
			float(player_node.pitch), _mp_local_skin(), int(player_node.cur),
			_mp_anim_code(), not _mp_dead, int(player_node.move_state_flags()))
		for ev in player_node.net_events:
			_rpc_move_event.rpc(String(ev), player_node.global_position, player_node.velocity)
		player_node.net_events.clear()
	# RTT ping (client -> host) for lag-comp rewind estimate
	if not mp_is_host:
		_mp_ping_t -= delta
		if _mp_ping_t <= 0.0:
			_mp_ping_t = 2.0
			_rpc_ping.rpc_id(1, Time.get_ticks_msec())
	# Interpolate remote avatars + animation
	for id in mp_peers.keys():
		if int(id) == multiplayer.get_unique_id():
			continue
		var e: Dictionary = mp_peers[id]
		var n: Node3D = e.get("node")
		if n == null or not is_instance_valid(n) or not bool(e["seen"]):
			continue
		_mp_render_remote(e, n)
		var wn: Node3D = e.get("weapon_node")
		if wn and is_instance_valid(wn):
			wn.rotation.x = clampf(-float(e.get("target_pitch", 0.0)), -0.6, 0.6)
		# Procedural pose layer: roll/pitch from state flags + velocity
		var flags := int(e.get("flags", 0))
		var vel_r: Vector3 = e.get("target_vel", Vector3.ZERO)
		var target_roll := 0.0
		if flags & 2:
			target_roll = -0.24 * signf(sin(float(e.get("target_yaw", 0.0)) - n.rotation.y) + 0.001)
		elif flags & 1:
			target_roll = 0.06
		n.rotation.z = lerpf(n.rotation.z, target_roll, clampf(delta * 8.0, 0.0, 1.0))
		var target_pitch := clampf(-vel_r.y * 0.02, -0.25, 0.35) if flags & 64 else 0.0
		if flags & 128:
			target_pitch = 0.30  # Booster Pack: lean into the boost
		elif flags & 1:
			target_pitch = 0.18
		n.rotation.x = lerpf(n.rotation.x, target_pitch, clampf(delta * 8.0, 0.0, 1.0))
		# Remote movement audio (counterplay): scrape loop by state
		var rap: AudioStreamPlayer3D = e.get("move_audio")
		if rap and is_instance_valid(rap):
			var audible := (flags & 3) != 0 and bool(e["alive"])
			var spd_r := Vector2(vel_r.x, vel_r.z).length()
			var vol_r := clampf(float(settings.get("move_audio_vol", 0.7)), 0.0, 1.0)
			rap.volume_db = lerpf(rap.volume_db, -14.0 + (vol_r - 0.7) * 12.0 if audible and vol_r > 0.01 else -60.0, clampf(delta * 8.0, 0.0, 1.0))
			rap.pitch_scale = lerpf(0.9, 1.3, clampf(spd_r / 14.0, 0.0, 1.0))
	_mp_update_nametags(delta)
	# Host-authoritative health regen: starts after 3 s without
	# damage, 25 HP/s, replicated ~5x/s (and on reaching full).
	if mp_is_host:
		_mp_regen_sync_t -= delta
		var flush := _mp_regen_sync_t <= 0.0
		if flush:
			_mp_regen_sync_t = 0.2
		for pid in mp_peers.keys():
			var pe: Dictionary = mp_peers[pid]
			# Spawn protection ticks unconditionally: it used to sit
			# below the full-HP continue, and protection itself kept
			# HP at 100, so respawned pilots stayed invulnerable
			# forever (zero damage while being shot, Logan video).
			pe["protect_t"] = maxf(float(pe.get("protect_t", 0.0)) - delta, 0.0)
			if not bool(pe["alive"]) or float(pe["hp"]) >= 100.0:
				continue
			pe["regen_delay_t"] = maxf(float(pe.get("regen_delay_t", 0.0)) - delta, 0.0)
			if float(pe["regen_delay_t"]) > 0.0:
				continue
			pe["hp"] = minf(float(pe["hp"]) + 18.0 * delta, 100.0)
			pe["regen_dirty"] = true
			if flush or float(pe["hp"]) >= 100.0:
				pe["regen_dirty"] = false
				_rpc_health.rpc(int(pid), float(pe["hp"]), true, int(pe["kills"]), int(pe["deaths"]), "", 0)
				_mp_on_health(int(pid), float(pe["hp"]), true, int(pe["kills"]), int(pe["deaths"]), "", 0)
	# Local respawn countdown (host confirms via _rpc_health)
	if _mp_dead:
		_mp_respawn_t -= delta
		mp_set_status("Down — respawning in %d ..." % maxi(1, int(ceil(_mp_respawn_t))))
		if _mp_respawn_t <= 0.0 and mp_is_host:
			_mp_host_respawn(1)

@rpc("any_peer", "call_remote", "unreliable")
func _rpc_state(pos: Vector3, vel: Vector3, yaw: float, pitch_v: float, skin: int, weapon: int, anim_code: int, alive: bool, flags: int) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not mp_peers.has(id):
		mp_peers[id] = _mp_entry("Pilot", skin)
	var e: Dictionary = mp_peers[id]
	var now := Time.get_ticks_msec()
	# Host sanity: no speed limit (Logan) — displacement allowance
	# scales with the faster of the previous/current reported
	# velocity, so legit high-speed chaining is never clamped,
	# while a teleport (big jump with no matching velocity) is.
	if not (pos.is_finite() and vel.is_finite()):
		return
	if mp_is_host and e.has("last_pos"):
		var dt_s := clampf(float(now - int(e.get("last_ms", now))) / 1000.0, 0.01, 0.25)
		var prev_vel: Vector3 = e.get("target_vel", Vector3.ZERO)
		var allow_speed := maxf(26.0, maxf(prev_vel.length(), vel.length()))
		var max_disp := allow_speed * dt_s * 1.5 + 1.0
		var disp: Vector3 = pos - (e["last_pos"] as Vector3)
		if disp.length() > max_disp and bool(e["alive"]):
			pos = (e["last_pos"] as Vector3) + disp.normalized() * max_disp
			e["sanity_flags"] = int(e.get("sanity_flags", 0)) + 1
	e["last_pos"] = pos
	e["last_ms"] = now
	e["target_pos"] = pos
	e["target_vel"] = vel
	e["target_yaw"] = yaw
	e["target_pitch"] = pitch_v
	e["flags"] = flags
	var weapon_changed := int(e.get("weapon", -1)) != weapon
	e["weapon"] = weapon
	e["seen"] = true
	var snaps: Array = e.get("snapshots", [])
	snaps.append([now, pos, vel, yaw])
	while snaps.size() > 24:
		snaps.remove_at(0)
	e["snapshots"] = snaps
	if int(e["skin"]) != skin:
		e["skin"] = skin
		if e.get("node") != null:
			_mp_build_avatar_model(e)
	_mp_ensure_avatar(id)
	if weapon_changed and e.get("visual") != null:
		_mp_build_remote_weapon(e, e["visual"])
	var n: Node3D = e.get("node")
	if n and is_instance_valid(n):
		n.visible = alive and bool(e["alive"]) and not (flags & 512)
		n.set_meta("cloaked", bool(flags & 256))
		if flags & 256:
			n.visible = false  # cloak real vs pilots; Smart lock rejects cloaked
	var anim: AnimationPlayer = e.get("anim")
	if anim:
		var want: String = ["idle", "run", "sprint", "slide", "wallrun_right", "fall", "wallrun_left"][clampi(anim_code, 0, 6)]
		if String(e["anim_state"]) != want and anim.has_animation(want):
			e["anim_state"] = want
			anim.play(want, 0.14 if want == "slide" or want.begins_with("wallrun") else 0.24)
		# Stride matched to replicated movement speed (less foot-sliding)
		var n2: Node3D = e.get("node")
		if n2 and is_instance_valid(n2):
			var sp2 := Vector2(n2.global_position.x - float(e.get("anim_px", n2.global_position.x)), n2.global_position.z - float(e.get("anim_pz", n2.global_position.z))).length() / 0.05
			e["anim_px"] = n2.global_position.x
			e["anim_pz"] = n2.global_position.z
			var ts := 1.0
			match want:
				"run":
					ts = clampf(sp2 / 4.4, 0.8, 1.25)
				"sprint":
					ts = clampf(sp2 / 6.8, 0.85, 1.2)
				"slide":
					ts = 0.9
				_:
					if want.begins_with("wallrun"):
						ts = clampf(sp2 / 8.0, 0.9, 1.12)
			anim.speed_scale = lerpf(anim.speed_scale, ts, 0.35)

# Shooting FX replication (damage itself is host-authoritative)
func mp_on_shoot(weapon: int, origin: Vector3, dir: Vector3) -> void:
	if mp_active and mp_started:
		_rpc_shot.rpc(weapon, origin, dir)

@rpc("any_peer", "call_remote", "unreliable")
func _rpc_shot(weapon: int, origin: Vector3, dir: Vector3) -> void:
	# Minimap firing ping: stamp the shooter (HUD fades it over 2.5 s)
	var shooter := multiplayer.get_remote_sender_id()
	if mp_peers.has(shooter):
		mp_peers[shooter]["last_shot_ms"] = Time.get_ticks_msec()
	var snd: String = ["ar", "smg", "gl", "pistol", "lmg", "revolver", "shotgun", "smart_fire", "sniper", "sniper", "pistol", "ar", "revolver", "rpg_launch", "agl_fire", "sniper"][clampi(weapon, 0, 15)]
	play_sfx_3d(snd, origin)
	if bool(settings.get("sound_icons_on", true)) and player_node:
		var rel := origin - player_node.global_position
		var ang := wrapf(atan2(-rel.x, -rel.z) - float(player_node.yaw), -PI, PI)
		var arrow := "⬆" if absf(ang) < 0.6 else ("⬅" if ang > 0 else "➡")
		if absf(ang) > 2.4: arrow = "⬇"
		sound_icon_text = "🔊 %s %dm" % [arrow, int(rel.length())]; _sound_icon_t = 1.4
	if weapon not in [2, 13, 14]:
		_enemy_tracer(origin, origin + dir.normalized() * 60.0)

# --- Host-authoritative damage / death / respawn ---
func mp_request_damage(target_id: int, amount: float, headshot: bool, weapon_key := "", instant := false, hit_pos := Vector3.ZERO, shot_origin := Vector3.ZERO) -> void:
	if not mp_active or amount <= 0.0 or not is_finite(amount):
		return
	if int(settings.get("gamemode", 0)) > 0 and int(settings.get("gamemode", 0)) != 8 and mp_peers.has(target_id) and int(mp_peers[target_id].get("team", 0)) == _mp_local_team():
		return  # no friendly fire in team modes
	# No predicted hitmarker: it used to show even when the host
	# rejected the hit (spawn protection / phase / validation),
	# which read as "hitmarker but zero damage". The host now
	# confirms every accepted hit via _rpc_damage_confirm.
	var origin := shot_origin
	if origin == Vector3.ZERO and player_node and player_node.cam:
		origin = player_node.cam.global_position
	if mp_is_host:
		_mp_apply_damage(multiplayer.get_unique_id(), target_id, amount, origin, 0.0, weapon_key, instant, headshot, hit_pos)
	else:
		_rpc_damage.rpc_id(1, target_id, clampf(amount, 0.0, 400.0), origin, _mp_rtt_ms, weapon_key, instant, headshot, hit_pos)

@rpc("any_peer", "call_remote", "reliable")
func _rpc_damage(target_id: int, amount: float, origin: Vector3, rtt_ms: float, weapon_key := "", instant := false, headshot := false, hit_pos := Vector3.ZERO) -> void:
	if mp_is_host:
		_mp_apply_damage(multiplayer.get_remote_sender_id(), target_id, clampf(amount, 0.0, 400.0), origin, rtt_ms, weapon_key, instant, headshot, hit_pos)

# Host -> attacker: this hit really landed (dealt = post-scale HP).
@rpc("authority", "call_remote", "reliable")
func _rpc_damage_confirm(dealt: float, target_hp: float, killed: bool, headshot: bool) -> void:
	_mp_damage_confirmed(dealt, target_hp, killed, headshot)

func _mp_damage_confirmed(_dealt: float, _target_hp: float, killed: bool, headshot: bool) -> void:
	get_tree().call_group("hud", "show_hitmarker", killed, headshot)
	play_hitmarker(killed, headshot)

@rpc("any_peer", "call_remote", "unreliable")
func _rpc_ping(t_ms: int) -> void:
	if mp_is_host:
		_rpc_pong.rpc_id(multiplayer.get_remote_sender_id(), t_ms)

@rpc("authority", "call_remote", "unreliable")
func _rpc_pong(t_ms: int) -> void:
	_mp_rtt_ms = lerpf(_mp_rtt_ms, float(Time.get_ticks_msec() - t_ms), 0.5)

@rpc("any_peer", "call_remote", "unreliable")
func _rpc_move_event(ev: String, pos: Vector3, vel: Vector3) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not mp_peers.has(id):
		return
	var e: Dictionary = mp_peers[id]
	e["last_event"] = ev
	# Snap a snapshot so interpolation doesn't smooth the discontinuity
	var snaps: Array = e.get("snapshots", [])
	snaps.append([Time.get_ticks_msec(), pos, vel, float(e.get("target_yaw", 0.0))])
	e["snapshots"] = snaps
	if ev == "booster_pack":
		play_sfx_3d("explosion", pos, -20.0, 1.8)  # remote jet whoosh
	elif ev in ["crouch_kick", "wall_attach", "wall_hang", "explosion_boost", "slant_boost"]:
		play_sfx_3d("hit", pos, -16.0, 0.6)

# Host cap on claimed pre-scale damage, by weapon + range. Generous
# (headshot x2, amped x1.25, A-Wall x2 all stack legitimately) but a
# client can no longer claim 400 with an AR. Falloff mirrors
# player.gd: full to optimal range, easing to a 60% floor.
func _mp_damage_cap(weapon_key: String, dist: float) -> float:
	match weapon_key:
		"7":
			return SMART_PVP_DAMAGE
		"hmg":
			return 180.0
		"melee", "axe":
			return 100.0
		"molotov":
			return 18.0
		"smoke":
			return 12.0
		"burn_card":
			return 250.0
		"shield_reflect":
			return 200.0
		"2":
			return 130.0
		"13":
			return 220.0
		"14":
			return 58.0
		"6":
			# Shotgun pellet curve (player.gd), amped +15%, hs/A-Wall
			var pts := [[6.0, 20.0], [12.0, 14.0], [20.0, 9.0], [30.0, 4.5]]
			var per := 4.5
			if dist <= pts[0][0]:
				per = pts[0][1]
			else:
				for i in range(1, pts.size()):
					if dist <= pts[i][0]:
						per = lerpf(pts[i - 1][1], pts[i][1], (dist - pts[i - 1][0]) / (pts[i][0] - pts[i - 1][0]))
						break
			return per * 1.15 * 4.0
		_:
			var base := {"0": 19.0, "1": 13.0, "3": 24.0, "4": 17.0, "5": 50.0,
				"8": 150.0, "9": 175.0, "10": 25.0, "11": 28.0, "12": 90.0, "15": 50.0}
			var opt := {"0": 28.0, "1": 14.0, "3": 18.0, "4": 26.0, "5": 22.0,
				"8": 90.0, "9": 60.0, "10": 16.0, "11": 24.0, "12": 30.0, "15": 60.0}
			if not base.has(weapon_key):
				return 100.0
			var fall := 1.0
			if dist > float(opt[weapon_key]):
				fall = maxf(0.60, 1.0 - (dist - float(opt[weapon_key])) / 90.0 * 0.40)
			return float(base[weapon_key]) * 5.0 * fall

func _mp_segment_distance(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return p.distance_to(a + ab * t)

func _mp_apply_damage(attacker_id: int, target_id: int, amount: float, origin := Vector3.ZERO, rtt_ms := 0.0, weapon_key := "", instant := false, headshot := false, hit_pos := Vector3.ZERO) -> void:
	if not mp_is_host or not mp_peers.has(target_id):
		return
	if amount <= 0.0 or not is_finite(amount) or not origin.is_finite() or not hit_pos.is_finite():
		return  # negative/NaN claims used to heal
	var e: Dictionary = mp_peers[target_id]
	if not bool(e["alive"]):
		return
	if attacker_id != target_id and not mp_peers.has(attacker_id):
		return
	if attacker_id != target_id and (int(e.get("flags", 0)) & 512):
		return  # Phase Shift invulnerable
	if attacker_id != target_id and float(e.get("protect_t", 0.0)) > 0.0:
		return  # spawn protection (2 s, ticks at full HP now)
	if int(settings.get("gamemode", 0)) > 0 and int(settings.get("gamemode", 0)) != 8 and attacker_id != target_id and mp_peers.has(attacker_id) and int(mp_peers[attacker_id].get("team", 0)) == int(e.get("team", 0)):
		return
	# Shooting ends your own spawn protection.
	if attacker_id != target_id and mp_peers.has(attacker_id):
		mp_peers[attacker_id]["protect_t"] = 0.0
	# Lag-comp validation against the ACTUAL hit point (spread and
	# pellets included), not the camera centre ray: the old check
	# rejected real pellet/spread hits whose centre ray missed.
	# Rewind = 100 ms render interp + full RTT (target state had to
	# travel target->host->shooter, the shot travels back), with
	# interpolated snapshots. Generous 1.15 m capsule tolerance:
	# only clearly-impossible hits are rejected.
	var hitscan: bool = weapon_key in ["0", "1", "3", "4", "5", "6", "8", "9", "10", "11", "12", "15", "hmg", "melee", "axe"]
	var shot_dist := origin.distance_to(hit_pos) if hit_pos != Vector3.ZERO else 0.0
	if attacker_id != target_id and hitscan and hit_pos != Vector3.ZERO:
		if shot_dist > 260.0:
			return
		if weapon_key in ["melee", "axe"] and shot_dist > 30.0:
			return
		var rewind_pos := _mp_rewound_pos(e, 100.0 + clampf(rtt_ms, 0.0, 250.0))
		var seg := _mp_segment_distance(hit_pos, rewind_pos + Vector3(0, -0.55, 0), rewind_pos + Vector3(0, 0.55, 0))
		if seg > 1.15:
			return
		# Origin must be near where the host last saw the attacker
		# (eye height + state latency + fast movement allowance).
		if origin != Vector3.ZERO and mp_peers.has(attacker_id):
			var known: Vector3 = player_node.global_position if attacker_id == 1 and player_node else Vector3(mp_peers[attacker_id].get("target_pos", origin))
			if origin.distance_to(known + Vector3(0, 0.7, 0)) > 9.0:
				return
	# PvP damage host-side so every path is covered; NPC damage
	# never reaches here, self-damage is unscaled. Instant-kill is
	# honoured ONLY for direct GL/RPG/sniper/Thunder, Smart is
	# host-fixed at 34 (exactly 3 hits), everything else is capped
	# by weapon/range then scaled.
	var dealt := amount
	if attacker_id != target_id:
		if instant and weapon_key in ["2", "13", "8", "9"]:
			dealt = 400.0  # direct hit: instant kill vs players
		elif weapon_key == "7":
			dealt = SMART_PVP_DAMAGE
		else:
			dealt = minf(amount, _mp_damage_cap(weapon_key, shot_dist)) * PVP_DAMAGE_SCALE
	e["regen_delay_t"] = 5.0
	e["hp"] = float(e["hp"]) - dealt
	var killed := float(e["hp"]) <= 0.0
	if killed:
		e["hp"] = 0.0
		e["alive"] = false
		e["deaths"] = int(e["deaths"]) + 1
		if mp_peers.has(attacker_id) and attacker_id != target_id:
			mp_peers[attacker_id]["kills"] = int(mp_peers[attacker_id]["kills"]) + 1
			var gm_k := int(settings.get("gamemode", 0))
			if gm_k in [1, 8, 11]:
				_mode_add_score(int(mp_peers[attacker_id].get("team", 0)), 1)
			elif gm_k == 4:
				bounty_carried += 25
			elif gm_k == 7 and marked_team[int(e.get("team", 0))] == target_id:
				_mode_add_score(int(mp_peers[attacker_id].get("team", 0)), 1); _pick_marked()
		for fi in 2:
			if flag_carrier[fi] == "peer%d" % target_id:
				var vp: Vector3 = player_node.global_position if target_id == 1 and player_node else Vector3(e.get("target_pos", mode_bases[fi]))
				_flag_drop(fi, vp)
		var killer_name := String(mp_peers[attacker_id]["name"]) if mp_peers.has(attacker_id) else "?"
		_rpc_health.rpc(target_id, 0.0, false, int(e["kills"]), int(e["deaths"]), killer_name, attacker_id)
		_mp_on_health(target_id, 0.0, false, int(e["kills"]), int(e["deaths"]), killer_name, attacker_id)
		# Host schedules the respawn
		var t := get_tree().create_timer(3.0)
		t.timeout.connect(func() -> void:
			if mp_is_host and mp_peers.has(target_id) and not bool(mp_peers[target_id]["alive"]):
				_mp_host_respawn(target_id))
	else:
		_rpc_health.rpc(target_id, float(e["hp"]), true, int(e["kills"]), int(e["deaths"]), "", attacker_id)
		_mp_on_health(target_id, float(e["hp"]), true, int(e["kills"]), int(e["deaths"]), "", attacker_id)
	if attacker_id != target_id and mp_peers.has(attacker_id):
		if attacker_id == 1:
			_mp_damage_confirmed(dealt, float(e["hp"]), killed, headshot)
		else:
			_rpc_damage_confirm.rpc_id(attacker_id, dealt, float(e["hp"]), killed, headshot)

func _mp_host_respawn(target_id: int) -> void:
	if not mp_peers.has(target_id):
		return
	if int(settings.get("gamemode", 0)) in [6, 11] and mode_over_t <= 0.0:
		return  # Live Fire / One Life: no respawn this round
	var e: Dictionary = mp_peers[target_id]
	e["hp"] = 100.0
	e["alive"] = true
	e["regen_delay_t"] = 0.0
	e["regen_dirty"] = false
	var pos := _best_spawn(int(e.get("team", 0)))
	e["protect_t"] = 2.0
	_rpc_respawn.rpc(target_id, pos)
	_mp_on_respawn(target_id, pos)

@rpc("authority", "call_remote", "reliable")
func _rpc_health(target_id: int, hp: float, alive: bool, kills_n: int, deaths_n: int, killer: String, attacker_id := 0) -> void:
	_mp_on_health(target_id, hp, alive, kills_n, deaths_n, killer, attacker_id)

func _mp_on_health(target_id: int, hp: float, alive: bool, kills_n: int, deaths_n: int, killer: String, attacker_id := 0) -> void:
	if mp_peers.has(target_id):
		var e: Dictionary = mp_peers[target_id]
		e["hp"] = hp
		e["alive"] = alive
		e["kills"] = kills_n
		e["deaths"] = deaths_n
		var n: Node3D = e.get("node")
		if n and is_instance_valid(n):
			n.set_meta("hp", hp)
			n.visible = alive
			n.collision_layer = 1 if alive else 0
	if target_id == multiplayer.get_unique_id():
		if player_node:
			player_node.hp = hp
		if not alive and not _mp_dead:
			burn_on_death()
			profile_record_death()
			if not dev_mode:
				begin_death_loadout(killer)
			_mp_dead = true
			_mp_respawn_t = 3.0
			if player_node:
				player_node.visible = false
			mp_feed("%s took you down" % killer if killer != "" else "You are down")
			play_sfx("kill", 0.0, 0.0, 0.7)
	elif not alive:
		if attacker_id == multiplayer.get_unique_id() and attacker_id != 0:
			profile_record_kill("")
			_on_kill_reward("", -1, true)
		var victim := String(mp_peers[target_id]["name"]) if mp_peers.has(target_id) else "Pilot"
		mp_feed("%s ▸ %s" % [killer, victim])

@rpc("authority", "call_remote", "reliable")
func _rpc_respawn(target_id: int, pos: Vector3) -> void:
	_mp_on_respawn(target_id, pos)

func _mp_on_respawn(target_id: int, pos: Vector3) -> void:
	if target_id == multiplayer.get_unique_id() and awaiting_respawn:
		_mp_pending_respawn = pos
		return
	_mp_apply_respawn(target_id, pos)

func _mp_apply_respawn(target_id: int, pos: Vector3) -> void:
	if mp_peers.has(target_id):
		var e: Dictionary = mp_peers[target_id]
		e["hp"] = 100.0
		e["alive"] = true
		e["target_pos"] = pos
		e["seen"] = true
		var n: Node3D = e.get("node")
		if n and is_instance_valid(n):
			n.global_position = pos
			n.set_meta("hp", 100.0)
			n.visible = true
			n.collision_layer = 1
	if target_id == multiplayer.get_unique_id():
		_mp_dead = false
		if player_node:
			player_node.teleport_to(pos)
			player_node.hp = 100.0
			player_node.visible = true
			for i in player_node.weapons.size():
				player_node.ammo[i] = player_node._mag_cap(i)
				player_node.reserve[i] = player_node.weapons[i]["reserve"]
		burn_apply_pending()
		mp_set_status("In match — %d pilot(s)" % mp_peers.size())

# Self-damage in MP (own explosives etc.) goes through the host too.
func mp_self_damage(amount: float) -> void:
	if mp_is_host:
		_mp_apply_damage(multiplayer.get_unique_id(), multiplayer.get_unique_id(), amount)
	else:
		_rpc_damage.rpc_id(1, multiplayer.get_unique_id(), clampf(amount, 0.0, 400.0), Vector3.ZERO, 0.0, "", false)

# --- Two-instance headless test: --mp-host-test / --mp-join-test ---
func _mp_test_tick(delta: float) -> void:
	_mp_test_t -= delta
	if _mp_test_t > 0.0:
		return
	_mp_test_stage += 1
	match _mp_test_stage:
		1:
			settings["player_name"] = "HostPilot" if _mp_test == "host" else "JoinPilot"
			if _mp_test == "host":
				mp_host()
				print("MPTEST host_started peers=", mp_peers.size())
			else:
				mp_join("127.0.0.1")
				print("MPTEST join_started")
			_mp_test_t = 2.0
		2:
			print("MPTEST ", _mp_test, " peers=", mp_peers.keys(), " lobby=", mp_in_lobby, " started=", mp_started, " state=", state)
			if _mp_test == "host":
				if mp_peers.size() < 2:
					_mp_test_stage = 1  # keep waiting in lobby
					_mp_test_t = 1.0
					return
				mp_start_match()
				print("MPTEST host_started_match peers=", mp_peers.size())
			if player_node:
				player_node.position += Vector3(3, 0, 0)
			_mp_test_t = 1.5
		3:
			# Host shoots the joiner (host-authoritative damage path)
			if _mp_test == "host":
				for id in mp_peers.keys():
					if int(id) != 1:
						_mp_apply_damage(1, int(id), 40.0)
						print("MPTEST host_dealt_damage to=", id)
			_mp_test_t = 1.5
		4:
			var my_id := multiplayer.get_unique_id()
			var my_hp := float(mp_peers[my_id]["hp"]) if mp_peers.has(my_id) else -1.0
			var remote_seen := 0
			for id in mp_peers.keys():
				if int(id) != my_id and bool(mp_peers[id].get("seen", false)):
					remote_seen += 1
			print("MPTEST ", _mp_test, " RESULT peers=", mp_peers.size(),
				" my_hp=", my_hp, " remote_seen=", remote_seen,
				" avatars=", get_tree().get_nodes_in_group("mp_player").size(), " lobby=", mp_in_lobby)
			_mp_test_t = 0.5
		_:
			get_tree().quit()

# Death -> loadout menu -> respawn (Logan)
var death_killer_name := ""
func begin_death_loadout(killer: String = "") -> void:
	death_killer_name = killer
	get_tree().call_group("hud", "show_death_card", "Killed by %s · %s · %s · %d dmg" % [killer if killer != "" else "the Frontier", death_weapon if death_weapon != "" else "unknown weapon", death_dir, int(death_damage)])
	awaiting_respawn = true
	state = "paused"
	clear_input_state()
	if not mp_active:
		get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().call_group("menu", "show_death_loadout")

func finish_respawn() -> void:
	get_tree().call_group("hud", "hide_death_card")
	if not awaiting_respawn:
		return
	awaiting_respawn = false
	state = "playing"
	clear_input_state()
	get_tree().paused = false
	get_tree().call_group("menu", "hide_menu")
	if mp_active:
		if _mp_pending_respawn != Vector3.INF:
			var pos := _mp_pending_respawn
			_mp_pending_respawn = Vector3.INF
			_mp_apply_respawn(multiplayer.get_unique_id(), pos)
		# else: host respawn timer still running; _mp_on_respawn
		# applies it when it lands. Player stays down until then.
	elif player_node:
		player_node.apply_loadout()
		player_node._do_respawn()
	if not (mp_active and _mp_dead):
		burn_apply_pending()  # picked card burns this life (MP waiting: _mp_apply_respawn does it)
	if player_node and player_node.cam:
		player_node.cam.current = true
	if not DisplayServer.is_touchscreen_available():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

# ================= Profile stats (local save) =================
# Name + email + stats live in user://settings.cfg on this device
# only -- there is no account server, so the email is a local label
# for the profile, not a login/recovery system (told to Logan).
const PROFILE_WEAPON_NAMES := {"hmg": "M2 Browning HMG", "axe": "Throwing Axe",
	"frag": "Frag Grenade", "molotov": "Molotov", "melee": "Melee"}

func profile_weapon_name(key: String) -> String:
	if PROFILE_WEAPON_NAMES.has(key):
		return PROFILE_WEAPON_NAMES[key]
	if key.is_valid_int() and player_node:
		var i := int(key)
		if i >= 0 and i < player_node.weapons.size():
			return String(player_node.weapons[i]["name"])
	return key

func profile_record_kill(weapon_key := "") -> void:
	# Profile kills/KDR count actual players only (Logan):
	# multiplayer kills count, NPC bot kills never do.
	if dev_mode or not mp_active:
		return
	settings["profile_kills"] = int(settings.get("profile_kills", 0)) + 1
	ach_stat("pvp_kills", 1)
	var key := weapon_key
	if key == "":
		if player_node and bool(player_node.get("hmg_mounted")):
			key = "hmg"
		elif player_node:
			key = str(int(player_node.cur))
		else:
			key = "0"
	var wk: Dictionary = settings.get("weapon_kills", {})
	wk[key] = int(wk.get(key, 0)) + 1
	settings["weapon_kills"] = wk
	save_settings()

func profile_record_death() -> void:
	# Profile deaths/KDR count actual players only (Logan):
	# deaths in multiplayer count, SP/bot deaths never do.
	if dev_mode or not mp_active:
		return
	settings["profile_deaths"] = int(settings.get("profile_deaths", 0)) + 1
	save_settings()

# SP player death hook (player._respawn_player): profile + TDM score
# for red + drop a carried flag where you died.
func on_player_death() -> void:
	burn_on_death()
	profile_record_death()
	if int(settings.get("gamemode", 0)) == 1 and not dev_mode and not mp_active:
		_mode_add_score(1, 1)
	if flag_carrier[1] == "player" and player_node:
		_flag_drop(1, player_node.global_position)

# ================= Gamemodes =================
func _mode_mat(c: Color, alpha := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	c.a = alpha
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = Color(c.r, c.g, c.b)
	m.emission_energy_multiplier = 0.55
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m

func _mode_box(parent: Node, size: Vector3, pos: Vector3, c: Color, alpha := 1.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = _mode_mat(c, alpha)
	mi.mesh = bm
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

func _mode_label3d(parent: Node, text: String, pos: Vector3, c: Color) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = 96
	l.pixel_size = 0.01
	l.position = pos
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.modulate = c
	l.outline_size = 12
	l.outline_modulate = Color(0, 0, 0, 0.85)
	parent.add_child(l)

func _setup_gamemode() -> void:
	if mode_root and is_instance_valid(mode_root):
		mode_root.queue_free()
	mode_root = Node3D.new()
	mode_root.name = "Gamemode"
	add_child(mode_root)
	mode_score = [0, 0]
	mode_over_t = 0.0
	var gm := int(settings.get("gamemode", 0))
	mode_timer = [0.0, 300.0, 420.0, 300.0, 420.0, 300.0, 60.0, 300.0, 300.0, 600.0, 300.0, 300.0][clampi(gm, 0, 11)] * float(custom_settings.get("time_mult", settings.get("custom_time_mult", 1.0)))
	mode_bases = [player_spawn + Vector3(0, 0, 0), _mp_team_base(1)]
	mode_bases[0].y = 1.0
	mode_bases[1].y = 1.0
	flag_state = ["home", "home"]
	flag_carrier = ["", ""]
	flag_return_t = [0.0, 0.0]
	flag_nodes = [null, null]
	hp_node = null
	hp_index = 0
	hp_rotate_t = 60.0
	hp_tick_t = 0.0
	bounty_carried = 0; bounty_banked = [0, 0]; livefire_round = 0; epilogue_t = -1.0
	defense_wave = 1; harvester_hp = 1000.0
	if gm == 7: _pick_marked()
	if gm in [4, 5, 6, 9]:
		_build_mode_props(gm)
	announce(GAMEMODE_NAMES[clampi(gm,0,11)] + " — good hunting, Pilot", "fight" if gm > 0 else "survival")
	if dev_mode or gm == 0:
		_mode_update_label()
		return
	if gm == 2:
		var cols := [Color(0.25, 0.55, 1.0), Color(1.0, 0.3, 0.22)]
		for team in 2:
			flag_home[team] = mode_bases[team]
			flag_pos[team] = mode_bases[team]
			# Base pad
			var pad := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 3.2
			cm.bottom_radius = 3.2
			cm.height = 0.12
			cm.radial_segments = 24
			cm.material = _mode_mat(cols[team], 0.45)
			pad.mesh = cm
			pad.position = mode_bases[team] + Vector3(0, -0.4, 0)
			pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mode_root.add_child(pad)
			_mode_label3d(mode_root, "BLUE FLAG" if team == 0 else "RED FLAG",
				mode_bases[team] + Vector3(0, 4.6, 0), cols[team])
			flag_nodes[team] = _build_flag(cols[team])
			(flag_nodes[team] as Node3D).global_position = flag_pos[team]
	elif gm in [3, 5]:
		hp_points = [mode_bases[0].lerp(mode_bases[1], 0.5),
			mode_bases[0].lerp(mode_bases[1], 0.32),
			mode_bases[0].lerp(mode_bases[1], 0.68)]
		for i in hp_points.size():
			hp_points[i].y = 1.0
		hp_node = Node3D.new()
		mode_root.add_child(hp_node)
		var zone := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 7.0
		cm.bottom_radius = 7.0
		cm.height = 3.2
		cm.radial_segments = 28
		cm.material = _mode_mat(Color(1.0, 0.72, 0.2), 0.16)
		zone.mesh = cm
		zone.position = Vector3(0, 0.6, 0)
		zone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hp_node.add_child(zone)
		var ring := MeshInstance3D.new()
		var rm := CylinderMesh.new()
		rm.top_radius = 7.05
		rm.bottom_radius = 7.05
		rm.height = 0.14
		rm.radial_segments = 28
		rm.material = _mode_mat(Color(1.0, 0.72, 0.2), 0.8)
		ring.mesh = rm
		ring.position = Vector3(0, -0.9, 0)
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hp_node.add_child(ring)
		_mode_label3d(hp_node, "HARDPOINT", Vector3(0, 4.2, 0), Color(1.0, 0.8, 0.3))
		hp_node.global_position = hp_points[0]
	_mode_update_label()

func _build_flag(c: Color) -> Node3D:
	var root := Node3D.new()
	mode_root.add_child(root)
	_mode_box(root, Vector3(0.09, 3.4, 0.09), Vector3(0, 1.2, 0), Color(0.85, 0.87, 0.9))
	_mode_box(root, Vector3(1.15, 0.72, 0.05), Vector3(0.62, 2.45, 0), c)
	_mode_box(root, Vector3(0.3, 0.3, 0.3), Vector3(0, -0.35, 0), c)
	return root

func _flag_drop(team: int, pos: Vector3) -> void:
	if flag_state[team] != "carried":
		return
	flag_state[team] = "dropped"
	flag_carrier[team] = ""
	flag_pos[team] = Vector3(pos.x, 1.0, pos.z)
	flag_return_t[team] = 15.0
	mp_feed("%s flag dropped" % ("BLUE" if team == 0 else "RED"))

func _flag_reset(team: int) -> void:
	flag_state[team] = "home"
	flag_carrier[team] = ""
	flag_pos[team] = flag_home[team]
	flag_return_t[team] = 0.0

func _mode_add_score(team: int, pts: int) -> void:
	if mode_over_t > 0.0:
		return
	mode_score[team] = int(mode_score[team]) + pts
	_mode_update_label()
	_mode_check_win()

func _mode_target() -> int:
	return int([0, 25, 3, 100, 500, 100, 5, 10, 20, 5, 25, 1][clampi(int(settings.get("gamemode", 0)), 0, 11)] * float(custom_settings.get("score_mult", settings.get("custom_score_mult", 1.0))))

func _mode_check_win() -> void:
	if mode_over_t > 0.0:
		return
	var target := _mode_target()
	var winner := -1
	if int(mode_score[0]) >= target and target > 0:
		winner = 0
	elif int(mode_score[1]) >= target and target > 0:
		winner = 1
	elif mode_timer <= 0.0 and int(settings.get("gamemode", 0)) == 2 and int(mode_score[0]) == int(mode_score[1]):
		mode_timer = 60.0; announce("Sudden death — next capture wins!", "sudden_death"); return
	elif mode_timer <= 0.0 and int(settings.get("gamemode", 0)) > 0:
		winner = 0 if int(mode_score[0]) >= int(mode_score[1]) else 1
	if winner >= 0:
		mode_over_t = 6.0
		announce("%s wins!" % ("Blue" if winner == 0 else "Red"), "you_win" if winner == 0 else "you_lose")
		mp_feed("%s WINS %d — %d" % ["BLUE" if winner == 0 else "RED", int(mode_score[0]), int(mode_score[1])])
		play_sfx("kill", 0.0, 2.0, 0.8)

func _mode_update_label() -> void:
	score_bar_state = [int(mode_score[0]), int(mode_score[1]), maxi(_mode_target(), 1), ("carried $%d" % bounty_carried if int(settings.get("gamemode",0)) == 4 else "")]
	_update_objective_arrow()
	if mode_label == null:
		return
	var gm := int(settings.get("gamemode", 0))
	if dev_mode or gm == 0 or state == "menu":
		mode_label.text = ""
		mode_label.visible = false
		return
	mode_label.visible = true
	var t := maxi(0, int(ceil(mode_timer)))
	var extra := ""
	if gm == 2:
		extra = "   flags: %s / %s" % [flag_state[0], flag_state[1]]
	elif gm == 3:
		extra = "   zone moves %ds" % maxi(0, int(ceil(hp_rotate_t)))
	mode_label.text = "%s   BLUE %d — %d RED   %d:%02d%s" % [
		GAMEMODE_NAMES[gm], int(mode_score[0]), int(mode_score[1]), t / 60, t % 60, extra]

func _near_xz(a: Vector3, b: Vector3, r: float) -> bool:
	return Vector2(a.x - b.x, a.z - b.z).length() < r and absf(a.y - b.y) < 5.0

func _mode_tick(delta: float) -> void:
	var gm := int(settings.get("gamemode", 0))
	if dev_mode or gm == 0:
		return
	# Clients: visuals follow host state (see _rpc_mode_state).
	if mp_active and not mp_is_host:
		_mode_update_visuals()
		_mode_update_label()
		return
	if mode_over_t > 0.0:
		mode_over_t -= delta
		if mode_over_t <= 0.0:
			if epilogue_t < 0.0 and int(settings.get("gamemode", 0)) > 0:
				epilogue_t = 60.0; mode_over_t = 60.0
				announce("Epilogue — evacuate to the dropship pad!", "final_round")
				_build_mode_props(99)
			elif bool(settings.get("mixtape_on", false)) and mp_is_host:
				settings["gamemode"] = (int(settings.get("gamemode", 0)) + 1) % 12
				settings["map"] = (int(settings.get("map", 0)) + 1) % 7
				_setup_gamemode()
			else:
				award_match_end()
				_setup_gamemode()
			if mp_active:
				_rpc_mode_state.rpc(mode_score, mode_timer, flag_state, flag_carrier, flag_pos, hp_index, hp_rotate_t)
		_mode_update_visuals()
		return
	mode_timer = maxf(mode_timer - delta, 0.0)
	if gm == 2:
		_mode_tick_ctf(delta)
	elif gm in [3, 5]:
		_mode_tick_hardpoint(delta)
	elif gm in [4, 6, 7, 9, 10]:
		_mode_tick_new(delta, gm)
	_mode_check_win()
	_mode_update_visuals()
	_mode_update_label()
	if mp_active and mp_is_host:
		_mode_rpc_t -= delta
		if _mode_rpc_t <= 0.0:
			_mode_rpc_t = 0.2
			_rpc_mode_state.rpc(mode_score, mode_timer, flag_state, flag_carrier, flag_pos, hp_index, hp_rotate_t)

func _mode_update_visuals() -> void:
	for team in 2:
		var n: Node3D = flag_nodes[team]
		if n and is_instance_valid(n):
			var p: Vector3 = flag_pos[team]
			if flag_state[team] == "carried":
				p = _carrier_pos(flag_carrier[team], p)
			n.global_position = p + Vector3(0, 0.4, 0)
	if hp_node and is_instance_valid(hp_node) and not hp_points.is_empty():
		hp_node.global_position = hp_points[clampi(hp_index, 0, hp_points.size() - 1)]

func _carrier_pos(carrier: String, fallback: Vector3) -> Vector3:
	if carrier == "player" and player_node:
		return player_node.global_position
	if carrier.begins_with("bot"):
		var idx := int(carrier.substr(3))
		for e in enemies:
			if int(e.get("idx", -1)) == idx:
				return (e["body"] as Node3D).global_position
	if carrier.begins_with("peer"):
		var pid := int(carrier.substr(4))
		if pid == multiplayer.get_unique_id() and player_node:
			return player_node.global_position
		if mp_peers.has(pid):
			var n: Node3D = mp_peers[pid].get("node")
			if n and is_instance_valid(n):
				return n.global_position
			return Vector3(mp_peers[pid].get("target_pos", fallback))
	return fallback

func _mode_tick_ctf(delta: float) -> void:
	for team in 2:
		if flag_state[team] == "dropped":
			flag_return_t[team] -= delta
			if flag_return_t[team] <= 0.0:
				_flag_reset(team)
				mp_feed("%s flag returned" % ("BLUE" if team == 0 else "RED"))
		if flag_state[team] == "carried":
			flag_pos[team] = _carrier_pos(flag_carrier[team], flag_pos[team])
	if mp_active:
		_mode_tick_ctf_mp()
		return
	# --- SP: player (blue) vs bots (red) ---
	if player_node == null:
		return
	var pp: Vector3 = player_node.global_position
	# Player grabs red flag / returns blue flag / captures
	if flag_state[1] != "carried" and _near_xz(pp, flag_pos[1], 3.0):
		flag_state[1] = "carried"
		flag_carrier[1] = "player"
		mp_feed("You took the RED flag — bring it home!")
	if flag_state[0] == "dropped" and _near_xz(pp, flag_pos[0], 3.0):
		_flag_reset(0)
		mp_feed("BLUE flag returned")
	if flag_carrier[1] == "player" and _near_xz(pp, mode_bases[0], 4.0):  # capture counts even if own flag is taken
		_flag_reset(1)
		_mode_add_score(0, 1)
		mp_feed("CAPTURE! BLUE scores")
	# Bots grab blue flag / return red / capture
	for e in enemies:
		if e["dead"]:
			continue
		var bp: Vector3 = (e["body"] as Node3D).global_position
		var eidx := int(e.get("idx", 0))
		if eidx < 2 and flag_state[0] != "carried" and _near_xz(bp, flag_pos[0], 3.0):
			flag_state[0] = "carried"
			flag_carrier[0] = "bot%d" % eidx
			mp_feed("RED took your flag!")
		if flag_state[1] == "dropped" and _near_xz(bp, flag_pos[1], 3.0):
			_flag_reset(1)
			mp_feed("RED flag returned")
		if flag_carrier[0] == "bot%d" % eidx and _near_xz(bp, mode_bases[1], 4.0):
			_flag_reset(0)
			_mode_add_score(1, 1)
			mp_feed("RED captures!")

func _mode_tick_ctf_mp() -> void:
	for pid in mp_peers.keys():
		var e: Dictionary = mp_peers[pid]
		if not bool(e["alive"]):
			continue
		var team := int(e.get("team", 0))
		var enemy_flag := 1 - team
		var pos: Vector3 = player_node.global_position if int(pid) == 1 and player_node else Vector3(e.get("target_pos", Vector3.ZERO))
		if not bool(e.get("seen", false)) and int(pid) != 1:
			continue
		if flag_state[enemy_flag] != "carried" and _near_xz(pos, flag_pos[enemy_flag], 3.0):
			flag_state[enemy_flag] = "carried"
			flag_carrier[enemy_flag] = "peer%d" % int(pid)
			mp_feed("%s took the %s flag!" % [String(e["name"]), "RED" if enemy_flag == 1 else "BLUE"])
		if flag_state[team] == "dropped" and _near_xz(pos, flag_pos[team], 3.0):
			_flag_reset(team)
			mp_feed("%s flag returned" % ("BLUE" if team == 0 else "RED"))
		if flag_carrier[enemy_flag] == "peer%d" % int(pid) and _near_xz(pos, mode_bases[team], 4.0):
			_flag_reset(enemy_flag)
			_mode_add_score(team, 1)
			mp_feed("%s CAPTURES!" % ("BLUE" if team == 0 else "RED"))

func _mode_tick_hardpoint(delta: float) -> void:
	hp_rotate_t -= delta
	if hp_rotate_t <= 0.0:
		hp_rotate_t = 60.0
		hp_index = (hp_index + 1) % maxi(1, hp_points.size())
		mp_feed("Hardpoint moved!")
	hp_tick_t -= delta
	if hp_tick_t > 0.0 or hp_points.is_empty():
		return
	hp_tick_t = 1.0
	var zone: Vector3 = hp_points[hp_index]
	var counts := [0, 0]
	if mp_active:
		for pid in mp_peers.keys():
			var e: Dictionary = mp_peers[pid]
			if not bool(e["alive"]):
				continue
			var pos: Vector3 = player_node.global_position if int(pid) == 1 and player_node else Vector3(e.get("target_pos", Vector3.ZERO))
			if _near_xz(pos, zone, 7.0):
				counts[int(e.get("team", 0))] += 1
	else:
		if player_node and _near_xz(player_node.global_position, zone, 7.0):
			counts[0] += 1
		if int(settings.get("difficulty", 1)) < 3:
			for e in enemies:
				if not e["dead"] and _near_xz((e["body"] as Node3D).global_position, zone, 7.0):
					counts[1] += 1
	var amp := 2 if int(settings.get("gamemode", 0)) == 5 and (counts[0] == 0 or counts[1] == 0) and counts[0] + counts[1] >= 2 else 1
	if amp == 2: mp_feed("AMPED HARDPOINT x2!")
	if counts[0] > counts[1]:
		_mode_add_score(0, amp)
	elif counts[1] > counts[0]:
		_mode_add_score(1, amp)

@rpc("authority", "call_remote", "unreliable")
func _rpc_mode_state(scores: Array, timer: float, f_state: Array, f_carrier: Array,
		f_pos: Array, hp_idx: int, hp_rot: float) -> void:
	mode_score = [int(scores[0]), int(scores[1])]
	mode_timer = timer
	flag_state = [String(f_state[0]), String(f_state[1])]
	flag_carrier = [String(f_carrier[0]), String(f_carrier[1])]
	flag_pos = [f_pos[0], f_pos[1]]
	hp_index = hp_idx
	hp_rotate_t = hp_rot
	_mode_update_visuals()
	_mode_update_label()


# --- Round 3: netcode render, gauntlet ---
func _mp_render_remote(e: Dictionary, n: Node3D) -> void:
	var snaps: Array = e.get("snapshots", [])
	if snaps.is_empty():
		n.global_position = e.get("target_pos", n.global_position)
		return
	var render_ms := Time.get_ticks_msec() - 100
	if render_ms <= int(snaps[0][0]):
		n.global_position = snaps[0][1]
		n.rotation.y = float(snaps[0][3])
		return
	for i in range(snaps.size() - 1):
		var a: Array = snaps[i]
		var b: Array = snaps[i + 1]
		if render_ms >= int(a[0]) and render_ms <= int(b[0]):
			var dt_s := maxf(float(int(b[0]) - int(a[0])) / 1000.0, 0.001)
			var u := clampf(float(render_ms - int(a[0])) / maxf(float(int(b[0]) - int(a[0])), 1.0), 0.0, 1.0)
			var u2 := u * u
			var u3 := u2 * u
			var h00 := 2.0 * u3 - 3.0 * u2 + 1.0
			var h10 := u3 - 2.0 * u2 + u
			var h01 := -2.0 * u3 + 3.0 * u2
			var h11 := u3 - u2
			n.global_position = (a[1] as Vector3) * h00 + (a[2] as Vector3) * (h10 * dt_s) + (b[1] as Vector3) * h01 + (b[2] as Vector3) * (h11 * dt_s)
			n.rotation.y = lerp_angle(float(a[3]), float(b[3]), u)
			return
	# Extrapolate max 150 ms, then freeze.
	var last: Array = snaps[snaps.size() - 1]
	var over := clampf(float(render_ms - int(last[0])) / 1000.0, 0.0, 0.15)
	n.global_position = (last[1] as Vector3) + (last[2] as Vector3) * over
	n.rotation.y = float(last[3])

func _mp_rewound_pos(e: Dictionary, back_ms: float) -> Vector3:
	var snaps: Array = e.get("snapshots", [])
	if snaps.is_empty():
		return e.get("target_pos", Vector3.ZERO)
	var want_ms := Time.get_ticks_msec() - int(back_ms)
	if want_ms <= int(snaps[0][0]):
		return snaps[0][1]
	for i in range(snaps.size() - 1):
		var a: Array = snaps[i]
		var b: Array = snaps[i + 1]
		if want_ms >= int(a[0]) and want_ms <= int(b[0]):
			var u := clampf(float(want_ms - int(a[0])) / maxf(float(int(b[0]) - int(a[0])), 1.0), 0.0, 1.0)
			return (a[1] as Vector3).lerp(b[1] as Vector3, u)
	var last: Array = snaps[snaps.size() - 1]
	var over := clampf(float(want_ms - int(last[0])) / 1000.0, 0.0, 0.15)
	return (last[1] as Vector3) + (last[2] as Vector3) * over

func _remote_noise_stream() -> AudioStreamWAV:
	if _remote_noise:
		return _remote_noise
	var rate := 22050
	var frames := rate
	var data := PackedByteArray()
	data.resize(frames * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 999
	var lp := 0.0
	for i in frames:
		lp = lp * 0.75 + rng.randf_range(-1.0, 1.0) * 0.25
		var iv := int(clampf(lp * 2.4, -1.0, 1.0) * 32767.0)
		data[i * 2] = iv & 0xFF
		data[i * 2 + 1] = (iv >> 8) & 0xFF
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.data = data
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = frames
	_remote_noise = stream
	return stream

# Single source of truth for the displayed version:
# application/config/version in project.godot (export preset
# version/name is kept equal to it at release time).
func game_version() -> String:
	return "v" + String(ProjectSettings.get_setting("application/config/version", "0.0.0"))

func gauntlet_medal(time_s: float) -> String:
	if time_s <= 0.0:
		return ""
	if time_s <= GAUNTLET_MEDALS[0]:
		return "GOLD"
	if time_s <= GAUNTLET_MEDALS[1]:
		return "SILVER"
	if time_s <= GAUNTLET_MEDALS[2]:
		return "BRONZE"
	return "—"

func gauntlet_pb_summary() -> String:
	var best := float(settings.get("gauntlet_best_v3", 0.0))
	var runs := int(settings.get("gauntlet_runs", 0))
	var last := float(settings.get("gauntlet_last", 0.0))
	if best <= 0.0:
		return "Gauntlet PB: no finished run yet (%d runs)" % runs
	var txt := "Gauntlet PB: %.2fs  (%s)   Runs: %d" % [best, gauntlet_medal(best), runs]
	if last > 0.0:
		txt += "   Last: %.2fs" % last
	return txt

# Global leaderboard via EOS (4.5 build). Live 4.3 has no EosService
# autoload, and the portal definitions may not exist yet: both show
# the local PB plus a clear not-set-up message, never an error.
# submit_ms > 0 submits a finish time first. Returns display text.
func fetch_gauntlet_leaderboard(submit_ms: int = 0) -> String:
	if gauntlet_lb_busy:
		return gauntlet_lb_text
	gauntlet_lb_busy = true
	var svc := get_node_or_null("/root/EosService")
	if svc == null:
		gauntlet_lb_text = "GAUNTLET — FINAL TIME (with penalties)\nYou: %s · PB %s\nGlobal leaderboard lives in the online (Epic) build — this build shows your personal best only." % [String(settings.get("player_name", "Pilot")), ("%.2fs" % float(settings.get("gauntlet_best_v3", 0.0))) if float(settings.get("gauntlet_best_v3", 0.0)) > 0.0 else "no run yet"]
	else:
		var res: Dictionary = await svc.gauntlet_leaderboard(String(settings.get("player_name", "Pilot")), submit_ms)
		gauntlet_lb_text = _format_leaderboard(res)
	gauntlet_lb_busy = false
	settings["gauntlet_lb_cache"] = gauntlet_lb_text
	save_settings()
	_update_gauntlet_label()
	return gauntlet_lb_text


# Gauntlet RAW-time board (clock only, no target penalties).
# Separate EOS stat/leaderboard so raw and final never mix:
# stat GAUNTLET_RAW_TIME_MS (MIN) + leaderboard
# GAUNTLET_RAW_BEST_TIME (MIN, ascending, never expire) — portal
# definitions documented in eos-test/EOS_NOTES.md. Until created,
# shows local raw PB + the portal names. submit_ms > 0 on finish.
func fetch_gauntlet_raw_leaderboard(submit_ms: int = 0) -> String:
	if gauntlet_raw_lb_busy:
		return gauntlet_raw_lb_text
	gauntlet_raw_lb_busy = true
	var svc := get_node_or_null("/root/EosService")
	if svc == null or not svc.has_method("gauntlet_raw_leaderboard"):
		var raw_best := float(settings.get("gauntlet_raw_best_v3", 0.0))
		gauntlet_raw_lb_text = "GAUNTLET — RAW TIME (clock only)\nYou: %s · Raw PB %s\nGlobal raw board lives in the online (Epic) build (stat GAUNTLET_RAW_TIME_MS / leaderboard GAUNTLET_RAW_BEST_TIME)." % [String(settings.get("player_name", "Pilot")), ("%.2fs" % raw_best) if raw_best > 0.0 else "no run yet"]
	else:
		var res: Dictionary = await svc.gauntlet_raw_leaderboard(String(settings.get("player_name", "Pilot")), submit_ms)
		gauntlet_raw_lb_text = _format_leaderboard(res, "GAUNTLET — RAW TIME (clock only)")
	gauntlet_raw_lb_busy = false
	settings["gauntlet_raw_lb_cache"] = gauntlet_raw_lb_text
	save_settings()
	return gauntlet_raw_lb_text

func _format_leaderboard(res: Dictionary, heading := "GAUNTLET — FINAL TIME (with penalties)") -> String:
	var lines := [heading]
	var entries: Array = res.get("entries", [])
	if String(res.get("state", "")) == "ok" and not entries.is_empty():
		for e in entries:
			var mark := "  <- you" if bool(e.get("is_me", false)) else ""
			lines.append("#%d  %s  %.2fs%s" % [int(e.get("rank", 0)), String(e.get("name", "Pilot")), float(e.get("score_ms", 0)) / 1000.0, mark])
		var my_rank := int(res.get("my_rank", 0))
		if my_rank > entries.size():
			lines.append("Your rank: #%d  (%.2fs)" % [my_rank, float(res.get("my_score_ms", 0)) / 1000.0])
	elif String(res.get("state", "")) == "ok":
		lines.append("No times posted yet — finish a run to be first!")
	var msg := String(res.get("message", ""))
	if msg != "":
		lines.append(msg)
	return "\n".join(lines)

# Global pilot XP leaderboard via EOS (4.5 build). Stat PLAYER_XP
# (portal aggregation MAX, so EOS keeps each player's highest
# lifetime XP) ranked by leaderboard PLAYER_XP_LEADERBOARD (MAX,
# descending, never expire) — see eos-test/EOS_NOTES.md. The 4.3
# build has no EosService autoload: local level/XP fallback text.
# Lifetime XP is always submitted when EOS is present (MAX makes
# it idempotent; `submit` kept for call-site clarity). On error /
# not-set-up, falls back to the cached text or the local line,
# with the portal names in the message. Returns display text.
func fetch_player_leaderboard(submit: bool = false) -> String:
	if player_lb_busy:
		return player_lb_text
	player_lb_busy = true
	var svc := get_node_or_null("/root/EosService")
	if svc == null:
		player_lb_text = _player_lb_local_text() + "\nGlobal leaderboard lives in the online (Epic) build — stat PLAYER_XP / leaderboard PLAYER_XP_LEADERBOARD."
	else:
		var res: Dictionary = await svc.player_leaderboard(
			String(settings.get("player_name", "Pilot")), int(settings.get("xp", 0)))
		player_lb_text = _format_player_leaderboard(res)
	player_lb_busy = false
	settings["player_lb_cache"] = player_lb_text
	save_settings()
	return player_lb_text

func _player_lb_local_text() -> String:
	var prog := level_progress()
	return "GLOBAL LEADERBOARD — PILOT XP\nYou: %s · Lv %d · %d XP (%d/%d to next)" % [
		String(settings.get("player_name", "Pilot")), int(prog[2]),
		int(settings.get("xp", 0)), int(prog[0]), int(prog[1])]

func _format_player_leaderboard(res: Dictionary) -> String:
	var entries: Array = res.get("entries", [])
	if String(res.get("state", "")) == "ok" and not entries.is_empty():
		var lines := ["GLOBAL LEADERBOARD — PILOT XP"]
		for e in entries:
			var mark := "  <- you" if bool(e.get("is_me", false)) else ""
			lines.append("#%d  %s  Lv %d · %d XP%s" % [int(e.get("rank", 0)),
				String(e.get("name", "Pilot")), _level_for_xp(int(e.get("score", 0))),
				int(e.get("score", 0)), mark])
		var my_rank := int(res.get("my_rank", 0))
		if my_rank > entries.size():
			lines.append("Your rank: #%d  (Lv %d · %d XP)" % [my_rank,
				_level_for_xp(int(res.get("my_score", 0))), int(res.get("my_score", 0))])
		var ok_msg := String(res.get("message", ""))
		if ok_msg != "":
			lines.append(ok_msg)
		return "\n".join(lines)
	# Error / not set up / empty: cached board if we have one,
	# else the local line; portal names always in the message.
	var cache := String(settings.get("player_lb_cache", ""))
	var base := cache if cache != "" else _player_lb_local_text()
	var msg := String(res.get("message", ""))
	if msg == "":
		msg = "Global leaderboard not set up yet — create stat PLAYER_XP (MAX) + leaderboard PLAYER_XP_LEADERBOARD (MAX, descending, never expire) in the Epic Developer Portal."
	if msg not in base:
		base += "\n" + msg
	return base

func start_gauntlet() -> void:
	settings["map"] = 4
	settings["gamemode"] = 0
	save_settings()
	start_game()

func _ramp_box(pos: Vector3, size: Vector3, rot_z: float, color: Color) -> void:
	var body := _box(map_root, pos, size, color, "Ramp")
	body.rotation.z = rot_z

# --- Gauntlet v3: full circle loop (Logan 2026-12-19) ---
# Ring radius 52 m, track ~14 m wide, start/finish at the same
# gate (angle 0, east side); runner heads +Z and loops CCW
# (angle atan2(z,x) increasing) back through the gate. Sections
# by angle: slideboost straight -> wall chain -> upper platforms
# + slant -> crouch-kick / double-jump gate -> slide gate ->
# wall chain 2 -> boost pad -> finish straight. No ziplines, no
# mantle/slam/bullet-jump (standing exclusions), no roof lips.
const GAUNTLET_R := 52.0

func _g_pos(deg: float, radius: float, y: float) -> Vector3:
	var a := deg_to_rad(deg)
	return Vector3(cos(a) * radius, y, sin(a) * radius)

# Yaw facing along the tangent (direction of travel).
func _g_yaw(deg: float) -> float:
	var a := deg_to_rad(deg)
	var t := Vector3(-sin(a), 0, cos(a))
	return atan2(-t.x, -t.z)

# Box on the ring: size.x = radial width, size.z = along-track.
func _g_box(deg: float, radius: float, y: float, size: Vector3, color: Color, name := "GauntletBox") -> StaticBody3D:
	var body := _box(map_root, _g_pos(deg, radius, y), size, color, name)
	body.rotation.y = _g_yaw(deg)
	return body

func _g_sign(text: String, deg: float, radius: float, y: float, color: Color, font := 72) -> void:
	_sign(text, _g_pos(deg, radius, y), _g_yaw(deg) + PI, color, font)

func _g_gate(deg: float, color: Color, height := 5.0) -> void:
	# Bar only, ends flush with the barrier post track faces
	# (R-6.55 / R+6.55), never through the posts or panels.
	_g_box(deg, GAUNTLET_R, height + 0.25, Vector3(13.1, 0.5, 0.5), color, "Gate")

# Annular sector prism (ring segment with true curved inner/outer
# faces). Rectangular boxes on a ring always overlap at the inner
# corners or gap at the outer ones (Logan 2026-12-19 clipping
# screenshots); sectors butt-joint exactly at shared angle planes,
# so track/barrier/canopy/wall/platform pieces never poke through
# each other.
func _g_quad(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3,
		d: Vector3, n: Vector3) -> void:
	# Godot front faces wind CLOCKWISE viewed from the front, so
	# (b-a)x(c-a) must point OPPOSITE the outward normal (same as
	# BoxMesh's top face). Aligning it with n made every sector
	# face back-facing from outside: platforms rendered as hollow
	# open-top boxes with no top (Logan 2026-12-19).
	if (b - a).cross(c - a).dot(n) > 0.0:
		var t := b
		b = d
		d = t
	for v in [a, b, c, a, c, d]:
		tool.set_normal(n)
		tool.set_uv(Vector2(v.x, v.z))
		tool.add_vertex(v)

func _g_sector(deg0: float, deg1: float, r_in: float, r_out: float,
		y0: float, y1: float, color: Color, name := "GauntletSector",
		shadow := true) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = name
	var steps := maxi(1, int(ceil((deg1 - deg0) / 2.0)))
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_material(_mat(color, _tex_kind(name, color,
		Vector3(r_out - r_in, y1 - y0, deg_to_rad(deg1 - deg0) * GAUNTLET_R))))
	for i in steps:
		var a0 := deg0 + (deg1 - deg0) * float(i) / float(steps)
		var a1 := deg0 + (deg1 - deg0) * float(i + 1) / float(steps)
		var amid := deg_to_rad((a0 + a1) * 0.5)
		var radial := Vector3(cos(amid), 0, sin(amid))
		var ti0 := _g_pos(a0, r_in, y1)
		var ti1 := _g_pos(a1, r_in, y1)
		var to0 := _g_pos(a0, r_out, y1)
		var to1 := _g_pos(a1, r_out, y1)
		var bi0 := _g_pos(a0, r_in, y0)
		var bi1 := _g_pos(a1, r_in, y0)
		var bo0 := _g_pos(a0, r_out, y0)
		var bo1 := _g_pos(a1, r_out, y0)
		_g_quad(tool, ti0, ti1, to1, to0, Vector3.UP)
		_g_quad(tool, bi0, bi1, bo1, bo0, Vector3.DOWN)
		_g_quad(tool, bi0, bi1, ti1, ti0, -radial)
		_g_quad(tool, bo0, bo1, to1, to0, radial)
	# End caps (sector ends not covered by a neighbour would
	# otherwise show a hollow shell).
	for end in [[deg0, -1.0], [deg1, 1.0]]:
		var ea := deg_to_rad(float(end[0]))
		var tangent := Vector3(-sin(ea), 0, cos(ea)) * float(end[1])
		_g_quad(tool, _g_pos(float(end[0]), r_in, y0), _g_pos(float(end[0]), r_out, y0),
			_g_pos(float(end[0]), r_out, y1), _g_pos(float(end[0]), r_in, y1), tangent)
	var mesh := MeshInstance3D.new()
	mesh.mesh = tool.commit()
	if not shadow:
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(mesh)
	# Collision in <=5-degree convex chunks (chord stays within
	# ~5 cm of the true arc, no visible clip-through).
	var csteps := maxi(1, int(ceil((deg1 - deg0) / 5.0)))
	for i in csteps:
		var a0 := deg0 + (deg1 - deg0) * float(i) / float(csteps)
		var a1 := deg0 + (deg1 - deg0) * float(i + 1) / float(csteps)
		var pts := PackedVector3Array()
		for a in [a0, a1]:
			for r in [r_in, r_out]:
				pts.append(_g_pos(a, r, y0))
				pts.append(_g_pos(a, r, y1))
		var col := CollisionShape3D.new()
		var shape := ConvexPolygonShape3D.new()
		shape.points = pts
		col.shape = shape
		body.add_child(col)
	var mid := _g_pos((deg0 + deg1) * 0.5, (r_in + r_out) * 0.5, 0.0)
	body.set_meta("minimap_rect", Rect2(mid.x - (r_out - r_in) * 0.5,
		mid.z - deg_to_rad(deg1 - deg0) * GAUNTLET_R * 0.5,
		r_out - r_in, deg_to_rad(deg1 - deg0) * GAUNTLET_R))
	body.set_meta("minimap_color", color)
	map_root.add_child(body)
	return body


# Sloped annular sector (wedge): top surface height varies with
# angle, sides are true curved faces at r_in/r_out, end caps lie
# in the radial planes at deg0/deg1. A straight _slope slab on
# the ring cuts across the curved platform edge (Logan's
# slant-side screenshot: slab corner through the platform, post
# through the barrier trim). Sector wedge butt-joints flush:
# slant top edge is exactly even with the platform lip (y 6.0,
# not lower, not above), foot exactly even with the track (y 0).
func _g_slope_sector(deg0: float, deg1: float, r_in: float,
		r_out: float, y0: float, y1: float, color: Color,
		name := "CourseSlope") -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = name
	var steps := maxi(1, int(ceil((deg1 - deg0) / 2.0)))
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_material(_mat(color, _tex_kind(name, color,
		Vector3(r_out - r_in, absf(y1 - y0),
			deg_to_rad(deg1 - deg0) * GAUNTLET_R))))
	for i in steps:
		var a0 := deg0 + (deg1 - deg0) * float(i) / float(steps)
		var a1 := deg0 + (deg1 - deg0) * float(i + 1) / float(steps)
		var h0 := lerpf(y0, y1, float(i) / float(steps))
		var h1 := lerpf(y0, y1, float(i + 1) / float(steps))
		var amid := deg_to_rad((a0 + a1) * 0.5)
		var radial := Vector3(cos(amid), 0, sin(amid))
		var tangent := Vector3(-sin(amid), 0, cos(amid))
		var run := deg_to_rad(a1 - a0) * GAUNTLET_R
		var top_n := (tangent * (h0 - h1) + Vector3.UP * run).normalized()
		var ti0 := _g_pos(a0, r_in, h0)
		var ti1 := _g_pos(a1, r_in, h1)
		var to0 := _g_pos(a0, r_out, h0)
		var to1 := _g_pos(a1, r_out, h1)
		var bi0 := _g_pos(a0, r_in, 0.0)
		var bi1 := _g_pos(a1, r_in, 0.0)
		var bo0 := _g_pos(a0, r_out, 0.0)
		var bo1 := _g_pos(a1, r_out, 0.0)
		_g_quad(tool, ti0, ti1, to1, to0, top_n)
		_g_quad(tool, bi0, bi1, bo1, bo0, Vector3.DOWN)
		_g_quad(tool, bi0, bi1, ti1, ti0, -radial)
		_g_quad(tool, bo0, bo1, to1, to0, radial)
	for end in [[deg0, y0, -1.0], [deg1, y1, 1.0]]:
		var ea := deg_to_rad(float(end[0]))
		var tangent := Vector3(-sin(ea), 0, cos(ea)) * float(end[2])
		_g_quad(tool, _g_pos(float(end[0]), r_in, 0.0),
			_g_pos(float(end[0]), r_out, 0.0),
			_g_pos(float(end[0]), r_out, float(end[1])),
			_g_pos(float(end[0]), r_in, float(end[1])), tangent)
	var mesh := MeshInstance3D.new()
	mesh.mesh = tool.commit()
	body.add_child(mesh)
	# Collision chunks match the visual steps so the sliding
	# surface is the surface you see, lip included.
	for i in steps:
		var a0 := deg0 + (deg1 - deg0) * float(i) / float(steps)
		var a1 := deg0 + (deg1 - deg0) * float(i + 1) / float(steps)
		var h0 := lerpf(y0, y1, float(i) / float(steps))
		var h1 := lerpf(y0, y1, float(i + 1) / float(steps))
		var pts := PackedVector3Array()
		for a_h in [[a0, h0], [a1, h1]]:
			for r in [r_in, r_out]:
				pts.append(_g_pos(float(a_h[0]), r, 0.0))
				pts.append(_g_pos(float(a_h[0]), r, float(a_h[1])))
		var col := CollisionShape3D.new()
		var shape := ConvexPolygonShape3D.new()
		shape.points = pts
		col.shape = shape
		body.add_child(col)
	var mid := _g_pos((deg0 + deg1) * 0.5, (r_in + r_out) * 0.5, 0.0)
	body.set_meta("minimap_rect", Rect2(mid.x - (r_out - r_in) * 0.5,
		mid.z - deg_to_rad(deg1 - deg0) * GAUNTLET_R * 0.5,
		r_out - r_in, deg_to_rad(deg1 - deg0) * GAUNTLET_R))
	body.set_meta("minimap_color", color)
	map_root.add_child(body)
	return body

func _build_map_gauntlet() -> void:
	player_spawn = _g_pos(-6.0, GAUNTLET_R, 2.0)
	player_yaw = _g_yaw(-6.0)
	enemy_spawns = []
	cover_points = []
	var ground := Color(0.36, 0.4, 0.46)
	var concrete := Color(0.58, 0.57, 0.55)
	var dark := Color(0.3, 0.32, 0.36)
	var accent := Color(0.95, 0.55, 0.15)
	var cyan := Color(0.2, 0.8, 0.95)
	_box(map_root, Vector3(0, -0.6, 0), Vector3(150, 1, 150), ground, "Ground")
	for i in 36:
		var deg := float(i) * 10.0 + 5.0
		_g_sector(deg - 5.0, deg + 5.0, GAUNTLET_R - 7.0, GAUNTLET_R + 7.0,
			-0.5, 0.0, concrete if i % 2 == 0 else Color(0.5, 0.51, 0.53), "Track")
		if not deg in [105.0, 115.0, 125.0, 165.0, 175.0, 205.0, 215.0, 225.0, 235.0, 305.0]:
			_detail(_g_pos(deg, GAUNTLET_R, 0.06), Vector3(0.55, 0.1, 5.5),
				cyan if i % 2 == 0 else accent, _g_yaw(deg))
	_box(map_root, Vector3(0, 9, 0), Vector3(10, 18, 10), dark, "HubTower")
	_box(map_root, Vector3(0, 18.4, 0), Vector3(13, 0.8, 13), accent, "HubRoof")
	_sign("GAUNTLET", Vector3(0, 14, -5.4), 0.0, accent, 160)
	_sign("FULL LOOP — START = FINISH", Vector3(0, 11, -5.4), 0.0, cyan, 72)
	_g_gate(0.0, accent, 5.5)
	_g_sign("START / FINISH", 0.0, GAUNTLET_R, 7.6, accent, 128)
	_g_sign("PILOT CERTIFICATION — GAUNTLET v3 CIRCLE", -6.0, GAUNTLET_R, 5.6, cyan, 56)
	_g_sign("SHOOT 18 TARGETS  +2s EACH MISSED", -6.0, GAUNTLET_R, 4.2, cyan, 56)
	_g_sector(-14.4, -5.6, GAUNTLET_R - 6.5, GAUNTLET_R - 5.9, 0.0, 2.8, dark, "WeaponWall")
	_g_sign("WEAPON WALL — ammo refilled each run", -10.0, GAUNTLET_R - 5.4, 3.6, accent, 48)
	_g_sign("slideboost!", 14.0, GAUNTLET_R, 4.6, accent, 88)
	_g_sign("grenade clusters — splash clears 3!", 30.0, GAUNTLET_R + 5.0, 4.4, accent, 48)
	for deg in range(55, 96, 8):
		_g_sector(float(deg) - 4.0, float(deg) + 4.0, GAUNTLET_R - 3.7, GAUNTLET_R - 3.1, 0.0, 6.0, concrete, "Wall")
		_g_sector(float(deg) - 4.0, float(deg) + 4.0, GAUNTLET_R + 3.1, GAUNTLET_R + 3.7, 0.0, 6.0, concrete, "Wall")
		_g_sector(float(deg) - 4.0, float(deg) + 4.0, GAUNTLET_R - 3.85, GAUNTLET_R - 2.95, 6.0, 6.3, accent, "WallTrim")
		_g_sector(float(deg) - 4.0, float(deg) + 4.0, GAUNTLET_R + 2.95, GAUNTLET_R + 3.85, 6.0, 6.3, accent, "WallTrim")
	_g_sign("wall chain", 52.0, GAUNTLET_R, 7.4, cyan, 80)
	for deg in [62.0, 75.0, 88.0]:
		_g_sector(deg - 6.5, deg + 6.5, GAUNTLET_R - 4.5, GAUNTLET_R + 4.5, 7.25, 7.75, concrete, "UpperLoop")
	_g_sector(102.5, 113.5, GAUNTLET_R - 6.0, GAUNTLET_R + 6.0, 0.0, 6.0, dark, "Platform")
	# Slant sector wedge: top edge exactly even/flush with the
	# platform lip (y 6.0 -- not lower, not above, so sliding
	# down never hits a lip), foot flush with the track (y 0),
	# sides flush with the platform sides (R-6 / R+6).
	_g_slope_sector(113.5, 130.5, GAUNTLET_R - 6.0, GAUNTLET_R + 6.0,
		6.0, 0.0, concrete, "CourseSlope")
	_g_sign("slant!", 104.0, GAUNTLET_R, 8.6, cyan, 80)
	for deg in range(145, 181, 8):
		_g_sector(float(deg) - 4.0, float(deg) + 4.0, GAUNTLET_R + 4.2, GAUNTLET_R + 4.8, 0.0, 7.0, concrete, "Wall")
		_g_sector(float(deg) - 4.0, float(deg) + 4.0, GAUNTLET_R + 4.05, GAUNTLET_R + 4.95, 7.0, 7.3, accent, "WallTrim")
	_g_sector(161.5, 174.5, GAUNTLET_R - 6.0, GAUNTLET_R, 0.0, 3.0, dark, "Platform")
	_g_sign("crouch kick ->", 142.0, GAUNTLET_R, 5.6, cyan, 72)
	_g_sign("double jump", 178.0, GAUNTLET_R, 6.8, cyan, 56)
	# Slide gate clearance 1.45 m: sliding/crouch capsule top is
	# 1.15 m (was 0.7 m clearance -- could not slide under, Logan);
	# standing capsule is 1.8 m, so it still forces the slide.
	# Width 15 spans fence to fence: no running around the ends.
	_g_box(200.0, GAUNTLET_R, 2.65, Vector3(13.5, 2.4, 1.2), accent, "SlideGate")
	_g_sign("slide under!", 194.0, GAUNTLET_R, 4.8, cyan, 80)
	_g_slope_sector(205.5, 216.15, GAUNTLET_R - 4.0, GAUNTLET_R + 4.0,
		0.0, 2.4, concrete, "CourseSlope")
	_g_sector(216.15, 223.85, GAUNTLET_R - 4.0, GAUNTLET_R + 4.0, 0.0, 2.4, dark, "Platform")
	_g_sector(228.15, 235.85, GAUNTLET_R - 4.0, GAUNTLET_R + 4.0, 0.0, 5.0, dark, "Platform")
	for deg in range(240, 281, 8):
		_g_sector(float(deg) - 4.0, float(deg) + 4.0, GAUNTLET_R - 3.7, GAUNTLET_R - 3.1, 0.0, 6.0, concrete, "Wall")
		_g_sector(float(deg) - 4.0, float(deg) + 4.0, GAUNTLET_R + 3.1, GAUNTLET_R + 3.7, 0.0, 6.0, concrete, "Wall")
		_g_sector(float(deg) - 4.0, float(deg) + 4.0, GAUNTLET_R - 3.85, GAUNTLET_R - 2.95, 6.0, 6.3, accent, "WallTrim")
		_g_sector(float(deg) - 4.0, float(deg) + 4.0, GAUNTLET_R + 2.95, GAUNTLET_R + 3.85, 6.0, 6.3, accent, "WallTrim")
	_g_sign("wall chain!", 236.0, GAUNTLET_R, 8.4, accent, 88)
	_g_sector(300.6, 309.4, GAUNTLET_R - 4.0, GAUNTLET_R + 4.0, 0.0, 0.5, accent, "BoostPad")
	_g_sign("frag / RPG boost! (shoot your feet)", 298.0, GAUNTLET_R, 4.8, cyan, 56)
	# Gauntlet ramps removed (Logan 2026-12-19, screenshots
	# 45844-45850): the added transition ramp slabs poked through
	# walls, platforms and each other. No CourseRamp geometry;
	# the two original CourseSlope features (slant + slide slope)
	# stay, trimmed just inside their platform widths so slab
	# edges cannot poke past the platform sides.
	_g_sign("HOME STRAIGHT — full send!", 330.0, GAUNTLET_R, 5.2, accent, 80)
	# Enclosure (Logan 2026-12-19): continuous inner/outer barriers
	# on both track edges (R-7 / R+7) plus a transparent canopy, so
	# the lap cannot be shortened by running a smaller circle, cutting
	# the infield, or leaving the course. Solid base 0-3.2 m, energy
	# panel 3.2-16 m (see-through: hub/sky/signs stay visible), canopy
	# at 16 m stops grapple/explosion-boost escapes over the top.
	# Segments overlap at the joints so there are no gaps to slip
	# through; the map optimizer merges them like the track.
	var barrier := Color(0.2, 0.8, 0.95, 0.16)
	var canopy := Color(0.2, 0.8, 0.95, 0.09)
	for i in 36:
		var b0 := float(i) * 10.0
		var b1 := b0 + 10.0
		_g_sector(b0, b1, GAUNTLET_R - 7.4, GAUNTLET_R - 6.6, 0.0, 3.2, dark, "GauntletBarrierBase")
		_g_sector(b0, b1, GAUNTLET_R + 6.6, GAUNTLET_R + 7.4, 0.0, 3.2, dark, "GauntletBarrierBase")
		_g_sector(b0, b1, GAUNTLET_R - 7.475, GAUNTLET_R - 6.525, 3.2, 3.5, accent, "GauntletBarrierTrim")
		_g_sector(b0, b1, GAUNTLET_R + 6.525, GAUNTLET_R + 7.475, 3.2, 3.5, accent, "GauntletBarrierTrim")
		_g_sector(b0, b1, GAUNTLET_R - 7.5, GAUNTLET_R + 7.5, 15.95, 16.45, canopy, "GauntletCanopy", false)
	for i in 24:
		var pdeg := float(i) * 15.0
		# Panel spans post-to-post only (butt-jointed to the post
		# end caps) instead of slicing through the posts.
		_g_sector(pdeg + 0.45, pdeg + 14.55, GAUNTLET_R - 7.25,
			GAUNTLET_R - 6.75, 3.5, 15.95, barrier, "GauntletBarrier", false)
		_g_sector(pdeg + 0.34, pdeg + 14.66, GAUNTLET_R + 6.75,
			GAUNTLET_R + 7.25, 3.5, 15.95, barrier, "GauntletBarrier", false)
		_g_sector(pdeg - 0.45, pdeg + 0.45, GAUNTLET_R - 7.45, GAUNTLET_R - 6.55, 3.5, 15.95, dark, "GauntletBarrierPost")
		_g_sector(pdeg - 0.34, pdeg + 0.34, GAUNTLET_R + 6.55, GAUNTLET_R + 7.45, 3.5, 15.95, dark, "GauntletBarrierPost")
	# No blue checkpoint barriers between areas (Logan 2026-12-19):
	# GAUNTLET_CPS still drives splits/respawn logic in _gauntlet_tick,
	# while the inner/outer enclosure + canopy above stay in place.
	_sky_props(90.0, Color(0.32, 0.4, 0.46))
	_spawn_gauntlet_targets()

# Hologram targets live OUTSIDE map_root (the map optimizer merges
# map_root meshes/collision). Layer 2: hitscan/explosive rays hit
# them (default ray mask is all layers) but the player capsule
# (mask 1) runs straight through — they never block the route.
func _spawn_gauntlet_targets() -> void:
	var holo := StandardMaterial3D.new()
	holo.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	holo.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	holo.albedo_color = Color(1.0, 0.35, 0.15, 0.75)
	var visor_mat := StandardMaterial3D.new()
	visor_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	visor_mat.albedo_color = Color(0.3, 0.95, 1.0)
	for spot in GAUNTLET_TARGET_SPOTS:
		var body := StaticBody3D.new()
		body.name = "GauntletTarget"
		body.position = _g_pos(float(spot[0]), float(spot[1]), float(spot[2]))
		body.rotation.y = -deg_to_rad(float(spot[0])) - PI / 2.0
		body.collision_layer = 2
		body.collision_mask = 0
		body.set_meta("hp", 1.0)
		body.set_meta("gauntlet_target", true)
		body.set_meta("gauntlet_down", false)
		body.add_to_group("dummy")
		var col := CollisionShape3D.new()
		var shape := CapsuleShape3D.new()
		shape.radius = 0.45
		shape.height = 1.9
		col.shape = shape
		body.add_child(col)
		var mesh := MeshInstance3D.new()
		var cap := CapsuleMesh.new()
		cap.radius = 0.42
		cap.height = 1.85
		cap.material = holo
		mesh.mesh = cap
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.add_child(mesh)
		var visor := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.12, 0.14, 0.5)
		bm.material = visor_mat
		visor.mesh = bm
		visor.position = Vector3(-0.4, 0.62, 0)  # faces incoming runner (-x)
		visor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.add_child(visor)
		add_child(body)
		gauntlet_targets.append(body)

func _restore_gauntlet_targets() -> void:
	gauntlet_targets_hit = 0
	gauntlet_high_kills = 0
	for t in gauntlet_targets:
		if is_instance_valid(t):
			t.visible = true
			t.set_meta("hp", 1.0)
			t.set_meta("gauntlet_down", false)
			for c in t.get_children():
				if c is CollisionShape3D:
					(c as CollisionShape3D).set_deferred("disabled", false)

func _gauntlet_target_down(d: Node) -> void:
	if not gauntlet_active or gauntlet_finished or bool(d.get_meta("gauntlet_down")):
		return
	d.set_meta("gauntlet_down", true)
	d.set_meta("hp", 0.0)
	(d as Node3D).visible = false
	for c in d.get_children():
		if c is CollisionShape3D:
			(c as CollisionShape3D).set_deferred("disabled", true)
	get_tree().call_group("hud", "show_hitmarker", true, false)
	play_hitmarker(true)
	if gauntlet_started:
		gauntlet_targets_hit += 1
		if player_node:
			var hv := Vector2(player_node.velocity.x, player_node.velocity.z).length()
			if hv >= GAUNTLET_HIGH_SPEED:
				gauntlet_high_kills += 1
		gauntlet_flash_text = "TARGET DOWN  %d/%d" % [gauntlet_targets_hit, GAUNTLET_TARGET_TOTAL]
		gauntlet_flash_t = 1.2
	_update_gauntlet_label()

func _gauntlet_reset() -> void:
	gauntlet_t = 0.0
	gauntlet_started = false
	gauntlet_finished = false
	gauntlet_record = []
	gauntlet_rec_t = 0.0
	gauntlet_checkpoint = player_spawn
	gauntlet_checkpoint_yaw = player_yaw
	gauntlet_progress = 0.0
	gauntlet_prev_angle = atan2(player_spawn.z, player_spawn.x)
	gauntlet_cp_idx = 0
	gauntlet_splits_run = []
	gauntlet_flash_text = ""
	gauntlet_flash_t = 0.0
	gauntlet_new_pb = false
	gauntlet_final_t = 0.0
	gauntlet_speed_sum = 0.0
	gauntlet_speed_max = 0.0
	gauntlet_high_t = 0.0
	_restore_gauntlet_targets()
	# Weapon wall: full ammo + axes every attempt (TF2 loadout pick
	# happens in the menu loadout; here you never start dry).
	if player_node and player_node.ammo.size() == player_node.weapons.size():
		for i in player_node.weapons.size():
			player_node.ammo[i] = player_node._mag_cap(i)
			player_node.reserve[i] = int(player_node.weapons[i]["reserve"])
		player_node.axe_count = 2
	if gauntlet_results:
		gauntlet_results.visible = false
	if player_node:
		player_node.teleport_to(player_spawn)
		player_node.yaw = player_yaw
		player_node.pitch = 0.0
	_load_ghost()
	_update_gauntlet_label()

func _load_ghost() -> void:
	gauntlet_ghost_data = []
	if FileAccess.file_exists("user://gauntlet_ghost_v3.json"):
		var f := FileAccess.open("user://gauntlet_ghost_v3.json", FileAccess.READ)
		if f:
			var parsed = JSON.parse_string(f.get_as_text())
			if parsed is Array:
				gauntlet_ghost_data = parsed
	if gauntlet_ghost == null or not is_instance_valid(gauntlet_ghost):
		gauntlet_ghost = Node3D.new()
		add_child(gauntlet_ghost)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(0.3, 0.9, 1.0, 0.35)
		mat.no_depth_test = true
		var body := MeshInstance3D.new()
		var cap := CapsuleMesh.new()
		cap.radius = 0.35
		cap.height = 1.8
		cap.material = mat
		body.mesh = cap
		gauntlet_ghost.add_child(body)
		var visor := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.4, 0.12, 0.1)
		bm.material = mat
		visor.mesh = bm
		visor.position = Vector3(0, 0.55, -0.32)
		gauntlet_ghost.add_child(visor)
	gauntlet_ghost.visible = false

func _save_ghost() -> void:
	var f := FileAccess.open("user://gauntlet_ghost_v3.json", FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(gauntlet_record))

func _update_gauntlet_label() -> void:
	if gauntlet_label == null:
		var layer := CanvasLayer.new()
		layer.layer = 5
		add_child(layer)
		gauntlet_label = Label.new()
		gauntlet_label.add_theme_font_size_override("font_size", 34)
		gauntlet_label.add_theme_color_override("font_color", Color(1, 0.75, 0.3))
		gauntlet_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
		gauntlet_label.add_theme_constant_override("shadow_offset_x", 2)
		gauntlet_label.add_theme_constant_override("shadow_offset_y", 2)
		gauntlet_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
		gauntlet_label.position = Vector2(-340, 56)
		gauntlet_label.size = Vector2(680, 130)
		gauntlet_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		layer.add_child(gauntlet_label)
		# Results panel (finish): time, PB delta, medal, leaderboard.
		gauntlet_results = PanelContainer.new()
		gauntlet_results.set_anchors_preset(Control.PRESET_CENTER)
		gauntlet_results.position = Vector2(-380, -240)
		gauntlet_results.size = Vector2(760, 480)
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.05, 0.07, 0.1, 0.88)
		style.border_color = Color(0.95, 0.55, 0.15)
		style.set_border_width_all(2)
		style.set_corner_radius_all(10)
		style.set_content_margin_all(18)
		gauntlet_results.add_theme_stylebox_override("panel", style)
		layer.add_child(gauntlet_results)
		var vbox := VBoxContainer.new()
		vbox.add_theme_constant_override("separation", 10)
		gauntlet_results.add_child(vbox)
		gauntlet_results_label = Label.new()
		gauntlet_results_label.add_theme_font_size_override("font_size", 24)
		gauntlet_results_label.add_theme_color_override("font_color", Color(0.92, 0.95, 0.98))
		gauntlet_results_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		gauntlet_results_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vbox.add_child(gauntlet_results_label)
		var retry := Button.new()
		retry.text = "RUN AGAIN  (R / D-pad Right)"
		retry.custom_minimum_size = Vector2(0, 64)
		retry.add_theme_font_size_override("font_size", 28)
		retry.pressed.connect(func() -> void: _gauntlet_reset())
		vbox.add_child(retry)
		gauntlet_results.visible = false
	if not gauntlet_active:
		gauntlet_label.text = ""
		if gauntlet_results:
			gauntlet_results.visible = false
		return
	var best := float(settings.get("gauntlet_best_v3", 0.0))
	var best_txt := "   PB %.2f (%s)" % [best, gauntlet_medal(best)] if best > 0.0 else "   no PB yet"
	if gauntlet_finished:
		gauntlet_label.text = ""
		var delta_txt := ""
		if gauntlet_new_pb:
			delta_txt = "NEW PERSONAL BEST!" if gauntlet_prev_best <= 0.0 else "NEW PB!  -%.2fs" % (gauntlet_prev_best - gauntlet_final_t)
		elif best > 0.0:
			delta_txt = "+%.2fs vs PB" % (gauntlet_final_t - best)
		var lb := gauntlet_lb_text
		if lb == "":
			lb = String(settings.get("gauntlet_lb_cache", ""))
		if lb == "":
			lb = "GLOBAL LEADERBOARD\nLoading…"
		var missed := GAUNTLET_TARGET_TOTAL - gauntlet_targets_hit
		var avg_spd := gauntlet_speed_sum / maxf(gauntlet_t, 0.01) * 3.6
		gauntlet_results_label.text = "FINISH  %.2fs   %s\nRaw %.2fs  +  %d missed x %.0fs = +%.0fs penalty\nTargets %d/%d   ·   %s\nPILOT EVALUATION — avg %.0f km/h · max %.0f km/h\nhigh-speed %.1fs · high-speed kills %d\n%s\n\n%s" % [gauntlet_final_t, gauntlet_medal(gauntlet_final_t), gauntlet_t, missed, GAUNTLET_MISS_PENALTY, float(missed) * GAUNTLET_MISS_PENALTY, gauntlet_targets_hit, GAUNTLET_TARGET_TOTAL, delta_txt, avg_spd, gauntlet_speed_max * 3.6, gauntlet_high_t, gauntlet_high_kills, gauntlet_pb_summary(), lb]
		gauntlet_results.visible = true
	elif gauntlet_started:
		gauntlet_results.visible = false
		var flash := "\n" + gauntlet_flash_text if gauntlet_flash_t > 0.0 else ""
		gauntlet_label.text = "%.2f%s  TARGETS %d/%d%s" % [gauntlet_t, best_txt, gauntlet_targets_hit, GAUNTLET_TARGET_TOTAL, flash]
	else:
		gauntlet_results.visible = false
		gauntlet_label.text = "GAUNTLET CIRCLE — cross the gate, full loop!%s\nShoot %d targets (+%.0fs each missed) · Gold %.0f  Silver %.0f  Bronze %.0f\nR / D-pad Right / RESET = instant restart · ammo refilled" % [best_txt, GAUNTLET_TARGET_TOTAL, GAUNTLET_MISS_PENALTY, GAUNTLET_MEDALS[0], GAUNTLET_MEDALS[1], GAUNTLET_MEDALS[2]]

func _gauntlet_tick(delta: float) -> void:
	if player_node == null:
		return
	var reset_now := Input.is_key_pressed(KEY_R) or pad_pressed("gauntlet_reset")
	if reset_now and not _gauntlet_reset_prev:
		_gauntlet_reset_prev = true
		_gauntlet_reset()
		return
	_gauntlet_reset_prev = reset_now
	if gauntlet_flash_t > 0.0:
		gauntlet_flash_t -= delta
	var pos: Vector3 = player_node.global_position
	var ang := atan2(pos.z, pos.x)
	# Enclosed course: somehow outside the ring (infield/outfield)
	# is out of bounds -- back to the last checkpoint, no shortcut
	# and no getting stuck outside the barriers.
	var pos_rad := Vector2(pos.x, pos.z).length()
	if pos_rad < 40.0 or pos_rad > 64.0 or pos.y > 20.0:
		player_node.teleport_to(gauntlet_checkpoint)
		player_node.yaw = gauntlet_checkpoint_yaw
		player_node.velocity = Vector3.ZERO
		gauntlet_prev_angle = atan2(gauntlet_checkpoint.z, gauntlet_checkpoint.x)
		gauntlet_flash_text = "OUT OF BOUNDS — back to checkpoint"
		gauntlet_flash_t = 2.2
		get_tree().call_group("hud", "show_oob")
		_update_gauntlet_label()
		return
	if not gauntlet_started and not gauntlet_finished and gauntlet_prev_angle < 0.0 and ang >= 0.0 and ang < 0.6 and Vector2(pos.x, pos.z).length() >= 43.0 and Vector2(pos.x, pos.z).length() <= 61.0:
		gauntlet_started = true
		gauntlet_t = 0.0
		gauntlet_record = []
		gauntlet_splits_run = []
		gauntlet_cp_idx = 0
		gauntlet_speed_sum = 0.0
		gauntlet_speed_max = 0.0
		gauntlet_high_t = 0.0
		gauntlet_progress = 0.0
		_restore_gauntlet_targets()  # practice shots before the gate don't count
	if gauntlet_started and not gauntlet_finished:
		gauntlet_t += delta
		var rad := Vector2(pos.x, pos.z).length()
		if rad >= 43.0 and rad <= 61.0:
			gauntlet_progress += wrapf(ang - gauntlet_prev_angle, -PI, PI)
		var hspd := Vector2(player_node.velocity.x, player_node.velocity.z).length()
		gauntlet_speed_sum += hspd * delta
		gauntlet_speed_max = maxf(gauntlet_speed_max, hspd)
		if hspd >= GAUNTLET_HIGH_SPEED:
			gauntlet_high_t += delta
		gauntlet_rec_t -= delta
		if gauntlet_rec_t <= 0.0:
			gauntlet_rec_t = 0.05
			gauntlet_record.append([pos.x, pos.y, pos.z, float(player_node.yaw)])
		# Ghost replay at same elapsed time (20 Hz samples)
		if gauntlet_ghost and not gauntlet_ghost_data.is_empty():
			var idx := clampi(int(gauntlet_t / 0.05), 0, gauntlet_ghost_data.size() - 1)
			var g: Array = gauntlet_ghost_data[idx]
			if g.size() >= 4:
				gauntlet_ghost.visible = true
				gauntlet_ghost.global_position = Vector3(float(g[0]), float(g[1]), float(g[2]))
				gauntlet_ghost.rotation.y = float(g[3])
		while gauntlet_cp_idx < GAUNTLET_CPS.size() and gauntlet_progress >= deg_to_rad(float(GAUNTLET_CPS[gauntlet_cp_idx][0])):
			var cp: Array = GAUNTLET_CPS[gauntlet_cp_idx]
			gauntlet_checkpoint = _g_pos(float(cp[0]), GAUNTLET_R, 2.0)
			gauntlet_checkpoint_yaw = _g_yaw(float(cp[0]))
			gauntlet_splits_run.append(gauntlet_t)
			var pb_splits: Array = settings.get("gauntlet_splits_v3", [])
			if gauntlet_cp_idx < pb_splits.size():
				var d := gauntlet_t - float(pb_splits[gauntlet_cp_idx])
				gauntlet_flash_text = "%s  %.2f  (%s%.2f vs PB)" % [String(cp[1]), gauntlet_t, "+" if d >= 0.0 else "-", absf(d)]
			else:
				gauntlet_flash_text = "%s  %.2f" % [String(cp[1]), gauntlet_t]
			gauntlet_flash_t = 2.2
			gauntlet_cp_idx += 1
		if gauntlet_progress >= TAU - 0.02 and rad >= 43.0 and rad <= 61.0:
			gauntlet_finished = true
			gauntlet_started = false
			gauntlet_final_t = gauntlet_t + float(GAUNTLET_TARGET_TOTAL - gauntlet_targets_hit) * GAUNTLET_MISS_PENALTY
			gauntlet_prev_best = float(settings.get("gauntlet_best_v3", 0.0))
			gauntlet_new_pb = gauntlet_prev_best <= 0.0 or gauntlet_final_t < gauntlet_prev_best
			settings["gauntlet_runs"] = int(settings.get("gauntlet_runs", 0)) + 1
			settings["gauntlet_last"] = gauntlet_final_t
			settings["gauntlet_last_raw"] = gauntlet_t
			if float(settings.get("gauntlet_raw_best_v3", 0.0)) <= 0.0 or gauntlet_t < float(settings.get("gauntlet_raw_best_v3", 0.0)):
				settings["gauntlet_raw_best_v3"] = gauntlet_t
			if gauntlet_new_pb:
				settings["gauntlet_best_v3"] = gauntlet_final_t
				settings["gauntlet_splits_v3"] = gauntlet_splits_run.duplicate()
				_save_ghost()
			save_settings()
			play_sfx("kill", 0.0, 0.0, 1.2)
			# Submit every finish (EOS MIN aggregation keeps the
			# best); results panel refreshes when it returns.
			gauntlet_lb_text = ""
			fetch_gauntlet_leaderboard(int(round(gauntlet_final_t * 1000.0)))
			fetch_gauntlet_raw_leaderboard(int(round(gauntlet_t * 1000.0)))
			ach_stat("gauntlet_finishes", 1)
			if gauntlet_targets_hit >= GAUNTLET_TARGET_TOTAL:
				ach_stat("gauntlet_clean", 1)
			ach_check_all()
	gauntlet_prev_angle = ang
	_update_gauntlet_label()

# ================= All-decisions bundle systems =================
var _announcer_player: AudioStreamPlayer
func announce(text: String, voice := "") -> void:
	if bool(settings.get("subtitles_on", true)):
		get_tree().call_group("hud", "show_announcer", text)
	if not bool(settings.get("announcer_on", true)) or voice == "":
		return
	var path := "res://assets/audio/announcer/%s.ogg" % voice
	if not ResourceLoader.exists(path):
		return
	if _announcer_player == null:
		_announcer_player = AudioStreamPlayer.new()
		add_child(_announcer_player)
	# Threat-priority ducking: announcer ducks weapon pool briefly
	for ap in _sfx_pool:
		ap.volume_db -= 6.0
	_announcer_player.stream = load(path)
	_announcer_player.volume_db = -2.0
	_announcer_player.play()
	get_tree().create_timer(1.6).timeout.connect(func() -> void:
		for ap in _sfx_pool:
			ap.volume_db += 6.0)

func smart_lock_warning(target_peer: int) -> void:
	var now := Time.get_ticks_msec()
	if now - int(_smart_warn_cd.get(target_peer, 0)) < 900:
		return
	_smart_warn_cd[target_peer] = now
	if mp_active and target_peer != multiplayer.get_unique_id() and target_peer > 0:
		_rpc_smart_warn.rpc_id(target_peer)
	else:
		get_tree().call_group("hud", "show_smart_warning")
		play_sfx("smart_lock", 0.0, 4.0, 1.4)

@rpc("authority", "call_remote", "unreliable")
func _rpc_smart_warn() -> void:
	get_tree().call_group("hud", "show_smart_warning")
	play_sfx("smart_lock", 0.0, 4.0, 1.4)

func pulse_reveal(dur: float) -> void:
	pulse_reveal_t = dur
	announce("Pulse Blade — enemies revealed", "")

func spawn_holo(pos: Vector3, dir: Vector3) -> void:
	if holo_node and is_instance_valid(holo_node):
		holo_node.queue_free()
	holo_node = Node3D.new()
	holo_node.position = pos + Vector3(0, 0.1, 0)
	holo_node.rotation.y = atan2(-dir.x, -dir.z)
	add_child(holo_node)
	var pilot: Node3D = MP_PILOT_SCENES[clampi(int(settings.get("loadout_pilot", 0)), 0, 3)].instantiate()
	pilot.scale = Vector3.ONE * 0.93
	pilot.position = Vector3(0, -0.9, 0)
	pilot.rotation.y = PI
	holo_node.add_child(pilot)
	PilotRigid.make_rigid(pilot, true)
	holo_t = 6.0
	if mp_active:
		_rpc_holo.rpc(pos, dir)

@rpc("any_peer", "call_remote", "unreliable")
func _rpc_holo(pos: Vector3, dir: Vector3) -> void:
	spawn_holo(pos, dir)

# A-Wall: deployable energy wall (TF2). Blocks enemy LOS/fire
# (AI + Smart locks via _enemy_los), amplifies owner's shots x1.5
# fired through it. 25s cooldown (player), lasts 15s.
var awall_amped := false  # set by player when Amped A-Wall card burned
func spawn_awall(pos: Vector3, yaw: float) -> void:
	_build_awall(pos, yaw, awall_amped)
	if mp_active:
		_rpc_awall.rpc(pos, yaw)

@rpc("any_peer", "call_remote", "reliable")
func _rpc_awall(pos: Vector3, yaw: float) -> void:
	_build_awall(pos, yaw)

func _build_awall(pos: Vector3, yaw: float, amped := false) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = yaw
	root.add_to_group("awall")
	root.set_meta("normal", Vector3(-sin(yaw), 0, -cos(yaw)))
	root.set_meta("amped", amped)
	add_child(root)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(6.0, 3.2, 0.08) if amped else Vector3(4.2, 2.6, 0.08)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.25, 0.75, 1.0, 0.32)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.emission_enabled = true
	m.emission = Color(0.25, 0.75, 1.0)
	bm.material = m
	mi.mesh = bm
	root.add_child(mi)
	# frame + base emitter
	for sx in ([-3.0, 3.0] if amped else [-2.1, 2.1]):
		var post := MeshInstance3D.new()
		var pb := BoxMesh.new()
		pb.size = Vector3(0.12, 2.7, 0.16)
		pb.material = _mat(Color(0.15, 0.18, 0.22))
		post.mesh = pb
		post.position = Vector3(sx, 0, 0)
		root.add_child(post)
	var base := MeshInstance3D.new()
	var bb := BoxMesh.new()
	bb.size = Vector3(0.5, 0.18, 0.4)
	bb.material = _mat(Color(0.95, 0.55, 0.15))
	base.mesh = bb
	base.position = Vector3(0, -1.35, 0)
	root.add_child(base)
	play_sfx_3d("smart_lock", pos, 2.0, 0.7)
	get_tree().create_timer(25.0 if amped else 15.0).timeout.connect(func() -> void:
		if is_instance_valid(root):
			root.queue_free())

func awall_amp(from_pos: Vector3, dir: Vector3) -> bool:
	return awall_amp_mult(from_pos, dir) > 1.0

func awall_amp_mult(from_pos: Vector3, dir: Vector3) -> float:
	for aw in get_tree().get_nodes_in_group("awall"):
		var to_aw: Vector3 = aw.global_position - from_pos
		if to_aw.length() < 4.0 and dir.dot(to_aw.normalized()) > 0.7:
			return 2.0 if bool(aw.get_meta("amped", false)) else 1.5
	return 1.0

func _oob_check() -> void:
	if player_node == null or state != "playing":
		return
	var bounds := {0: Vector2(96, 42), 1: Vector2(70, 70), 2: Vector2(96, 78), 3: Vector2(42, 48), 4: Vector2(82, 82), 5: Vector2(84, 62), 6: Vector2(72, 58)}
	var b: Vector2 = bounds.get(built_map, Vector2(96, 60))
	var pp: Vector3 = player_node.global_position
	if absf(pp.x) > b.x or absf(pp.z) > b.y or pp.y > 90.0:
		player_node.teleport_to(gauntlet_checkpoint if gauntlet_active else player_spawn)
		if gauntlet_active:
			player_node.yaw = gauntlet_checkpoint_yaw
		player_node.velocity = Vector3.ZERO
		get_tree().call_group("hud", "show_oob")
		if mp_active:
			_rpc_move_event.rpc("oob", player_spawn, Vector3.ZERO)

func _best_spawn(team: int) -> Vector3:
	var candidates: Array = []
	if int(settings.get("gamemode", 0)) > 0 and int(settings.get("gamemode", 0)) != 8:
		var base := _mp_team_base(team)
		for i in 6:
			candidates.append(base + Vector3(randf_range(-6, 6), 0, randf_range(-6, 6)))
	else:
		candidates = _mp_spawn_points()
	var best: Vector3 = candidates[0]
	var best_score := -1e18
	for c in candidates:
		var score := randf() * 4.0
		for pid in mp_peers.keys():
			var e: Dictionary = mp_peers[pid]
			if int(e.get("team", 0)) != team and bool(e.get("alive", false)):
				var ep: Vector3 = e.get("target_pos", Vector3.ZERO)
				score += minf(c.distance_to(ep), 60.0)
				if _enemy_los(ep + Vector3(0, 0.5, 0), c + Vector3(0, 0.5, 0), []):
					score -= 80.0  # enemy can see this spawn: hard reject
		if score > best_score:
			best_score = score
			best = c
	# spawn circle visual
	var ring := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 2.2; cm.bottom_radius = 2.2; cm.height = 0.08; cm.radial_segments = 24
	cm.material = _mode_mat(Color(0.3, 0.6, 1.0) if team == 0 else Color(1.0, 0.32, 0.24), 0.5)
	ring.mesh = cm
	ring.position = best + Vector3(0, 0.15, 0)
	add_child(ring)
	get_tree().create_timer(2.0).timeout.connect(func() -> void:
		if is_instance_valid(ring):
			ring.queue_free())
	return best

func _drop_pod_telegraph(pos: Vector3) -> void:
	var pod := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.6, 3.2, 1.6)
	bm.material = _mat(Color(0.55, 0.2, 0.15))
	pod.mesh = bm
	pod.position = pos + Vector3(0, 26, 0)
	add_child(pod)
	play_sfx_3d("titan", pos, -6.0, 1.3)
	var tw := create_tween()
	tw.tween_property(pod, "position:y", pos.y + 1.6, 0.7)
	tw.tween_callback(func() -> void:
		play_sfx_3d("explosion", pos, -10.0, 1.2)
		if is_instance_valid(pod):
			pod.queue_free())

func _pick_marked() -> void:
	marked_team = [-1, -1]
	if mp_active:
		for team in 2:
			var ids: Array = []
			for pid in mp_peers.keys():
				if int(mp_peers[pid].get("team", 0)) == team and bool(mp_peers[pid].get("alive", false)):
					ids.append(int(pid))
			if not ids.is_empty():
				marked_team[team] = ids[randi() % ids.size()]
	announce("Marked for Death — kill the marked pilot!", "")

func _build_mode_props(gm: int) -> void:
	if mode_root == null or not is_instance_valid(mode_root):
		return
	if gm == 4:  # Bounty bank pads at bases
		for team in 2:
			var pad := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 4.0; cm.bottom_radius = 4.0; cm.height = 0.15; cm.radial_segments = 24
			cm.material = _mode_mat(Color(1.0, 0.8, 0.25), 0.55)
			pad.mesh = cm
			pad.position = mode_bases[team] + Vector3(0, -0.3, 0)
			mode_root.add_child(pad)
			_mode_label3d(mode_root, "BANK $", mode_bases[team] + Vector3(0, 4.0, 0), Color(1.0, 0.85, 0.3))
	elif gm == 6:  # Live Fire neutral flag mid
		flag_home[0] = mode_bases[0].lerp(mode_bases[1], 0.5)
		flag_pos[0] = flag_home[0]
		flag_state[0] = "home"
		flag_nodes[0] = _build_flag(Color(1.0, 0.85, 0.3))
		(flag_nodes[0] as Node3D).global_position = flag_pos[0]
		_mode_label3d(mode_root, "NEUTRAL FLAG", flag_pos[0] + Vector3(0, 4.5, 0), Color(1.0, 0.85, 0.3))
	elif gm == 9:  # Frontier Defense harvester
		var mid: Vector3 = mode_bases[0].lerp(mode_bases[1], 0.5)
		_mode_box(mode_root, Vector3(6, 5, 6), mid + Vector3(0, 1.5, 0), Color(0.35, 0.55, 0.35))
		_mode_label3d(mode_root, "HARVESTER — DEFEND IT", mid + Vector3(0, 6.0, 0), Color(0.5, 1.0, 0.6))
	elif gm == 99:  # Epilogue evac pad
		var pad2 := MeshInstance3D.new()
		var cm2 := CylinderMesh.new()
		cm2.top_radius = 6.0; cm2.bottom_radius = 6.0; cm2.height = 0.15; cm2.radial_segments = 28
		cm2.material = _mode_mat(Color(0.35, 0.95, 1.0), 0.6)
		pad2.mesh = cm2
		pad2.position = mode_bases[1] + Vector3(0, -0.3, 0)
		mode_root.add_child(pad2)
		_mode_label3d(mode_root, "EVAC — DROPSHIP PAD", mode_bases[1] + Vector3(0, 5.0, 0), Color(0.35, 0.95, 1.0))

func _mode_tick_new(delta: float, gm: int) -> void:
	if player_node == null:
		return
	var pp: Vector3 = player_node.global_position
	if gm == 4:  # Bounty: bank carried at own base
		if bounty_carried > 0 and _near_xz(pp, mode_bases[0], 4.5):
			mode_score[0] = int(mode_score[0]) + bounty_carried
			announce("Banked $%d!" % bounty_carried, "objective")
			bounty_carried = 0
			_mode_check_win()
	elif gm == 6:  # Live Fire rounds
		if flag_state[0] != "carried" and _near_xz(pp, flag_pos[0], 3.0):
			flag_state[0] = "carried"
			flag_carrier[0] = "player"
		if flag_carrier[0] == "player":
			flag_pos[0] = pp
			if _near_xz(pp, mode_bases[1], 4.0):
				_mode_add_score(0, 1)
				livefire_round += 1
				mode_timer = 60.0
				announce("Round won!", "you_win")
				_setup_gamemode()
		if mode_timer <= 0.0:
			livefire_round += 1
			mode_timer = 60.0
			announce("Round over — next round", "final_round")
	elif gm == 9:  # Defense waves vs harvester
		var mid: Vector3 = mode_bases[0].lerp(mode_bases[1], 0.5)
		for e in enemies:
			if not e["dead"] and (e["body"] as Node3D).global_position.distance_to(mid) < 9.0:
				harvester_hp -= delta * 6.0
		if harvester_hp <= 0.0:
			mode_score[1] = 5
			_mode_check_win()
		if kills >= defense_wave * 8 and defense_wave < 5:
			defense_wave += 1
			mode_score[0] = defense_wave - 1
			announce("Wave %d incoming!" % defense_wave, "prepare")
			for e in enemies:
				_respawn_enemy(e, true)
		if defense_wave >= 5 and kills >= 40:
			mode_score[0] = 5
			_mode_check_win()

func _update_objective_arrow() -> void:
	objective_arrow_text = ""
	if player_node == null or state != "playing":
		return
	var gm := int(settings.get("gamemode", 0))
	var target := Vector3.INF
	var label := ""
	if gm == 2 and flag_carrier[1] == "player":
		target = mode_bases[0]; label = "CAPTURE"
	elif gm == 2:
		target = flag_pos[1]; label = "ENEMY FLAG"
	elif gm in [3, 5] and not hp_points.is_empty():
		target = hp_points[clampi(hp_index, 0, hp_points.size() - 1)]; label = "HARDPOINT"
	elif gm == 4 and bounty_carried > 0:
		target = mode_bases[0]; label = "BANK $%d" % bounty_carried
	elif gm == 6:
		target = flag_pos[0] if flag_carrier[0] != "player" else mode_bases[1]; label = "FLAG"
	elif epilogue_t > 0.0:
		target = mode_bases[1]; label = "EVAC"
	if target == Vector3.INF:
		return
	var rel := target - player_node.global_position
	var ang := wrapf(atan2(-rel.x, -rel.z) - float(player_node.yaw), -PI, PI)
	var arrow := "⬆" if absf(ang) < 0.5 else ("⬅" if ang > 0 else "➡")
	if absf(ang) > 2.5:
		arrow = "⬇"
	objective_arrow_text = "%s %s %dm" % [arrow, label, int(rel.length())]

func _on_kill_reward(weapon_key: String, victim_tier: int = -1, victim_is_player: bool = false) -> void:
	# Kill-reward recovery + progression + burn card earn.
	# victim_tier: 0 grunt / 1 Stalker / 2 Brute (-1 = pilot/none).
	if player_node:
		if not mp_active:
			player_node.hp = minf(float(player_node.hp) + 12.0, 100.0)
		if player_node.has_method("_weapon_mod") and int(player_node._weapon_mod()) == 4:
			player_node.tactical_cd = maxf(float(player_node.tactical_cd) - 4.0, 0.0)  # Tactikill (SP + MP)
	var xp_gain := 25
	var credit_gain := 10
	# Economy burn cards (bonus on top of the base kill reward;
	# Fast Learner doubles the XP part inside award_xp).
	if _burn_has("most_wanted") and victim_is_player:
		xp_gain += 25; credit_gain += 25
		if player_node and player_node.get("tactical_cd") != null:
			player_node.set("tactical_cd", maxf(float(player_node.get("tactical_cd")) - 5.0, 0.0))
		if player_node and player_node.get("special_cd") != null:
			player_node.set("special_cd", maxf(float(player_node.get("special_cd")) - 5.0, 0.0))
	if _burn_has("thin_ranks") and victim_tier == 0:
		xp_gain += 15; credit_gain += 10
	if _burn_has("urban_renewal") and victim_tier >= 1:
		xp_gain += 20; credit_gain += 15
	if _burn_has("outsource"):
		xp_gain += 10; credit_gain += 10
	settings["credits"] = int(settings.get("credits", 0)) + credit_gain
	# Kill milestone: +1 random burn card every 25 kills.
	var kc := int(settings.get("burn_kill_counter", 0)) + 1
	if kc >= 25:
		kc -= 25
		var won := burn_random_id()
		burn_add(won)
		announce("Kill milestone — burn card earned: %s" % BurnCards.display_name(won), "objective")
	settings["burn_kill_counter"] = kc
	var wm: Dictionary = settings.get("weapon_mastery", {})
	if weapon_key != "":
		wm[weapon_key] = int(wm.get(weapon_key, 0)) + 1
		settings["weapon_mastery"] = wm
	ach_stat("kills", 1)
	telemetry.append({"t": Time.get_ticks_msec(), "ev": "kill", "w": weapon_key})
	award_xp(xp_gain, "kill")
	save_settings()

func award_match_end() -> void:
	ach_stat("matches", 1)
	settings["credits"] = int(settings.get("credits", 0)) + 50
	var won := burn_random_id()
	burn_add(won)
	announce("Match reward — burn card earned: %s" % BurnCards.display_name(won), "objective")
	if bool(settings.get("telemetry_on", true)):
		var f := FileAccess.open("user://telemetry.json", FileAccess.WRITE)
		if f:
			f.store_string(JSON.stringify({"events": telemetry, "fps_p95_ms": benchmark_p95()}))
	telemetry.clear()
	award_xp(100, "match")
	save_settings()

# ================= Achievements =================
# Catalogue scripts/achievements.gd (24). Local unlocks in
# settings["achievements"] {id: unix}; counters in
# settings["ach_stats"]. EOS build also unlocks via
# HAchievements (portal definitions needed, ids identical);
# unlocks made offline queue in ach_pending_sync and sync on
# next Epic login / profile view. Toast + credits on unlock.

func ach_stat(key: String, amount: int = 1) -> void:
	var stats: Dictionary = settings.get("ach_stats", {})
	stats[key] = int(stats.get(key, 0)) + amount
	settings["ach_stats"] = stats
	ach_check_all()

func _ach_value(stat: String) -> int:
	var stats: Dictionary = settings.get("ach_stats", {})
	match stat:
		"level":
			return player_level()
		"deck":
			return burn_total()
		"credits":
			return int(settings.get("credits", 0))
		"play_hours":
			return int(float(settings.get("profile_time", 0.0)) / 3600.0)
		"account_linked":
			return 1 if bool(settings.get("epic_linked", false)) else 0
		"gauntlet_medal":
			var best := float(settings.get("gauntlet_best_v3", 0.0))
			if best <= 0.0:
				return 0
			if best <= GAUNTLET_MEDALS[0]:
				return 3
			if best <= GAUNTLET_MEDALS[1]:
				return 2
			if best <= GAUNTLET_MEDALS[2]:
				return 1
			return 0
		"gauntlet_finishes":
			return maxi(int(stats.get(stat, 0)), int(settings.get("gauntlet_runs", 0)) if float(settings.get("gauntlet_best_v3", 0.0)) > 0.0 else int(stats.get(stat, 0)))
		_:
			return int(stats.get(stat, 0))

func ach_unlocked_count() -> int:
	return (settings.get("achievements", {}) as Dictionary).size()

func ach_check_all(silent := false) -> Array:
	var unlocked: Dictionary = settings.get("achievements", {})
	var newly: Array = []
	for a in FpAchievements.ACHIEVEMENTS:
		var id := String(a["id"])
		if unlocked.has(id):
			continue
		if _ach_value(String(a["stat"])) >= int(a["goal"]):
			unlocked[id] = int(Time.get_unix_time_from_system())
			settings["credits"] = int(settings.get("credits", 0)) + int(a["credits"])
			newly.append(id)
			var pending: Array = settings.get("ach_pending_sync", [])
			if id not in pending:
				pending.append(id)
			settings["ach_pending_sync"] = pending
			if not silent:
				get_tree().call_group("hud", "show_achievement",
					"🏆 %s — %s  (+%d cr)" % [String(a["name"]), String(a["desc"]), int(a["credits"])])
				announce("Achievement unlocked: %s" % String(a["name"]), "objective")
	if not newly.is_empty():
		settings["achievements"] = unlocked
		save_settings()
		ach_sync_eos()
	return newly

# Push pending unlocks to EOS (fire-and-forget; stays queued
# until the portal definitions exist / login succeeds).
func ach_sync_eos() -> void:
	var svc := get_node_or_null("/root/EosService")
	if svc == null or not svc.has_method("unlock_achievements"):
		return
	var pending: Array = settings.get("ach_pending_sync", [])
	if pending.is_empty():
		return
	_ach_sync_async(svc, pending.duplicate())

func _ach_sync_async(svc: Node, ids: Array) -> void:
	var done: Array = await svc.unlock_achievements(String(settings.get("player_name", "Pilot")), ids)
	if done.is_empty():
		return
	var pending: Array = settings.get("ach_pending_sync", [])
	for id in done:
		pending.erase(id)
	settings["ach_pending_sync"] = pending
	save_settings()

func achievements_summary() -> String:
	ach_check_all(true)
	var unlocked: Dictionary = settings.get("achievements", {})
	var lines := ["ACHIEVEMENTS  %d/%d" % [unlocked.size(), FpAchievements.ACHIEVEMENTS.size()]]
	for a in FpAchievements.ACHIEVEMENTS:
		var id := String(a["id"])
		if unlocked.has(id):
			lines.append("🏆 %s — %s" % [String(a["name"]), String(a["desc"])])
		else:
			lines.append("🔒 %s — %s  (%d/%d)" % [String(a["name"]), String(a["desc"]),
				mini(_ach_value(String(a["stat"])), int(a["goal"])), int(a["goal"])])
	return "\n".join(lines)

# ================= Account recovery =================
# Three layers, honest limits:
# 1. Epic account link (EOS build): link this device's anonymous
#    product user to an Epic account (email sign-in). Signing in
#    with that Epic account on a new phone recovers the SAME
#    product user: leaderboards + EOS achievements + cloud
#    profile backup. Needs Epic Account Services set up in the
#    portal (see EOS_NOTES.md); until then the button explains.
# 2. Cloud profile backup (EOS Player Data Storage, tied to the
#    product user above).
# 3. Export/import code (both builds, works today): copy the
#    code, email it to yourself, paste it on the new phone.
#    Anyone with the code can import the profile — treat it
#    like a password. No server of ours is involved.

const PROFILE_EXPORT_KEYS := ["player_name", "player_email", "xp", "level",
	"credits", "burn_deck", "burn_slots", "achievements", "ach_stats",
	"gauntlet_best_v3", "gauntlet_splits_v3", "gauntlet_runs", "gauntlet_last",
	"profile_time", "profile_kills", "profile_deaths", "weapon_kills",
	"weapon_mastery", "calling_card", "camo", "loadout_primary",
	"loadout_secondary", "loadout_lethal", "loadout_tactical",
	"loadout_passive", "loadout_passive2", "loadout_pilot", "epic_linked"]

func profile_export_dict() -> Dictionary:
	var out := {"v": 1, "game": "frontier-pilot"}
	for k in PROFILE_EXPORT_KEYS:
		if settings.has(k):
			out[k] = settings[k]
	return out

func profile_apply_dict(data: Dictionary) -> bool:
	if String(data.get("game", "")) != "frontier-pilot":
		return false
	for k in PROFILE_EXPORT_KEYS:
		if data.has(k):
			settings[k] = data[k]
	save_settings()
	ach_check_all(true)
	return true

func profile_export_code() -> String:
	var raw := JSON.stringify(profile_export_dict())
	var body := Marshalls.utf8_to_base64(raw)
	var check := raw.sha256_text().substr(0, 8)
	return "FP1." + body + "." + check

func profile_import_code(code: String) -> String:
	var parts := code.strip_edges().split(".")
	if parts.size() != 3 or parts[0] != "FP1":
		return "That doesn't look like a Frontier Pilot recovery code (it starts with FP1.)."
	var raw := Marshalls.base64_to_utf8(parts[1])
	if raw == "" or raw.sha256_text().substr(0, 8) != parts[2]:
		return "Code is damaged or incomplete — copy the whole code and try again."
	var data = JSON.parse_string(raw)
	if not (data is Dictionary) or not profile_apply_dict(data):
		return "Code didn't contain a Frontier Pilot profile."
	return "Profile restored: %s, level %d, %d credits." % [
		String(settings.get("player_name", "Pilot")), player_level(),
		int(settings.get("credits", 0))]

# EOS account actions (delegated; live 4.3 explains the limit).
func account_link_epic() -> String:
	var svc := get_node_or_null("/root/EosService")
	if svc == null:
		return "Epic account linking lives in the online (Epic) build. Here, use the recovery code below — email it to yourself."
	var res: Dictionary = await svc.link_epic_account(String(settings.get("player_name", "Pilot")))
	if bool(res.get("ok", false)):
		settings["epic_linked"] = true
		save_settings()
		ach_check_all()
		account_backup_cloud()
	return String(res.get("message", ""))

func account_sign_in_epic() -> String:
	var svc := get_node_or_null("/root/EosService")
	if svc == null:
		return "Epic sign-in lives in the online (Epic) build. Here, paste a recovery code below."
	var res: Dictionary = await svc.sign_in_epic_account()
	if bool(res.get("ok", false)):
		settings["epic_linked"] = true
		save_settings()
		ach_check_all()
	return String(res.get("message", ""))

func account_backup_cloud() -> String:
	var svc := get_node_or_null("/root/EosService")
	if svc == null:
		return "Cloud backup lives in the online (Epic) build. Use the recovery code below."
	var ok: bool = await svc.backup_profile(String(settings.get("player_name", "Pilot")), profile_export_dict())
	return "Profile backed up to your Epic product user." if ok else String(svc.status)

func account_restore_cloud() -> String:
	var svc := get_node_or_null("/root/EosService")
	if svc == null:
		return "Cloud restore lives in the online (Epic) build. Paste a recovery code below."
	var data: Dictionary = await svc.restore_profile(String(settings.get("player_name", "Pilot")))
	if data.is_empty():
		return String(svc.status)
	if profile_apply_dict(data):
		return "Cloud profile restored: %s, level %d." % [String(settings.get("player_name", "Pilot")), player_level()]
	return "Cloud backup wasn't a Frontier Pilot profile."

# ================= Leveling (lifetime XP) =================
# settings["xp"] is the LIFETIME total; level is derived, never
# stored as truth (settings["level"] is kept synced for old UI).
# Curve (Logan 2026-12-19): exponential, doubling every 7 levels.
#   xp_next(level) = 500 * 2^((level-1)/7)   (XP for level -> level+1)
#   L1->2 = 500, L8->9 = 1000, L15->16 = 2000, L22->23 = 4000 ...
# xp_for_level(n) = cumulative sum of xp_next(1..n-1). Cap level 50.
const LEVEL_CAP := 50
const XP_BASE := 500.0

func xp_next(level: int) -> int:
	if level >= LEVEL_CAP:
		return 0
	return int(round(XP_BASE * pow(2.0, float(maxi(level, 1) - 1) / 7.0)))

func xp_for_level(n: int) -> int:
	var total := 0
	for l in range(1, mini(n, LEVEL_CAP)):
		total += xp_next(l)
	return total

func _level_for_xp(xp: int) -> int:
	var level := 1
	while level < LEVEL_CAP and xp >= xp_for_level(level + 1):
		level += 1
	return level

func player_level() -> int:
	return _level_for_xp(int(settings.get("xp", 0)))

# [xp into current level, xp needed for next level, level]
func level_progress() -> Array:
	var xp := int(settings.get("xp", 0))
	var level := _level_for_xp(xp)
	return [xp - xp_for_level(level), xp_next(level), level]

func award_xp(amount: int, reason: String = "") -> void:
	if amount <= 0:
		return
	if _burn_has("fast_learner"):
		amount *= 2  # Fast Learner: double XP this life
	var old_level := player_level()
	var xp := mini(int(settings.get("xp", 0)) + amount, xp_for_level(LEVEL_CAP))
	settings["xp"] = xp
	var new_level := _level_for_xp(xp)
	settings["level"] = new_level
	if new_level > old_level:
		for lvl in range(old_level + 1, new_level + 1):
			settings["credits"] = int(settings.get("credits", 0)) + 100 * lvl
			var pack := _burn_level_pack(lvl)
			var names: Array = []
			for cid in pack:
				names.append(BurnCards.display_name(String(cid)))
			announce("Level %d! +%d credits, burn cards: %s" % [lvl, 100 * lvl, ", ".join(names)], "level_up")
	save_settings()
	if new_level > old_level:
		fetch_player_leaderboard(true)  # fire-and-forget submit

# Level-up pack: 3 cards, a Rare guaranteed every 5 levels.
func _burn_level_pack(lvl: int) -> Array:
	var out: Array = []
	for i in 3:
		var cid := burn_random_id(lvl % 5 == 0 and i == 0)
		burn_add(cid)
		out.append(cid)
	return out

# ================= Burn cards =================
# Catalogue: scripts/burn_cards.gd (55 cards). Deck = counts dict
# in settings["burn_deck"], 3 slots in settings["burn_slots"].
# Death screen picks 1 slotted card (burn_pick) or none; it burns
# on respawn (burn_apply_pending) and lasts that life. Max 3 burns
# per match. Cards are OFF in the Gauntlet. Player-side effects
# live in player.gd apply_burn_card(id); intel/AI/economy ticks
# live here. Specials are card-only: atlas_hmg / ogre_shield /
# stryder_smart grant the special for that life.

func _burn_deck() -> Dictionary:
	var deck = settings.get("burn_deck", {})
	if not (deck is Dictionary):
		deck = {}
		settings["burn_deck"] = deck
	return deck

func burn_count(id: String) -> int:
	return int(_burn_deck().get(id, 0))

func burn_total() -> int:
	var total := 0
	for k in _burn_deck().keys():
		total += int(_burn_deck()[k])
	return total

func burn_deck_cap() -> int:
	return 46

# Add n copies. Copies over the deck cap convert to credits
# (100 common / 400 rare) instead of vanishing. Returns how many
# overflowed. Invalid id: everything overflows, no credits.
func burn_add(id: String, n: int = 1) -> int:
	if BurnCards.by_id(id).is_empty():
		return n
	var deck := _burn_deck()
	var overflow := 0
	for i in n:
		if burn_total() < burn_deck_cap():
			deck[id] = int(deck.get(id, 0)) + 1
		else:
			overflow += 1
			settings["credits"] = int(settings.get("credits", 0)) + (200 if BurnCards.is_rare(id) else 50)
	settings["burn_deck"] = deck
	save_settings()
	return overflow

func burn_sell(id: String) -> bool:
	if burn_count(id) <= 0:
		return false
	var deck := _burn_deck()
	deck[id] = int(deck[id]) - 1
	if int(deck[id]) <= 0:
		deck.erase(id)
	settings["burn_deck"] = deck
	settings["credits"] = int(settings.get("credits", 0)) + (200 if BurnCards.is_rare(id) else 50)
	save_settings()
	return true

# Random card id: ~12% Rare on a normal roll.
func burn_random_id(rare_only: bool = false) -> String:
	var want_rare := rare_only or randf() < 0.12
	var pool: Array = []
	for c in BurnCards.CARDS:
		if bool(c["rare"]) == want_rare:
			pool.append(String(c["id"]))
	return String(pool[randi() % pool.size()])

# Packs bought with earned credits only. standard: 6 cards / 500cr,
# premium: 4 Rares / 2500cr. Returns the ids drawn ([] = can't
# afford / unknown kind). Stack the Deck guarantees a Rare in the
# next standard pack (settings["burn_next_rare"]).
func burn_buy_pack(kind: String) -> Array:
	var cost := 0
	var count := 0
	if kind == "standard":
		cost = 500; count = 6
	elif kind == "premium":
		cost = 2500; count = 4
	else:
		return []
	if int(settings.get("credits", 0)) < cost:
		return []
	settings["credits"] = int(settings.get("credits", 0)) - cost
	var out: Array = []
	for i in count:
		var rare_only := kind == "premium"
		if kind == "standard" and i == 0 and bool(settings.get("burn_next_rare", false)):
			rare_only = true
			settings["burn_next_rare"] = false
		var cid := burn_random_id(rare_only)
		burn_add(cid)
		out.append(cid)
	save_settings()
	return out

func burn_set_slot(i: int, id: String) -> bool:
	if i < 0 or i > 2:
		return false
	if id != "" and BurnCards.by_id(id).is_empty():
		return false
	var slots: Array = settings.get("burn_slots", ["", "", ""])
	while slots.size() < 3:
		slots.append("")
	slots[i] = id
	settings["burn_slots"] = slots
	save_settings()
	return true

# Death-screen pick. Consumes 1 copy, counts toward the 3-per-match
# cap, sets burn_pending (burns on respawn). select_card instead
# fills burn_select_choices with 3 random ids; burn_pick_choice
# then chooses the effect for free (no extra copy, no extra burn).
func burn_pick(id: String) -> bool:
	if gauntlet_active or burn_burned >= 3 or burn_pending != "":
		return false
	if not burn_select_choices.is_empty():
		return false
	var slots: Array = settings.get("burn_slots", ["", "", ""])
	if id not in slots or burn_count(id) <= 0:
		return false
	var deck := _burn_deck()
	deck[id] = int(deck[id]) - 1
	if int(deck[id]) <= 0:
		deck.erase(id)
	settings["burn_deck"] = deck
	burn_burned += 1
	ach_stat("burns", 1)
	if id == "select_card":
		burn_select_choices = []
		while burn_select_choices.size() < 3:
			var cid := burn_random_id()
			if cid not in burn_select_choices and cid != "select_card":
				burn_select_choices.append(cid)
	else:
		burn_pending = id
	save_settings()
	return true

func burn_pick_choice(id: String) -> bool:
	if id not in burn_select_choices:
		return false
	burn_select_choices = []
	burn_pending = id
	return true

func burn_pick_none() -> void:
	burn_pending = ""
	burn_select_choices = []

func _burn_has(id: String) -> bool:
	return burn_active == id or burn_dice_effect == id

# Respawn / match start: the pending card burns for this life.
func burn_apply_pending() -> void:
	_burn_dead_flag = false
	if gauntlet_active:
		burn_pending = ""
		burn_select_choices = []
		return
	if burn_pending == "":
		return
	var id := burn_pending
	burn_pending = ""
	burn_select_choices = []
	if burn_active == "conscription" and id != "conscription":
		_burn_clear_conscription()
	burn_active = id
	burn_dice_effect = ""
	_burn_dice_t = 0.0
	_burn_intel_t = 0.0
	# Instant / economy effects applied here; the rest is player.gd.
	if id in ["decisive_action", "pull_rank", "super_charger", "atlas_hmg", "ogre_shield", "stryder_smart"]:
		if player_node and player_node.get("tactical_cd") != null:
			player_node.set("tactical_cd", 0.0)
		if player_node and player_node.get("special_cd") != null:
			player_node.set("special_cd", 0.0)
	if id == "pull_rank":
		settings["credits"] = int(settings.get("credits", 0)) + 500
		save_settings()
	elif id == "stack_deck":
		settings["credits"] = int(settings.get("credits", 0)) + 250
		settings["burn_next_rare"] = true
		save_settings()
	if player_node and player_node.has_method("apply_burn_card"):
		player_node.apply_burn_card(id)
	if id == "rematch" and player_node and _burn_has_death_pos:
		var pos := burn_last_death_pos + Vector3(0, 1.0, 0)
		if player_node.has_method("teleport_to"):
			player_node.teleport_to(pos)
		else:
			player_node.global_position = pos
		spawn_protect_t = maxf(spawn_protect_t, 2.0)
	announce("Burn card: %s" % BurnCards.display_name(id))
	get_tree().call_group("hud", "show_message", "BURN CARD: %s" % BurnCards.display_name(id))

# Death (SP on_player_death + MP _mp_on_health; guarded so a
# double call can't double-explode Massive Payload).
func burn_on_death() -> void:
	if _burn_dead_flag:
		return
	_burn_dead_flag = true
	if player_node:
		burn_last_death_pos = player_node.global_position
		_burn_has_death_pos = true
	if burn_active == "massive_payload" and _burn_has_death_pos:
		_burn_explode(burn_last_death_pos, 9.0, 250.0)
	_burn_clear_conscription()
	_burn_clear_ordnance()
	burn_active = ""
	burn_dice_effect = ""
	_burn_dice_t = 0.0

func burn_reset_match() -> void:
	burn_burned = 0
	burn_active = ""
	burn_pending = ""
	burn_select_choices = []
	burn_dice_effect = ""
	_burn_dice_t = 0.0
	_burn_dead_flag = false
	_burn_clear_conscription()
	_burn_clear_ordnance()

# Match start (start_game): reset the per-match cap, then burn a
# card picked before the match (menu) if any. Gauntlet: cards off.
func burn_match_start() -> void:
	if mp_active and String(get("mp_transport")) == "eos":
		ach_stat("online_matches", 1)
	var pending := burn_pending
	burn_reset_match()
	if gauntlet_active:
		return
	burn_pending = pending
	burn_apply_pending()

func _burn_clear_conscription() -> void:
	for e in enemies:
		if bool(e.get("burn_hacked", false)):
			e["burn_hacked"] = false
			e["hacked"] = false

func _burn_clear_ordnance() -> void:
	for m in _burn_mines:
		if is_instance_valid(m):
			m.queue_free()
	_burn_mines = []
	if _burn_satchel and is_instance_valid(_burn_satchel):
		_burn_satchel.queue_free()
	_burn_satchel = null

# --- Burn ordnance (grenade.gd has no mine/satchel kinds, so
# player.gd calls these main-side spawners) ---
func spawn_burn_mine(pos: Vector3) -> Node3D:
	var root := Node3D.new()
	root.position = pos
	add_child(root)
	var base := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.42, 0.14, 0.42)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.16, 0.17, 0.2)
	bm.material = mat
	base.mesh = bm
	root.add_child(base)
	var eye := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.07; sm.height = 0.14
	var em := StandardMaterial3D.new()
	em.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	em.albedo_color = Color(1.0, 0.2, 0.1)
	sm.material = em
	eye.mesh = sm
	eye.position = Vector3(0, 0.12, 0)
	root.add_child(eye)
	root.set_meta("arm_t", 1.0)
	_burn_mines.append(root)
	while _burn_mines.size() > 8:
		var old = _burn_mines.pop_front()
		if is_instance_valid(old):
			old.queue_free()
	return root

func spawn_burn_satchel(pos: Vector3) -> Node3D:
	if _burn_satchel and is_instance_valid(_burn_satchel):
		_burn_satchel.queue_free()
	var root := Node3D.new()
	root.position = pos
	add_child(root)
	var pack := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.5, 0.22, 0.36)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.3, 0.34, 0.22)
	bm.material = mat
	pack.mesh = bm
	root.add_child(pack)
	var light := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.05; sm.height = 0.1
	var em := StandardMaterial3D.new()
	em.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	em.albedo_color = Color(1.0, 0.55, 0.1)
	sm.material = em
	light.mesh = sm
	light.position = Vector3(0, 0.15, 0)
	root.add_child(light)
	_burn_satchel = root
	return root

func detonate_satchel() -> bool:
	if _burn_satchel == null or not is_instance_valid(_burn_satchel):
		_burn_satchel = null
		return false
	var pos := _burn_satchel.global_position
	_burn_satchel.queue_free()
	_burn_satchel = null
	_burn_explode(pos, 7.0, 200.0)
	return true

# Shared burn blast (Massive Payload / mines / satchel): visual +
# falloff damage to enemy AI (not hacked friendlies) and, in MP,
# enemy-team pilots via damage_dummy routing. No self/team damage.
func _burn_explode(pos: Vector3, radius: float, damage: float) -> void:
	play_sfx_3d("explosion", pos)
	var flash := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0; sm.height = 2.0
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(1.0, 0.55, 0.15, 0.55)
	sm.material = m
	flash.mesh = sm
	flash.position = pos + Vector3(0, 0.6, 0)
	add_child(flash)
	var tw := create_tween()
	tw.tween_property(flash, "scale", Vector3.ONE * radius, 0.28)
	tw.tween_callback(flash.queue_free)
	for e in enemies:
		if bool(e.get("dead", false)) or bool(e.get("hacked", false)):
			continue
		var d: Node3D = e["body"]
		var dist := d.global_position.distance_to(pos)
		if dist <= radius:
			damage_dummy(d, damage * (1.0 - 0.6 * dist / radius), false, "burn_card", false, pos)
	if mp_active:
		for pid in mp_peers.keys():
			if int(pid) == multiplayer.get_unique_id():
				continue
			var pe: Dictionary = mp_peers[pid]
			if int(pe.get("team", 0)) == _mp_local_team() or not bool(pe.get("alive", false)):
				continue
			var n: Node3D = pe.get("node")
			if n and is_instance_valid(n):
				var dist2 := n.global_position.distance_to(pos)
				if dist2 <= radius:
					damage_dummy(n, damage * (1.0 - 0.6 * dist2 / radius), false, "burn_card", false, pos)

# Per-frame burn ticks (from _physics_process while playing):
# intel pulses, Spider Sense, Conscription / WiFi Virus hacking,
# Roll the Dice, mine proximity. Double Agent / Spectre Camo act
# in _update_enemies (AI los forced false).
func _burn_tick(delta: float) -> void:
	if gauntlet_active or player_node == null:
		return
	# Mines tick even if the card that placed them just ended.
	for i in range(_burn_mines.size() - 1, -1, -1):
		var mine = _burn_mines[i]
		if not is_instance_valid(mine):
			_burn_mines.remove_at(i)
			continue
		var arm := float(mine.get_meta("arm_t", 0.0)) - delta
		mine.set_meta("arm_t", arm)
		if arm > 0.0:
			continue
		var boom := false
		for e in enemies:
			if bool(e.get("dead", false)) or bool(e.get("hacked", false)):
				continue
			if (e["body"] as Node3D).global_position.distance_to(mine.global_position) < 3.5:
				boom = true
				break
		if boom:
			var mpos: Vector3 = mine.global_position
			mine.queue_free()
			_burn_mines.remove_at(i)
			_burn_explode(mpos, 6.0, 150.0)
	if burn_active == "":
		return
	var pp: Vector3 = player_node.global_position
	# Intel pulses (pulse_reveal_t drives HUD/minimap reveal).
	if _burn_has("map_hack"):
		pulse_reveal_t = maxf(pulse_reveal_t, 0.5)
	else:
		var interval := 0.0
		if _burn_has("echo_vision"):
			interval = 2.0
		elif _burn_has("packet_sniffer"):
			interval = 6.0
		elif _burn_has("satellite_uplink"):
			interval = 10.0
		if interval > 0.0:
			_burn_intel_t += delta
			if _burn_intel_t >= interval:
				_burn_intel_t = 0.0
				pulse_reveal_t = maxf(pulse_reveal_t, 1.2)
	# Spider Sense: beep + direction icon, faster as they close in.
	if _burn_has("spider_sense"):
		var nearest := 18.0
		var nearest_pos := Vector3.ZERO
		for e in enemies:
			if bool(e.get("dead", false)) or bool(e.get("hacked", false)):
				continue
			var ep: Vector3 = (e["body"] as Node3D).global_position
			var dist := ep.distance_to(pp)
			if dist < nearest:
				nearest = dist
				nearest_pos = ep
		if nearest < 18.0:
			_burn_spider_t -= delta
			if _burn_spider_t <= 0.0:
				_burn_spider_t = lerpf(0.35, 0.9, nearest / 18.0)
				play_sfx("smart_lock", 0.0, -6.0, 1.6)
				var rel := nearest_pos - pp
				var ang := wrapf(atan2(-rel.x, -rel.z) - float(player_node.yaw), -PI, PI)
				var arrow := "⬆" if absf(ang) < 0.5 else ("⬅" if ang > 0 else "➡")
				if absf(ang) > 2.5:
					arrow = "⬇"
				sound_icon_text = "🕷 %s %dm" % [arrow, int(nearest)]
				_sound_icon_t = 0.5
	# Conscription: crimson AI near you fight for you while active
	# (reverted on death / card change via burn_hacked marker).
	if _burn_has("conscription"):
		for e in enemies:
			if bool(e.get("dead", false)) or bool(e.get("hacked", false)):
				continue
			if (e["body"] as Node3D).global_position.distance_to(pp) < 25.0:
				e["hacked"] = true
				e["burn_hacked"] = true
	# WiFi Virus: Stalkers (tier 1) near you are captured for good.
	if _burn_has("wifi_virus"):
		for e in enemies:
			if bool(e.get("dead", false)) or bool(e.get("hacked", false)):
				continue
			if int(e.get("tier", 0)) == 1 and (e["body"] as Node3D).global_position.distance_to(pp) < 20.0:
				e["hacked"] = true
				mp_feed("WiFi Virus — Stalker captured!")
	# Roll the Dice: a fresh random effect every 20s.
	if burn_active == "roll_dice":
		_burn_dice_t += delta
		if _burn_dice_t >= 20.0:
			_burn_dice_t = 0.0
			var pool := ["active_camo", "prosthetic_legs", "bottomless_frags",
				"fast_learner", "echo_vision", "spider_sense", "super_charger",
				"shock_rocks", "double_agent", "amped_ar"]
			burn_dice_effect = String(pool[randi() % pool.size()])
			if player_node.has_method("apply_burn_card"):
				player_node.apply_burn_card(burn_dice_effect)
			announce("Roll the Dice: %s" % BurnCards.display_name(burn_dice_effect))

# One-time deck migration + per-load normalization. Legacy
# cards_smart/hmg/shield counts become stryder_smart / atlas_hmg /
# ogre_shield; an empty deck gets the starter set; slots default
# to the first 3 owned cards. Legacy keys stay harmless.
func _burn_migrate() -> void:
	var deck := _burn_deck()
	# Normalize: valid ids, positive counts only.
	for k in deck.keys():
		if BurnCards.by_id(String(k)).is_empty() or int(deck[k]) <= 0:
			deck.erase(k)
	if int(settings.get("burn_v", 0)) < 1:
		var legacy := {"cards_smart": "stryder_smart", "cards_hmg": "atlas_hmg", "cards_shield": "ogre_shield"}
		for old_key in legacy.keys():
			var n := int(settings.get(old_key, 0))
			if n > 0:
				var cid := String(legacy[old_key])
				deck[cid] = int(deck.get(cid, 0)) + n
		if deck.is_empty():
			deck = {"active_camo": 1, "prosthetic_legs": 1, "bottomless_frags": 1,
				"amped_ar": 1, "stryder_smart": 1, "fast_learner": 1}
		settings["burn_v"] = 1
	settings["burn_deck"] = deck
	var slots: Array = settings.get("burn_slots", ["", "", ""])
	var clean: Array = ["", "", ""]
	for i in mini(slots.size(), 3):
		var sid := String(slots[i])
		if sid == "" or not BurnCards.by_id(sid).is_empty():
			clean[i] = sid
	if clean == ["", "", ""]:
		var fill := 0
		for cid in BurnCards.ids():
			if fill >= 3:
				break
			if int(deck.get(cid, 0)) > 0:
				clean[fill] = cid
				fill += 1
	settings["burn_slots"] = clean
	settings["level"] = player_level()

func benchmark_p95() -> float:
	if _frame_times.size() < 20:
		return 0.0
	var sorted := _frame_times.duplicate()
	sorted.sort()
	return float(sorted[int(sorted.size() * 0.95)]) * 1000.0

func renderer_info() -> String:
	return "Draw calls: %d · FPS: %d · frame p95: %.1f ms" % [int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), Engine.get_frames_per_second(), benchmark_p95()]

func kick_peer(pid: int) -> void:
	if mp_is_host and mp_peers.has(pid):
		_rpc_kicked.rpc_id(pid)
		mp_peers.erase(pid)
		_mp_remove_avatar(pid)
		_mp_broadcast_lobby()

@rpc("authority", "call_remote", "reliable")
func _rpc_kicked() -> void:
	mp_disconnect()
	mp_set_status("Removed by host.")

func block_peer(pid: int) -> void:
	var b: Array = settings.get("blocked_peers", [])
	if pid not in b:
		b.append(pid)
	settings["blocked_peers"] = b
	save_settings()

@rpc("any_peer", "call_remote", "unreliable")
func _rpc_bots(data: Array) -> void:
	# Bot backfill proxies (clients): dummy-group bodies so hitscan works
	for row in data:
		var idx := int(row[0])
		if not bot_proxies.has(idx):
			var d := CharacterBody3D.new()
			d.add_to_group("dummy")
			d.set_meta("hp", float(row[3]))
			var col := CollisionShape3D.new()
			var shape := CapsuleShape3D.new()
			shape.radius = 0.38; shape.height = 1.8
			col.shape = shape
			d.add_child(col)
			var pilot: Node3D = ENEMY_PILOT_SCENE.instantiate()
			pilot.scale = Vector3.ONE * 0.93
			pilot.position = Vector3(0, -0.9, 0)
			pilot.rotation.y = PI
			d.add_child(pilot)
			PilotRigid.make_rigid(pilot, true)
			add_child(d)
			bot_proxies[idx] = d
		var d2: Node3D = bot_proxies[idx]
		d2.global_position = row[1]
		d2.rotation.y = float(row[2])
		d2.visible = bool(row[4])
		d2.set_meta("hp", float(row[3]))

var _bot_rpc_t := 0.0
func _replicate_bots(delta: float) -> void:
	_bot_rpc_t -= delta
	if _bot_rpc_t > 0.0:
		return
	_bot_rpc_t = 0.1
	var data: Array = []
	for e in enemies:
		var d: Node3D = e["body"]
		data.append([int(e.get("idx", 0)), d.global_position, d.rotation.y, float(d.get_meta("hp", 0.0)), not bool(e["dead"])])
	_rpc_bots.rpc(data)

# ---- New maps ----
func _build_map_city() -> void:
	# Angel City-style: streets, rooftops, wall-run walls, team halves
	player_spawn = Vector3(-72, 2, 0)
	player_yaw = -PI / 2.0
	enemy_spawns = [Vector3(72, 1, -18), Vector3(72, 1, 18), Vector3(50, 1, 0), Vector3(30, 1, -24), Vector3(30, 1, 24), Vector3(0, 1, 0), Vector3(-30, 1, -24), Vector3(-30, 1, 24)]
	cover_points = []
	var ground := Color(0.32, 0.33, 0.36)
	var blue_tint := Color(0.30, 0.42, 0.62)
	var red_tint := Color(0.62, 0.34, 0.30)
	_box(map_root, Vector3(0, -0.5, 0), Vector3(168, 1, 124), ground, "Ground")
	_detail(Vector3(-42, 0.06, 0), Vector3(84, 0.1, 124), Color(0.25, 0.45, 0.85, 0.35))
	_detail(Vector3(42, 0.06, 0), Vector3(84, 0.1, 124), Color(0.85, 0.30, 0.25, 0.35))
	var cols := [Color(0.72, 0.68, 0.60), Color(0.62, 0.66, 0.72), Color(0.78, 0.62, 0.50), Color(0.55, 0.60, 0.58)]
	var i := 0
	for bx in [-56, -28, 0, 28, 56]:
		for bz in [-38, 38]:
			_building(bx, bz, 20, 12 + (i % 3) * 4, 18, cols[i % 4], "CityBlock", ["N" if bz > 0 else "S", "E", "W"])
			i += 1
	for bx in [-42, -14, 14, 42]:
		_building(bx, 0, 16, 9, 14, cols[i % 4], "CityMid", ["N", "S"])
		i += 1
	# wall-run route walls along main street (orange trim = route signpost)
	for sx in [-1, 1]:
		_box(map_root, Vector3(0, 3.5, sx * 13), Vector3(120, 7, 0.6), Color(0.60, 0.62, 0.66), "WallRunWall")
		_detail(Vector3(0, 7.1, sx * 13), Vector3(120, 0.25, 0.8), Color(0.95, 0.55, 0.15))
	_sign("ANGEL CITY — wall-run the orange walls!", Vector3(-72, 5, 0), -PI / 2.0, Color(0.95, 0.6, 0.2), 80)
	_sign("BLUE SPAWN", Vector3(-72, 3.5, 0), -PI / 2.0, blue_tint, 64)
	_sign("RED SPAWN", Vector3(72, 3.5, 0), PI / 2.0, red_tint, 64)
	for cx in [-60, -20, 20, 60]:
		_box(map_root, Vector3(cx, 1.1, -8), Vector3(6, 2.2, 2), Color(0.45, 0.48, 0.52), "Cover")
		_box(map_root, Vector3(cx, 1.1, 8), Vector3(6, 2.2, 2), Color(0.45, 0.48, 0.52), "Cover")

func _build_map_glitch() -> void:
	# Glitch-style symmetrical sim map: mirrored halves, clean geometry
	player_spawn = Vector3(-58, 2, 0)
	player_yaw = -PI / 2.0
	enemy_spawns = [Vector3(58, 1, -14), Vector3(58, 1, 14), Vector3(40, 1, 0), Vector3(20, 1, -20), Vector3(20, 1, 20), Vector3(0, 1, 0), Vector3(-20, 1, -20), Vector3(-20, 1, 20)]
	cover_points = []
	_box(map_root, Vector3(0, -0.5, 0), Vector3(144, 1, 116), Color(0.78, 0.80, 0.84), "Ground")
	_detail(Vector3(-36, 0.06, 0), Vector3(72, 0.1, 116), Color(0.25, 0.45, 0.85, 0.30))
	_detail(Vector3(36, 0.06, 0), Vector3(72, 0.1, 116), Color(0.85, 0.30, 0.25, 0.30))
	var white := Color(0.92, 0.93, 0.95)
	var accent := Color(0.20, 0.75, 0.95)
	for sx in [-1, 1]:
		_building(sx * 44, -26, 22, 11, 20, white, "SimBlock", ["S", "E", "W"])
		_building(sx * 44, 26, 22, 11, 20, white, "SimBlock", ["N", "E", "W"])
		_building(sx * 18, 0, 16, 8, 16, white, "SimMid", ["N", "S", "E", "W"])
		_box(map_root, Vector3(sx * 30, 3.5, -9), Vector3(36, 7, 0.6), white, "WallRunWall")
		_box(map_root, Vector3(sx * 30, 3.5, 9), Vector3(36, 7, 0.6), white, "WallRunWall")
		_detail(Vector3(sx * 30, 7.1, -9), Vector3(36, 0.25, 0.8), Color(0.95, 0.55, 0.15))
		_detail(Vector3(sx * 30, 7.1, 9), Vector3(36, 0.25, 0.8), Color(0.95, 0.55, 0.15))
		_slope(Vector3(sx * 58, 0, -26), Vector3(sx * 46, 5, -26), 8, accent, "SimRamp")
	_box(map_root, Vector3(0, 2.5, 0), Vector3(4, 5, 24), accent, "SimSpine")
	_sign("GLITCH — symmetrical sim. Live Fire lives here.", Vector3(-58, 5, 0), -PI / 2.0, accent, 72)
