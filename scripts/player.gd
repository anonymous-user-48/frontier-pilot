extends CharacterBody3D
# Pilot movement: sprint, slide, double jump, wall-run, air control.
# Weapons: AR / SMG / GL / pistol / LMG / revolver / shotgun (pump, pellets).

# Titanfall-tuned (scaled up for this map, TF2 ratios/mechanics):
# momentum is preserved, never lerped toward a cap. Sprint/walk ratio
# ~1.5x, slide only above walk speed, slideboost then friction decay
# with a ~2 s boost timer, Source air-accel projection cap, 1.75 s
# wall-run accelerating to ~1.3x sprint, wall-kick timing bonus.
const WALK := 5.6
const SPRINT := 8.6
const GROUND_ACCEL := 50.0
const GROUND_FRICTION := 4.2
const AIR_ACCEL := 21.0  # B1 retune (was 32): TF2-slower strafe gain
const AIR_WISH_CAP := 1.05  # Source-style projection cap -> air-strafe gains speed
const AIR_STEER := 0.7  # analog/touch air control (controller is lurchless)
const GRAVITY := 16.5
const JUMP_VEL := 7.3
const DOUBLE_JUMP_VEL := 6.7
const WALLRUN_TIME := 1.75
const WALLRUN_SPEED := 11.2
const WALLRUN_ACCEL := 3.0
const SLIDE_BOOST := 11.0  # minimum speed granted by a slideboost
const SLIDE_BOOST_ADD := 1.6  # extra speed added on top of current momentum
# No speed limit (Logan 2026-12-18): no sanity ceiling, no soft
# cap. Boosts keep diminishing gains only; chaining slide/wall/
# explosion/grapple can exceed any speed.
const SLIDE_BOOST_TIMER := 1.8  # TF2 slideboost timer: one boost per string
const SLIDE_TIME := 0.9
const SLIDE_COOLDOWN := 0.35
const SLIDE_MIN_SPEED := 5.9  # just above walk, like TF2's ~15 km/h gate
const BASE_FOV := 82.0

# Balance (vs 100 HP enemy): primaries ~0.4-0.55 s body TTK,
# secondaries slower, heavies/launchers 1-shot or blast. "range"
# is optimal range before falloff to 60%.
var weapons := [
	{"name": "Assault Rifle", "damage": 19.0, "rate": 0.105, "mag": 30, "reserve": 180, "auto": true, "spread": 0.012, "reload": 1.7, "zoom": 1.35, "kick": 0.013, "range": 28.0},
	{"name": "SMG", "damage": 13.0, "rate": 0.06, "mag": 36, "reserve": 216, "auto": true, "spread": 0.03, "reload": 1.3, "zoom": 1.2, "kick": 0.008, "range": 14.0},
	{"name": "Grenade Launcher", "damage": 115.0, "rate": 0.85, "mag": 6, "reserve": 24, "auto": false, "spread": 0, "reload": 2.6, "zoom": 1.2, "kick": 0.05, "range": 40.0},
	{"name": "Pistol", "damage": 24.0, "rate": 0.2, "mag": 12, "reserve": 96, "auto": false, "spread": 0.008, "reload": 1.1, "zoom": 1.25, "kick": 0.019, "range": 18.0},
	{"name": "LMG", "damage": 17.0, "rate": 0.085, "mag": 100, "reserve": 300, "auto": true, "spread": 0.024, "reload": 3.6, "zoom": 1.25, "kick": 0.011, "range": 26.0},
	{"name": "Revolver", "damage": 50.0, "rate": 0.36, "mag": 5, "reserve": 60, "auto": false, "spread": 0.006, "reload": 2.6, "zoom": 1.3, "kick": 0.028, "range": 22.0},
	{"name": "Shotgun", "damage": 20.0, "rate": 0.9, "mag": 6, "reserve": 48, "auto": false, "spread": 0.085, "reload": 3.2, "zoom": 1.2, "kick": 0.045, "range": 10.0},
	{"name": "Smart Pistol", "damage": 38.0, "rate": 0.3, "mag": 12, "reserve": 12, "auto": false, "spread": 0.004, "reload": 1.2, "zoom": 1.2, "kick": 0.008, "range": 38.0},
	{"name": "Double-Barrel Sniper", "damage": 150.0, "rate": 0.6, "mag": 2, "reserve": 32, "auto": false, "spread": 0.002, "reload": 2.8, "zoom": 4.0, "kick": 0.055, "range": 90.0},
	# Triple Action Thunder: Logan's mod gun -- single-shot
	# breech-loading .50 BMG pistol, swing-down breech, huge brake.
	{"name": "Triple Action Thunder", "damage": 175.0, "rate": 1.1, "mag": 1, "reserve": 16, "auto": false, "spread": 0.002, "reload": 3.2, "zoom": 1.4, "kick": 0.085, "range": 60.0},
	# Burst pistol: machine-pistol style, 3-round burst per trigger pull.
	{"name": "Burst Pistol", "damage": 25.0, "rate": 0.085, "mag": 20, "reserve": 120, "auto": false, "spread": 0.014, "reload": 1.4, "zoom": 1.25, "kick": 0.015, "range": 16.0},
	# AK-style rifle: slower fire, harder hitting than the AR.
	{"name": "AK Rifle", "damage": 28.0, "rate": 0.135, "mag": 30, "reserve": 150, "auto": true, "spread": 0.019, "reload": 2.0, "zoom": 1.3, "kick": 0.022, "range": 24.0},
	# High-powered revolver primary: big frame, huge damage/recoil.
	{"name": "High-Powered Revolver", "damage": 90.0, "rate": 0.75, "mag": 5, "reserve": 40, "auto": false, "spread": 0.004, "reload": 3.2, "zoom": 1.4, "kick": 0.058, "range": 30.0},
	# Primary heavy weapons: RPG-7 / Auto GL.
	{"name": "RPG-7", "damage": 150.0, "rate": 1.2, "mag": 1, "reserve": 8, "auto": false, "spread": 0, "reload": 3.4, "zoom": 1.3, "kick": 0.07, "range": 80.0},
	{"name": "Auto Grenade Launcher", "damage": 50.0, "rate": 0.38, "mag": 20, "reserve": 80, "auto": true, "spread": 0.011, "reload": 3.0, "zoom": 1.2, "kick": 0.034, "range": 35.0},
	# DMR primary: semi-auto marksman rifle, scoped, hard-hitting.
	{"name": "DMR", "damage": 50.0, "rate": 0.34, "mag": 12, "reserve": 96, "auto": false, "spread": 0.003, "reload": 2.2, "zoom": 2.2, "kick": 0.03, "range": 60.0},
]
var cur := 0
var loadout := [0, 3]  # [primary, secondary] weapon indices
var ammo: Array = []
var reserve: Array = []
var fire_cd := 0.0
var swap_t := 0.0  # weapon draw time; Gun Ready mod shortens it
var swap_dur := 0.22
var reload_t := 0.0
var prev_reload := false
var ads := false
var hybrid_ads_on := false
var hybrid_ads_press_t := -1.0
var hybrid_ads_prev_raw := false
var smart_warn_t := 0.0
var phase_t := 0.0
var holo_t := 0.0
var pulse_t := 0.0
var arc_star_t := -1.0
var gravity_star_t := -1.0
var last_wall_key := ""
var wall_reattach_block_t := 0.0
var burn_card_active := false
# --- Burn cards (Logan 2026-12-19): one card per life, applied by
# main via apply_burn_card(id) after apply_loadout() on spawn.
# Specials are CARD-ONLY now: no loadout special, no 60s cooldown;
# smart/hmg/shield only work when the burned card grants them.
var burn_id := ""
var special_kind := ""  # "" | "smart" | "hmg" | "shield"
var amped_weapon := -1  # weapon index amped this life, -1 = none
var base_weapons: Array = []  # snapshot at _ready, restored per life
var dice_id := ""  # Roll the Dice current sub-effect id
var dice_t := 0.0
var tactical_cd_mult := 1.0  # Super Charger / Pull Rank: 0.5
var smart_lock_time := 0.8  # seconds per smart lock (amped: 0.45)
var ghost_break_t := 0.0  # Ghost Squad cloak broken by firing
var sonar_t := 0.0  # amped sniper/DMR ADS sonar throttle
var booster_extra := false  # Turbo Engine second Booster charge
var shield_max_hp := 300.0  # SHIELD_MAX_HP, x1.6 on Amped Shield
var shield_broken := false  # shield card spent this life
var smart_spent := false  # smart card ammo exhausted this life
var spectre_camo_on := false
var burn_satchel_placed := false  # main-side satchel awaiting detonate
var dice_amped := false  # amped_ar granted by Roll the Dice (reverted next roll)
const AMPED_MAP := {"amped_ar": 0, "amped_smg": 1, "amped_gl": 2, "amped_pistol": 3, "amped_lmg": 4, "amped_revolver": 5, "amped_shotgun": 6, "amped_smart": 7, "amped_sniper": 8, "amped_thunder": 9, "amped_burst": 10, "amped_ak": 11, "amped_hp_revolver": 12, "amped_rpg": 13, "amped_auto_gl": 14, "amped_dmr": 15}
const DICE_POOL := ["active_camo", "ghost_squad", "smuggled_stimulant", "adrenaline", "prosthetic_legs", "aural_implant", "super_charger", "bottomless_frags", "shock_rocks", "personal_alarm", "surplus_satchel", "turbo_engine"]
const BURN_NAMES := {"active_camo": "Active Camo", "ghost_squad": "Ghost Squad", "smuggled_stimulant": "Smuggled Stimulant", "adrenaline": "Adrenaline Transfusion", "prosthetic_legs": "Prosthetic Legs", "aural_implant": "Aural Implant", "echo_vision": "Echo Vision", "packet_sniffer": "Packet Sniffer", "satellite_uplink": "Satellite Uplink", "map_hack": "Map Hack", "spider_sense": "Spider Sense", "conscription": "Conscription", "double_agent": "Double Agent", "wifi_virus": "WiFi Virus", "spectre_camo": "Spectre Camo", "bottomless_frags": "Bottomless Frags", "shock_rocks": "Shock Rocks", "personal_alarm": "Personal Alarm System", "surplus_satchel": "Surplus Satchels", "rematch": "Rematch", "massive_payload": "Massive Payload", "super_charger": "Super Charger", "fast_learner": "Fast Learner", "most_wanted": "Most Wanted List", "thin_ranks": "Thin the Ranks", "urban_renewal": "Urban Renewal", "outsource": "Outsource", "decisive_action": "Decisive Action", "pull_rank": "Pull Rank", "atlas_hmg": "Atlas Refurb", "ogre_shield": "Reserve Ogre", "stryder_smart": "Spare Stryder", "roll_dice": "Roll the Dice", "select_card": "Select a Burn Card", "stack_deck": "Stack the Deck", "amped_ar": "Amped Assault Rifle", "amped_smg": "Amped SMG", "amped_gl": "Amped Grenade Launcher", "amped_pistol": "Amped Pistol", "amped_lmg": "Amped LMG", "amped_revolver": "Amped Revolver", "amped_shotgun": "Amped Shotgun", "amped_smart": "Amped Smart Pistol", "amped_sniper": "Amped Double-Barrel Sniper", "amped_thunder": "Amped Triple Action Thunder", "amped_burst": "Amped Burst Pistol", "amped_ak": "Amped AK Rifle", "amped_hp_revolver": "Amped High-Powered Revolver", "amped_rpg": "Amped RPG-7", "amped_auto_gl": "Amped Auto Grenade Launcher", "amped_dmr": "Amped DMR", "amped_awall": "Amped A-Wall", "amped_shield": "Amped Shield", "amped_smoke": "Amped Smoke", "turbo_engine": "Turbo Engine"}

func _burn(id: String) -> bool:
	return burn_id == id or dice_id == id

func _stim_speed() -> bool:
	# Adrenaline = permanent stim SPEED only (regen stays stim_t).
	return stim_t > 0.0 or _burn("adrenaline")

func _legs_mult() -> float:
	return 1.1 if _burn("prosthetic_legs") else 1.0

func _burn_lethal_kind() -> String:
	if _burn("bottomless_frags"): return "frag"
	if _burn("shock_rocks"): return "arc"
	if _burn("personal_alarm"): return "mine"
	if _burn("surplus_satchel"): return "satchel"
	return ""

func _effective_tactical() -> int:
	# Tactical-replacement cards win over loadout/everyone picks.
	if _burn("amped_awall"): return 7
	if _burn("amped_smoke"): return 3
	if _burn("active_camo"): return 0
	if _burn("smuggled_stimulant"): return 1
	if _burn("aural_implant"): return 4
	if game and int(game.custom_settings.get("everyone_tactical", -1)) >= 0:
		return int(game.custom_settings.get("everyone_tactical", -1))
	return int(game.settings.get("loadout_tactical", 0)) if game else 0
var yaw := 0.0
var pitch := 0.0
var jumps := 0
var wallrun_t := 0.0
var wall_normal := Vector3.ZERO
var sliding := 0.0
var coyote := 0.0
var embarked := false
var cam: Camera3D
var viewmodel: Node3D
# Full-body shadow: chosen-skin pilot, shadows-only casting, so the
# shadow is a whole pilot (not just FP arms). FP viewmodel casts none.
const PilotRigid = preload("res://scripts/pilot_rigid.gd")
const SHADOW_PILOT_SCENES := [
	preload("res://assets/models/pilot_olive_animated.glb"),
	preload("res://assets/models/pilot_coat_animated.glb"),
	preload("res://assets/models/pilot_robot_animated.glb"),
	preload("res://assets/models/pilot_fur_animated.glb")]
const ENEMY_PILOT_SCENE := preload("res://assets/models/pilot_enemy_red_animated.glb")
var shadow_body: Node3D
var shadow_anim: AnimationPlayer
var shadow_anim_state := ""
var shadow_skin := -1
var muzzle: Marker3D
var game: Node
var hud: Node
var prev_jump := false
var prev_crouch := false  # slide/crouch button last frame (release-jump)
var slide_recent := 0.0   # grace after a slide ends (release-jump window)
var slide_cooldown := 0.0
var slide_boost_timer := 0.0  # time until next slideboost is available
var slide_input_consumed := false  # one grounded slide per press; release to re-arm
var slide_hop_armed := false  # jumped out of a slide: landing crouched re-slides
var ground_time := 0.0
var was_on_floor := false
var wall_side := 0.0
var wallrun_grace := 0.0   # keep attach briefly through gaps/corners
var was_wall_running := false
var wall_hang_t := 0.0  # Wall Hangs passive: seconds of hang remaining
var wall_hanging := false
var wall_hang_used := false  # informational; hang re-arms every wall-run
var wall_hang_stick_armed := false  # stick engaged since hang start: releasing it drops
var jump_buffer := 0.0     # buffered jump press (wall/ground responsiveness)
var prev_fire := false
var melee_cd := 0.0
var prev_melee := false
var cloak_t := 0.0
var tactical_cd := 0.0
var ordnance_cd := 0.0
var prev_tactical := false
var prev_ordnance := false
var prev_special := false
var prev_anti := false
var interact_hold := 0.0
var prompt_t := 0.0
var walljump_cd := 0.0
# Movement study 2026-12-18 (bryonato TF2 guide): wall coyote / crouch
# kick / wall bump / stick-flick tap-strafe / half-slide / feedback.
var wall_coyote := 0.0       # A2: jump window after leaving a wall
var wall_coyote_normal := Vector3.ZERO
var last_wall_normal := Vector3.ZERO
var crouch_kick_t := 0.0     # A2: crouch pressed on wall, jump to kick
var crouch_held_t := 0.0     # B5: held (not tapped) crouch = wall bump
var bump_cd := 0.0
var bump_suppress := false   # after a bump, don't re-attach while crouch held
var wall_approach := 0.0     # B7: viewmodel lean-in cue near a wall
var half_slide_t := 0.0      # A4: crouch pressed near landing
var flick_cd := 0.0          # A3: stick-flick redirect cooldown
var stick_hist: Array = []   # [[time, wish_dir], ...] for flick detect
var move_clock := 0.0
var land_dip := 0.0          # B7: landing camera dip (m)
var prev_vy := 0.0
var cam_base_y := 0.7
var cam_y_vel := 0.0  # critically-damped eye-height spring velocity
var capsule_col: CollisionShape3D
var capsule_shape: CapsuleShape3D
var capsule_h := 1.8
var wind_player: AudioStreamPlayer
# --- Round 3 movement ---
var slide_player: AudioStreamPlayer
var wall_player: AudioStreamPlayer
var crouch_buffer := 0.0
var grapple_buffer := 0.0
var jump_kick_t := 0.0  # jump-then-crouch crouch-kick pairing
var wall_detach_t := 0.0
var wall_dir_detach_t := 0.0
var last_touch_input := false
var crouch_toggle_state := false
var sprint_toggle_state := false
var prev_sprint_btn := false
var roll_t := 0.0
var fov_punch := 0.0
var booster_t := 0.0  # Booster Pack passive: boost FX/flag timer
var booster_cd := 0.0  # Booster Pack recharge (5s; landing does not re-arm early)
var grapple_los_t := 0.0
var grapple_age := 0.0
var net_events: Array = []
var haptic_last_ms := 0
var gyro_bias := Vector3.ZERO
var gyro_cal_t := 0.0
var gyro_cal_sum := Vector3.ZERO
var gyro_cal_n := 0
var prev_ads_gyro := false
var tech_prev := false
var is_wall_running_now := false
var is_slide_now := false
var reload_dur := 0.0
var reload_snd := 0
var reload_rounds := 0  # GL: grenades to insert one by one, drum rotates out
var reload_inserted := 0
var reload_start_ammo := 0
var gl_drum_pivot: Node3D  # roll-out pivot for the procedural GL drum
var gl_drum_spin_node: Node3D  # drum body; rotation.z indexes chambers
var gl_chamber_bases: Array = []  # brass base groups of loaded chambers
var gl_drum_spin := 0.0  # current drum index angle (radians, persists)
var gl_drum_spin_target := 0.0
var gl_spin_start := 0.0  # spin at reload start
var gl_spin_load0 := 0.0  # spin aligning first empty chamber to load port
var slide_pose := 0.0  # 0..1 blend into Titanfall slide weapon hold
var crouch_held := false  # slide/crouch button held: weapon cants (Logan)
var lmg_mag_node: Node3D  # procedural LMG box mag (hidden while carried in reload)
var lmg_belt_node: Node3D  # LMG belt (feed pulse per shot)
var axe_count := 2  # throwing axes (lethal), refilled on respawn/menu
var holding_throw := ""  # "axe"/"frag" while RB held, item in hand
var throw_prop: Node3D
var throw_arm: Node3D  # dynamic wrist->elbow->shoulder arm (viewmodel space)
var throw_arm_parts: Array = []
var throw_wrist_local := Vector3.ZERO
var throw_hold_t := 0.0
var throw_anim_t := 0.0
var throw_pose := 0.0  # 0..1 gun-lowered blend while holding lethal
var firing_arm: Node3D  # firing hand/arm (hidden while it throws)
var smart_active := false  # Smart Pistol replacing the secondary
var smart_prev_secondary := 3
var smart_locks := {}  # dummy -> lock progress 0..3 (pilots stack 3 locks; max 3 enemies)
# Deployable M2 Browning HMG (special ability alternative)
var hmg_root: Node3D
var hmg_yaw_node: Node3D
var hmg_pitch_node: Node3D
var hmg_hands: Node3D
var hmg_flash: MeshInstance3D
var hmg_flash_light: OmniLight3D
var hmg_ammo := 0
var hmg_cd := 0.0  # redeploy cooldown
var hmg_mounted := false
var hmg_deploy_yaw := 0.0
var hmg_fire_cd := 0.0
var hmg_kick := 0.0
var hmg_flash_t := 0.0
var switch_hold := 0.0
var hmg_mount_grace := 0.0
var hmg_switch_armed := true  # dismount hold only counts after switch released post-mount
var hmg_mount_age := 0.0  # time since mount (input grace)
var special_cd := 0.0  # legacy, always 0: specials are card-only, no cooldown
var hmg_ads := false
var hmg_lower_t := 0.0  # own-weapon lowering blend while mounting
# Ballistic shield special
var shield_active := false  # shield currently OUT (secondary equipped)
var shield_in_slot := false  # shield+pistol occupy the secondary slot
var shield_node: Node3D
var shield_arm: Node3D  # handle + holding arm, offset out in hip carry
var shield_pose := 0.0
const SHIELD_MAX_HP := 300.0
var shield_hp := SHIELD_MAX_HP
var shield_cracks: Array = []  # crack-line groups shown as HP falls
var shield_hit_t := 0.0  # impact shake/flash timer
var shield_throw_t := 0.0  # broken-shield throw-away animation
var shield_fire_t := 0.0  # dummy training-fire timer vs shield
var shield_ads_pose := 0.0  # 0 hip (shield off left) -> 1 ADS (viewport fills screen)
var hp := 100.0
const HEALTH_REGEN_DELAY := 5.0  # slower regen (Logan middle-TTK decision)
const HEALTH_REGEN_RATE := 18.0  # HP per second once regen starts
var time_since_damage := 999.0
var stim_t := 0.0
var grapple_anchor := Vector3.ZERO
var grapple_t := 0.0
var grapple_line: MeshInstance3D
var support_joints: Array = []  # wrist/cuff/elbow joint spheres
var rev_cyl_pivot: Node3D  # revolver cylinder swing-out pivot
var rev_cyl_spin: Node3D  # cylinder body; rotation.z indexes chambers
var rev_spin := 0.0
var rev_spin_target := 0.0
var rev_bases: Array = []  # brass bases of loaded chambers
var sg_pump_node: Node3D  # shotgun pump forend (slides on pump/reload)
var pump_t := 0.0  # pump-action timer after firing shotgun
var pump_snd_t := -1.0
var bolt_node: Node3D  # cycling bolt/charging handle
var bolt_home := Vector3.ZERO
var hammer_node: Node3D  # revolver/shotgun hammer pivot
var thunder_breech: Node3D  # Triple Action Thunder swing-down barrel pivot
var ds_breech: Node3D  # double-barrel sniper break-action barrel pivot
var rpg_warhead_node: Node3D  # loaded RPG warhead (hidden when tube is empty/reloading)
var burst_left := 0  # burst pistol rounds remaining in this burst
var action_t := 0.0  # moving-parts cycle timer per shot
var action_dur := 0.2
var mag_prop: Node3D
var support_arm: Node3D  # support hand node (origin at hand)
var support_forearm: Array = []  # dynamic limb meshes wrist->elbow
var support_elbow := Vector3.ZERO
var support_wrist_off := Vector3.ZERO
var gun_shader: ShaderMaterial
var prev_yaw := 0.0
var prev_pitch := 0.0
# Aim assist (mobile/controller style): slowdown near target and
# rotational pull while strafing/looking. No bullet magnetism:
# shots hit only where aimed. Strength: Off/Low/Normal/High.
var aim_slowdown := 1.0  # current look-sensitivity multiplier
var aim_target: Node3D = null
var aim_target_angle := 999.0
var sway := Vector2.ZERO
var idle_t := 0.0
# Firing animation: spring recoil (position + muzzle-rise rotation),
# muzzle flash, shell casings, recoverable camera kick.
var recoil_pos := Vector3.ZERO
var recoil_vel := Vector3.ZERO
var recoil_rot := Vector3.ZERO
var recoil_rot_vel := Vector3.ZERO
var cam_kick := 0.0
var cam_kick_vel := 0.0
var flash: Node3D
var flash_light: OmniLight3D
var flash_t := 0.0
var casings: Array = []  # {node, vel, spin, life}
var casing_mesh: BoxMesh
# Per-weapon recoil feel: back/up impulse, muzzle rise, roll jitter,
# spring stiffness (recovery speed), camera kick, flash size.
const RECOIL := [
	{"back": 0.085, "up": 0.026, "rise": 0.125, "roll": 0.030, "stiff": 115.0, "cam": 0.016, "flash": 0.18},  # AR
	{"back": 0.052, "up": 0.016, "rise": 0.075, "roll": 0.038, "stiff": 155.0, "cam": 0.010, "flash": 0.13},  # SMG
	{"back": 0.200, "up": 0.065, "rise": 0.320, "roll": 0.045, "stiff": 55.0, "cam": 0.050, "flash": 0.34},   # GL
	{"back": 0.110, "up": 0.045, "rise": 0.240, "roll": 0.018, "stiff": 100.0, "cam": 0.024, "flash": 0.16},  # pistol
	{"back": 0.068, "up": 0.022, "rise": 0.095, "roll": 0.028, "stiff": 110.0, "cam": 0.014, "flash": 0.19},  # LMG
	{"back": 0.125, "up": 0.055, "rise": 0.300, "roll": 0.020, "stiff": 85.0, "cam": 0.030, "flash": 0.20},   # revolver
	{"back": 0.185, "up": 0.072, "rise": 0.380, "roll": 0.030, "stiff": 62.0, "cam": 0.044, "flash": 0.30},   # shotgun
	{"back": 0.070, "up": 0.028, "rise": 0.150, "roll": 0.014, "stiff": 120.0, "cam": 0.014, "flash": 0.13},  # smart pistol
	{"back": 0.240, "up": 0.090, "rise": 0.460, "roll": 0.035, "stiff": 48.0, "cam": 0.060, "flash": 0.38},  # double-barrel sniper
	{"back": 0.260, "up": 0.110, "rise": 0.560, "roll": 0.040, "stiff": 44.0, "cam": 0.070, "flash": 0.42},  # Triple Action Thunder .50 BMG pistol
	{"back": 0.085, "up": 0.032, "rise": 0.170, "roll": 0.022, "stiff": 115.0, "cam": 0.016, "flash": 0.15},  # burst pistol
	{"back": 0.120, "up": 0.040, "rise": 0.190, "roll": 0.036, "stiff": 95.0, "cam": 0.026, "flash": 0.22},  # AK rifle
	{"back": 0.210, "up": 0.095, "rise": 0.520, "roll": 0.032, "stiff": 52.0, "cam": 0.058, "flash": 0.36},  # high-powered revolver
	{"back": 0.220, "up": 0.080, "rise": 0.420, "roll": 0.035, "stiff": 50.0, "cam": 0.060, "flash": 0.40},  # RPG-7
	{"back": 0.140, "up": 0.055, "rise": 0.280, "roll": 0.040, "stiff": 75.0, "cam": 0.038, "flash": 0.30},  # auto GL
	{"back": 0.135, "up": 0.048, "rise": 0.260, "roll": 0.022, "stiff": 88.0, "cam": 0.032, "flash": 0.24},  # DMR
]

# Passives (loadout): 0 Slide Boosters, 1 Jump Boosters, 2 Wall Hangs,
# 3 Booster Pack (double jump becomes a forward boost)
func _kit2() -> int:
	return clampi(int(game.settings.get("loadout_passive2", 0)), 0, 3) if game else 0
func _weapon_mod() -> int:
	return clampi(int(game.settings.get("mod_%d" % cur, 0)), 0, 5) if game else 0
# Weapon mods (loadout MOD slot): 1 Gunrunner, 2 Gun Ready,
# 3 Speedloader, 4 Tactikill, 5 Threat Scope.
func _mod_is(m: int) -> bool:
	return _weapon_mod() == m
func _passive() -> int:
	return clampi(int(game.settings.get("loadout_passive", 0)), 0, 3) if game else 0

# A1: clamp horizontal speed only at the sanity ceiling.
func _s(key: String, def):
	return game.settings.get(key, def) if game else def

func _forgive() -> float:
	return clampf(float(_s("timing_forgiveness", 1.0)), 0.5, 1.5)

func _buffer_window() -> float:
	return (0.16 if last_touch_input else 0.13) * _forgive()

func _haptic(ms: int, amp: float) -> void:
	if not bool(_s("haptics_on", true)):
		return
	var now := Time.get_ticks_msec()
	if now - haptic_last_ms < 60:
		return
	haptic_last_ms = now
	var strength := clampf(float(_s("haptics_strength", 1.0)), 0.0, 1.5)
	if strength <= 0.01:
		return
	Input.vibrate_handheld(ms, clampf(amp * strength, 0.0, 1.0))
	var pads := Input.get_connected_joypads()
	if not pads.is_empty():
		Input.start_joy_vibration(pads[0], clampf(amp * 0.6 * strength, 0.0, 1.0),
			clampf(amp * strength, 0.0, 1.0), float(ms) / 1000.0)

func _net_event(ev: String) -> void:
	net_events.append(ev)

func move_state_flags() -> int:
	var f := 0
	if sliding > 0.0: f |= 1
	if is_wall_running_now: f |= 2
	if crouch_held: f |= 8
	if grapple_t > 0.0: f |= 16
	if roll_t > 0.0: f |= 32
	if not is_on_floor(): f |= 64
	if booster_t > 0.0: f |= 128
	if cloak_t > 0.0: f |= 256
	if phase_t > 0.0: f |= 512
	return f

func teleport_to(pos: Vector3) -> void:
	global_position = pos
	velocity = Vector3.ZERO
	cam_y_vel = 0.0
	crouch_buffer = 0.0
	grapple_buffer = 0.0
	jump_buffer = 0.0
	if has_method("reset_physics_interpolation"):
		call("reset_physics_interpolation")

# Slight speed boost when jumping off a wall (Logan): +10% horizontal
# exit speed, gain capped at +1.0 m/s and tapering above 14 m/s
# (diminishing gain only, no speed limit). Vertical unchanged,
# so it adds no climb height. Crouch kick passes a smaller fraction
# since its kick is already the biggest.
func _wall_jump_boost(frac: float) -> void:
	var hv := Vector3(velocity.x, 0, velocity.z)
	var speed := hv.length()
	if speed < 0.1:
		return
	var taper := clampf(1.0 - (maxf(speed, 14.0) - 14.0) / 12.0, 0.2, 1.0)
	var gain := minf(speed * frac, 1.0) * taper
	var target := speed + gain
	velocity.x = hv.normalized().x * target
	velocity.z = hv.normalized().z * target

# A6: blend a wall-jump exit direction toward camera forward (35%),
# preserving speed magnitude. Geometry only if looking into the wall.
func _look_blend_exit() -> void:
	var hv := Vector3(velocity.x, 0, velocity.z)
	if hv.length() < 0.1:
		return
	var fwd := -transform.basis.z
	fwd.y = 0.0
	if fwd.length() < 0.01:
		return
	fwd = fwd.normalized()
	if fwd.dot(wall_normal) < -0.2:
		return
	var dir := hv.normalized().lerp(fwd, 0.35).normalized()
	var spd := hv.length()
	velocity.x = dir.x * spd
	velocity.z = dir.z * spd

# C1: explosion boosting. Radial impulse from own blasts (frag/GL/RPG/
# Auto GL via grenade.gd); self-damage unchanged. Vertical capped,
# reduced in multiplayer.
# power > 1 only for the RPG-7 (Logan: boost a lot): ~2x impulse,
# vertical cap raised to 18. Other explosives stay at power 1.
func apply_explosion_boost(blast_pos: Vector3, radius: float, power := 1.0) -> void:
	if embarked or hmg_mounted:
		return
	var to := (global_position + Vector3(0, 0.2, 0)) - blast_pos
	var dist := to.length()
	if dist >= radius:
		return
	var dir := to.normalized() if dist > 0.05 else Vector3.UP
	var mag := lerpf(13.0, 4.0, dist / radius) * power
	if game and bool(game.get("mp_active")):
		mag *= 0.6
	var impulse := dir * mag
	impulse.y = minf(impulse.y, minf(10.0 * power, 18.0))
	velocity += impulse
	sliding = 0.0
	jumps = mini(jumps, 1)  # double jump available after the boost
	coyote = 0.0
	fov_punch = 3.0 * power
	_net_event("explosion_boost")
	_haptic(40, 0.9)

# B4: headroom check before standing back up (rays above the head).
func _can_stand() -> bool:
	var space := get_world_3d().direct_space_state
	for off in [Vector3.ZERO, Vector3(0.25, 0, 0), Vector3(-0.25, 0, 0),
			Vector3(0, 0, 0.25), Vector3(0, 0, -0.25)]:
		var from: Vector3 = global_position + (off as Vector3) + Vector3(0, 0.2, 0)
		var q := PhysicsRayQueryParameters3D.create(from, from + Vector3(0, 0.78, 0))
		q.exclude = [get_rid()]
		if not space.intersect_ray(q).is_empty():
			return false
	return true

# B7: procedural looped wind noise (no asset needed), volume by speed.
func _build_wind() -> void:
	var rate := 22050
	var frames := rate * 2
	var data := PackedByteArray()
	data.resize(frames * 2)
	var lp := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	for i in frames:
		# One-pole lowpass on white noise = soft wind rumble; fade the
		# loop seam by crossfading the tail into the head values.
		lp = lp * 0.92 + rng.randf_range(-1.0, 1.0) * 0.08
		var v := clampf(lp * 3.2, -1.0, 1.0)
		var iv := int(v * 32767.0)
		data[i * 2] = iv & 0xFF
		data[i * 2 + 1] = (iv >> 8) & 0xFF
	for i in 2000:
		var k := float(i) / 2000.0
		var tail := frames - 2000 + i
		var tv := (data[tail * 2] | (data[tail * 2 + 1] << 8))
		if tv >= 32768: tv -= 65536
		var hv2 := (data[i * 2] | (data[i * 2 + 1] << 8))
		if hv2 >= 32768: hv2 -= 65536
		var bv := int(lerpf(float(tv), float(hv2), k))
		data[tail * 2] = bv & 0xFF
		data[tail * 2 + 1] = (bv >> 8) & 0xFF
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.data = data
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = frames
	wind_player = AudioStreamPlayer.new()
	wind_player.stream = stream
	wind_player.volume_db = -60.0
	add_child(wind_player)
	wind_player.play()
	for kind in ["slide", "wall"]:
		var lp2 := AudioStreamPlayer.new()
		lp2.stream = stream
		lp2.volume_db = -60.0
		add_child(lp2)
		lp2.play()
		if kind == "slide":
			slide_player = lp2
		else:
			wall_player = lp2

func base_fov() -> float:
	return float(game.settings["fov"]) if game else BASE_FOV

func invert_sign() -> float:
	return -1.0 if game and bool(game.settings["invert_y"]) else 1.0

# --- Aim assist ---
# Strength multiplier by setting (Off / Low / Normal / High).
# Normal (1.0) is moderate: noticeable slowdown, rotational
# pull and a small ADS snap, but not sticky. No bullet magnetism.
func _aim_strength() -> float:
	if game == null:
		return 0.0
	if not bool(game.settings.get("aim_assist_on", true)):
		return 0.0
	return [0.0, 0.45, 0.85, 1.35][clampi(int(game.settings.get("aim_assist", 2)), 0, 3)]  # Expert/Standard/Beginner tiers

func _aim_point(d: Node3D) -> Vector3:
	return d.global_position + Vector3(0, 0.15, 0)

# Line of sight from camera to a point (walls block assist).
# The ray ends inside the dummy capsule, so hitting the dummy
# itself counts as clear.
func _aim_los(point: Vector3, target: Node = null) -> bool:
	var from := cam.global_position
	if game:
		for z in game.smoke_zones:
			var ab := point - from
			var tt := clampf((z["pos"] - from).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
			if from.lerp(point, tt).distance_to(z["pos"]) < float(z["radius"]):
				return false  # smoke breaks the lock, like enemy LOS
	var query := PhysicsRayQueryParameters3D.create(from, point)
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return true
	# Clear only if the first thing hit IS the target. (Previously any
	# dummy counted, so locks formed on targets hidden behind walls
	# or other bodies -- "locking onto nothing".)
	return target != null and hit.collider == target

# Dummies inside a cone around dir, nearest-to-crosshair first,
# first one with clear line of sight wins. (Previously only the
# single nearest dummy was LOS-checked, so one blocked dummy
# cancelled assist even with a visible dummy beside it.)
# The cone grows by the dummy's angular radius so close targets
# are not harder to assist on than far ones.
func _assist_candidates(from: Vector3, dir: Vector3, cone: float, max_dist: float) -> Array:
	var cands: Array = []
	for d in get_tree().get_nodes_in_group("dummy"):
		var dn := d as Node3D
		var to := _aim_point(dn) - from
		var dist := to.length()
		if dist < 1.0 or dist > max_dist:
			continue
		var ang := dir.angle_to(to / dist)
		var reach := cone + atan(0.5 / dist)
		if ang < reach:
			cands.append({"node": dn, "ang": ang, "reach": reach})
	cands.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["ang"] < b["ang"])
	return cands

var _prev_ads_assist := false

# Pick the dummy nearest the crosshair inside the assist cone and
# compute the slowdown multiplier. Moderate in ADS; hip
# assist is much weaker (Logan: reduce hip significantly).
func _update_aim_assist() -> void:
	aim_target = null
	aim_target_angle = 999.0
	aim_slowdown = 1.0
	var strength := _aim_strength()
	var ads_now := ads
	var ads_just_pressed := ads_now and not _prev_ads_assist
	_prev_ads_assist = ads_now
	if strength <= 0.0 or cam == null:
		return
	var class_radius: float = {1:0.72,0:0.85,11:0.85,4:0.8,6:0.65,8:1.25,15:1.2,12:1.1}.get(cur,1.0)
	var cone := deg_to_rad(9.5 if ads else 3.5) * (0.65 + 0.35 * strength) * class_radius
	var fwd := -cam.global_transform.basis.z
	for c in _assist_candidates(cam.global_position, fwd, cone, 90.0):
		var dn: Node3D = c["node"]
		if not _aim_los(_aim_point(dn), dn):
			continue
		aim_target = dn
		aim_target_angle = c["ang"]
		# Slowdown: sensitivity eases down as the crosshair nears
		# the target. Normal ADS at center = ~45% sensitivity.
		var t := 1.0 - float(c["ang"]) / float(c["reach"])
		var max_slow := clampf((0.55 if ads else 0.18) * strength, 0.0, 0.75)
		aim_slowdown = 1.0 - max_slow * pow(t, 1.25)
		break
	# ADS snap: engaging ADS near a target pulls the view partway
	# onto it (mobile-FPS style), capped so it never yanks.
	if ads_just_pressed and aim_target != null:
		var dir := (_aim_point(aim_target) - cam.global_position).normalized()
		var dyaw := wrapf(atan2(-dir.x, -dir.z) - yaw, -PI, PI)
		var dpitch := asin(clampf(dir.y, -1.0, 1.0)) - pitch
		var snap := clampf(0.3 * strength, 0.0, 0.55)
		yaw += clampf(dyaw * snap, -0.06, 0.06)
		pitch = clamp(pitch + clampf(dpitch * snap, -0.04, 0.04), -1.45, 1.45)

# Rotational assist: while strafing/moving, actively looking, or
# holding ADS, gently rotate the view toward the target center.
# Fighting it with look input in the opposite direction cancels it.
func _apply_rotational_assist(delta: float, look_input: Vector2, moving: bool) -> void:
	if not is_on_floor() or is_wall_running_now:
		return  # rotational assist off airborne/fast wall-run (research decision)
	if aim_target == null or not is_instance_valid(aim_target):
		return
	var idle_ads := ads and not moving and look_input.length() < 0.05
	if not moving and look_input.length() < 0.05 and not ads:
		return
	var strength := _aim_strength()
	var dir := (_aim_point(aim_target) - cam.global_position).normalized()
	var want_yaw := atan2(-dir.x, -dir.z)
	var want_pitch := asin(clampf(dir.y, -1.0, 1.0))
	var dyaw := wrapf(want_yaw - yaw, -PI, PI)
	var dpitch := want_pitch - pitch
	# Don't pull against a deliberate look away from the target.
	# (Look right = +look_input.x and yaw decreases, so looking
	# toward the target makes these products negative.)
	if look_input.x * dyaw > 0.06 or look_input.y * dpitch > 0.06:
		return
	var rate := 0.5 if idle_ads else 1.0
	var frac := (4.0 if ads else 1.2) * strength * rate  # fraction of gap / sec
	var cap := (0.50 if ads else 0.12) * strength * rate  # rad/sec ceiling
	yaw += clampf(dyaw * frac * delta, -cap * delta, cap * delta)
	pitch = clamp(pitch + clampf(dpitch * frac * delta, -cap * delta, cap * delta), -1.45, 1.45)


func _ready() -> void:
	add_to_group("player")
	game = get_tree().get_first_node_in_group("game")
	base_weapons = weapons.duplicate(true)
	for w in weapons:
		ammo.append(_mag_cap(ammo.size()))
		reserve.append(w["reserve"])
	var col := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.35
	shape.height = 1.8
	col.shape = shape
	add_child(col)
	capsule_col = col
	capsule_shape = shape
	floor_snap_length = 0.4  # A5: crests/stairs don't un-ground strings
	floor_max_angle = deg_to_rad(50.0)
	_build_wind()
	cam = Camera3D.new()
	cam.position = Vector3(0, 0.7, 0)
	cam.fov = 82.0
	add_child(cam)
	cam.current = true
	loadout = _settings_loadout()
	cur = loadout[0]
	_build_shadow_body()
	_build_viewmodel()
	# Mouse capture happens when Play is pressed (main menu first)

# Side-chat weapon models (GLB, forward +Z in file -> rotate Y 180 so the
# muzzle points down camera -Z; origin at receiver, real-world meters).
const WEAPON_MODELS := [
	"res://assets/models/weapon_assault_rifle.glb",
	"res://assets/models/weapon_smg.glb",
	"res://assets/models/weapon_grenade_launcher.glb",
	"res://assets/models/weapon_pistol.glb",
	"",  # LMG: procedural low-poly model (see _build_lmg)
	"",  # Revolver: procedural (see _build_revolver)
	"",  # Shotgun: procedural Winchester-style (see _build_shotgun)
	"",  # Smart Pistol: procedural (see _build_smart_pistol)
	"",  # Double-Barrel Sniper: procedural (see _build_double_sniper)
	"",  # Triple Action Thunder: procedural (see _build_thunder)
	"",  # Burst Pistol: procedural (see _build_burst_pistol)
	"",  # AK Rifle: procedural (see _build_ak)
	"",  # High-Powered Revolver: procedural (see _build_big_revolver)
	"",  # RPG-7: procedural
	"",  # Auto Grenade Launcher: procedural
	"",  # DMR: procedural
]
# Per-weapon hip / ADS offsets. Gun models are real-world meters with the
# origin at the receiver; at scale ~0.72 and z ~-0.62 they sit in the
# lower-right quadrant like a standard FPS instead of filling the screen.
# ADS y = -(sight-line height in model space * scale) so the sight sits
# exactly on the crosshair.
# Scaled up ~35% per Logan (models read too small); hip pushed right/down
# and ADS pushed forward so the bigger gun does not fill the screen.
const VM_SCALE := [1.15, 1.18, 1.65, 1.25, 1.0, 1.28, 1.12, 1.25, 1.05, 1.18, 1.25, 1.08, 1.18, 1.0, 1.1, 1.05]  # GL bulked up (Softball-like)
const VM_HIP := [Vector3(0.30, -0.27, -0.52), Vector3(0.29, -0.26, -0.48), Vector3(0.36, -0.36, -0.56), Vector3(0.26, -0.24, -0.44), Vector3(0.26, -0.25, -0.62), Vector3(0.24, -0.225, -0.48), Vector3(0.32, -0.29, -0.56), Vector3(0.26, -0.24, -0.44), Vector3(0.27, -0.25, -0.72), Vector3(0.28, -0.25, -0.52), Vector3(0.26, -0.24, -0.46), Vector3(0.29, -0.26, -0.56), Vector3(0.26, -0.25, -0.52), Vector3(0.30, -0.28, -0.62), Vector3(0.31, -0.29, -0.58), Vector3(0.28, -0.26, -0.58)]
# ADS y = -(red-dot height in model space * scale): dot on crosshair,
# receiver/rear block below the sight line, open frame around the dot.
const VM_ADS := [Vector3(0.0, -0.118, -0.52), Vector3(0.0, -0.116, -0.50), Vector3(0.0, -0.195, -0.66), Vector3(0.0, -0.100, -0.46), Vector3(0.0, -0.115, -0.56), Vector3(0.0, -0.097, -0.49), Vector3(0.0, -0.106, -0.54), Vector3(0.0, -0.100, -0.46), Vector3(0.0, -0.130, -0.55), Vector3(0.0, -0.080, -0.56), Vector3(0.0, -0.100, -0.48), Vector3(0.0, -0.110, -0.54), Vector3(0.0, -0.108, -0.52), Vector3(0.0, -0.100, -0.54), Vector3(0.0, -0.110, -0.56), Vector3(0.0, -0.108, -0.56)]
# Red-dot sight anchor in gun-local space (x, dot height, z forward).
# Dot height = receiver-top height + mount + window half-height, so the
# sight sits ON the rail/receiver with a physical mount (see _build_sight).
# VM_ADS.y = -(SIGHT_POS.y * VM_SCALE) exactly: dot on the crosshair.
# Low-profile: dot sits just above the rail (small window, short mount).
const SIGHT_POS := [Vector3(0, 0.103, 0.02), Vector3(0, 0.098, 0.0), Vector3(0, 0.118, 0.03), Vector3(0, 0.080, -0.02), Vector3(0, 0.115, 0.0), Vector3(0, 0.076, -0.005), Vector3(0, 0.095, 0.02), Vector3(0, 0.080, -0.02), Vector3(0, 0.124, 0.0), Vector3(0, 0.078, -0.01), Vector3(0, 0.080, -0.01), Vector3(0, 0.102, 0.0), Vector3(0, 0.092, 0.0), Vector3(0, 0.100, 0.0), Vector3(0, 0.100, 0.0), Vector3(0, 0.103, 0.0)]
# Receiver/rail top height the sight mount stands on (gun-local meters).
const RAIL_TOP := [0.071, 0.072, 0.096, 0.058, 0.082, 0.048, 0.068, 0.058, 0.085, 0.060, 0.058, 0.065, 0.068, 0.070, 0.072, 0.070]
# Magazine pivot (center of the model's magazine) + shader hide region
# for the model's built-in magazine, from the model build dimensions.
const MAG_PIVOT := [Vector3(0, -0.140, 0.050), Vector3(0, -0.130, 0.065), Vector3(0, -0.010, 0.095), Vector3(0, -0.110, -0.075), Vector3(0, -0.165, 0.030), Vector3(0, 0.002, 0.0), Vector3(0, -0.055, 0.06), Vector3(0, -0.110, -0.075), Vector3(0, -0.150, 0.06), Vector3(0, 0.0, 0.0), Vector3(0, -0.120, -0.07), Vector3(0, -0.120, 0.06), Vector3(0, 0.004, 0.0), Vector3(0, 0.03, 0.68), Vector3(0, -0.150, 0.02), Vector3(0, -0.135, 0.04)]
const MAG_HIDE_MIN := [Vector3(-0.030, -0.230, 0.000), Vector3(-0.028, -0.210, 0.020), Vector3.ZERO, Vector3(-0.030, -0.175, -0.125), Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
const MAG_HIDE_MAX := [Vector3(0.030, -0.070, 0.125), Vector3(0.028, -0.070, 0.115), Vector3.ZERO, Vector3(0.030, -0.140, -0.045), Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
const VM_MUZZLE_Z := [-0.48, -0.30, -0.36, -0.16, -0.52, -0.27, -0.58, -0.20, -0.78, -0.64, -0.24, -0.60, -0.40, -0.55, -0.52, -0.66]
# Slide weapon hold, Titanfall 2 style (Logan's reference video):
# legs-first slide, weapon canted diagonally across the lower-center
# of the screen, muzzle still forward at the crosshair. Pushed well
# CLOSE to the camera (Logan: canted gun should look closer, same cant
# amount) but kept lower-center/right so it sits in the lower third
# instead of obstructing the whole screen. Hip framing unchanged.
const VM_SLIDE := [Vector3(0.16, -0.20, -0.53), Vector3(0.15, -0.19, -0.50), Vector3(0.22, -0.28, -0.60), Vector3(0.14, -0.18, -0.46), Vector3(0.18, -0.22, -0.61), Vector3(0.14, -0.17, -0.48), Vector3(0.17, -0.21, -0.55), Vector3(0.14, -0.18, -0.46), Vector3(0.18, -0.22, -0.60), Vector3(0.14, -0.18, -0.48), Vector3(0.14, -0.18, -0.48), Vector3(0.16, -0.20, -0.54), Vector3(0.15, -0.19, -0.52), Vector3(0.18, -0.20, -0.56), Vector3(0.18, -0.22, -0.56), Vector3(0.16, -0.20, -0.56)]
# Slide hold rotation (pitch up, yaw inward, cant roll) in radians.
# Strong cant like TF2 (top of gun rolled over, magazine angled out),
# cant direction the flipped one Logan approved (muzzle up-right);
# pitch/yaw keep the muzzle converged on the crosshair.
const VM_SLIDE_ROT := Vector3(0.16, 0.24, -0.85)
# Hands/arms are built procedurally per weapon as children of the gun
# model, in gun-local space (file space: +Z = muzzle, so the shooter's
# right side is local -X after the Y-180 rotation). The old fp_arms GLB
# was one fixed pose that could not grip four different guns: hands
# floated/clipped and its shoulder mass filled the bottom-right.
# FPS holding basics (per viewmodel guides): firing hand wrapped around
# the pistol grip, index finger toward the trigger; support hand under
# the handguard with fingers wrapping up the far side (pistol: support
# hand wrapped around/under the firing hand); forearms enter from the
# bottom corners, elbows down and out of frame. Because the arms are
# children of the gun, hands stay glued to grip/handguard through hip,
# ADS, recoil, bob, sway and reload motion.
# Grip / support-hand anchor points in gun-local meters.
const GRIP_POS := [Vector3(0, -0.105, -0.065), Vector3(0, -0.095, -0.04), Vector3(0, -0.085, -0.03), Vector3(0, -0.095, -0.075), Vector3(0, -0.100, -0.085), Vector3(0, -0.088, -0.072), Vector3(0, -0.090, -0.070), Vector3(0, -0.095, -0.075), Vector3(0, -0.100, -0.10), Vector3(0, -0.105, -0.125), Vector3(0, -0.095, -0.07), Vector3(0, -0.100, -0.095), Vector3(0, -0.105, -0.085), Vector3(0, -0.110, -0.02), Vector3(0, -0.105, -0.08), Vector3(0, -0.100, -0.09)]
const SUPPORT_POS := [Vector3(0, -0.035, 0.21), Vector3(0, -0.03, 0.145), Vector3(0, -0.055, 0.17), Vector3(0, -0.115, -0.07), Vector3(0, -0.045, 0.24), Vector3(0, -0.102, -0.062), Vector3(0, -0.045, 0.20), Vector3(0, -0.115, -0.07), Vector3(0, -0.055, 0.24), Vector3(0, -0.125, -0.125), Vector3(0, -0.070, 0.15), Vector3(0, -0.035, 0.22), Vector3(0, -0.115, -0.075), Vector3(0, -0.075, 0.22), Vector3(0, -0.105, 0.28), Vector3(0, -0.040, 0.26)]
var arms: Node3D
var gun_model: Node3D
var gun_base_pos := Vector3.ZERO
var bob_t := 0.0

func _vm_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.9
	return m

func _vm_box(parent: Node3D, size: Vector3, pos: Vector3, rot: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	b.material = mat
	mi.mesh = b
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)

# Tapered limb segment between two points (forearm / upper arm).
func _vm_limb(parent: Node3D, a: Vector3, b: Vector3, r0: float, r1: float, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = r1
	cyl.bottom_radius = r0
	cyl.height = a.distance_to(b)
	# Mercenary armour is angular plate, not round tubes (Logan)
	var merc: bool = game != null and int(game.settings.get("loadout_pilot", 0)) == 3
	cyl.radial_segments = 6 if merc else 14
	cyl.material = mat
	mi.mesh = cyl
	mi.position = (a + b) * 0.5
	var dir := (b - a).normalized()
	var up := Vector3.UP
	if absf(dir.dot(up)) > 0.98:
		up = Vector3.RIGHT
	mi.transform.basis = Basis.looking_at(dir, up) * Basis(Vector3.RIGHT, PI * 0.5)
	# Elliptical cross-section: arms are wider than they are thick,
	# not round tubes -- flattened, tapered, subtle muscle shape.
	mi.scale = Vector3(1.18, 1.0, 0.82) if merc else Vector3(1.10, 1.0, 0.76)
	parent.add_child(mi)

# Joint sphere capping a limb junction (wrist/cuff/elbow) so arm
# segments connect seamlessly instead of showing disconnected ends.
func _vm_joint(parent: Node3D, pos: Vector3, radius: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	if game != null and int(game.settings.get("loadout_pilot", 0)) == 3:
		var bm := BoxMesh.new()
		bm.size = Vector3(radius * 1.7, radius * 2.0, radius * 1.55)
		bm.material = mat
		mi.mesh = bm
		mi.position = pos
		mi.rotation = Vector3(0.3, 0.4, 0.2)
		parent.add_child(mi)
		return mi
	var sm := SphereMesh.new()
	sm.radius = radius * 0.92
	sm.height = radius * 1.84
	sm.radial_segments = 12
	sm.rings = 8
	sm.material = mat
	mi.mesh = sm
	mi.position = pos
	mi.scale = Vector3(0.82, 1.18, 0.92)  # ellipsoid, not a balloon sphere
	parent.add_child(mi)
	return mi

# Rounded ellipsoid part (scaled sphere) for organic/rounded models.
func _vm_ball(parent: Node3D, radius: float, pos: Vector3, scl: Vector3, rot: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	sm.radial_segments = 20
	sm.rings = 12
	sm.material = mat
	mi.mesh = sm
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	parent.add_child(mi)

# Torus ring (axis = gun-forward Z after rotation) for rounded rims/guards.
func _vm_ring(parent: Node3D, inner_r: float, outer_r: float, pos: Vector3, rot: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = inner_r
	tm.outer_radius = outer_r
	tm.rings = 24
	tm.ring_segments = 10
	tm.material = mat
	mi.mesh = tm
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)

# A gripping hand at `pos`: palm on the shooter's-right side of the grip
# (local -X), four fingers wrapping across the front (+Z) of the grip
# with fingertips curling to the far side, thumb up the far side, index
# finger extended toward the trigger when `trigger` is set.
func _vm_grip_hand(parent: Node3D, pos: Vector3, rake: float, trigger: bool,
		glove: Material, skin: Material) -> void:
	var hand := Node3D.new()
	hand.position = pos
	hand.rotation.x = rake
	parent.add_child(hand)
	# Palm/back of hand against the right side of the grip
	_vm_box(hand, Vector3(0.048, 0.115, 0.068), Vector3(-0.036, 0, -0.005),
		Vector3(0, 0, 0.1), glove)
	# Fingers wrapping the front of the grip, stacked top to bottom
	for i in 4:
		var y := 0.040 - i * 0.026
		if trigger and i == 0:
			# Index finger reaching forward/up to the trigger
			_vm_box(hand, Vector3(0.021, 0.021, 0.062), Vector3(-0.020, y + 0.012, 0.040),
				Vector3(-0.35, 0, 0), skin)
			continue
		# Finger segment across the front face
		_vm_box(hand, Vector3(0.072, 0.023, 0.026), Vector3(0.0, y, 0.032),
			Vector3(0, 0, 0), skin)
		# Fingertip curling around the far (left) side
		_vm_box(hand, Vector3(0.024, 0.022, 0.048), Vector3(0.038, y, 0.008),
			Vector3(0, 0, 0), skin)
	# Thumb up the far side, angled forward
	_vm_box(hand, Vector3(0.023, 0.026, 0.072), Vector3(0.037, 0.046, 0.012),
		Vector3(-0.5, 0, 0), skin)

# Support hand under a handguard: palm underneath, fingers wrapping up
# the far side with fingertips over the top edge, thumb along near side.
func _vm_support_hand(parent: Node3D, pos: Vector3, width: float,
		glove: Material, skin: Material) -> void:
	var hand := Node3D.new()
	hand.position = pos
	parent.add_child(hand)
	# Palm cupped under the handguard
	_vm_box(hand, Vector3(width + 0.060, 0.048, 0.105), Vector3(0, -0.020, 0),
		Vector3(0, 0, 0.06), glove)
	# Four fingers up the far side (local +X), fingertips over the top
	for i in 4:
		var z := 0.040 - i * 0.027
		_vm_box(hand, Vector3(0.027, 0.088, 0.024), Vector3(width * 0.5 + 0.012, 0.032, z),
			Vector3(0, 0, -0.12), skin)
		_vm_box(hand, Vector3(0.065, 0.022, 0.023), Vector3(width * 0.5 - 0.018, 0.076, z),
			Vector3(0, 0, 0.25), skin)
	# Thumb along the near side pointing forward
	_vm_box(hand, Vector3(0.023, 0.024, 0.082), Vector3(-width * 0.5 - 0.008, 0.020, 0.01),
		Vector3(0.1, 0, 0), skin)

# First-person arm materials match the chosen pilot skin:
# 0 Frontier (olive/orange), 1 Freelancer (yellow coat),
# 2 Robo (dark-green metal, pale fingers), 3 Mercenary (dark
# grey + orange, fur-grey cuff). Returns [glove, skin, sleeve, cuff].
func _arm_mats() -> Array:
	var skin_i := clampi(int(game.settings.get("loadout_pilot", 0)), 0, 3) if game else 0
	var palettes := [
		[Color(0.25, 0.26, 0.22), Color(0.76, 0.57, 0.42), Color(0.42, 0.45, 0.29), Color(0.88, 0.48, 0.17)],
		[Color(0.20, 0.18, 0.16), Color(0.76, 0.57, 0.42), Color(0.85, 0.58, 0.13), Color(0.30, 0.24, 0.16)],
		[Color(0.16, 0.22, 0.18), Color(0.62, 0.66, 0.62), Color(0.24, 0.36, 0.26), Color(0.55, 0.85, 0.55)],
		[Color(0.18, 0.18, 0.19), Color(0.72, 0.54, 0.40), Color(0.29, 0.30, 0.28), Color(0.45, 0.44, 0.42)]]
	var pal: Array = palettes[skin_i]
	return [_vm_mat(pal[0]), _vm_mat(pal[1]), _vm_mat(pal[2]), _vm_mat(pal[3])]

func _build_arms() -> void:
	arms = Node3D.new()
	gun_model.add_child(arms)
	var _am := _arm_mats()
	var glove: Material = _am[0]
	var skin: Material = _am[1]
	var sleeve: Material = _am[2]
	var cuff: Material = _am[3]
	var grip: Vector3 = GRIP_POS[cur]
	var support: Vector3 = SUPPORT_POS[cur]
	# Firing (right) hand on the grip; forearm exits bottom-right.
	# Own node so it can leave the gun to throw a lethal (the
	# throwing arm IS this arm -- no third arm).
	# Local -X is the shooter's right, -Z is back toward the camera.
	firing_arm = Node3D.new()
	arms.add_child(firing_arm)
	_vm_grip_hand(firing_arm, grip, -0.32 if cur in [3, 5, 7, 9, 10, 12] else -0.22, true, glove, skin)
	var r_wrist := grip + Vector3(-0.045, -0.045, -0.045)
	var r_elbow := Vector3(-0.46, -0.70, -0.55)
	# Segments overlap well past each junction and sphere caps cover
	# the wrist/cuff/elbow joins: one continuous arm, no gaps.
	_vm_limb(firing_arm, grip + Vector3(-0.035, -0.03, -0.035), r_wrist.lerp(r_elbow, 0.55), 0.034, 0.047, glove)
	_vm_limb(firing_arm, r_wrist.lerp(r_elbow, 0.34), r_elbow + (r_elbow - r_wrist).normalized() * 0.10, 0.049, 0.060, sleeve)
	_vm_limb(firing_arm, r_wrist.lerp(r_elbow, 0.36), r_wrist.lerp(r_elbow, 0.54), 0.052, 0.055, cuff)
	_vm_joint(firing_arm, r_wrist, 0.040, glove)
	_vm_joint(firing_arm, r_wrist.lerp(r_elbow, 0.45), 0.054, cuff)
	_vm_joint(firing_arm, r_elbow, 0.060, sleeve)
	# Support (left) hand is its OWN node (origin at the hand) so reloads
	# can animate it independently: leave the handguard, grab the
	# magazine, pull it out, insert a fresh one, rack, return. The
	# forearm is dynamic geometry from wrist to a FIXED elbow, so the
	# arm pivots naturally instead of translating across the screen.
	support_arm = Node3D.new()
	support_arm.position = support
	gun_model.add_child(support_arm)
	if cur in [3, 5, 9, 12]:
		# Pistol/revolver/Thunder two-hand grip: support hand wraps around/under the
		# firing hand's fingers, forearm exits bottom-left.
		_vm_box(support_arm, Vector3(0.092, 0.058, 0.072), Vector3(0.01, -0.01, 0.005),
			Vector3(-0.3, 0, -0.15), glove)
		for i in 4:
			var y := 0.026 - i * 0.026
			_vm_box(support_arm, Vector3(0.084, 0.022, 0.024), Vector3(0.005, y, 0.042),
				Vector3(-0.3, 0, 0), skin)
		_vm_box(support_arm, Vector3(0.022, 0.024, 0.066), Vector3(-0.042, 0.042, 0.015),
			Vector3(-0.5, 0, 0), skin)
		support_wrist_off = Vector3(0.05, -0.04, -0.04)
		support_elbow = Vector3(0.34, -0.64, -0.46)
	else:
		var width := 0.085 if cur == 2 else (0.078 if cur == 4 else (0.070 if cur == 6 else 0.062))
		_vm_support_hand(support_arm, Vector3.ZERO, width, glove, skin)
		support_wrist_off = Vector3(0.035, -0.045, -0.05)
		support_elbow = Vector3(0.36, -0.64, -0.42)
	support_forearm = []
	for spec in [[0.034, 0.047, glove], [0.049, 0.060, sleeve], [0.052, 0.055, cuff]]:
		var mi := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = spec[1]
		cyl.bottom_radius = spec[0]
		cyl.height = 1.0
		cyl.radial_segments = 8
		cyl.material = spec[2]
		mi.mesh = cyl
		gun_model.add_child(mi)
		support_forearm.append(mi)
	support_joints = [_vm_joint(gun_model, Vector3.ZERO, 0.040, glove),
		_vm_joint(gun_model, Vector3.ZERO, 0.054, cuff),
		_vm_joint(gun_model, Vector3.ZERO, 0.060, sleeve)]
	_pose_support(Vector3.ZERO, Vector3.ZERO)

func _set_limb(mi: MeshInstance3D, a: Vector3, b: Vector3) -> void:
	mi.position = (a + b) * 0.5
	var dir := (b - a).normalized()
	var up := Vector3.UP
	if absf(dir.dot(up)) > 0.98:
		up = Vector3.RIGHT
	mi.transform.basis = Basis.looking_at(dir, up) * Basis(Vector3.RIGHT, PI * 0.5)
	mi.scale = Vector3(1.10, a.distance_to(b), 0.76)  # elliptical arm section

# Pose support hand at SUPPORT_POS + hand_off with rotation hrot;
# forearm stretches/pivots from wrist to the fixed elbow.
func _pose_support(hand_off: Vector3, hrot: Vector3) -> void:
	if support_arm == null:
		return
	support_arm.position = SUPPORT_POS[cur] + hand_off
	support_arm.rotation = hrot
	var wrist: Vector3 = support_arm.position + Basis.from_euler(hrot) * support_wrist_off
	if support_forearm.size() == 3:
		# Overlap past every junction; joint spheres cap wrist/cuff/elbow
		# so the arm reads as one connected limb in every pose.
		var hand_end: Vector3 = support_arm.position + Basis.from_euler(hrot) * (support_wrist_off * 0.45)
		_set_limb(support_forearm[0], hand_end, wrist.lerp(support_elbow, 0.55))
		_set_limb(support_forearm[1], wrist.lerp(support_elbow, 0.34),
			support_elbow + (support_elbow - wrist).normalized() * 0.10)
		_set_limb(support_forearm[2], wrist.lerp(support_elbow, 0.36), wrist.lerp(support_elbow, 0.54))
	if support_joints.size() == 3:
		support_joints[0].position = wrist
		support_joints[1].position = wrist.lerp(support_elbow, 0.45)
		support_joints[2].position = support_elbow

# Mounted red-dot sight. The AR model ships with a solid built-in scope
# block; that is removed via the gun shader (hide_scope region) and this
# red dot is mounted in its place. Every part is physically connected:
# rail clamp base sits on the receiver/rail top (RAIL_TOP), two mount
# legs rise from the base to the window frame, dot centered in the open
# window. Nothing floats. VM_ADS puts the dot exactly on the crosshair.
# Iron sights (base attachment): rear aperture + front post,
# tops aligned at SIGHT_POS height so ADS centers them.
# Per-weapon iron sight placement (gun-local, +Z = muzzle):
# [rear_z, front_z, rear_base_y, front_base_y, rear_half_gap, style]
# style 0 = notch rear + post front (rifles/SMG/GL/LMG),
# style 1 = low notch + blade (pistol/revolver), 2 = notch + bead (shotgun).
# Front posts sit ON the barrel/handguard near the muzzle, rear notch
# on the receiver -- the old single fixed layout floated past the
# pistol muzzle, sat mid-barrel on the shotgun, and its framed rear
# (two posts + top bar) read as a red-dot housing.
const IRON_SIGHTS := {
	0: [-0.145, 0.335, 0.071, 0.048, 0.011, 0],   # AR
	1: [-0.105, 0.220, 0.072, 0.045, 0.010, 0],   # SMG
	2: [-0.085, 0.275, 0.096, 0.070, 0.013, 0],   # GL
	3: [-0.105, 0.128, 0.058, 0.052, 0.009, 1],   # Pistol
	4: [-0.165, 0.520, 0.082, 0.031, 0.011, 0],   # LMG
	5: [-0.048, 0.205, 0.048, 0.040, 0.008, 1],    # Revolver
	6: [-0.105, 0.545, 0.068, 0.054, 0.010, 2],    # Shotgun
	9: [-0.070, 0.360, 0.068, 0.062, 0.010, 0],    # Triple Action Thunder .50 pistol
	10: [-0.100, 0.170, 0.058, 0.052, 0.009, 1],   # Burst Pistol
	11: [-0.140, 0.500, 0.065, 0.075, 0.011, 0],   # AK Rifle
	12: [-0.055, 0.300, 0.068, 0.060, 0.009, 1],   # High-Powered Revolver
	13: [-0.060, 0.380, 0.070, 0.062, 0.012, 0],   # RPG-7
	14: [-0.140, 0.400, 0.072, 0.068, 0.012, 0],   # Auto GL
	15: [-0.150, 0.520, 0.070, 0.055, 0.010, 0],   # DMR
}

func _build_iron_sights() -> void:
	if not IRON_SIGHTS.has(cur):
		return
	var fm := _vm_mat(Color(0.07, 0.07, 0.08))
	var tip_mat := _vm_mat(Color(0.92, 0.88, 0.78))
	var y: float = SIGHT_POS[cur].y  # sight line; VM_ADS centers it
	var spec: Array = IRON_SIGHTS[cur]
	var rear_z: float = spec[0]
	var front_z: float = spec[1]
	var rear_base: float = spec[2]
	var front_base: float = spec[3]
	var gap: float = spec[4]  # half-width of the rear notch opening
	var style: int = spec[5]
	# --- Rear sight: low base plate + two solid wings with a square
	# notch between them. NO top bar / frame (that read as a red dot).
	# Wing tops sit just above the sight line, notch floor below it,
	# so the front post tip centers in the notch on the crosshair.
	_vm_box(gun_model, Vector3(0.040, 0.008, 0.055), Vector3(0, rear_base + 0.003, rear_z), Vector3.ZERO, fm)
	var wing_top := y + 0.006
	var wing_w := 0.010
	for sx in [-1.0, 1.0]:
		_vm_box(gun_model, Vector3(wing_w, wing_top - rear_base, 0.016),
			Vector3(sx * (gap + wing_w * 0.5), (wing_top + rear_base) * 0.5, rear_z), Vector3.ZERO, fm)
	# Notch floor between the wings
	# Small adjustment screw heads on the base (reads as iron, not optic)
	for sx in [-1.0, 1.0]:
		_vm_box(gun_model, Vector3(0.007, 0.006, 0.007), Vector3(sx * 0.017, rear_base + 0.008, rear_z + 0.018), Vector3.ZERO, fm)
	# --- Front sight: base on the barrel/handguard + post/blade/bead
	# with its tip exactly on the sight line.
	_vm_box(gun_model, Vector3(0.036, 0.008, 0.045), Vector3(0, front_base + 0.002, front_z), Vector3.ZERO, fm)
	if style == 2:
		# Shotgun: thin post + bead at the sight line
		_vm_box(gun_model, Vector3(0.004, y - front_base, 0.006), Vector3(0, (y + front_base) * 0.5, front_z), Vector3.ZERO, fm)
		_vm_ball(gun_model, 0.0055, Vector3(0, y, front_z), Vector3.ONE, Vector3.ZERO, tip_mat)
	else:
		# Post/blade, tip at sight line, pale tip segment for visibility
		var post_w := 0.005 if style == 0 else 0.006
		_vm_box(gun_model, Vector3(post_w, y - front_base - 0.006, 0.007), Vector3(0, (y + front_base - 0.006) * 0.5, front_z), Vector3.ZERO, fm)
		_vm_box(gun_model, Vector3(post_w, 0.007, 0.007), Vector3(0, y - 0.0035, front_z), Vector3.ZERO, tip_mat)
		if style == 0:
			# Protective ears either side of the post (rifle style),
			# tops below the sight line so they never block the notch
			for sx in [-1.0, 1.0]:
				_vm_box(gun_model, Vector3(0.006, y - front_base - 0.004, 0.010),
					Vector3(sx * 0.020, (y + front_base - 0.004) * 0.5, front_z), Vector3.ZERO, fm)

func _sight_pick() -> int:
	# Attachment: 0 iron sights (base), 1 red dot. Scoped guns
	# (double-barrel sniper + DMR) keep their built-in scope.
	if cur == 8 or cur == 15:
		return 2
	return int(game.settings.get("sight_%d" % cur, 0)) if game else 0

func _suppressed(idx := -1) -> bool:
	var i := cur if idx < 0 else idx
	if i in [2, 6, 8, 9, 13, 14]:
		return false  # no suppressor for GL / shotgun / twin-barrel sniper / heavies
	return int(game.settings.get("supp_%d" % i, 0)) == 1 if game else false

func _mag_cap(idx := -1) -> int:
	var i := cur if idx < 0 else idx
	var base := int(weapons[i]["mag"])
	if amped_weapon == i:
		return base  # amped mag is exact; attachments don't override
	if not game or int(game.settings.get("mag_%d" % i, 0)) != 1:
		return base
	match i:
		0: return 45   # AR extended
		1: return 54   # SMG extended
		3: return 20   # pistol extended
		4: return 50   # LMG decreased mag
		6: return 8    # shotgun tube +2
		10: return 32  # burst pistol extended
		11: return 45  # AK extended
		15: return 20  # DMR extended
	return base

func _reload_time() -> float:
	var t := float(weapons[cur]["reload"])
	if cur == 4 and amped_weapon != 4 and game and int(game.settings.get("mag_4", 0)) == 1:
		t *= 0.55  # smaller LMG mag reloads much faster
	return t


# Suppressor + magazine attachment models on the gun.
func _build_attachments() -> void:
	var dark := _vm_mat(Color(0.10, 0.10, 0.11))
	if _suppressed():
		var mz := absf(VM_MUZZLE_Z[cur])
		var by := 0.02
		_gl_cyl(gun_model, 0.030, 0.20, Vector3(0, by, mz + 0.07), dark, 16)
		_gl_cyl(gun_model, 0.034, 0.03, Vector3(0, by, mz - 0.01), dark, 16)
		_gl_cyl(gun_model, 0.012, 0.012, Vector3(0, by, mz + 0.175), _vm_mat(Color(0.02,0.02,0.02)), 10)
	if game and int(game.settings.get("mag_%d" % cur, 0)) == 1:
		match cur:
			0, 1, 3, 10, 11:  # extended mag: longer box below mag well
				var mp: Vector3 = MAG_PIVOT[cur]
				_vm_box(gun_model, Vector3(0.04, 0.20, 0.07), mp + Vector3(0, -0.07, 0),
					Vector3(deg_to_rad(-10), 0, 0), dark)
			4:  # LMG decreased mag: smaller box
				_vm_box(gun_model, Vector3(0.13, 0.13, 0.16), Vector3(0, -0.16, 0.02), Vector3.ZERO, dark)
			6:  # shotgun tube extension
				_gl_cyl(gun_model, 0.024, 0.34, Vector3(0, -0.045, 0.42), dark, 12)

func _build_sight() -> void:
	if cur == 8 or cur == 15 or cur == 7:
		return  # built-in scope (sniper/DMR); Smart Pistol has no sight
	if _sight_pick() == 0:
		_build_iron_sights()
		return
	var sight := Node3D.new()
	sight.position = SIGHT_POS[cur]
	# Equalize apparent sight size across gun scales (GL is scaled up).
	sight.scale = Vector3.ONE * (1.15 / float(VM_SCALE[cur]))
	gun_model.add_child(sight)
	var frame_mat := _vm_mat(Color(0.08, 0.08, 0.09))
	# Realistic micro red-dot proportions (~42x32mm window, not a TV):
	var w := 0.021 if cur != 3 else 0.018  # half-width of the window
	var h := 0.016 if cur != 3 else 0.014  # half-height
	var depth := 0.042 if cur != 3 else 0.034
	var post := 0.0045
	# Window frame: slim side posts + top/bottom bars, open middle
	_vm_box(sight, Vector3(post, h * 2.0, depth), Vector3(-w, 0, 0), Vector3.ZERO, frame_mat)
	_vm_box(sight, Vector3(post, h * 2.0, depth), Vector3(w, 0, 0), Vector3.ZERO, frame_mat)
	_vm_box(sight, Vector3(w * 2.0 + post, post, depth), Vector3(0, h, 0), Vector3.ZERO, frame_mat)
	_vm_box(sight, Vector3(w * 2.0 + post, post, depth), Vector3(0, -h, 0), Vector3.ZERO, frame_mat)
	# Housing body behind/below window connecting frame to mount
	_vm_box(sight, Vector3(w * 2.0, 0.012, depth * 0.8), Vector3(0, -h - 0.004, 0), Vector3.ZERO, frame_mat)
	# Mount: slim base plate clamped on the rail + short neck to housing.
	# Local y of the rail top relative to the dot (sight node is scaled,
	# so divide by that scale to land exactly on the rail):
	var ss: float = 1.15 / float(VM_SCALE[cur])
	var rail_y: float = (float(RAIL_TOP[cur]) - SIGHT_POS[cur].y) / ss
	var neck_top := -h - 0.008
	var neck_h := neck_top - (rail_y + 0.006)
	_vm_box(sight, Vector3(0.034, 0.007, depth + 0.014), Vector3(0, rail_y + 0.0035, 0), Vector3.ZERO, frame_mat)
	_vm_box(sight, Vector3(0.006, 0.010, depth + 0.008), Vector3(-0.016, rail_y + 0.001, 0), Vector3.ZERO, frame_mat)
	_vm_box(sight, Vector3(0.006, 0.010, depth + 0.008), Vector3(0.016, rail_y + 0.001, 0), Vector3.ZERO, frame_mat)
	if neck_h > 0.002:
		_vm_box(sight, Vector3(0.020, neck_h, 0.026), Vector3(0, rail_y + 0.006 + neck_h * 0.5, 0), Vector3.ZERO, frame_mat)
	# Small adjustment dial on the right side, attached to the housing
	var dial := MeshInstance3D.new()
	var dc := CylinderMesh.new()
	dc.top_radius = 0.006; dc.bottom_radius = 0.006; dc.height = 0.007; dc.radial_segments = 10
	dc.material = frame_mat
	dial.mesh = dc
	dial.position = Vector3(w + 0.004, -h - 0.004, 0)
	dial.rotation.z = PI * 0.5
	sight.add_child(dial)
	# Crisp small dot (~3.5mm) + faint halo, centered in the window.
	var dot := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.0018
	sm.height = 0.0036
	var dm := StandardMaterial3D.new()
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.albedo_color = Color(1.0, 0.12, 0.08)
	sm.material = dm
	dot.mesh = sm
	sight.add_child(dot)
	var halo := MeshInstance3D.new()
	var hm := SphereMesh.new()
	hm.radius = 0.0038
	hm.height = 0.0076
	var hmat := StandardMaterial3D.new()
	hmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hmat.albedo_color = Color(1.0, 0.15, 0.1, 0.22)
	hmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	hm.material = hmat
	halo.mesh = hm
	sight.add_child(halo)

# Gun shader: the weapon models are single meshes, so parts that must
# move/disappear during reloads are handled in shader space by local
# position: hide_mag discards the model's built-in magazine (the mag
# prop replica takes its place and moves with the support hand),
# hide_scope removes the AR's built-in scope block (red dot replaces
# it), slide_back racks the pistol slide (verts above the frame).
const GUN_SHADER := """
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
varying vec3 local_pos;
uniform vec3 hide_min;
uniform vec3 hide_max;
uniform float hide_mag = 0.0;
uniform float hide_scope = 0.0;
uniform float slide_back = 0.0;
uniform float hide_drum = 0.0;
void vertex() {
	local_pos = VERTEX;
	if (VERTEX.y > 0.003) {
		VERTEX.z -= slide_back;
	}
}
void fragment() {
	if (hide_mag > 0.5 && all(greaterThan(local_pos, hide_min)) && all(lessThan(local_pos, hide_max))) {
		discard;
	}
	if (hide_scope > 0.5 && local_pos.y > 0.065 && local_pos.z > -0.065 && local_pos.z < 0.025 && abs(local_pos.x) < 0.045) {
		discard;
	}
	// GL: the model's drum is replaced by a procedural drum that can
	// rotate out of the way and index chamber-by-chamber on reload
	// (single-mesh model drum cannot). Discard the drum shell + end
	// caps (z -0.034..0.098, radius ~0.086 about y=-0.01); the
	// procedural drum sits exactly in its place.
	if (hide_drum > 0.5 && local_pos.y < 0.080) {
		vec2 dc = vec2(local_pos.x / 0.092, (local_pos.y + 0.01) / 0.090);
		float rr = length(dc);
		bool shell = local_pos.z > -0.040 && local_pos.z < 0.104 && rr > 0.72 && rr < 1.12;
		bool cap = ((local_pos.z > -0.037 && local_pos.z < -0.030) || (local_pos.z > 0.094 && local_pos.z < 0.101)) && rr < 1.12;
		if (shell || cap) {
			discard;
		}
	}
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.85;
	if (COLOR.g > 0.8 && COLOR.b > 0.85) {
		EMISSION = COLOR.rgb * 0.9;
	}
}
"""

func _apply_gun_shader() -> void:
	gun_shader = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = GUN_SHADER
	gun_shader.shader = sh
	gun_shader.set_shader_parameter("hide_min", MAG_HIDE_MIN[cur])
	gun_shader.set_shader_parameter("hide_max", MAG_HIDE_MAX[cur])
	gun_shader.set_shader_parameter("hide_mag", 0.0)
	gun_shader.set_shader_parameter("hide_scope", 1.0 if cur == 0 else 0.0)
	gun_shader.set_shader_parameter("slide_back", 0.0)
	gun_shader.set_shader_parameter("hide_drum", 1.0 if cur == 2 else 0.0)
	var stack: Array = [gun_model]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			var mi := n as MeshInstance3D
			for si in mi.mesh.get_surface_count():
				mi.set_surface_override_material(si, gun_shader)
		for c in n.get_children():
			stack.append(c)

# Magazine prop: exact replica of the model's magazine segments (from
# the model build dimensions/colors), pivoted at MAG_PIVOT, child of the
# gun so it follows cant/recoil. Hidden except while the support hand
# is carrying it during a reload (model mag hidden by shader then).
func _build_mag_prop() -> void:
	mag_prop = Node3D.new()
	mag_prop.position = MAG_PIVOT[cur]
	mag_prop.visible = false
	gun_model.add_child(mag_prop)
	var gm := _vm_mat(Color(0.227, 0.251, 0.282))   # gunmetal #3a4048
	var dk := _vm_mat(Color(0.133, 0.149, 0.173))   # dark #22262c
	var orng := _vm_mat(Color(0.878, 0.482, 0.165)) # orange #e07b2a
	var piv: Vector3 = MAG_PIVOT[cur]
	if cur == 0:  # AR curved mag, 3 segments + orange baseplate
		_vm_box(mag_prop, Vector3(0.044, 0.10, 0.065), Vector3(0, -0.09, 0.035) - piv, Vector3(deg_to_rad(-6), 0, 0), gm)
		_vm_box(mag_prop, Vector3(0.042, 0.08, 0.06), Vector3(0, -0.16, 0.055) - piv, Vector3(deg_to_rad(-16), 0, 0), gm)
		_vm_box(mag_prop, Vector3(0.044, 0.03, 0.07), Vector3(0, -0.205, 0.085) - piv, Vector3(deg_to_rad(-16), 0, 0), orng)
	elif cur == 1:  # SMG straight angled mag + baseplate
		_vm_box(mag_prop, Vector3(0.042, 0.15, 0.056), Vector3(0, -0.11, 0.06) - piv, Vector3(deg_to_rad(-10), 0, 0), gm)
		_vm_box(mag_prop, Vector3(0.044, 0.026, 0.064), Vector3(0, -0.186, 0.076) - piv, Vector3(deg_to_rad(-10), 0, 0), orng)
	elif cur == 4:  # LMG 100-round box mag replica + belt stub on top
		_vm_box(mag_prop, Vector3(0.085, 0.13, 0.11), Vector3.ZERO, Vector3.ZERO, dk)
		_vm_box(mag_prop, Vector3(0.09, 0.025, 0.115), Vector3(0, -0.075, 0), Vector3.ZERO, orng)
		_vm_box(mag_prop, Vector3(0.05, 0.03, 0.07), Vector3(0.01, 0.075, 0), Vector3(0, 0, 0.25), _vm_mat(Color(0.85, 0.65, 0.25)))
	elif cur == 5 or cur == 12:  # speedloader: disc + 5 brass rounds in a ring
		_gl_cyl(mag_prop, 0.027, 0.016, Vector3.ZERO, dk, 16)
		for i in 5:
			var a := deg_to_rad(90.0 + i * 72.0)
			var cp := Vector3(cos(a), sin(a), 0) * 0.018
			_gl_cyl(mag_prop, 0.0075, 0.040, cp + Vector3(0, 0, 0.025), _vm_mat(Color(0.85, 0.65, 0.25)), 8)
			_gl_cyl(mag_prop, 0.005, 0.018, cp + Vector3(0, 0, 0.052), orng, 8)
		_gl_cyl(mag_prop, 0.010, 0.03, Vector3(0, 0, -0.02), gm, 10)
	elif cur == 8:  # two big sniper cartridges, side by side
		for sx in [-1.0, 1.0]:
			_gl_cyl(mag_prop, 0.013, 0.075, Vector3(sx * 0.034, 0, -0.01), _vm_mat(Color(0.85, 0.65, 0.25)), 12)
			_gl_cyl(mag_prop, 0.008, 0.045, Vector3(sx * 0.034, 0, 0.05), _vm_mat(Color(0.72, 0.45, 0.25)), 10)
			_gl_cyl(mag_prop, 0.014, 0.008, Vector3(sx * 0.034, 0, -0.05), dk, 12)
	elif cur == 6:  # shotgun shell: red hull + brass base
		_gl_cyl(mag_prop, 0.011, 0.052, Vector3.ZERO, _vm_mat(Color(0.72, 0.12, 0.10)), 12)
		_gl_cyl(mag_prop, 0.0115, 0.016, Vector3(0, 0, -0.032), _vm_mat(Color(0.85, 0.65, 0.25)), 12)
	elif cur == 11:  # AK curved mag replica
		_vm_box(mag_prop, Vector3(0.040, 0.10, 0.062), Vector3(0, 0.035, -0.015), Vector3(deg_to_rad(-14), 0, 0), dk)
		_vm_box(mag_prop, Vector3(0.038, 0.09, 0.058), Vector3(0, -0.040, 0.015), Vector3(deg_to_rad(-28), 0, 0), dk)
		_vm_box(mag_prop, Vector3(0.040, 0.028, 0.062), Vector3(0, -0.085, 0.045), Vector3(deg_to_rad(-28), 0, 0), orng)
	elif cur == 9:  # one huge .50 BMG cartridge
		_gl_cyl(mag_prop, 0.016, 0.075, Vector3(0, 0, 0), _vm_mat(Color(0.85,0.65,0.25)), 14)
		_gl_cyl(mag_prop, 0.009, 0.045, Vector3(0, 0.055, 0), _vm_mat(Color(0.72,0.45,0.25)), 12)
	elif cur == 13:  # RPG rocket: BIG warhead + cone + motor stick + fins.
		# Origin = seated warhead-body centre; +Z is the nose. The
		# motor stick trails -Z and slides into the tube from the front.
		var olive15 := _vm_mat(Color(0.32, 0.38, 0.22))
		_gl_cyl(mag_prop, 0.098, 0.34, Vector3(0, 0, 0), olive15, 18)
		_gl_cyl(mag_prop, 0.102, 0.035, Vector3(0, 0, -0.155), dk, 18)
		var cone := MeshInstance3D.new()
		var ccm := CylinderMesh.new()
		ccm.top_radius = 0.004; ccm.bottom_radius = 0.098; ccm.height = 0.24; ccm.radial_segments = 18
		ccm.material = olive15
		cone.mesh = ccm
		cone.position = Vector3(0, 0, 0.29)
		cone.rotation.x = PI / 2.0
		mag_prop.add_child(cone)
		_gl_cyl(mag_prop, 0.038, 0.34, Vector3(0, 0, -0.33), dk, 12)  # motor stick (thickened)
		# No fins (Logan): thick tail section at the back of the stick.
		_gl_cyl(mag_prop, 0.058, 0.16, Vector3(0, 0, -0.46), olive15, 14)
	elif cur == 14:  # AGL belt box
		_vm_box(mag_prop, Vector3(0.10, 0.14, 0.12), Vector3.ZERO, Vector3.ZERO, dk)
		_vm_box(mag_prop, Vector3(0.104, 0.028, 0.124), Vector3(0, -0.082, 0), Vector3.ZERO, orng)
	elif cur == 15:  # DMR straight mag
		_vm_box(mag_prop, Vector3(0.042, 0.14, 0.06), Vector3.ZERO, Vector3(deg_to_rad(-6), 0, 0), dk)
		_vm_box(mag_prop, Vector3(0.046, 0.026, 0.064), Vector3(0, -0.082, 0.008), Vector3(deg_to_rad(-6), 0, 0), orng)
	elif cur in [3, 7, 10]:  # pistol mag (inside grip; body + orange baseplate)
		_vm_box(mag_prop, Vector3(0.036, 0.13, 0.05), Vector3(0, -0.10, -0.072) - piv, Vector3(deg_to_rad(13), 0, 0), dk)
		_vm_box(mag_prop, Vector3(0.048, 0.024, 0.07), Vector3(0, -0.152, -0.086) - piv, Vector3(deg_to_rad(13), 0, 0), orng)
	else:  # GL grenade round: olive body, orange tip, brass base
		var body := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.024; cm.bottom_radius = 0.028; cm.height = 0.075; cm.radial_segments = 10
		cm.material = _vm_mat(Color(0.35, 0.42, 0.22))
		body.mesh = cm
		mag_prop.add_child(body)
		var tip := MeshInstance3D.new()
		var tm := CylinderMesh.new()
		tm.top_radius = 0.006; tm.bottom_radius = 0.024; tm.height = 0.03; tm.radial_segments = 10
		tm.material = orng
		tip.mesh = tm
		tip.position = Vector3(0, 0.052, 0)
		mag_prop.add_child(tip)
		var base := MeshInstance3D.new()
		var bm := CylinderMesh.new()
		bm.top_radius = 0.028; bm.bottom_radius = 0.028; bm.height = 0.014; bm.radial_segments = 10
		bm.material = _vm_mat(Color(0.85, 0.65, 0.25))
		base.mesh = bm
		base.position = Vector3(0, -0.044, 0)
		mag_prop.add_child(base)


# Procedural GL drum replacing the model drum (hidden by shader).
# It can ROTATE out of the way on reload: the whole drum rolls
# sideways/up around a longitudinal pivot at its upper-right edge,
# exposing the rear chamber face, then indexes 60 degrees per
# grenade so each empty chamber rotates up to the load port at the
# top. Chamber discs are depth-staggered (ring / recessed bore /
# proud brass base / primer, each rear face >=2.5mm apart) so
# nothing is coplanar -- the old chamber face had bore and base
# caps on the exact same plane, which z-fought as flickering
# star patterns in Logan's video.
const GL_DRUM_CENTER := Vector3(0, -0.01, 0.032)
const GL_DRUM_PIVOT := Vector3(-0.078, 0.062, 0.032)  # upper-right edge
const GL_DRUM_ROLL := 0.90  # roll-out angle, radians (~52 deg, out to the left/up)
const GL_CHAMBER_R := 0.052

func _gl_cyl(parent: Node3D, radius: float, height: float, pos: Vector3, mat: Material, seg: int = 20) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = seg
	cm.material = mat
	mi.mesh = cm
	mi.position = pos
	mi.rotation.x = PI * 0.5  # cylinder axis Y -> gun-forward Z
	parent.add_child(mi)
	return mi

func _gl_update_bases(count: int) -> void:
	for i in gl_chamber_bases.size():
		(gl_chamber_bases[i] as Node3D).visible = i < count

func _build_gl_drum() -> void:
	gl_drum_pivot = null
	gl_drum_spin_node = null
	gl_chamber_bases = []
	if cur != 2:
		return
	gl_drum_pivot = Node3D.new()
	gl_drum_pivot.position = GL_DRUM_PIVOT
	gun_model.add_child(gl_drum_pivot)
	gl_drum_spin_node = Node3D.new()
	gl_drum_spin_node.position = GL_DRUM_CENTER - GL_DRUM_PIVOT
	gl_drum_spin_node.rotation.z = gl_drum_spin
	gl_drum_pivot.add_child(gl_drum_spin_node)
	var drum := gl_drum_spin_node
	var slate := _vm_mat(Color(0.35, 0.38, 0.44))
	var dark := _vm_mat(Color(0.13, 0.15, 0.17))
	var olive := _vm_mat(Color(0.36, 0.40, 0.25))
	var orange := _vm_mat(Color(0.878, 0.482, 0.165))
	var plate_mat := _vm_mat(Color(0.20, 0.21, 0.24))
	var bore_mat := _vm_mat(Color(0.025, 0.025, 0.03))
	bore_mat.roughness = 1.0
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color(0.85, 0.65, 0.25)
	brass.metallic = 0.65
	brass.roughness = 0.35
	var primer_mat := _vm_mat(Color(0.45, 0.36, 0.20))
	# Drum body + end rings + middle band (model drum: z -0.034..0.098,
	# radius ~0.086 about y=-0.01; here local origin is drum center)
	_gl_cyl(drum, 0.086, 0.128, Vector3.ZERO, slate, 28)
	_gl_cyl(drum, 0.089, 0.016, Vector3(0, 0, -0.056), dark, 28)
	_gl_cyl(drum, 0.089, 0.016, Vector3(0, 0, 0.056), dark, 28)
	_gl_cyl(drum, 0.0885, 0.024, Vector3(0, 0, 0.004), olive, 28)
	# Longitudinal ribs over each chamber so drum rotation reads clearly
	for i in 6:
		var a := deg_to_rad(90.0 + i * 60.0)
		var rib_pos := Vector3(cos(a), sin(a), 0) * 0.086
		_vm_box(drum, Vector3(0.020, 0.010, 0.104),
			rib_pos + Vector3(0, 0, 0.0), Vector3(0, 0, a - PI * 0.5),
			orange if i == 0 else dark)
	# Rear chamber plate + front plate
	_gl_cyl(drum, 0.082, 0.010, Vector3(0, 0, -0.066), plate_mat, 28)
	_gl_cyl(drum, 0.082, 0.010, Vector3(0, 0, 0.066), plate_mat, 28)
	# Center axle caps
	_gl_cyl(drum, 0.017, 0.008, Vector3(0, 0, -0.073), orange, 14)
	_gl_cyl(drum, 0.017, 0.008, Vector3(0, 0, 0.073), dark, 14)
	for i in 6:
		var a := deg_to_rad(90.0 + i * 60.0)
		var cp := Vector3(cos(a), sin(a), 0) * GL_CHAMBER_R
		# Chamber mouth ring, rear face at z=-0.076
		_gl_cyl(drum, 0.027, 0.008, cp + Vector3(0, 0, -0.072), dark, 18)
		# Recessed black bore, rear face at z=-0.073 (3mm inside ring)
		_gl_cyl(drum, 0.0235, 0.004, cp + Vector3(0, 0, -0.071), bore_mat, 18)
		# Brass grenade base, proud of the ring: rear face z=-0.0785,
		# primer center stepped further back to z=-0.081. No two
		# rear faces share a plane -> no z-fighting.
		var base_grp := Node3D.new()
		base_grp.position = cp
		drum.add_child(base_grp)
		_gl_cyl(base_grp, 0.021, 0.006, Vector3(0, 0, -0.0755), brass, 18)
		_gl_cyl(base_grp, 0.007, 0.003, Vector3(0, 0, -0.0795), primer_mat, 10)
		gl_chamber_bases.append(base_grp)
		# Front chamber mouth (dark disc, staggered off the plate)
		_gl_cyl(drum, 0.0235, 0.004, cp + Vector3(0, 0, 0.0725), bore_mat, 18)
	_gl_update_bases(ammo[cur] if ammo.size() > cur else 6)

# Procedural low-poly LMG (belt/box-fed, bipod, carry handle) in the
# same gun-local convention as the GLBs: +Z muzzle, origin at receiver,
# real-world meters. Box mag is its own node so reloads can hide it
# while the support hand carries the replica.
func _build_lmg() -> Node3D:
	var gun := Node3D.new()
	var gm := _vm_mat(Color(0.227, 0.251, 0.282))
	var dk := _vm_mat(Color(0.133, 0.149, 0.173))
	var olive := _vm_mat(Color(0.36, 0.40, 0.25))
	var orange := _vm_mat(Color(0.878, 0.482, 0.165))
	var brass := _vm_mat(Color(0.85, 0.65, 0.25))
	# Receiver + top cover + rail (rail top y=0.082 for the red dot)
	_vm_box(gun, Vector3(0.075, 0.11, 0.42), Vector3(0, 0.005, -0.02), Vector3.ZERO, gm)
	_vm_box(gun, Vector3(0.082, 0.035, 0.30), Vector3(0, 0.062, 0.02), Vector3.ZERO, dk)
	_vm_box(gun, Vector3(0.04, 0.012, 0.26), Vector3(0, 0.076, 0.0), Vector3.ZERO, dk)
	# Feed port + tray + belt: the belt visibly feeds INTO the
	# receiver. Cartridges (axis muzzle-forward, +Z) drape from the
	# box mag below, up the receiver's feed side (local +X), across
	# the feed tray and through the dark feed port under the top
	# cover -- the first rounds disappear inside the receiver, the
	# last ones emerge from the box mag. Per shot the whole belt
	# pulses a few mm into the port (feed pawl), no floating blocks.
	var bore := _vm_mat(Color(0.03, 0.03, 0.035))
	# Dark feed opening in the receiver side, under the top cover
	_vm_box(gun, Vector3(0.012, 0.048, 0.115), Vector3(0.038, 0.030, 0.03), Vector3.ZERO, bore)
	# Feed tray plate the belt slides across + outer guide lip
	_vm_box(gun, Vector3(0.080, 0.008, 0.120), Vector3(0.052, 0.010, 0.03), Vector3.ZERO, dk)
	_vm_box(gun, Vector3(0.008, 0.034, 0.120), Vector3(0.090, 0.024, 0.03), Vector3.ZERO, dk)
	# Top-cover extension over the feed port (belt enters under it)
	_vm_box(gun, Vector3(0.075, 0.014, 0.135), Vector3(0.048, 0.060, 0.03), Vector3.ZERO, gm)
	_vm_box(gun, Vector3(0.010, 0.030, 0.135), Vector3(0.083, 0.045, 0.03), Vector3.ZERO, gm)
	var copper := _vm_mat(Color(0.72, 0.42, 0.22))
	lmg_belt_node = Node3D.new()
	gun.add_child(lmg_belt_node)
	# Belt path: inside receiver -> out the port -> down into box mag
	var belt_pts := [Vector3(0.000, 0.032, 0.03), Vector3(0.022, 0.032, 0.03),
		Vector3(0.044, 0.030, 0.03), Vector3(0.063, 0.022, 0.03),
		Vector3(0.074, 0.004, 0.03), Vector3(0.076, -0.022, 0.03),
		Vector3(0.070, -0.050, 0.03), Vector3(0.056, -0.076, 0.03),
		Vector3(0.038, -0.096, 0.03), Vector3(0.018, -0.110, 0.03)]
	for bp in belt_pts:
		_gl_cyl(lmg_belt_node, 0.0062, 0.042, bp + Vector3(0, 0, -0.010), brass, 10)
		_gl_cyl(lmg_belt_node, 0.0042, 0.020, bp + Vector3(0, 0, 0.021), copper, 10)
		_vm_box(lmg_belt_node, Vector3(0.016, 0.016, 0.016), bp + Vector3(0, 0, -0.020), Vector3.ZERO, dk)
	# Handguard + barrel + muzzle brake
	_vm_box(gun, Vector3(0.07, 0.085, 0.26), Vector3(0, -0.005, 0.30), Vector3.ZERO, olive)
	for i in 4:
		_vm_box(gun, Vector3(0.076, 0.02, 0.02), Vector3(0, -0.005, 0.21 + i * 0.06), Vector3.ZERO, dk)
	_gl_cyl(gun, 0.016, 0.24, Vector3(0, 0.015, 0.50), dk, 12)
	_gl_cyl(gun, 0.024, 0.07, Vector3(0, 0.015, 0.60), gm, 12)
	# Bipod: hub + two splayed legs folded down-forward
	_vm_box(gun, Vector3(0.05, 0.04, 0.05), Vector3(0, -0.055, 0.40), Vector3.ZERO, dk)
	_vm_limb(gun, Vector3(-0.02, -0.06, 0.40), Vector3(-0.085, -0.22, 0.47), 0.010, 0.008, dk)
	_vm_limb(gun, Vector3(0.02, -0.06, 0.40), Vector3(0.085, -0.22, 0.47), 0.010, 0.008, dk)
	_vm_box(gun, Vector3(0.045, 0.014, 0.06), Vector3(-0.085, -0.225, 0.48), Vector3.ZERO, dk)
	_vm_box(gun, Vector3(0.045, 0.014, 0.06), Vector3(0.085, -0.225, 0.48), Vector3.ZERO, dk)
	# Stock + pistol grip + trigger guard
	_vm_box(gun, Vector3(0.055, 0.09, 0.24), Vector3(0, -0.01, -0.33), Vector3(deg_to_rad(4), 0, 0), olive)
	_vm_box(gun, Vector3(0.05, 0.13, 0.035), Vector3(0, -0.02, -0.455), Vector3.ZERO, dk)
	_vm_box(gun, Vector3(0.04, 0.12, 0.05), Vector3(0, -0.10, -0.085), Vector3(deg_to_rad(18), 0, 0), dk)
	_vm_box(gun, Vector3(0.012, 0.035, 0.09), Vector3(0, -0.075, -0.02), Vector3.ZERO, dk)
	# NO carry handle over the receiver: it sat behind the red dot at dot
	# height and blocked the ADS sight picture (Logan's video). A low side
	# carry grip on the left (local +X) keeps the silhouette, sight line clear.
	_vm_limb(gun, Vector3(0.045, 0.02, -0.20), Vector3(0.075, 0.02, -0.10), 0.013, 0.013, dk)
	_vm_box(gun, Vector3(0.02, 0.035, 0.02), Vector3(0.042, 0.005, -0.20), Vector3.ZERO, dk)
	_vm_box(gun, Vector3(0.02, 0.035, 0.02), Vector3(0.042, 0.005, -0.10), Vector3.ZERO, dk)
	# Charging handle on the right side (local -X)
	_vm_box(gun, Vector3(0.045, 0.018, 0.03), Vector3(-0.055, 0.0, -0.10), Vector3.ZERO, orange)
	# 100-round box mag under the receiver (own node for reload hiding)
	lmg_mag_node = Node3D.new()
	lmg_mag_node.position = MAG_PIVOT[4]
	gun.add_child(lmg_mag_node)
	_vm_box(lmg_mag_node, Vector3(0.085, 0.13, 0.11), Vector3.ZERO, Vector3.ZERO, dk)
	_vm_box(lmg_mag_node, Vector3(0.09, 0.025, 0.115), Vector3(0, -0.075, 0), Vector3.ZERO, orange)
	_vm_box(lmg_mag_node, Vector3(0.05, 0.03, 0.07), Vector3(0.01, 0.075, 0), Vector3(0, 0, 0.25), brass)
	return gun

# Procedural low-poly revolver, 5-round cylinder (Logan). Cylinder is
# its own swing-out pivot + spin node: it indexes 72 degrees per shot
# and swings out sideways on reload for the speedloader.
func _rev_update_bases(count: int) -> void:
	for i in rev_bases.size():
		(rev_bases[i] as Node3D).visible = i < count

func _build_revolver() -> Node3D:
	var gun := Node3D.new()
	var gm := _vm_mat(Color(0.34, 0.36, 0.40))   # blued steel frame/barrel
	var cyl_mat := _vm_mat(Color(0.24, 0.26, 0.30))  # cylinder, a shade darker
	var dk := _vm_mat(Color(0.13, 0.14, 0.16))
	var olive := _vm_mat(Color(0.36, 0.40, 0.25))
	var orange := _vm_mat(Color(0.878, 0.482, 0.165))
	var bore_mat := _vm_mat(Color(0.03, 0.03, 0.035))
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color(0.85, 0.65, 0.25)
	brass.metallic = 0.65
	brass.roughness = 0.35
	# Proper revolver proportions (Logan: old one read wrong -- huge
	# sideways pentagon block, ball hammer, ellipsoid frame blob).
	# Barrel axis y=0.020 = top chamber; cylinder center y=0.002,
	# radius 0.032, length 0.056, chambers on an 0.018 ring. Frame is
	# built AROUND the cylinder window (top strap / rear frame /
	# bottom frame / barrel lug) so the cylinder stays exposed.
	# --- Top strap + rail over the cylinder (rail top y=0.048) ---
	_vm_box(gun, Vector3(0.026, 0.013, 0.150), Vector3(0, 0.0415, -0.005), Vector3.ZERO, gm)
	_vm_box(gun, Vector3(0.020, 0.006, 0.130), Vector3(0, 0.045, -0.005), Vector3.ZERO, dk)
	# --- Rear frame behind the cylinder (hammer + grip attach here) ---
	_vm_box(gun, Vector3(0.032, 0.082, 0.040), Vector3(0, -0.001, -0.052), Vector3.ZERO, gm)
	_vm_ball(gun, 0.020, Vector3(0, 0.030, -0.068), Vector3(0.80, 0.85, 0.70), Vector3.ZERO, gm)
	# Recoil shield cheeks either side of the cylinder rear
	_vm_ball(gun, 0.030, Vector3(-0.020, 0.002, -0.036), Vector3(0.35, 1.05, 0.55), Vector3.ZERO, gm)
	_vm_ball(gun, 0.030, Vector3(0.020, 0.002, -0.036), Vector3(0.35, 1.05, 0.55), Vector3.ZERO, gm)
	# Cylinder release thumb piece, left side (local +X)
	_vm_box(gun, Vector3(0.008, 0.016, 0.028), Vector3(0.019, 0.012, -0.048), Vector3.ZERO, dk)
	# --- Bottom frame under the cylinder, into trigger guard + grip ---
	_vm_box(gun, Vector3(0.028, 0.024, 0.115), Vector3(0, -0.041, -0.012), Vector3.ZERO, gm)
	# --- Barrel: heavy tube + top rib + muzzle crown, from z=0.030 ---
	_gl_cyl(gun, 0.0165, 0.055, Vector3(0, 0.020, 0.055), gm, 20)  # forcing cone / lug
	_gl_cyl(gun, 0.0155, 0.150, Vector3(0, 0.020, 0.150), gm, 20)
	_gl_cyl(gun, 0.0155, 0.016, Vector3(0, 0.020, 0.222), dk, 20)  # muzzle ring
	_gl_cyl(gun, 0.0075, 0.006, Vector3(0, 0.020, 0.231), bore_mat, 14)  # bore
	_vm_box(gun, Vector3(0.016, 0.007, 0.175), Vector3(0, 0.0365, 0.128), Vector3.ZERO, dk)  # top rib
	# Underlug + ejector rod housing under the barrel
	_gl_cyl(gun, 0.0115, 0.145, Vector3(0, -0.004, 0.115), gm, 16)
	_vm_ball(gun, 0.0115, Vector3(0, -0.004, 0.188), Vector3(1, 1, 1), Vector3.ZERO, gm)
	_gl_cyl(gun, 0.0045, 0.030, Vector3(0, -0.004, 0.196), dk, 10)  # ejector rod tip
	# --- Hammer: small spur at the rear top, thumb piece angled back.
	# (Old one was an oversized black ball on a stick.) ---
	hammer_node = Node3D.new()
	hammer_node.position = Vector3(0, 0.016, -0.064)
	gun.add_child(hammer_node)
	_vm_box(hammer_node, Vector3(0.013, 0.030, 0.016), Vector3(0, 0.012, -0.008), Vector3(deg_to_rad(18), 0, 0), dk)
	_vm_box(hammer_node, Vector3(0.016, 0.008, 0.026), Vector3(0, 0.023, -0.019), Vector3(deg_to_rad(28), 0, 0), dk)
	for i in 3:  # thumb serrations
		_vm_box(hammer_node, Vector3(0.017, 0.0025, 0.004), Vector3(0, 0.0275 - i * 0.0022, -0.014 - i * 0.006), Vector3(deg_to_rad(28), 0, 0), gm)
	# --- Trigger + guard ---
	_vm_limb(gun, Vector3(0, -0.048, -0.030), Vector3(0, -0.072, -0.038), 0.005, 0.004, dk)
	_vm_ring(gun, 0.023, 0.0295, Vector3(0, -0.062, -0.020), Vector3(0, PI * 0.5, 0), gm)
	# --- Grip: raked, rounded, olive side panels (flat, not discs) ---
	_vm_limb(gun, Vector3(0, -0.048, -0.058), Vector3(0, -0.148, -0.092), 0.024, 0.027, dk)
	_vm_ball(gun, 0.028, Vector3(-0.016, -0.102, -0.078), Vector3(0.38, 1.55, 0.95), Vector3(deg_to_rad(17), 0, 0), olive)
	_vm_ball(gun, 0.028, Vector3(0.016, -0.102, -0.078), Vector3(0.38, 1.55, 0.95), Vector3(deg_to_rad(17), 0, 0), olive)
	_vm_ball(gun, 0.027, Vector3(0, -0.152, -0.094), Vector3(0.95, 0.50, 1.05), Vector3(deg_to_rad(17), 0, 0), dk)  # butt cap
	# --- Cylinder: swing-out pivot at the crane (front-bottom),
	# spin node indexes 72 deg/shot. Pentagon prism (5 flats, one per
	# chamber): a 5-segment CylinderMesh already has face normals at
	# the chamber angles once its axis is rotated to +Z -- do NOT add
	# a Z euler on top (that was the bug: it tipped the prism sideways
	# into a huge block). ---
	rev_cyl_pivot = Node3D.new()
	rev_cyl_pivot.position = Vector3(0, -0.038, 0.042)
	gun.add_child(rev_cyl_pivot)
	# Crane/yoke arm from frame to cylinder front (swings with it)
	_vm_box(rev_cyl_pivot, Vector3(0.020, 0.045, 0.018), Vector3(0, 0.018, 0.002), Vector3.ZERO, gm)
	rev_cyl_spin = Node3D.new()
	rev_cyl_spin.position = Vector3(0, 0.040, -0.042)  # cylinder center (0, 0.002, 0)
	rev_cyl_spin.rotation.z = rev_spin
	rev_cyl_pivot.add_child(rev_cyl_spin)
	var cyl := rev_cyl_spin
	_gl_cyl(cyl, 0.032, 0.056, Vector3.ZERO, cyl_mat, 5)  # pentagon body
	_gl_cyl(cyl, 0.033, 0.006, Vector3(0, 0, 0.026), gm, 5)   # front chamfer ring
	_gl_cyl(cyl, 0.033, 0.006, Vector3(0, 0, -0.026), gm, 5)  # rear chamfer ring
	_gl_cyl(cyl, 0.006, 0.075, Vector3(0, 0, 0.004), dk, 10)  # center pin / ejector
	_gl_cyl(cyl, 0.011, 0.005, Vector3(0, 0, -0.030), dk, 10)  # ratchet star
	for i in 5:  # flute grooves along the pentagon vertices
		var va := deg_to_rad(-90.0 + i * 72.0)
		_vm_box(cyl, Vector3(0.009, 0.007, 0.042), Vector3(cos(va), sin(va), 0) * 0.0295, Vector3(0, 0, va - PI * 0.5), dk)
	rev_bases = []
	for i in 5:
		var a := deg_to_rad(90.0 + i * 72.0)
		var cp := Vector3(cos(a), sin(a), 0) * 0.018
		# Chamber mouth at the front face
		_gl_cyl(cyl, 0.0085, 0.004, cp + Vector3(0, 0, 0.0285), bore_mat, 12)
		# Brass case head at the rear face (visible on swing-out)
		var bg := Node3D.new()
		bg.position = cp
		cyl.add_child(bg)
		_gl_cyl(bg, 0.008, 0.005, Vector3(0, 0, -0.0285), brass, 12)
		_gl_cyl(bg, 0.003, 0.003, Vector3(0, 0, -0.0315), dk, 8)  # primer
		rev_bases.append(bg)
	_rev_update_bases(ammo[cur] if ammo.size() > cur else 5)
	return gun


# Procedural Winchester-style pump shotgun (Model 1897/1887 family
# look: exposed hammer, tube magazine, heat shield). GRAY furniture
# (stock + pump forend) per Logan, blued steel barrel/receiver.
# Pump forend is its own node so it slides on pump + reload rack.
func _build_shotgun() -> Node3D:
	var gun := Node3D.new()
	var steel := _vm_mat(Color(0.30, 0.32, 0.36))
	var dk := _vm_mat(Color(0.14, 0.15, 0.17))
	var gray := _vm_mat(Color(0.54, 0.56, 0.59))   # gray furniture
	var gray_dk := _vm_mat(Color(0.34, 0.36, 0.39))
	var orange := _vm_mat(Color(0.878, 0.482, 0.165))
	var bore_mat := _vm_mat(Color(0.03, 0.03, 0.035))
	var brass := _vm_mat(Color(0.85, 0.65, 0.25))
	# Receiver (rail top y=0.068 for the red dot) + ejection port
	_vm_box(gun, Vector3(0.052, 0.095, 0.24), Vector3(0, 0.012, -0.03), Vector3.ZERO, steel)
	_vm_box(gun, Vector3(0.056, 0.020, 0.20), Vector3(0, 0.058, -0.02), Vector3.ZERO, dk)
	_vm_box(gun, Vector3(0.038, 0.010, 0.16), Vector3(0, 0.063, 0.0), Vector3.ZERO, dk)
	_vm_box(gun, Vector3(0.004, 0.034, 0.085), Vector3(-0.027, 0.022, 0.01), Vector3.ZERO, bore_mat)
	_vm_box(gun, Vector3(0.004, 0.020, 0.050), Vector3(0.027, 0.010, -0.05), Vector3.ZERO, dk)
	# Barrel (axis y=0.038) + muzzle + bead sight
	_gl_cyl(gun, 0.017, 0.52, Vector3(0, 0.038, 0.33), steel, 18)
	_gl_cyl(gun, 0.019, 0.035, Vector3(0, 0.038, 0.575), dk, 18)
	_gl_cyl(gun, 0.009, 0.006, Vector3(0, 0.038, 0.594), bore_mat, 12)
	# Heat shield over rear barrel: vented sleeve with hole dots
	_gl_cyl(gun, 0.023, 0.24, Vector3(0, 0.038, 0.22), dk, 18)
	for i in 6:
		for sx in [-1.0, 1.0]:
			_vm_ball(gun, 0.0045, Vector3(sx * 0.020, 0.048, 0.13 + i * 0.036), Vector3.ONE, Vector3.ZERO, bore_mat)
	# Tube magazine under barrel + cap + loading port underside
	_gl_cyl(gun, 0.014, 0.46, Vector3(0, -0.012, 0.30), steel, 16)
	_gl_cyl(gun, 0.016, 0.025, Vector3(0, -0.012, 0.535), dk, 16)
	_vm_box(gun, Vector3(0.030, 0.012, 0.10), Vector3(0, -0.038, 0.02), Vector3.ZERO, dk)
	# Pump forend (gray, ribbed) -- slides on pump action
	sg_pump_node = Node3D.new()
	sg_pump_node.position = Vector3(0, -0.012, 0.20)
	gun.add_child(sg_pump_node)
	_gl_cyl(sg_pump_node, 0.027, 0.17, Vector3.ZERO, gray, 18)
	for i in 7:
		_gl_cyl(sg_pump_node, 0.0295, 0.011, Vector3(0, 0, -0.066 + i * 0.022), gray_dk, 18)
	_vm_limb(gun, Vector3(-0.018, -0.005, 0.10), Vector3(-0.018, -0.005, 0.20), 0.004, 0.004, dk)
	_vm_limb(gun, Vector3(0.018, -0.005, 0.10), Vector3(0.018, -0.005, 0.20), 0.004, 0.004, dk)
	# Exposed hammer at rear top + thumb spur
	hammer_node = Node3D.new()
	hammer_node.position = Vector3(0, 0.028, -0.145)
	gun.add_child(hammer_node)
	_vm_box(hammer_node, Vector3(0.012, 0.030, 0.015), Vector3(0, 0.014, -0.007), Vector3(deg_to_rad(24), 0, 0), dk)
	_vm_box(hammer_node, Vector3(0.016, 0.008, 0.024), Vector3(0, 0.028, -0.019), Vector3(deg_to_rad(32), 0, 0), dk)
	# Trigger + guard
	_vm_limb(gun, Vector3(0, -0.038, -0.055), Vector3(0, -0.062, -0.062), 0.005, 0.004, dk)
	_vm_ring(gun, 0.024, 0.030, Vector3(0, -0.055, -0.045), Vector3(0, PI * 0.5, 0), steel)
	# Gray stock: wrist grip + buttstock + buttplate
	_vm_limb(gun, Vector3(0, -0.030, -0.13), Vector3(0, -0.115, -0.20), 0.026, 0.030, gray)
	_vm_box(gun, Vector3(0.042, 0.100, 0.26), Vector3(0, -0.050, -0.32), Vector3(deg_to_rad(-7), 0, 0), gray)
	_vm_ball(gun, 0.040, Vector3(0, -0.075, -0.40), Vector3(0.52, 1.05, 1.35), Vector3(deg_to_rad(-7), 0, 0), gray)
	_vm_box(gun, Vector3(0.046, 0.130, 0.020), Vector3(0, -0.068, -0.455), Vector3(deg_to_rad(-7), 0, 0), dk)
	_vm_box(gun, Vector3(0.050, 0.030, 0.10), Vector3(0, 0.018, -0.20), Vector3(deg_to_rad(-7), 0, 0), gray_dk)
	return gun


# Moving action parts per weapon: bolt + charging handle cycle on
# AR/SMG/GL/LMG (visible on the shooter's-right side, local -X).
# Pistol slide cycles via shader, revolver/shotgun hammers pivot,
# GL drum + revolver cylinder index, shotgun
# pump racks, casings eject -- every weapon visibly cycles.
func _build_action_parts() -> void:
	if cur in [3, 5, 6, 8, 9, 12, 13, 14]:
		return  # slide shader / hammer pivot already built
	bolt_node = Node3D.new()
	var homes := {0: Vector3(-0.034, 0.032, 0.0), 1: Vector3(-0.032, 0.030, 0.02),
		2: Vector3(-0.052, 0.025, -0.02), 4: Vector3(-0.052, 0.0, -0.10), 7: Vector3(-0.026, 0.035, -0.02)}
	if cur == 10:
		homes[10] = Vector3(-0.028, 0.030, -0.03)
	if cur == 11:
		homes[11] = Vector3(-0.032, 0.020, -0.02)
	if cur == 15:
		homes[15] = Vector3(-0.032, 0.028, -0.02)
	bolt_home = homes.get(cur, Vector3.ZERO)
	bolt_node.position = bolt_home
	gun_model.add_child(bolt_node)
	var dk := _vm_mat(Color(0.13, 0.14, 0.16))
	var orange := _vm_mat(Color(0.878, 0.482, 0.165))
	var brass := _vm_mat(Color(0.85, 0.65, 0.25))
	_vm_box(bolt_node, Vector3(0.014, 0.028, 0.075), Vector3.ZERO, Vector3.ZERO, dk)
	_vm_box(bolt_node, Vector3(0.016, 0.012, 0.030), Vector3(-0.004, 0.012, -0.045), Vector3.ZERO, orange)
	_vm_box(bolt_node, Vector3(0.010, 0.018, 0.020), Vector3(0.0, -0.005, 0.045), Vector3.ZERO, brass)

func _build_viewmodel() -> void:
	if viewmodel:
		viewmodel.queue_free()
	viewmodel = Node3D.new()  # root at camera origin; gun+arms offset inside
	cam.add_child(viewmodel)
	lmg_mag_node = null
	lmg_belt_node = null
	sg_pump_node = null
	bolt_node = null
	hammer_node = null
	action_t = 0.0
	rev_cyl_pivot = null
	rev_cyl_spin = null
	thunder_breech = null
	ds_breech = null
	rpg_warhead_node = null
	burst_left = 0
	match cur:
		4: gun_model = _build_lmg()
		5: gun_model = _build_revolver()
		6: gun_model = _build_shotgun()
		7: gun_model = _build_smart_pistol()
		8: gun_model = _build_double_sniper()
		9: gun_model = _build_thunder()
		10: gun_model = _build_burst_pistol()
		11: gun_model = _build_ak()
		12: gun_model = _build_big_revolver()
		13: gun_model = _build_rpg()
		14: gun_model = _build_auto_gl()
		15: gun_model = _build_dmr()
		_: gun_model = (load(WEAPON_MODELS[cur]) as PackedScene).instantiate()
	gun_model.rotation.y = PI  # file forward +Z -> camera -Z
	gun_model.scale = Vector3.ONE * VM_SCALE[cur]
	gun_model.position = VM_HIP[cur]
	gun_base_pos = VM_HIP[cur]
	viewmodel.add_child(gun_model)
	if cur < 4:
		_apply_gun_shader()
	else:
		gun_shader = null
	_build_arms()  # procedural hands/arms, children of the gun
	_build_sight()
	_build_attachments()
	_build_mag_prop()
	_build_gl_drum()
	_build_action_parts()
	muzzle = Marker3D.new()
	muzzle.position = VM_HIP[cur] + Vector3(0, 0.03, VM_MUZZLE_Z[cur])
	viewmodel.add_child(muzzle)
	_build_flash()
	# FP arms/gun must not cast the (giant, wrong) shadow -- the
	# shadows-only pilot body does that.
	_no_shadow(viewmodel)
	if shield_node and is_instance_valid(shield_node):
		_no_shadow(shield_node)

# Muzzle flash: two crossed unshaded quads + a brief point light.
# Cheap, low-poly, reads well at phone resolution.
func _build_flash() -> void:
	flash = Node3D.new()
	flash.visible = false
	viewmodel.add_child(flash)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.72, 0.25, 0.9)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.no_depth_test = false
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	for i in 2:
		var mi := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(1, 1)
		q.material = mat
		mi.mesh = q
		mi.rotation.z = i * PI * 0.5
		flash.add_child(mi)
	var core := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.32
	sm.height = 0.64
	var cmat := StandardMaterial3D.new()
	cmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cmat.albedo_color = Color(1.0, 0.92, 0.6, 0.95)
	cmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	sm.material = cmat
	core.mesh = sm
	flash.add_child(core)
	flash_light = OmniLight3D.new()
	flash_light.light_color = Color(1.0, 0.7, 0.35)
	flash_light.light_energy = 2.2
	flash_light.omni_range = 6.0
	flash.add_child(flash_light)

func _eject_casing() -> void:
	if cur in [2, 5, 8, 9, 12, 13, 14]:
		return  # GL/revolver/break-action: no casing ejected per shot
	if casing_mesh == null:
		casing_mesh = BoxMesh.new()
		casing_mesh.size = Vector3(0.012, 0.012, 0.035)
		var bm := StandardMaterial3D.new()
		bm.albedo_color = Color(0.85, 0.65, 0.25)
		bm.metallic = 0.7
		bm.roughness = 0.35
		casing_mesh.material = bm
	# Pool cap: recycle oldest
	if casings.size() >= 24:
		var old: Dictionary = casings.pop_front()
		(old["node"] as Node).queue_free()
	var node := MeshInstance3D.new()
	node.mesh = casing_mesh
	if cur == 6:
		node.scale = Vector3(1.8, 1.8, 1.6)  # fat shotgun hull
	get_parent().add_child(node)
	# Ejection port: right side of receiver, slightly above gun line
	var port: Vector3 = cam.global_position \
		+ cam.global_transform.basis.x * (0.16 if not ads else 0.05) \
		+ cam.global_transform.basis.y * -0.10 \
		- cam.global_transform.basis.z * 0.45
	node.global_position = port
	var vel: Vector3 = cam.global_transform.basis.x * randf_range(1.4, 2.2) \
		+ cam.global_transform.basis.y * randf_range(1.6, 2.4) \
		+ cam.global_transform.basis.z * randf_range(0.2, 0.7)
	casings.append({"node": node, "vel": vel,
		"spin": Vector3(randf_range(-18, 18), randf_range(-18, 18), randf_range(-18, 18)),
		"life": 0.85})

# Spring recoil integration + flash/casing lifetimes. Runs every physics
# frame so recovery continues through reload/ADS transitions.
func _update_firing_anim(delta: float) -> void:
	var r: Dictionary = RECOIL[cur]
	var stiff: float = float(r["stiff"])
	var damp := 2.0 * sqrt(stiff) * 0.82  # slightly underdamped: snappy settle
	recoil_vel += (-recoil_pos * stiff - recoil_vel * damp) * delta
	recoil_pos += recoil_vel * delta
	recoil_rot_vel += (-recoil_rot * stiff - recoil_rot_vel * damp) * delta
	recoil_rot += recoil_rot_vel * delta
	# Cap sustained-fire accumulation so full-auto climbs but stays readable
	recoil_pos.z = minf(recoil_pos.z, 0.16)
	recoil_pos.y = minf(recoil_pos.y, 0.07)
	recoil_rot.x = minf(recoil_rot.x, 0.30)
	cam_kick_vel += (-cam_kick * 160.0 - cam_kick_vel * 2.0 * sqrt(160.0) * 0.85) * delta
	cam_kick += cam_kick_vel * delta
	if flash_t > 0.0:
		flash_t -= delta
		if flash_t <= 0.0 and flash:
			flash.visible = false
	for i in range(casings.size() - 1, -1, -1):
		var c: Dictionary = casings[i]
		c["life"] = float(c["life"]) - delta
		var node := c["node"] as MeshInstance3D
		if float(c["life"]) <= 0.0 or not is_instance_valid(node):
			if is_instance_valid(node):
				node.queue_free()
			casings.remove_at(i)
			continue
		var vel: Vector3 = c["vel"]
		vel.y -= 9.8 * delta
		c["vel"] = vel
		node.global_position += vel * delta
		node.rotation += (c["spin"] as Vector3) * delta
		if float(c["life"]) < 0.2:
			node.scale = Vector3.ONE * (float(c["life"]) / 0.2)

func _process(delta: float) -> void:
	# Gyro aim (Settings, default OFF; mode 1 = ADS-only, 2 = always).
	# Axis signs are per spec and MUST be verified on the Pixel.
	var mode := int(_s("gyro_mode", 0))
	if mode <= 0 or embarked or game == null:
		prev_ads_gyro = ads
		return
	if game.has_method("pad_mode") and game.pad_mode():
		return
	if mode == 1 and not ads:
		prev_ads_gyro = ads
		return
	var g := Input.get_gyroscope()
	if ads and not prev_ads_gyro:
		gyro_cal_t = 0.4
		gyro_cal_sum = Vector3.ZERO
		gyro_cal_n = 0
	prev_ads_gyro = ads
	if gyro_cal_t > 0.0:
		gyro_cal_t -= delta
		if g.length() < 0.05:
			gyro_cal_sum += g
			gyro_cal_n += 1
		if gyro_cal_t <= 0.0 and gyro_cal_n > 0:
			gyro_bias = gyro_cal_sum / float(gyro_cal_n)
		return
	g -= gyro_bias
	if g.length() < 0.015:
		return
	var sens := clampf(float(_s("gyro_sens", 1.4)), 0.5, 3.0)
	var inv := -1.0 if bool(_s("gyro_invert", false)) else 1.0
	yaw -= g.y * sens * inv * delta
	pitch = clamp(pitch - g.x * sens * inv * delta * invert_sign(), -1.45, 1.45)

func _unhandled_input(event: InputEvent) -> void:
	if embarked:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw -= event.relative.x * 0.0022 * aim_slowdown
		pitch = clamp(pitch - event.relative.y * 0.0022 * aim_slowdown * invert_sign(), -1.45, 1.45)
	if event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		if not DisplayServer.is_touchscreen_available():
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _touch() -> Dictionary:
	if hud == null:
		hud = get_tree().get_first_node_in_group("hud")
	if hud:
		return hud.touch_state
	return {}

func _physics_process(delta: float) -> void:
	if embarked:
		return
	if game and bool(game.get("awaiting_respawn")):
		velocity = Vector3.ZERO
		return
	_update_health_regen(delta)
	_update_shadow_body()
	var t := _touch()
	hmg_cd = maxf(hmg_cd - delta, 0.0)
	_burn_tick(delta)
	shield_hit_t = maxf(shield_hit_t - delta, 0.0)
	hmg_mount_grace = maxf(hmg_mount_grace - delta, 0.0)
	if hmg_mounted:
		_hmg_mounted_process(delta, t)
		return
	_update_hmg_mount(delta, t)
	# Aim assist target + slowdown for this frame's look input
	_update_aim_assist()
	# Look: gamepad right stick + touch drag (hud feeds look_delta)
	var look: Vector2 = game.pad_look_vector()
	var look_input := look
	if look.length() > 0.0:
		var ads_mult := clampf(float(_s("alc_ads_mult", 0.75)), 0.5, 1.0) if ads else 1.0
		var yaw_rate := deg_to_rad(clampf(float(_s("alc_yaw", 300.0)), 180.0, 450.0))
		var pitch_rate := deg_to_rad(clampf(float(_s("alc_pitch", 250.0)), 150.0, 360.0))
		var ls: float = float(game.settings["pad_sens"]) * ads_mult * aim_slowdown
		yaw -= look.x * yaw_rate * ls * delta
		pitch = clamp(pitch - look.y * pitch_rate * ls * delta * invert_sign(), -1.45, 1.45)
	if t.has("look_delta"):
		var ld: Vector2 = t["look_delta"]
		if ld.length() > 0.5:
			look_input += ld.normalized()
		last_touch_input = true
		var ts: float = 0.004 * float(game.settings["touch_sens"]) * aim_slowdown
		if bool(_s("touch_look_accel", false)):
			ts *= 1.0 + minf(ld.length() / 200.0, 1.0) * 0.6
		yaw -= ld.x * ts
		pitch = clamp(pitch - ld.y * ts * invert_sign(), -1.45, 1.45)
		t["look_delta"] = Vector2.ZERO
	# Rotational assist while strafing/moving or looking
	var move_speed := Vector2(velocity.x, velocity.z).length()
	_apply_rotational_assist(delta, look_input, move_speed > 1.2)
	rotation.y = yaw
	cam.rotation.x = pitch + cam_kick

	# Move input
	var input2: Vector2 = game.pad_move_vector()
	if Input.is_key_pressed(KEY_A): input2.x -= 1.0
	if Input.is_key_pressed(KEY_D): input2.x += 1.0
	if Input.is_key_pressed(KEY_W): input2.y -= 1.0
	if Input.is_key_pressed(KEY_S): input2.y += 1.0
	if t.has("move"):
		var mv: Vector2 = t["move"]
		if mv.length() > 0.1:
			last_touch_input = true
			var ml := mv.length()
			var shaped := clampf((ml - 0.08) / (0.95 - 0.08), 0.0, 1.0)
			input2 = mv.normalized() * pow(shaped, 1.15)
	input2 = input2.limit_length(1.0)
	var wish := (transform.basis * Vector3(input2.x, 0, input2.y))
	wish.y = 0.0
	if wish.length() > 0.01:
		wish = wish.normalized() * input2.length()

	var crouch_raw: bool = Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_C) or game.pad_pressed("crouch") or bool(t.get("crouch", false))
	if bool(t.get("crouch", false)):
		last_touch_input = true
	var crouching := false
	if bool(_s("crouch_toggle", false)):
		if crouch_raw and not prev_crouch:
			crouch_toggle_state = not crouch_toggle_state
		crouching = crouch_toggle_state
	else:
		crouch_toggle_state = false
		crouching = crouch_raw
	crouch_held = crouching
	# Auto-sprint (Logan): moving forward sprints automatically, no sprint
	# button/toggle. Controller LS click / Shift are no longer required
	# (LS click stays mapped harmlessly, e.g. Titan dash).
	# B2: TF2 sprint cone -- full stick, not backpedalling. Strafe-
	# running to a wall keeps sprint speed; pure backpedal walks.
	var sprint_btn: bool = Input.is_key_pressed(KEY_SHIFT) or game.pad_pressed("sprint")
	if sprint_btn and not prev_sprint_btn:
		sprint_toggle_state = not sprint_toggle_state
	prev_sprint_btn = sprint_btn
	var sprint_mode := int(_s("sprint_mode", 0))  # 0 auto / 1 hold / 2 toggle
	var sprinting: bool = input2.length() > 0.85 and input2.y < 0.35
	if sprint_mode == 1 and not last_touch_input:
		sprinting = sprinting and sprint_btn
	elif sprint_mode == 2:
		sprinting = sprinting and sprint_toggle_state
	var speed := SPRINT if sprinting else WALK
	if _stim_speed():
		# Stim vastly stronger (Logan 2026-12-19): 2.15x ground
		# speed -- sprint 8.6 -> 18.5 m/s, walk 5.6 -> 12.0 m/s.
		speed *= 2.15
	if ads:
		# Gunrunner: much less ADS slowdown (0.55 -> 0.85 of move speed)
		if _mod_is(1):
			speed *= 0.95 if (cur == 4 and amped_weapon == 4) else 0.85
		else:
			speed *= 0.70 if (cur == 4 and amped_weapon == 4) else 0.55
	if cur == 4 and amped_weapon != 4:
		speed *= 0.88  # LMG is heavy: slightly slower movement (amped: no penalty)
	if shield_active:
		speed *= 0.55  # shield out: much slower
	speed *= _legs_mult()  # Prosthetic Legs +10%

	var on_floor := is_on_floor()
	if on_floor and not was_on_floor:
		ground_time = 0.0  # landing: keep horizontal momentum (slide/bhop out of it)
		# B7: landing dip proportional to fall speed, capped 0.09 m.
		land_dip = clampf(-prev_vy * 0.008, 0.0, 0.09) * clampf(float(_s("camera_fx", 1.0)), 0.0, 1.0)
		var fall_speed := -prev_vy
		_haptic(int(clampf(10.0 + fall_speed, 10.0, 35.0)), clampf(0.3 + fall_speed * 0.04, 0.3, 0.8))
		# Slant boost: steep down-ramp landing converts fall to speed.
		var fn_land := get_floor_normal()
		var slope_ang := rad_to_deg(acos(clampf(fn_land.y, -1.0, 1.0)))
		if fall_speed > 4.0 and slope_ang >= 25.0 and slope_ang <= 50.0:
			var downhill := (Vector3.DOWN - fn_land * Vector3.DOWN.dot(fn_land)).normalized()
			var hv_land := Vector3(velocity.x, 0, velocity.z)
			var heading_ok := hv_land.length() < 1.0 or hv_land.normalized().dot(Vector3(downhill.x, 0, downhill.z).normalized()) > 0.5
			if heading_ok:
				var gain := fall_speed * 0.55 * sin(deg_to_rad(slope_ang)) / sin(deg_to_rad(35.0))
				gain *= clampf(1.0 - (hv_land.length() - 14.0) / 8.0, 0.2, 1.0)
				velocity.x += downhill.x * gain
				velocity.z += downhill.z * gain
				velocity.y = maxf(velocity.y, -1.5)
				slide_boost_timer = 0.0
				land_dip *= 0.5
				_net_event("slant_boost")
		# Landing roll: big fall + crouch keeps 85% speed, no dip.
		elif fall_speed > 9.0 and (crouching or crouch_buffer > 0.0):
			roll_t = 0.45
			velocity.x *= 0.85
			velocity.z *= 0.85
			land_dip = 0.0
			_net_event("landing_roll")
	if not on_floor:
		prev_vy = velocity.y  # last airborne fall speed for landing dip
	if sliding <= 0.0:
		land_dip = move_toward(land_dip, 0.0, delta * 0.72)  # recover; paused mid-slide so the eye never rises while sliding (Logan)
	move_clock += delta
	crouch_buffer = maxf(crouch_buffer - delta, 0.0)
	grapple_buffer = maxf(grapple_buffer - delta, 0.0)
	jump_kick_t = maxf(jump_kick_t - delta, 0.0)
	roll_t = maxf(roll_t - delta, 0.0)
	fov_punch = move_toward(fov_punch, 0.0, delta * 10.0)
	booster_t = maxf(booster_t - delta, 0.0)
	booster_cd = maxf(booster_cd - delta, 0.0)
	flick_cd = maxf(flick_cd - delta, 0.0)
	bump_cd = maxf(bump_cd - delta, 0.0)
	crouch_kick_t = maxf(crouch_kick_t - delta, 0.0)
	half_slide_t = maxf(half_slide_t - delta, 0.0)
	wall_coyote = maxf(wall_coyote - delta, 0.0)
	crouch_held_t = crouch_held_t + delta if crouching else 0.0
	if not crouching:
		bump_suppress = false
	was_on_floor = on_floor
	if on_floor:
		coyote = 0.12
		jumps = 0
		wallrun_t = 0.0
		wallrun_grace = 0.0
		was_wall_running = false
		wall_hanging = false
		wall_hang_t = 0.0
		wall_hang_used = false
		ground_time += delta
	else:
		coyote -= delta
	slide_cooldown = maxf(slide_cooldown - delta, 0.0)
	slide_boost_timer = maxf(slide_boost_timer - delta, 0.0)
	var hvel := Vector3(velocity.x, 0, velocity.z)
	var hspeed := hvel.length()

	# Jump input (plain tap/hold jumps immediately, buffered 0.18 s).
	# Optional (Settings, default on): releasing the slide/crouch
	# button while sliding -- or within a short grace after it ends --
	# jumps, giving a slide-hop on release. Releasing crouch while
	# standing/walking slowly never jumps: it requires an active or
	# very recent slide at speed.
	var jump_now: bool = Input.is_key_pressed(KEY_SPACE) or game.pad_pressed("jump") or bool(t.get("jump", false))
	var jump_edge := jump_now and not prev_jump
	prev_jump = jump_now
	if sliding > 0.0:
		slide_recent = 0.30
	else:
		slide_recent = maxf(slide_recent - delta, 0.0)
	var crouch_released := prev_crouch and not crouching
	var crouch_edge := crouching and not prev_crouch
	prev_crouch = crouching
	# A4 half-slide: crouch pressed just before/after touchdown.
	if crouch_edge:
		crouch_buffer = _buffer_window()
		if jump_kick_t > 0.0 and is_wall_running_now:
			crouch_kick_t = 0.10
			jump_buffer = 0.10 * _forgive()
	if crouch_edge and (not on_floor or ground_time <= 0.12):
		half_slide_t = 0.12 * _forgive()
	var tech_now: bool = bool(t.get("tech", false))
	if tech_now and not tech_prev:
		last_touch_input = true
		if is_wall_running_now:
			crouch_kick_t = 0.10
			jump_buffer = 0.10 * _forgive()
		elif not on_floor:
			jump_buffer = 0.18 * _forgive()
		else:
			crouch_buffer = _buffer_window()
	tech_prev = tech_now
	if jump_edge:
		jump_buffer = 0.18 * _forgive()
		if is_wall_running_now:
			jump_kick_t = 0.06 * _forgive()
	elif crouch_released and bool(game.settings.get("slide_release_jump", true)) \
			and on_floor and slide_recent > 0.0 and hspeed > SLIDE_MIN_SPEED:
		jump_buffer = 0.18 * _forgive()
		coyote = maxf(coyote, 0.05)
	else:
		jump_buffer = maxf(jump_buffer - delta, 0.0)



	# Slide (TF2): crouch above walk speed. The boost is
	# granted once at slide start, then friction continuously decays
	# speed until the finite slide ends -- even if the button is still
	# held, dropping into crouch. A ~1.8 s slideboost timer (TF2) means
	# chained slides preserve momentum without re-boosting; releasing
	# the button re-arms a grounded slide, and jumping out (slide-hop)
	# re-enters the slide on landing while crouch is held.
	if not crouching:
		slide_input_consumed = false
		slide_hop_armed = false
	var half_slide := half_slide_t > 0.0 and slide_boost_timer > 0.0
	var slide_gate := 4.5 if bool(_s("slide_assist", false)) else SLIDE_MIN_SPEED
	if on_floor and (crouching or crouch_buffer > 0.0) and sliding <= 0.0 and not shield_active \
			and (not slide_input_consumed or slide_hop_armed or half_slide) \
			and (slide_cooldown <= 0.0 or half_slide) and hspeed > slide_gate:
		# A4: half-slide = shorter slide, no boost (timer governs),
		# entered instantly on a landing-timed crouch press.
		sliding = 0.55 if half_slide else SLIDE_TIME
		if half_slide:
			# No extra land_dip here: dip recovery read as a camera
			# kick-up at slide start (Logan). Landing dip itself stays.
			half_slide_t = 0.0
		slide_input_consumed = true
		crouch_buffer = 0.0
		roll_t = 0.0  # no forced pitch while sliding (Logan)
		if ground_time <= delta * 1.5:
			land_dip = 0.0  # landed this frame: dip never rendered, drop it so it can't recover upward mid-slide
		_haptic(10, 0.25)
		_net_event("slide")
		slide_hop_armed = false
		if slide_boost_timer <= 0.0:
			slide_boost_timer = SLIDE_BOOST_TIMER
			var d := hvel.normalized()
			var sb := _passive() == 0
			# A1 soft cap: boost gain diminishes with speed instead of
			# clamping (full +1.6 at 11 m/s, ~15% of it at 25 m/s).
			# B6: stim raises slide numbers so stim strings chain.
			# Stim slide (2026-12-19): +3.2 add (4.8 total before
			# diminishing gain_scale) and 17.5 m/s floor below
			# (20.1 with Slide Boosters passive).
			var add := _legs_mult() * (SLIDE_BOOST_ADD + (1.8 if sb else 0.0) + (3.2 if _stim_speed() else 0.0))
			var gain_scale := clampf(1.0 - (maxf(hspeed, 11.0) - 11.0) / 14.0, 0.15, 1.0)
			var floor_speed := (SLIDE_BOOST + (2.6 if sb else 0.0) + (6.5 if _stim_speed() else 0.0)) * _legs_mult()
			var boosted := maxf(floor_speed, hspeed + add * gain_scale)
			velocity.x = d.x * boosted
			velocity.z = d.z * boosted
			hvel = Vector3(velocity.x, 0, velocity.z)
			hspeed = hvel.length()
	var slide_active := sliding > 0.0
	if slide_active:
		sliding -= delta
		hvel = Vector3(velocity.x, 0, velocity.z)
		hspeed = hvel.length()
		if not on_floor:
			# Slid off a ledge: landing crouched re-enters the slide.
			sliding = 0.0
			slide_active = false
			slide_hop_armed = true
			slide_cooldown = 0.0
		elif not crouching or sliding <= 0.0 or hspeed < 3.6:
			sliding = 0.0
			slide_active = false
			slide_hop_armed = false
			slide_cooldown = SLIDE_COOLDOWN
			# Brief friction grace so the remaining boost carries into
			# a run/crouch exit instead of being eaten in one frame.
			ground_time = minf(ground_time, 0.0)
	if slide_active:
		# A5 slope-aware slide: gravity along the floor tangent, so
		# downhill slides gain speed and uphill slides bleed it.
		var fn := get_floor_normal()
		if fn.y < 0.999:
			var gvec := Vector3.DOWN * GRAVITY
			var tangent := gvec - fn * gvec.dot(fn)
			velocity.x += tangent.x * delta
			velocity.z += tangent.z * delta
			hvel = Vector3(velocity.x, 0, velocity.z)
			hspeed = hvel.length()
		# Slide friction: boost only at start, then continuous decay
		# (B3 softened: 1.1 + 7% of speed) until the slide ends.
		# Steering bends direction while preserving the decaying speed.
		# Stim slides also bleed speed at ~half rate, so the
		# bigger boost carries through the whole slide.
		var ns := maxf(hspeed - delta * (1.1 + hspeed * 0.07) * (0.55 if _stim_speed() else 1.0), 0.0)
		if wish.length() > 0.1 and hspeed > 0.1:
			var bent := hvel.normalized().slerp(wish.normalized(), clampf(delta * 1.6, 0.0, 1.0)).normalized()
			velocity.x = bent.x * ns
			velocity.z = bent.z * ns
		elif hspeed > 0.1:
			velocity.x = hvel.normalized().x * ns
			velocity.z = hvel.normalized().z * ns
	elif crouching and on_floor:
		speed *= 0.5
	# Eye height (Logan): sliding keeps the shipped dip depth
	# (0.70 -> 0.30, a 0.40 m drop, same eye as crouch) on a gentle
	# critically-damped spring -- zero starting velocity, eases
	# in/out, never overshoots, so no pop up on entry or exit.
	# Peak eye speed on slide entry/exit is ~0.82 m/s
	# (~14 mm/frame at 60 Hz).
	var cam_target := 0.30 if (slide_active or (crouching and on_floor)) else 0.7
	if cam_target > 0.3 and capsule_h < 1.79 and not _can_stand():
		cam_target = 0.3  # under a ceiling: stay at slide/crouch height, no snap clamp
	var cam_omega := 5.5
	cam_y_vel += (cam_omega * cam_omega * (cam_target - cam_base_y) - 2.0 * cam_omega * cam_y_vel) * delta
	cam_base_y += cam_y_vel * delta
	cam.position.y = cam_base_y - land_dip
	# B4 capsule shrink: slide/crouch actually lowers the body (feet
	# stay planted) so slides fit under obstacles; standing back up
	# waits for headroom instead of clipping ceilings.
	if capsule_shape:
		var want_h := 1.15 if (slide_active or (crouching and on_floor)) else 1.8
		if want_h > capsule_h + 0.01 and not _can_stand():
			want_h = capsule_h
		capsule_h = move_toward(capsule_h, want_h, delta * 6.0)
		capsule_shape.height = capsule_h
		capsule_col.position.y = -(1.8 - capsule_h) * 0.5

	# Wall-run (contact only, per Logan): no long-range magnet attach.
	# Detection is physical wall contact (slide collisions from the last
	# move_and_slide) plus very short side rays (0.52 m; capsule radius is
	# 0.35, so this is "against the wall", not near it). Attach is generous
	# once touching: the old code required hspeed>3.5, a near-parallel
	# normal and picked the best-scoring of 40 long rays, so touching a
	# wall often did nothing. Now any airborne contact at reasonable speed
	# that is not straight head-on starts the run. Releasing the joystick
	# (no move input) detaches immediately.
	var wall_running := false
	var wall_candidate := {}
	walljump_cd = maxf(walljump_cd - delta, 0.0)
	var move_input := input2.length()
	var prev_was_wall_running := was_wall_running
	# Detach hysteresis: release must be <0.10 sustained >0.05 s so
	# analog noise cannot flicker Logan's stick-release rule.
	if move_input < 0.10:
		wall_detach_t += delta
	else:
		wall_detach_t = 0.0
	var stick_released := move_input < 0.10 and wall_detach_t > 0.05
	if was_wall_running and wish.length() > 0.5 and hspeed > 1.0 and wish.normalized().dot(hvel.normalized()) < -0.5:
		wall_dir_detach_t += delta
	else:
		wall_dir_detach_t = 0.0
	if wall_dir_detach_t > 0.08:
		stick_released = true
	if stick_released and not wall_hanging:
		# Joystick released: stop wall-running (Logan's rule). Do NOT clear
		# was_wall_running here: the unified Wall Hangs check below needs to
		# see that a run just ended. (Old code cleared it during the detach
		# hysteresis, before stick_released ever went true, so releasing the
		# stick could never start a hang -- the passive looked dead.)
		wallrun_t = 0.0
	elif not on_floor and not wall_hanging and wallrun_t < WALLRUN_TIME and hspeed > 1.2 and velocity.y < 7.0 and walljump_cd <= 0.0:
		wall_candidate = _find_wall(hvel)
	# During the detach hysteresis (stick just released, <0.05 s) keep the
	# run attached so was_wall_running survives until the release confirms;
	# otherwise the hang check below never sees the run end.
	var attach_input_ok := move_input >= 0.18 or (prev_was_wall_running and move_input >= 0.10) \
			or (prev_was_wall_running and move_input < 0.10 and wall_detach_t <= 0.05)
	wall_reattach_block_t = maxf(wall_reattach_block_t - delta, 0.0)
	if on_floor:
		last_wall_key = ""
	if not wall_candidate.is_empty() and attach_input_ok and not shield_active:
		var n: Vector3 = wall_candidate["normal"]
		# B5 wall bump: crouch HELD (not tapped) into a wall bumps off
		# with minimal loss + double-jump refresh instead of attaching.
		# A crouch tap just before contact still attaches (crouch kick).
		var into_speed := -hvel.dot(n)
		if crouching and crouch_held_t > 0.12 and not prev_was_wall_running \
				and into_speed > 1.0 and bump_cd <= 0.0:
			var along_b := hvel - n * hvel.dot(n)
			var out_speed := maxf(2.2, into_speed * 0.35)
			velocity.x = along_b.x * 0.97 + n.x * out_speed
			velocity.z = along_b.z * 0.97 + n.z * out_speed
			velocity.y = maxf(velocity.y, 1.5)
			jumps = 1  # double jump refreshed
			bump_cd = 0.35
			bump_suppress = true
			walljump_cd = 0.16
			wall_coyote = 0.0
		elif crouching and bump_suppress:
			pass  # still holding crouch after a bump: don't re-attach
		else:
			var wall_key := "%d,%d,%d" % [int(round(n.x*10)), int(round(n.z*10)), int(round(global_position.dot(n)))]
			if not prev_was_wall_running and wall_key == last_wall_key and wall_reattach_block_t > 0.0:
				wall_running = false  # TF2 same-wall prevention
			else:
				if wall_normal != Vector3.ZERO and n.dot(wall_normal) < 0.90:
					wallrun_t = 0.0
				last_wall_key = wall_key
				wall_normal = n
				last_wall_normal = n
				wall_running = true
				wallrun_grace = 0.0
				wall_coyote = 0.0
				slide_boost_timer = 0.0
				if not prev_was_wall_running:
					_haptic(12, 0.35)
					_net_event("wall_attach")
	# A2 wall coyote: leaving a wall by edge/expiry (NOT stick-release,
	# Logan's detach rule, and not by jumping) opens a 0.14 s window
	# where jump still wall-kicks instead of wasting the double jump.
	if prev_was_wall_running and not wall_running and not on_floor \
			and not wall_hanging and not stick_released and walljump_cd <= 0.0 \
			and last_wall_normal != Vector3.ZERO:
		wall_coyote = 0.14
		wall_coyote_normal = last_wall_normal
		wall_reattach_block_t = 1.2
	# A2 crouch kick arming: crouch pressed while wall-running.
	if crouch_edge and wall_running:
		crouch_kick_t = 0.10
	# B7 lean-in cue: viewmodel cants as a wall approaches.
	wall_approach = move_toward(wall_approach,
		1.0 if (not wall_candidate.is_empty() and not on_floor) else 0.0, delta * 8.0)
	# Wall Hangs passive: ANY wall-run end while airborne starts the hang --
	# timer expiry, stick release, direction-reverse detach, speed loss --
	# as long as the wall is still beside you (no hanging on air past an
	# edge) and you didn't just jump off (jump_buffer / walljump_cd).
	# Re-arms on every wall-run, not once per airborne string.
	if not wall_running and prev_was_wall_running and not wall_hanging \
			and _passive() == 2 and not on_floor and jump_buffer <= 0.0 \
			and walljump_cd <= 0.0 and grapple_t <= 0.0 and _hang_wall_present():
		wall_hanging = true
		wall_hang_t = 3.0
		wall_hang_used = true
		# Entered holding the stick (timer expiry): releasing drops.
		# Entered BY releasing: stay hung until the stick is pushed
		# again and released, or jump / 3 s timer.
		wall_hang_stick_armed = move_input >= 0.35
		wall_coyote = 0.0
		velocity = Vector3.ZERO
		_haptic(14, 0.4)
		_net_event("wall_hang")
	if wall_hanging:
		wall_hang_t -= delta
		velocity = Vector3.ZERO  # hang right where you are
		wall_side = clampf(wall_normal.dot(transform.basis.x), -1.0, 1.0)
		cam.rotation.z = lerpf(cam.rotation.z, -wall_side * 0.24 * clampf(float(_s("camera_fx", 1.0)), 0.0, 1.0), clampf(delta * 9.0, 0.0, 1.0))
		if move_input >= 0.35:
			wall_hang_stick_armed = true
		var hang_age := 3.0 - wall_hang_t
		# Drop exits: timer out, stick released (once armed), or stick
		# pushed away from the wall / pulled back. Jump exits below.
		var push_away := hang_age > 0.15 and wish.length() > 0.5 \
			and wish.normalized().dot(wall_normal) > 0.6
		if wall_hang_t <= 0.0 or push_away \
				or (wall_hang_stick_armed and stick_released and hang_age > 0.15):
			wall_hanging = false
			wall_hang_t = 0.0
			was_wall_running = false  # don't instantly re-hang
			wallrun_t = 0.0  # fresh run if you re-attach
			walljump_cd = 0.25
			jumps = 1  # double jump still available after dropping
			if push_away:
				velocity = wish.normalized() * 3.0
	if wall_running:
		wallrun_t += delta
		jumps = 1  # double jump refreshed
		var sink := lerpf(0.6, -2.8, clampf(wallrun_t / WALLRUN_TIME, 0.0, 1.0))
		velocity.y = lerpf(velocity.y, sink, clampf(delta * 6.0, 0.0, 1.0))
		var along := Vector3.UP.cross(wall_normal).normalized()
		var ref := hvel if hvel.length() > 0.5 else -transform.basis.z
		if along.dot(ref) < 0.0:
			along = -along
		# Wall-run speed builds gradually to WALLRUN_SPEED from
		# below; entering faster keeps that speed (no decay, no
		# speed limit — Logan).
		var cur_along := hvel.dot(along)
		# Stim wall-runs build fast to 16.5 m/s instead of 11.2;
		# entering faster still keeps that speed (no cap).
		var wall_target := (16.5 if _stim_speed() else WALLRUN_SPEED) * _legs_mult()
		var wall_accel := 9.0 if _stim_speed() else WALLRUN_ACCEL
		var boosted := cur_along if cur_along >= wall_target else move_toward(cur_along, wall_target, wall_accel * delta)
		# Small into-wall pressure keeps physical contact so the run holds.
		var into := 1.0
		velocity.x = along.x * boosted - wall_normal.x * into
		velocity.z = along.z * boosted - wall_normal.z * into
		# Camera roll: top of head tilts AWAY from wall.
		wall_side = clampf(wall_normal.dot(transform.basis.x), -1.0, 1.0)
		cam.rotation.z = lerpf(cam.rotation.z, -wall_side * 0.24 * clampf(float(_s("camera_fx", 1.0)), 0.0, 1.0), clampf(delta * 9.0, 0.0, 1.0))
	elif not wall_hanging:
		# B7 strafe lean; ADS removes roll for aim stability.
		# No roll while sliding (Logan): lean target is neutral for
		# the whole slide (any pre-slide lean eases out, never
		# freezes rolled), strafe lean resumes on exit.
		var fx := clampf(float(_s("camera_fx", 1.0)), 0.0, 1.0)
		var lean := (-input2.x * 0.03 if on_floor else 0.0) * fx
		if grapple_t > 0.0:
			lean += clampf(input2.x * 0.08, -0.08, 0.08) * fx
		if ads or slide_active:
			lean = 0.0
		cam.rotation.z = lerpf(cam.rotation.z, lean, clampf(delta * 9.0, 0.0, 1.0))
		if not on_floor:
			velocity.y -= GRAVITY * (0.90 if velocity.y > 0.0 else 1.08) * delta
	if wall_running:
		was_wall_running = true
	elif not wall_hanging:
		was_wall_running = false
	is_wall_running_now = wall_running
	is_slide_now = slide_active
	if roll_t > 0.0 and not slide_active:
		var roll_p := 1.0 - roll_t / 0.45
		cam.rotation.x = pitch + cam_kick + sin(roll_p * PI) * 0.35 * clampf(float(_s("camera_fx", 1.0)), 0.0, 1.0)

	# Horizontal movement: Source-style accelerate (no velocity lerp caps)
	if sliding <= 0.0 and not wall_running and not wall_hanging:
		if on_floor:
			# A4 friction ramp: 0 -> full over 0.05..0.28 s grounded,
			# so a late bhop/slide-hop press doesn't kill the string.
			var fric_scale := 0.0 if roll_t > 0.0 else smoothstep(0.05, 0.28, ground_time)
			if fric_scale > 0.0 and hspeed > 0.01:
				var drop := hspeed * GROUND_FRICTION * fric_scale * delta
				var ns2 := maxf(hspeed - drop, 0.0)
				velocity.x *= ns2 / hspeed
				velocity.z *= ns2 / hspeed
			# A5 slope gravity while running at 40% strength.
			var fn2 := get_floor_normal()
			if fn2.y < 0.999:
				var gvec2 := Vector3.DOWN * GRAVITY
				var tangent2 := gvec2 - fn2 * gvec2.dot(fn2)
				velocity.x += tangent2.x * 0.4 * delta
				velocity.z += tangent2.z * 0.4 * delta
			# Stim doubles ground accel too: with accel 50 vs friction
			# 4.2/s the old stim sprint equilibrated at ~11.9 m/s no
			# matter the multiplier, so the boost never showed up.
			velocity = _accelerate(velocity, wish, speed, GROUND_ACCEL * (2.0 if _stim_speed() else 1.0), delta)
		else:
			velocity = _air_accelerate(velocity, wish, delta)
			# Air control (Logan): steer the horizontal velocity toward
			# the stick direction while preserving speed/momentum, so
			# jumps, slide-hops and wall-run exits can be aimed in the
			# air Titanfall-style without killing momentum.
			# A3 analog tap-strafe: a fast stick flick in air redirects
			# velocity up to 38 deg at 97% speed; stackable every 0.22 s.
			# Settings toggle (default on). History is wish directions.
			if wish.length() > 0.01:
				stick_hist.append([move_clock, wish.normalized()])
			while stick_hist.size() > 0 and move_clock - float(stick_hist[0][0]) > 0.14:
				stick_hist.remove_at(0)
			if flick_cd <= 0.0 and not wall_running \
					and grapple_t <= 0.0 and input2.length() > 0.7 \
					and bool(game.settings.get("flick_strafe_on", true)):
				var hv0 := Vector3(velocity.x, 0, velocity.z)
				if hv0.length() > 7.0 and wish.length() > 0.1:
					var old_dir := Vector3.ZERO
					for entry in stick_hist:
						if move_clock - float(entry[0]) >= 0.10:
							old_dir = entry[1]
					if old_dir != Vector3.ZERO:
						var flick_ang := old_dir.angle_to(wish.normalized())
						if flick_ang > deg_to_rad(55.0):
							var turn := minf(flick_ang, deg_to_rad(38.0))
							var nd := hv0.normalized().slerp(wish.normalized(),
								minf(turn / maxf(hv0.normalized().angle_to(wish.normalized()), 0.001), 1.0)).normalized()
							velocity.x = nd.x * hv0.length() * 0.97
							velocity.z = nd.z * hv0.length() * 0.97
							flick_cd = 0.22
							stick_hist.clear()
			if wish.length() > 0.1:
				var hv := Vector3(velocity.x, 0, velocity.z)
				var spd := hv.length()
				if spd > 0.5:
					# A3: base steer scales with speed.
					var steer_rate := AIR_STEER * clampf(spd / 9.0, 0.8, 1.6)
					var steered := hv.normalized().slerp(wish.normalized(), clampf(delta * steer_rate, 0.0, 1.0)).normalized()
					velocity.x = steered.x * spd
					velocity.z = steered.z * spd
				else:
					velocity.x += wish.x * delta * 10.0
					velocity.z += wish.z * delta * 10.0

	# Jump / double jump / wall jump / slide-hop: preserve horizontal
	# momentum. Input buffering (0.18 s): a press just before landing or
	# just before wall attach still counts, instead of being eaten or
	# wasted as an early double jump. (jump_now/edge/buffer are handled
	# above.)
	if jump_buffer > 0.0:
		if grapple_t > 0.0 and grapple_age > 0.15:
			jump_buffer = 0.0
			grapple_t = 0.0
			velocity.y = maxf(velocity.y, 5.5)
			jumps = 1
			_net_event("grapple_cancel")
		elif wall_hanging:
			jump_buffer = 0.0
			wall_hanging = false
			wall_hang_t = 0.0
			was_wall_running = false
			velocity.y = JUMP_VEL * (1.28 if _passive() == 1 else 0.95)
			velocity += wall_normal * 3.4
			_wall_jump_boost(0.06)  # hang exit: smaller, it's a passive start
			walljump_cd = 0.16
			jumps = 1
		elif wall_running:
			jump_buffer = 0.0
			# A2 crouch kick: crouch+jump on the wall = bigger, harsher
			# angle kick (more away, full jump height).
			var crouch_kick := crouch_kick_t > 0.0
			crouch_kick_t = 0.0
			if crouch_kick:
				_net_event("crouch_kick")
				_haptic(18, 0.5)
			velocity.y = JUMP_VEL * (1.0 if crouch_kick else 0.95) * (1.28 if _passive() == 1 else 1.0)
			# Wall-kick (TF2): jumping in the first ~5 ticks of contact
			# grants the biggest along-wall boost; a regular wall jump
			# still boosts, plus the kick away from the wall.
			var along := Vector3.UP.cross(wall_normal).normalized()
			var ref := Vector3(velocity.x, 0, velocity.z)
			if along.dot(ref) < 0.0:
				along = -along
			var kick := 2.6 if crouch_kick else (2.0 if wallrun_t <= 0.09 else (1.2 if wallrun_t <= 0.30 else 0.7))
			velocity += wall_normal * (3.8 if crouch_kick else 3.4) + along * kick
			if not crouch_kick:
				_look_blend_exit()  # A6 (crouch kick keeps harsh geometry)
			_wall_jump_boost(0.06 if crouch_kick else 0.10)
			wallrun_t = 0.0
			walljump_cd = 0.16
			wall_reattach_block_t = 1.2  # TF2 same-wall prevention
			wallrun_grace = 0.0
			was_wall_running = false
			wall_coyote = 0.0
			jumps = 1
		elif wall_coyote > 0.0 and not on_floor:
			# A2 edge/end boost: jump just after leaving the wall.
			jump_buffer = 0.0
			wall_coyote = 0.0
			wall_normal = wall_coyote_normal
			velocity.y = JUMP_VEL * 0.95 * (1.28 if _passive() == 1 else 1.0)
			var along2 := Vector3.UP.cross(wall_coyote_normal).normalized()
			var ref2 := Vector3(velocity.x, 0, velocity.z)
			if along2.dot(ref2) < 0.0:
				along2 = -along2
			velocity += wall_coyote_normal * 3.0 + along2 * 1.6
			_look_blend_exit()
			_wall_jump_boost(0.10)
			wallrun_t = 0.0
			walljump_cd = 0.16
			jumps = 1
		elif coyote > 0.0:
			jump_buffer = 0.0
			velocity.y = JUMP_VEL * (1.30 if _passive() == 1 else 1.0)
			jumps = 1
			coyote = 0.0
			if sliding > 0.0:
				# Slide-hop: speed carries into the air, and landing
				# with crouch held re-enters the slide (TF2 string).
				slide_hop_armed = true
				slide_cooldown = 0.0
			sliding = 0.0
		elif jumps < 2 and (wall_candidate.is_empty() or jump_buffer <= 0.02):
			# Spend double jump immediately unless a wall is right there:
			# then hold the buffered press briefly for attach -> wall-jump
			# instead of wasting it as an early double jump.
			jump_buffer = 0.0
			if _passive() == 3 and booster_cd > 0.0 and not booster_extra:
				pass  # Booster Pack recharging: no boost (and no double jump);
				# air move stays unspent, HUD card shows the countdown.
			elif _passive() == 3:
				jumps = 2  # one air move per airtime (double jump or boost)
				# Booster Pack: the double jump becomes a forward boost.
				# Direction = move input if held, else look direction.
				# Guarantees ~13 m/s along the boost (above wall-run
				# speed), adds up to +6 m/s on top of current momentum
				# with diminishing gain at high speed (no speed limit),
				# keeps sideways momentum, and only a small lift
				# instead of double-jump height.
				var bdir := wish
				if bdir.length() < 0.1:
					bdir = -transform.basis.z
				bdir.y = 0.0
				bdir = bdir.normalized() if bdir.length() > 0.01 else Vector3.FORWARD
				var hvb := Vector3(velocity.x, 0, velocity.z)
				var along_b := hvb.dot(bdir)
				var gain_b := 6.0 * clampf(1.0 - maxf(along_b - 12.0, 0.0) / 25.0, 0.25, 1.0)
				var target_b := maxf(along_b + gain_b, 13.0)
				var perp_b := hvb - bdir * along_b
				velocity.x = perp_b.x + bdir.x * target_b
				velocity.z = perp_b.z + bdir.z * target_b
				velocity.y = maxf(velocity.y, 1.2)
				booster_t = 0.45
				if booster_cd > 0.0 and booster_extra:
					booster_extra = false  # Turbo Engine second charge spent; cd keeps running
				else:
					booster_cd = 5.0  # recharge before the next boost, even after landing
				fov_punch = maxf(fov_punch, 4.5)
				_net_event("booster_pack")
				_haptic(30, 0.7)
				if game:
					game.play_sfx("explosion", 0.05, -18.0, 1.8)  # jet whoosh
			else:
				jumps = 2  # one air move per airtime (double jump or boost)
				velocity.y = DOUBLE_JUMP_VEL * (1.32 if _passive() == 1 else 1.0)
				# Jump-kit double jump nudges momentum toward input
				# (pressing back bleeds speed, like TF2).
				if wish.length() > 0.1:
					var wd := wish.normalized()
					velocity.x += wd.x * 0.65
					velocity.z += wd.z * 0.65
			
	# FOV kick with speed (sprint / slide / wall-run), ADS overrides in _weapons
	if not ads:
		var sp := Vector3(velocity.x, 0, velocity.z).length()
		var kick := 14.0 * smoothstep(SPRINT, 20.0, sp) * clampf(float(_s("fov_kick", 1.0)), 0.0, 1.0)
		var fov_t := base_fov() + kick + (6.0 if _stim_speed() else 0.0) + fov_punch
		var frate := 5.0 if fov_t > cam.fov else 3.0
		cam.fov = lerpf(cam.fov, fov_t, 1.0 - exp(-frate * delta))

	_update_move_audio(delta)
	move_and_slide()
	_weapons(delta, t)


# Forgiving wall detection: rays to both sides (facing-relative and
# velocity-relative, plus forward diagonals for corners) at 3 heights,
# range 1.15 m from center (capsule radius 0.35, so ~0.8 m gap allowed).
# Accepts wider approach angles; only rejects near head-on walls and
# floors/ceilings. Returns {normal, distance} or {}.
# Contact wall detection: slide-collision normals from the last
# move_and_slide (true physical contact) plus short side rays as a
# fallback for the frame contact is first made. Generous acceptance:
# only straight head-on impacts with almost no along-wall speed are
# rejected. Returns {normal, distance} or {}.
# Is the wall we were running on still beside us? Short ray toward it
# (capsule radius 0.35, so 0.80 m = touching/just off it). Prevents the
# Wall Hangs passive from freezing the player in mid-air past a wall edge.
func _hang_wall_present() -> bool:
	var n := wall_normal if wall_normal != Vector3.ZERO else last_wall_normal
	if n == Vector3.ZERO:
		return false
	var space := get_world_3d().direct_space_state
	for h in [-0.5, 0.0, 0.5]:
		var origin := global_position + Vector3(0, h, 0)
		var query := PhysicsRayQueryParameters3D.create(origin, origin - n * 0.80)
		query.exclude = [get_rid()]
		var hit := space.intersect_ray(query)
		if not hit.is_empty() and absf(hit.normal.y) <= 0.35 \
				and Vector3(hit.normal.x, 0, hit.normal.z).normalized().dot(n) > 0.5:
			return true
	return false

func _find_wall(hvel: Vector3) -> Dictionary:
	var candidates: Array = []
	for i in get_slide_collision_count():
		var col := get_slide_collision(i)
		var n := col.get_normal()
		if absf(n.y) <= 0.35:
			n.y = 0.0
			if n.length() > 0.01:
				candidates.append({"normal": n.normalized(), "distance": 0.35})
	var space := get_world_3d().direct_space_state
	var right := transform.basis.x
	right.y = 0.0
	right = right.normalized()
	var dirs: Array[Vector3] = [right, -right]
	if hvel.length() > 0.5:
		var vright := Vector3(-hvel.z, 0, hvel.x).normalized()
		dirs.append(vright)
		dirs.append(-vright)
	for h in [-0.5, 0.0, 0.5]:
		var origin := global_position + Vector3(0, h, 0)
		for d in dirs:
			var ray_len := 0.70 if bool(_s("wall_assist", false)) else 0.52
			var query := PhysicsRayQueryParameters3D.create(origin, origin + d * ray_len)
			query.exclude = [get_rid()]
			var hit := space.intersect_ray(query)
			if hit.is_empty():
				continue
			var n: Vector3 = hit.normal
			if absf(n.y) > 0.35:
				continue
			n.y = 0.0
			if n.length() < 0.01:
				continue
			candidates.append({"normal": n.normalized(),
				"distance": origin.distance_to(hit.position)})
	var best := {}
	var best_score := -999.0
	for c in candidates:
		var n: Vector3 = c["normal"]
		var along_speed := absf(hvel.dot(Vector3.UP.cross(n).normalized()))
		var into := hvel.normalized().dot(-n) if hvel.length() > 0.01 else 0.0
		if into > 0.97 and along_speed < 0.8:
			continue  # straight head-on: bounce off, don't run
		var score := along_speed - float(c["distance"])
		if score > best_score:
			best_score = score
			best = c
	return best

func _accelerate(vel: Vector3, wish_dir: Vector3, wish_speed: float, accel: float, delta: float) -> Vector3:
	if wish_dir.length() < 0.01:
		return vel
	var cur := Vector3(vel.x, 0, vel.z).dot(wish_dir)
	var add := wish_speed - cur
	if add <= 0.0:
		return vel
	var gain := minf(accel * delta, add)
	vel.x += wish_dir.x * gain
	vel.z += wish_dir.z * gain
	return vel

func _air_accelerate(vel: Vector3, wish_dir: Vector3, delta: float) -> Vector3:
	# Quake/Source air accel: capped projection lets strafing turn + gain speed
	if wish_dir.length() < 0.01:
		return vel
	var cur := Vector3(vel.x, 0, vel.z).dot(wish_dir)
	var add := AIR_WISH_CAP - cur
	if add <= 0.0:
		return vel
	var gain := minf(AIR_ACCEL * delta, add)
	vel.x += wish_dir.x * gain
	vel.z += wish_dir.z * gain
	return vel

func _weapons(delta: float, t: Dictionary) -> void:
	_update_smart_locks(delta)
	# Pick stuck axes back up by walking over them (cap 2)
	if axe_count < 2:
		for a in get_tree().get_nodes_in_group("stuck_axe"):
			if is_instance_valid(a) and global_position.distance_to((a as Node3D).global_position) < 1.6:
				axe_count = mini(axe_count + 1, 2)
				a.queue_free()
				game.play_sfx("hit", 0.05)
				get_tree().call_group("hud", "show_message", "Axe recovered (%d)" % axe_count)
				break
	# Held lethal wind-up: item+hand pull back/up while RB held, sway
	if throw_prop and is_instance_valid(throw_prop) and holding_throw != "":
		throw_hold_t += delta
		var wk := clampf(throw_hold_t / 0.35, 0.0, 1.0)
		wk = wk * wk * (3.0 - 2.0 * wk)
		throw_prop.position = Vector3(0.20, -0.16, -0.58).lerp(Vector3(0.27, -0.05, -0.50), wk) + Vector3(0, sin(idle_t * 2.2) * 0.004, 0)
		throw_prop.rotation = Vector3(-0.25, 0.15, 0.18).lerp(Vector3(-0.62, 0.20, 0.38), wk)
		_pose_throw_arm(wk)
	if throw_anim_t > 0.0:
		throw_anim_t = maxf(throw_anim_t - delta, 0.0)
	# Lethal hold: firing arm leaves the gun to throw (throw_prop
	# hand is that arm), support arm holds the gun lowered.
	var throw_target := 1.0 if holding_throw != "" or throw_anim_t > 0.0 else 0.0
	throw_pose = move_toward(throw_pose, throw_target, delta * 7.0)
	if firing_arm:
		firing_arm.visible = throw_pose < 0.35
	shield_pose = move_toward(shield_pose, 1.0 if shield_active else 0.0, delta * 6.0)
	if shield_throw_t > 0.0:
		shield_throw_t = maxf(shield_throw_t - delta, 0.0)
		if shield_node and is_instance_valid(shield_node):
			var tk := 1.0 - shield_throw_t / 0.65
			shield_node.visible = shield_throw_t > 0.0
			shield_node.position = Vector3(-0.30, -0.10, -0.55).lerp(Vector3(0.55, -0.85, -1.35), tk * tk)
			shield_node.rotation = Vector3(-1.9, 0.7, 1.4) * tk
			shield_node.scale = Vector3.ONE * lerpf(0.95, 0.75, tk)
	# CoD Mobile shield poses (Logan's references): hip/walking the
	# shield is carried off to the LEFT, seen mostly edge-on with the
	# centre view clear and the pistol right; ADS brings it up centre
	# until the viewport window fills the screen. Smooth blend.
	shield_ads_pose = move_toward(shield_ads_pose, 1.0 if shield_active and ads else 0.0, delta * 7.0)
	if shield_node and is_instance_valid(shield_node) and shield_throw_t <= 0.0:
		var sap := shield_ads_pose * shield_ads_pose * (3.0 - 2.0 * shield_ads_pose)
		shield_node.visible = shield_pose > 0.02
		var hip_pos := Vector3(-0.74, -0.16, -0.55)
		var ads_pos := Vector3(-0.04, -0.205, -0.42)
		var carry_pos := hip_pos.lerp(ads_pos, sap)
		var shake := Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * 0.018 * clampf(shield_hit_t / 0.18, 0.0, 1.0) if shield_hit_t > 0.0 else Vector3.ZERO
		shield_node.position = (carry_pos + Vector3(0, -0.55, 0)).lerp(carry_pos, shield_pose) + shake
		shield_node.scale = Vector3.ONE * lerpf(0.95, 1.50, sap)
		# Hip: twisted a little more to the right (inner edge swung
		# toward centre/camera) so it reads as a natural one-arm
		# carry at the side, holding arm visible behind the inner
		# edge. ADS pose unchanged (zero).
		shield_node.rotation = Vector3(-0.03, -1.02, -0.06).lerp(Vector3.ZERO, sap) * shield_pose
	fire_cd -= delta
	swap_t = maxf(swap_t - delta, 0.0)
	if reload_t > 0.0:
		reload_t -= delta
		if reload_t <= 0.0 and cur != 2 and cur != 6:
			var need: int = _mag_cap() - ammo[cur]
			var take: int = mini(need, reserve[cur])
			ammo[cur] += take
			reserve[cur] -= take
			_update_hud()
	# Switch: 1 = primary, 2 = secondary/heavy; Q/Y swaps the two
	for slot in 2:
		if Input.is_key_pressed(KEY_1 + slot) and cur != loadout[slot]:
			switch_weapon(loadout[slot])
	if (Input.is_key_pressed(KEY_Q) or game.pad_pressed("weapon_next")) and not _hmg_look_target():
		if not get_meta("q_prev", false):
			switch_weapon(loadout[1] if cur == loadout[0] else loadout[0])
		set_meta("q_prev", true)
	else:
		set_meta("q_prev", false)
	if t.has("weapon") and int(t["weapon"]) != cur and int(t["weapon"]) >= 0 and not _hmg_look_target():
		switch_weapon(int(t["weapon"]))
	# ADS: purely level-based, recomputed every physics frame. Mouse only
	# counts when captured (desktop); on the phone emulate_mouse_from_touch
	# is on for menu Buttons, and an emulated/stale mouse button must never
	# hold ADS (it previously had no capture check, unlike fire).
	var ads_raw: bool = holding_throw == "" and ((Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED) \
		or game.pad_pressed("ads") or (bool(t.get("ads", false)) and not game.pad_mode()))
	# Hybrid ADS: quick tap toggles, hold is momentary. Touch/pad/mouse all use it.
	if ads_raw and not hybrid_ads_prev_raw:
		hybrid_ads_press_t = 0.0
	elif ads_raw:
		hybrid_ads_press_t += delta
	elif hybrid_ads_prev_raw:
		if hybrid_ads_press_t >= 0.0 and hybrid_ads_press_t < 0.25:
			hybrid_ads_on = not hybrid_ads_on
		elif hybrid_ads_press_t >= 0.25:
			hybrid_ads_on = false
		hybrid_ads_press_t = -1.0
	hybrid_ads_prev_raw = ads_raw
	ads = ads_raw or hybrid_ads_on
	if sliding > 0.0 or is_wall_running_now:
		ads = false  # Logan: no ADS while sliding/wall-running
		hybrid_ads_on = false
	get_tree().call_group("hud", "set_scope", (cur == 8 or cur == 15) and ads)
	# Amped sniper/DMR sonar scope: pulse while ADS, throttled.
	sonar_t = maxf(sonar_t - delta, 0.0)
	if ads and amped_weapon == cur and cur in [8, 15] and sonar_t <= 0.0:
		sonar_t = 0.9
		if game and game.has_method("pulse_reveal"): game.pulse_reveal(0.6)
	if gun_model:
		gun_model.visible = not ((cur == 8 or cur == 15) and ads)  # scope view replaces gun
	var target_fov := base_fov() / float(weapons[cur]["zoom"]) if ads else cam.fov
	cam.fov = lerpf(cam.fov, target_fov, delta * (22.0 if _mod_is(2) else 12.0))  # Gun Ready: faster ADS
	# Hip/ADS lerp (recoil kick in _shoot decays through this), plus
	# movement bob + look sway, reduced while ADS.
	bob_t += delta * (4.0 + Vector3(velocity.x, 0, velocity.z).length() * 0.9)
	var bob_amp := 0.004 if ads else 0.012
	var bob := Vector3(sin(bob_t) * bob_amp, -absf(cos(bob_t)) * bob_amp, 0) \
		if is_on_floor() and Vector3(velocity.x, 0, velocity.z).length() > 1.0 else Vector3.ZERO
	# Look sway (weapon lags camera, settles) + idle breathing; reduced in ADS
	idle_t += delta
	var look_d := Vector2(wrapf(yaw - prev_yaw, -PI, PI), pitch - prev_pitch)
	prev_yaw = yaw; prev_pitch = pitch
	sway = sway.lerp(Vector2(clampf(look_d.x * 0.55, -0.035, 0.035), clampf(-look_d.y * 0.4, -0.025, 0.025)), delta * 10.0)
	var sway_amp := 0.25 if ads else 1.0
	var breathe := Vector3(0, sin(idle_t * 1.7) * 0.0016, 0) if not ads else Vector3.ZERO
	_update_firing_anim(delta)
	# Titanfall slide hold: gun raises toward center and cants
	# (muzzle up-RIGHT, cant direction flipped per Logan) while the
	# barrel stays pointed at the crosshair; smooth in/out.
	# Cant whenever the slide/crouch button is pushed (Logan), not
	# only during an actual slide; releasing returns the weapon.
	var slide_target := 1.0 if (sliding > 0.0 or crouch_held) and not ads else 0.0
	slide_pose = move_toward(slide_pose, slide_target, delta * (5.0 if slide_target > slide_pose else 7.0))
	var sp := slide_pose * slide_pose * (3.0 - 2.0 * slide_pose)  # smoothstep
	var slide_pos: Vector3 = (VM_SLIDE[cur] - VM_HIP[cur]) * sp
	var slide_rot := VM_SLIDE_ROT * sp
	if cur in [5, 12] and reload_t <= 0.0 and rev_cyl_spin:
		rev_spin = move_toward(rev_spin, rev_spin_target, delta * 14.0)
		rev_cyl_spin.rotation.z = rev_spin
	if cur == 2 and reload_t <= 0.0 and gl_drum_spin_node:
		gl_drum_spin = move_toward(gl_drum_spin, gl_drum_spin_target, delta * 9.0)
		gl_drum_spin_node.rotation.z = gl_drum_spin
	var rp := _reload_pose()
	# Shotgun pump action after each shot: forend + support hand
	# rack back then forward; pump sound at the back-stroke.
	if cur == 6 and reload_t <= 0.0:
		if pump_snd_t > 0.0:
			pump_snd_t -= delta
			if pump_snd_t <= 0.0:
				game.play_sfx("shotgun_pump", 0.02)
		if pump_t > 0.0:
			pump_t = maxf(pump_t - delta, 0.0)
			var pk := sin(clampf(1.0 - pump_t / 0.55, 0.0, 1.0) * PI)
			if sg_pump_node:
				sg_pump_node.position.z = 0.20 - 0.085 * pk
			_pose_support(Vector3(0, 0, -0.085 * pk), Vector3.ZERO)
		elif sg_pump_node:
			sg_pump_node.position.z = 0.20
	if gun_model:
		# Recoil offset added AFTER the hip/ADS lerp target so kick is
		# immediate (no smoothing lag) and ADS sight returns to center.
		var tp := throw_pose * throw_pose * (3.0 - 2.0 * throw_pose)
		gun_base_pos = gun_base_pos.lerp(
			(VM_ADS[cur] if ads and reload_t <= 0.0 else VM_HIP[cur]) + bob + breathe + Vector3(sway.x, sway.y, 0) * sway_amp + rp[0] + slide_pos + Vector3(-0.30, -0.07, 0.02) * tp + (Vector3(0.22, -0.03, 0.02) + Vector3(0.16, -0.12, 0.12) * shield_ads_pose) * shield_pose, delta * (32.0 if _mod_is(2) else 18.0))  # Gun Ready: gun raises faster
		var swap_dip := Vector3(0, -0.16, 0.05) * clampf(swap_t / maxf(swap_dur, 0.01), 0.0, 1.0) if swap_t > 0.0 else Vector3.ZERO
		gun_model.position = gun_base_pos + recoil_pos + swap_dip
		gun_model.rotation = Vector3(rp[1].x + recoil_rot.x + slide_rot.x + 0.38 * tp, PI + rp[1].y + recoil_rot.y + slide_rot.y - 0.42 * tp, rp[1].z + recoil_rot.z + slide_rot.z + 0.42 * tp)
		# Slide pose brings the gun closer to camera (hands are children,
		# grips stay glued); position keeps it out of the crosshair.
		gun_model.scale = Vector3.ONE * float(VM_SCALE[cur]) * lerpf(1.0, 1.02, sp)  # closer/bigger while canted (Logan)
	# Arms are children of the gun model: hands stay on grip/handguard
	# through hip/ADS/recoil/reload automatically.
	if muzzle and gun_model:
		# Muzzle follows the barrel (local +Z is muzzle-forward).
		muzzle.position = gun_base_pos + Basis.from_euler(gun_model.rotation) * Vector3(0, 0.03, -VM_MUZZLE_Z[cur])
	if flash and muzzle:
		flash.position = muzzle.position + recoil_pos
	viewmodel.position = Vector3.ZERO
	# Separate viewmodel FOV equivalent (Panini-style goal, cheap): scale
	# viewmodel inversely with camera FOV so gun size/shape stays consistent
	# through sprint FOV kick and ADS zoom instead of stretching.
	var vm_k := clampf(tan(deg_to_rad(cam.fov) * 0.5) / tan(deg_to_rad(82.0) * 0.5), 0.78, 1.12)
	viewmodel.scale = Vector3.ONE * lerpf(viewmodel.scale.x, vm_k, delta * 10.0)
	viewmodel.rotation.z = lerpf(viewmodel.rotation.z, clampf(-wall_side * 0.06, -0.06, 0.06) + slide_pose * -0.16 + wall_approach * -wall_side * 0.05, delta * 8.0)
	# Moving parts cycle per shot (bolt/slide/hammer)
	if action_t > 0.0:
		action_t = maxf(action_t - delta, 0.0)
		var ak := sin(clampf(1.0 - action_t / action_dur, 0.0, 1.0) * PI)
		if bolt_node:
			bolt_node.position = bolt_home + Vector3(0, 0, -0.060 * ak)
		if lmg_belt_node:
			lmg_belt_node.position.x = -0.004 * ak  # belt pulled into feed port
		if hammer_node:
			hammer_node.rotation.x = 0.60 * ak  # hammer falls, recocks
		if cur == 3 and gun_shader and reload_t <= 0.0:
			gun_shader.set_shader_parameter("slide_back", 0.042 * ak)
	else:
		if bolt_node:
			bolt_node.position = bolt_home
		if lmg_belt_node:
			lmg_belt_node.position.x = 0.0
	# Reload. Per-round reloads (GL/shotgun) can be cancelled by
	# pressing reload again: rounds already inserted stay loaded
	# (ammo counts per insert) and the weapon is usable at once.
	# Edge-triggered so the cancelling press doesn't restart it.
	var reload_now: bool = Input.is_key_pressed(KEY_R) or (game.pad_pressed("reload") and not _near_titan()) or bool(t.get("reload", false))
	var reload_pressed: bool = reload_now and not prev_reload
	prev_reload = reload_now
	if reload_pressed and reload_t > 0.0 and cur in [2, 6]:
		reload_t = 0.0
		reload_dur = 0.0
		_update_hud()
	elif reload_pressed and reload_t <= 0.0 and ammo[cur] < _mag_cap() and reserve[cur] > 0:
		_start_reload()
	# Fire
	# Fire on ADS (Settings, default off, touch only): holding the
	# touch ADS button also fires. Semi/burst/charge keep their normal
	# edge/hold rules via want_fire/prev_fire below.
	var fire_now: bool = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED \
		or game.pad_pressed("fire") or (bool(t.get("fire", false)) and not game.pad_mode()) \
		or (_fire_on_ads_class() and ads and not game.pad_mode())
	var want_fire: bool = fire_now if weapons[cur]["auto"] else (fire_now and not prev_fire)
	prev_fire = fire_now
	# Burst pistol: one trigger pull = 3-round burst, then it stops
	# until the trigger is released and pulled again.
	if cur == 10 and want_fire and burst_left <= 0 and reload_t <= 0.0:
		burst_left = 5 if amped_weapon == 10 else 3  # Amped Burst: 5-round
	if cur == 10 and burst_left > 0 and fire_cd <= 0.0 and reload_t <= 0.0 and swap_t <= 0.0 and holding_throw == "":
		if ammo[cur] > 0:
			burst_left -= 1
			_shoot()
		else:
			burst_left = 0
			fire_cd = 0.3
			game.play_sfx("dry", 0.03)
			if reserve[cur] > 0:
				_start_reload()
	elif want_fire and fire_cd <= 0.0 and reload_t <= 0.0 and swap_t <= 0.0 and holding_throw == "":
		if ammo[cur] > 0:
			_shoot()
		else:
			fire_cd = 0.3
			game.play_sfx("dry", 0.03)
			if reserve[cur] > 0:
				_start_reload()
	_abilities(delta, t)
	# Titans disabled: no call/embark interact.
	if false and game.pad_pressed("reload") and _near_titan():
		# Hold-to-embark fires once per hold; the done flag clears on
		# release (previously a -999 sentinel that only reset the same way
		# but obscured stuck-button diagnosis).
		if interact_hold >= 0.0:
			interact_hold += delta
			if interact_hold > 0.4:
				interact_hold = -1.0
				get_tree().call_group("titan", "try_embark", self)
	else:
		interact_hold = 0.0
	# Context prompt
	prompt_t -= delta
	if prompt_t <= 0.0:
		prompt_t = 0.25
		var prompt := ""
		if _hmg_look_target():
			prompt = "[Hold %s / weapon slot] Mount M2 HMG (%d rds)" % [game.pad_button_name(int(game.pad_map["weapon_next"])), hmg_ammo]
		elif _near_titan():
			prompt = ""  # Titans disabled
		get_tree().call_group("hud", "set_prompt", prompt)

func _start_reload() -> void:
	reload_snd = 0
	reload_inserted = 0
	if cur == 6:
		# Tube reload: shells thumbed in one by one underneath,
		# length scales with shells missing, pump rack at the end.
		reload_rounds = mini(_mag_cap() - ammo[cur], reserve[cur])
		reload_start_ammo = ammo[cur]
		reload_dur = 0.85 + 0.50 * float(maxi(reload_rounds, 1))
	elif cur == 2:
		# Rotating-drum reload: the drum rolls out of the way
		# (sideways/down around its longitudinal pivot), exposing
		# the rear chambers; it indexes 60 degrees per grenade so
		# each empty chamber rotates up to the load port, grenades
		# go in from behind one by one, then the drum rolls back
		# into the frame. Length scales with rounds missing.
		reload_rounds = mini(_mag_cap() - ammo[cur], reserve[cur])
		reload_start_ammo = ammo[cur]
		reload_dur = 1.55 + 0.52 * float(maxi(reload_rounds, 1))
		gl_drum_spin = gl_drum_spin_target
		gl_spin_start = gl_drum_spin
		# Spin aligning the first empty chamber to the top load
		# port (nearest equivalent angle, either direction).
		var e := float(reload_start_ammo)
		var delta_deg := wrapf(rad_to_deg(gl_spin_start) + e * 60.0 + 180.0, 0.0, 360.0) - 180.0
		gl_spin_load0 = gl_spin_start - deg_to_rad(delta_deg)
	else:
		reload_rounds = 0
		reload_start_ammo = ammo[cur]
		reload_dur = float(_reload_time())
	if amped_weapon == cur and cur == 2: reload_dur *= 0.6  # Amped GL reloads faster (Logan)
	elif amped_weapon == cur and cur == 6: reload_dur *= 0.7  # Amped Shotgun tube reload
	if _weapon_mod() == 3: reload_dur *= 0.72  # Speedloader
	reload_t = reload_dur
	# Recorded reloads (CC0, see CREDITS.md): AR is one full-sequence
	# sample fitted to the 1.6s reload; SMG mag-out now, mag-in/rack at
	# their beats below; pistol mag/rack at beats, initial click is the
	# mag coming out; GL inserts play per grenade in _gl_reload_pose.
	if cur == 0 or cur == 11:
		game.play_sfx("ar_reload", 0.0)
	elif cur == 4:
		game.play_sfx("lmg_reload", 0.0)  # full belt/box sequence fitted to 3.4s
	elif cur == 5 or cur == 12:
		game.play_sfx("revolver_reload", 0.0)
	elif cur in [13, 14]:
		game.play_sfx("lmg_reload", 0.0, 0.0, 1.15)  # break/speedloader/close fitted to 2.8s
	# Double-barrel sniper: break-open reload, natural-speed sound segments at beats.
	# Pistol: NO start click (the old synthesized 3-click "reload" sample
	# sounded weird/glitchy at the beginning, Logan). Clean recorded
	# mag-out / mag-in / rack play at their animation beats below.

# Keyframe track: keys = [[p, Vector3], ...] sorted by p, smoothstep
# interpolation between keys. Used for gun / support-hand / mag motion.
func _key(p: float, keys: Array) -> Vector3:
	if p <= float(keys[0][0]):
		return keys[0][1]
	for i in range(1, keys.size()):
		if p <= float(keys[i][0]):
			var t0 := float(keys[i - 1][0])
			var t1 := float(keys[i][0])
			var k := clampf((p - t0) / maxf(t1 - t0, 0.0001), 0.0, 1.0)
			k = k * k * (3.0 - 2.0 * k)
			return (keys[i - 1][1] as Vector3).lerp(keys[i][1], k)
	return keys[keys.size() - 1][1]

func _set_hide_mag(on: bool) -> void:
	if gun_shader:
		gun_shader.set_shader_parameter("hide_mag", 1.0 if on else 0.0)
	if lmg_mag_node:
		lmg_mag_node.visible = not on

# Real reload animation. The support hand leaves the handguard, grabs
# the magazine, pulls it out (mag replica in hand, model mag hidden by
# shader), goes down out of frame, returns with a fresh mag, inserts
# and slaps it home, racks / hits the bolt release, and returns to the
# handguard. Gun cants toward center so the mag well stays readable.
# Returns [gun_pos_off, gun_rot]; support arm + mag are posed directly.
func _reload_pose() -> Array:
	if reload_t <= 0.0 or reload_dur <= 0.0:
		_pose_support(Vector3.ZERO, Vector3.ZERO)
		if arms:
			arms.transform = Transform3D.IDENTITY
		if mag_prop:
			mag_prop.visible = false
		_set_hide_mag(false)
		if gun_shader:
			gun_shader.set_shader_parameter("slide_back", 0.0)
		if gl_drum_pivot:
			gl_drum_pivot.rotation.z = 0.0
			_gl_update_bases(ammo[cur])
		if rev_cyl_pivot:
			rev_cyl_pivot.rotation = Vector3.ZERO
			_rev_update_bases(ammo[cur])
		if thunder_breech:
			thunder_breech.rotation = Vector3.ZERO
		if ds_breech:
			ds_breech.rotation = Vector3.ZERO
		if rpg_warhead_node:
			rpg_warhead_node.visible = ammo.size() > cur and ammo[cur] > 0
		if sg_pump_node and pump_t <= 0.0:
			sg_pump_node.position.z = 0.20
		return [Vector3.ZERO, Vector3.ZERO]
	var p := clampf(1.0 - reload_t / reload_dur, 0.0, 1.0)
	if cur == 2:
		return _gl_reload_pose(p)
	if cur == 5 or cur == 12:
		return _revolver_reload_pose(p)
	if cur == 6:
		return _shotgun_reload_pose(p)
	if shield_active and cur in [3, 5, 9, 10]:
		return _shield_reload_pose(p)
	if cur == 8:
		return _double_sniper_reload_pose(p)
	if cur == 9:
		return _thunder_reload_pose(p)
	if cur == 13:
		return _rpg_reload_pose(p)
	if cur in [3, 7, 10]:
		return _pistol_reload_pose(p)
	# --- AR / SMG ---
	var beats := [0.30, 0.66, 0.80]
	while reload_snd < 3 and p >= beats[reload_snd]:
		if cur == 1:  # SMG recorded beats; AR full sample already playing
			if reload_snd == 0:
				game.play_sfx("smg_mag_out", 0.0)
			elif reload_snd == 1:
				game.play_sfx("smg_mag_in", 0.0)
			elif reload_snd == 2:
				game.play_sfx("smg_rack", 0.0)
		reload_snd += 1
	var sup: Vector3 = SUPPORT_POS[cur]
	var piv: Vector3 = MAG_PIVOT[cur]
	var grab := Vector3(0.01, piv.y - sup.y, piv.z - sup.z)  # hand on the mag
	var gpos := _key(p, [[0.0, Vector3.ZERO], [0.12, Vector3(-0.13, 0.085, 0.02)],
		[0.55, Vector3(-0.16, 0.11, 0.03)], [0.82, Vector3(-0.09, 0.05, 0.015)], [1.0, Vector3.ZERO]])
	var grot := _key(p, [[0.0, Vector3.ZERO], [0.12, Vector3(0.10, 0.24, 0.26)],
		[0.70, Vector3(0.10, 0.24, 0.26)], [0.86, Vector3(0.04, 0.13, 0.11)], [1.0, Vector3.ZERO]])
	# Support hand path (offset from handguard origin)
	var hand := _key(p, [
		[0.0, Vector3.ZERO],
		[0.10, grab * Vector3(1, 0.55, 0.65)],
		[0.20, grab],
		[0.32, grab + Vector3(0.01, -0.20, 0.015)],
		[0.44, grab + Vector3(0.05, -0.34, -0.01)],
		[0.54, grab + Vector3(0.02, -0.26, 0.0)],
		[0.66, grab + Vector3(0, 0.01, 0)],
		[0.71, grab + Vector3(0, -0.035, 0)],
		[0.74, grab + Vector3(0, 0.015, 0)],
		[0.80, Vector3(0.065, -0.005, grab.z - 0.07)],
		[0.88, Vector3(0.01, -0.03, -0.04)],
		[1.0, Vector3.ZERO]])
	var hrot := _key(p, [
		[0.0, Vector3.ZERO], [0.20, Vector3(-0.55, 0, 0.35)],
		[0.44, Vector3(-0.75, 0, 0.45)], [0.66, Vector3(-0.55, 0, 0.35)],
		[0.80, Vector3(0, 0, 0.55)], [0.90, Vector3.ZERO], [1.0, Vector3.ZERO]])
	_pose_support(hand, hrot)
	# Magazine: replica in hand between grab and seat; model mag hidden
	if mag_prop:
		if p < 0.20:
			mag_prop.visible = false
			_set_hide_mag(false)
		elif p < 0.44:
			_set_hide_mag(true)
			mag_prop.visible = true
			mag_prop.position = piv + (hand - grab)
			mag_prop.rotation = Vector3(0.15, 0, 0.1) * clampf((p - 0.20) / 0.24, 0.0, 1.0)
		elif p < 0.54:
			mag_prop.visible = false
		elif p < 0.66:
			mag_prop.visible = true
			mag_prop.position = piv + (hand - grab)
			mag_prop.rotation = Vector3(0.15, 0, 0.1) * (1.0 - clampf((p - 0.54) / 0.12, 0.0, 1.0))
		else:
			mag_prop.visible = false
			_set_hide_mag(false)
	return [gpos, grot]

# Pistol reload: support hand drops the mag out of the grip, returns
# with a fresh mag, seats it with a slap, then goes over the top of
# the slide and racks it (slide moves via shader slide_back).
# Shield out: no third hand -- secondary drops down/out of view
# to reload behind the shield, returns loaded. Sounds still play.
func _shield_reload_pose(p: float) -> Array:
	if cur in [3, 10]:
		var beats := [0.14, 0.62, 0.80]
		while reload_snd < 3 and p >= beats[reload_snd]:
			game.play_sfx(["pistol_mag_out", "pistol_mag", "pistol_rack"][reload_snd], 0.0)
			reload_snd += 1
	elif cur == 9:
		var beats9 := [0.18, 0.55, 0.85]
		while reload_snd < 3 and p >= beats9[reload_snd]:
			game.play_sfx(["sniper_mag_out", "sniper_mag_in", "sniper_chamber"][reload_snd], 0.0)
			reload_snd += 1
	_pose_support(Vector3(0, -0.80, 0), Vector3.ZERO)
	if mag_prop:
		mag_prop.visible = false
	_set_hide_mag(false)
	if gun_shader:
		gun_shader.set_shader_parameter("slide_back", 0.0)
	var gpos := _key(p, [[0.0, Vector3.ZERO], [0.16, Vector3(0.20, -0.62, 0.06)],
		[0.84, Vector3(0.20, -0.62, 0.06)], [1.0, Vector3.ZERO]])
	var grot := _key(p, [[0.0, Vector3.ZERO], [0.16, Vector3(0.35, 0.15, 0.25)],
		[0.84, Vector3(0.35, 0.15, 0.25)], [1.0, Vector3.ZERO]])
	return [gpos, grot]

# RPG-7 reload, like the real thing: the rocket is loaded from the
# FRONT. Support hand brings a fresh rocket (big warhead, motor
# stick trailing) up in front of the muzzle, lines the stick up
# with the tube mouth, and pushes it straight back into the tube
# until the warhead seats. Gun cants muzzle-up/left so the front
# loading reads on screen. Loaded-warhead node stays hidden until
# the rocket seats near the end.
func _rpg_reload_pose(p: float) -> Array:
	var beats := [0.30, 0.62, 0.86]  # rocket up / stick enters tube / seats home
	while reload_snd < 3 and p >= beats[reload_snd]:
		game.play_sfx(["smg_mag_out", "gl_insert", "smg_mag_in"][reload_snd], 0.0)
		reload_snd += 1
	var gpos := _key(p, [[0.0, Vector3.ZERO], [0.15, Vector3(-0.14, 0.06, 0.04)],
		[0.85, Vector3(-0.14, 0.06, 0.04)], [1.0, Vector3.ZERO]])
	var grot := _key(p, [[0.0, Vector3.ZERO], [0.15, Vector3(-0.18, 0.38, 0.22)],
		[0.85, Vector3(-0.18, 0.38, 0.22)], [1.0, Vector3.ZERO]])
	# Rocket path in gun-local space (origin = warhead body centre,
	# seated at MAG_PIVOT[14]). It rises from below-right, aligns
	# ahead of the muzzle (stick pointing back at the tube mouth),
	# then slides straight back (-Z) into the tube.
	var seat: Vector3 = MAG_PIVOT[14]
	var rocket := _key(p, [
		[0.0, seat + Vector3(0.28, -0.62, 0.30)],
		[0.30, seat + Vector3(0.10, -0.34, 0.52)],
		[0.50, seat + Vector3(0, 0, 0.58)],
		[0.62, seat + Vector3(0, 0, 0.50)],
		[0.86, seat],
		[1.0, seat]])
	var rrot := _key(p, [
		[0.0, Vector3(0.55, 0, 0.35)], [0.30, Vector3(0.25, 0, 0.15)],
		[0.50, Vector3.ZERO], [1.0, Vector3.ZERO]])
	# Support hand grips the rocket body and pushes it home, then
	# lets go and returns to the front grip.
	var hand_target := rocket + Vector3(0.02, -0.10, -0.02)
	var hand := _key(p, [
		[0.0, Vector3.ZERO],
		[0.30, hand_target - SUPPORT_POS[13]],
		[0.86, hand_target - SUPPORT_POS[13]],
		[0.93, Vector3(0.02, -0.06, 0.10)],
		[1.0, Vector3.ZERO]])
	# Recompute hand on the moving rocket during carry/insert so it
	# never detaches (keyframe above only sets the endpoints).
	if p > 0.30 and p <= 0.86:
		hand = hand_target - SUPPORT_POS[13]
	_pose_support(hand, Vector3(-0.35, 0, 0.25) * clampf(p / 0.3, 0.0, 1.0) * clampf((1.0 - p) / 0.14, 0.0, 1.0))
	if rpg_warhead_node:
		rpg_warhead_node.visible = p >= 0.86
	if mag_prop:
		mag_prop.visible = p >= 0.08 and p < 0.86
		mag_prop.position = rocket
		mag_prop.rotation = rrot
	_set_hide_mag(false)
	return [gpos, grot]

func _pistol_reload_pose(p: float) -> Array:
	var beats := [0.14, 0.62, 0.80]  # mag drops / fresh mag seats / slide racks
	while reload_snd < 3 and p >= beats[reload_snd]:
		if reload_snd == 0:
			game.play_sfx("pistol_mag_out", 0.0)
		elif reload_snd == 1:
			game.play_sfx("pistol_mag", 0.0)
		elif reload_snd == 2:
			game.play_sfx("pistol_rack", 0.0)
		reload_snd += 1
	var sup: Vector3 = SUPPORT_POS[cur]
	var piv: Vector3 = MAG_PIVOT[cur]
	var gpos := _key(p, [[0.0, Vector3.ZERO], [0.15, Vector3(-0.11, 0.10, 0.02)],
		[0.70, Vector3(-0.12, 0.11, 0.025)], [0.92, Vector3(-0.05, 0.04, 0.01)], [1.0, Vector3.ZERO]])
	var grot := _key(p, [[0.0, Vector3.ZERO], [0.15, Vector3(0.14, 0.38, 0.38)],
		[0.70, Vector3(0.14, 0.38, 0.38)], [0.92, Vector3(0.05, 0.14, 0.14)], [1.0, Vector3.ZERO]])
	var hand := _key(p, [
		[0.0, Vector3.ZERO],
		[0.14, Vector3(0.015, -0.10, -0.01)],
		[0.30, Vector3(0.04, -0.34, -0.03)],
		[0.44, Vector3(0.015, -0.30, -0.01)],
		[0.60, Vector3(0.0, -0.045, 0.0)],
		[0.66, Vector3(0.0, -0.085, 0.0)],
		[0.70, Vector3(0.0, -0.02, 0.0)],
		[0.80, Vector3(0.0, 0.175, 0.015)],
		[0.86, Vector3(0.0, 0.175, -0.055)],
		[0.91, Vector3(0.0, 0.155, 0.02)],
		[1.0, Vector3.ZERO]])
	var hrot := _key(p, [
		[0.0, Vector3.ZERO], [0.30, Vector3(-0.4, 0, 0.3)],
		[0.62, Vector3(-0.3, 0, 0.25)], [0.80, Vector3(0.55, 0, 0.1)],
		[0.91, Vector3(0.4, 0, 0.05)], [1.0, Vector3.ZERO]])
	_pose_support(hand, hrot)
	if gun_shader:
		# Slide racks back with the hand pull, snaps forward on release
		var sb := 0.0
		if p > 0.80 and p < 0.91:
			sb = 0.038 * sin(clampf((p - 0.80) / 0.11, 0.0, 1.0) * PI)
		gun_shader.set_shader_parameter("slide_back", sb)
	if mag_prop:
		if p < 0.14:
			mag_prop.visible = false
			_set_hide_mag(false)
		elif p < 0.30:
			# Mag drops out of the grip, falling away below frame
			_set_hide_mag(true)
			mag_prop.visible = true
			var k := clampf((p - 0.14) / 0.16, 0.0, 1.0)
			mag_prop.position = piv + Vector3(0.01 * k, -0.34 * k * k, -0.02 * k)
			mag_prop.rotation = Vector3(0.3 * k, 0, 0.25 * k)
		elif p < 0.44:
			mag_prop.visible = false
		elif p < 0.62:
			# Fresh mag rises into the grip with the support hand
			mag_prop.visible = true
			var k := clampf((p - 0.44) / 0.18, 0.0, 1.0)
			mag_prop.position = piv + Vector3(0, -0.26 * (1.0 - k), -0.01 * (1.0 - k))
			mag_prop.rotation = Vector3(0.2, 0, 0.15) * (1.0 - k)
		else:
			mag_prop.visible = false
			_set_hide_mag(false)
	return [gpos, grot]

# Rotating-drum reload: support hand grabs the drum and it ROTATES
# out of the way -- rolling sideways/up around a longitudinal
# pivot at its upper-right edge, rear chamber face exposed toward
# the player. The drum then indexes 60 degrees per grenade so each
# empty chamber rotates up to the load port at the top; grenades
# are inserted tip-first from behind, then the drum rolls back
# into the frame. Timeline (seconds): cant/grab 0-0.30, drum
# rotates out 0.30-0.80, inserts 0.80-0.80+0.52/round (index in
# the first 0.28 of each beat), drum rotates back over 0.50, settle.
func _gl_reload_pose(p: float) -> Array:
	var rounds := maxi(reload_rounds, 1)
	var t := p * reload_dur
	var t_open0 := 0.30
	var t_open1 := 0.80
	var t_ins0 := 0.80
	var t_ins1 := t_ins0 + 0.52 * float(rounds)
	var t_close1 := t_ins1 + 0.50
	# Drum roll-out amount 0..1, smoothstep both ways
	var open_amt := 0.0
	if t < t_open0:
		open_amt = 0.0
	elif t < t_open1:
		var k := clampf((t - t_open0) / (t_open1 - t_open0), 0.0, 1.0)
		open_amt = k * k * (3.0 - 2.0 * k)
	elif t < t_ins1:
		open_amt = 1.0
	elif t < t_close1:
		var k := clampf((t - t_ins1) / (t_close1 - t_ins1), 0.0, 1.0)
		open_amt = 1.0 - k * k * (3.0 - 2.0 * k)
	else:
		open_amt = 0.0
	var roll := GL_DRUM_ROLL * open_amt
	# Drum index spin: align first empty chamber while rolling out,
	# then step -60 degrees at the start of each insert beat.
	var beat := clampf((t - t_ins0) / 0.52, 0.0, float(rounds) - 0.001)
	var beat_i := int(floor(beat))
	var beat_f := beat - float(beat_i)
	var spin := gl_spin_load0
	if t < t_open1:
		var k := clampf((t - t_open0) / (t_open1 - t_open0), 0.0, 1.0)
		spin = lerpf(gl_spin_start, gl_spin_load0, k * k * (3.0 - 2.0 * k))
	elif t < t_ins1:
		var prev := gl_spin_load0 - deg_to_rad(60.0) * float(beat_i)
		var k := clampf(beat_f / 0.28, 0.0, 1.0)
		spin = prev - deg_to_rad(60.0) * (k * k * (3.0 - 2.0 * k)) if beat_i > 0 else gl_spin_load0
	else:
		spin = gl_spin_load0 - deg_to_rad(60.0) * float(maxi(rounds - 1, 0))
	gl_drum_spin = spin
	gl_drum_spin_target = spin
	if gl_drum_pivot:
		gl_drum_pivot.rotation.z = roll
	if gl_drum_spin_node:
		gl_drum_spin_node.rotation.z = spin
	_gl_update_bases(reload_start_ammo + reload_inserted)
	# Sounds: latch clunk as the drum breaks free, clack fully out,
	# insert thunk per grenade, snap as it rolls home.
	if reload_snd == 0 and t >= t_open0:
		reload_snd = 1
		game.play_sfx("smg_mag_out", 0.0)
	if reload_snd == 1 and t >= t_open1:
		reload_snd = 2
		game.play_sfx("gl_charge", 0.02)
	while reload_inserted < rounds and t >= t_ins0 + 0.52 * (float(reload_inserted) + 0.68):
		reload_inserted += 1
		if ammo[cur] < _mag_cap() and reserve[cur] > 0:
			ammo[cur] += 1
			reserve[cur] -= 1
			_update_hud()
		game.play_sfx("gl_insert", 0.03)
	if reload_snd == 2 and t >= t_close1 - 0.03:
		reload_snd = 3
		game.play_sfx("gl_charge", 0.02)
		game.play_sfx("smg_mag_in", 0.0)
	# Gun pose: center-frame, canted so the exposed rear chamber
	# face reads; small jerk as the drum rolls home.
	var cant := clampf(t / 0.45, 0.0, 1.0) * clampf((reload_dur - t) / 0.25, 0.0, 1.0)
	cant = cant * cant * (3.0 - 2.0 * cant)
	var snap := exp(-pow((t - t_close1) * 9.0, 2.0))
	var gpos := Vector3(-0.30, 0.16, -0.10) * cant + Vector3(0, 0.015, 0.03) * snap
	var grot := Vector3(-0.06, -0.72, 0.28) * cant + Vector3(-0.08, 0, 0) * snap
	# Rolled drum center + load-port chamber (top of drum) in
	# gun-local space. Chamber rear face is 0.071 behind center.
	var roll_basis := Basis(Vector3(0, 0, 1), roll)
	var drum_center: Vector3 = GL_DRUM_PIVOT + roll_basis * (GL_DRUM_CENTER - GL_DRUM_PIVOT)
	var chamber: Vector3 = drum_center + roll_basis * Vector3(0, GL_CHAMBER_R, -0.071)
	# Support hand grab point on the drum rim (upper-left of drum)
	var grab: Vector3 = drum_center + roll_basis * Vector3(0.055, 0.068, 0.01)
	var sup: Vector3 = SUPPORT_POS[cur]
	var hand_abs := sup
	var hand_rot := Vector3.ZERO
	var gren_visible := false
	var gren_pos := Vector3.ZERO
	if t < t_ins0:
		# Hand leaves the handguard, grabs the drum rim, and rolls
		# the drum out of the way with it.
		var grab_k := clampf(t / t_open0, 0.0, 1.0)
		hand_abs = sup.lerp(grab, grab_k * grab_k * (3.0 - 2.0 * grab_k))
		hand_rot = Vector3(0, 0, roll * 0.7)
	elif t < t_ins1:
		# Per round: drum indexes the next empty chamber to the
		# top while the hand rises from below-behind holding a
		# grenade, lines it up, shoves it in tip-first from the
		# rear, then drops down for the next one.
		var low := chamber + Vector3(0.08, -0.26, -0.10)
		var present := chamber + Vector3(0.0, -0.02, -0.20)
		var seated := chamber + Vector3(0, 0, -0.012)
		gren_pos = _key(beat_f, [[0.0, low], [0.36, present],
			[0.52, chamber + Vector3(0, -0.008, -0.16)], [0.68, seated],
			[1.0, seated]])
		gren_visible = beat_f < 0.70
		hand_abs = _key(beat_f, [[0.0, low + Vector3(0.03, -0.07, -0.05)],
			[0.36, present + Vector3(0.03, -0.07, -0.05)],
			[0.68, seated + Vector3(0.02, -0.055, -0.07)],
			[0.86, chamber + Vector3(0.09, -0.22, -0.13)],
			[1.0, low + Vector3(0.03, -0.07, -0.05)]])
		hand_rot = Vector3(-0.7, 0, 0.35)
	elif t < t_close1:
		# Hand grabs the drum rim again and rolls it back into
		# the frame until it seats.
		var k := clampf((t - t_ins1) / (t_close1 - t_ins1), 0.0, 1.0)
		var from := chamber + Vector3(0.09, -0.22, -0.13)
		hand_abs = from.lerp(grab, clampf(k / 0.35, 0.0, 1.0)) if k < 0.35 else grab
		hand_rot = Vector3(0, 0, roll * 0.7)
	else:
		# Drum home: support hand returns to the handguard.
		var settle_k := clampf((t - t_close1) / maxf(reload_dur - t_close1, 0.01), 0.0, 1.0)
		hand_abs = grab.lerp(sup, settle_k * settle_k * (3.0 - 2.0 * settle_k))
	_pose_support(hand_abs - sup, hand_rot)
	if mag_prop:
		mag_prop.visible = gren_visible
		if gren_visible:
			mag_prop.position = gren_pos
			mag_prop.rotation = Vector3(PI * 0.5, 0, roll)  # tip forward, into chamber
			mag_prop.scale = Vector3.ONE * 1.0  # fits the chamber mouth
	return [gpos, grot]

# Revolver reload: gun cants, cylinder swings out sideways, support
# hand pushes the ejector (bases clear), brings a speedloader up and
# seats 5 rounds, then snaps the cylinder shut. Timeline (2.8s):
# cant 0-0.3, swing out 0.3-0.7, eject 0.7-1.1, speedloader
# 1.1-1.9, snap shut 1.9-2.3, settle.
func _revolver_reload_pose(p: float) -> Array:
	var t := p * reload_dur
	var cant := clampf(t / 0.35, 0.0, 1.0) * clampf((reload_dur - t) / 0.3, 0.0, 1.0)
	cant = cant * cant * (3.0 - 2.0 * cant)
	var gpos := Vector3(-0.14, 0.09, -0.02) * cant
	var grot := Vector3(0.12, 0.30, 0.42) * cant
	# Cylinder swing-out amount (sideways, local +X = shooter's left)
	var open_amt := 0.0
	if t < 0.3:
		open_amt = 0.0
	elif t < 0.7:
		var k := clampf((t - 0.3) / 0.4, 0.0, 1.0)
		open_amt = k * k * (3.0 - 2.0 * k)
	elif t < 1.9:
		open_amt = 1.0
	elif t < 2.3:
		var k2 := clampf((t - 1.9) / 0.4, 0.0, 1.0)
		open_amt = 1.0 - k2 * k2 * (3.0 - 2.0 * k2)
	if rev_cyl_pivot:
		rev_cyl_pivot.rotation.y = -1.15 * open_amt
		rev_cyl_pivot.position.x = 0.045 * open_amt
	# Bases: spent rounds eject at 0.95, fresh bases appear as the
	# speedloader seats at 1.75.
	if t < 0.95:
		_rev_update_bases(reload_start_ammo)
	elif t < 1.75:
		_rev_update_bases(0)
	else:
		_rev_update_bases(mini(5, reload_start_ammo + mini(5 - reload_start_ammo, reserve[cur] + (5 - reload_start_ammo))))
	# Support hand: leaves grip, pushes cylinder out, ejector tap,
	# down for speedloader, up to seat it, snap shut, back to grip.
	var hand := _key(p, [
		[0.0, Vector3.ZERO],
		[0.12, Vector3(0.05, 0.06, 0.03)],
		[0.25, Vector3(0.10, 0.09, 0.05)],
		[0.34, Vector3(0.10, 0.13, 0.02)],
		[0.45, Vector3(0.06, -0.28, -0.02)],
		[0.60, Vector3(0.08, -0.10, 0.02)],
		[0.68, Vector3(0.10, 0.085, -0.01)],
		[0.74, Vector3(0.10, 0.06, -0.03)],
		[0.82, Vector3(0.05, 0.05, 0.03)],
		[0.92, Vector3(0.01, -0.02, -0.01)],
		[1.0, Vector3.ZERO]])
	var hrot := _key(p, [
		[0.0, Vector3.ZERO], [0.25, Vector3(-0.4, 0, 0.5)],
		[0.60, Vector3(-0.7, 0, 0.3)], [0.82, Vector3(-0.3, 0, 0.4)],
		[1.0, Vector3.ZERO]])
	_pose_support(hand, hrot)
	# Speedloader prop rides with the support hand 0.45..0.74
	if mag_prop:
		if p > 0.45 and p < 0.74:
			mag_prop.visible = true
			var sup: Vector3 = SUPPORT_POS[cur]
			mag_prop.position = sup + hand + Vector3(0.0, 0.045, 0.01)
			mag_prop.rotation = Vector3(0, -1.15 * open_amt, 0)
		else:
			mag_prop.visible = false
	return [gpos, grot]


# Shotgun tube reload: gun cants roll-over so the loading port
# underneath reads; support hand leaves the pump, brings a shell
# up from below and thumbs it into the tube per shell (ammo counts
# per shell, insert click each), then racks the pump at the end.
# Timeline: cant 0-0.35, inserts 0.35-0.35+0.50/shell, pump rack
# over the last 0.50s, settle.
func _shotgun_reload_pose(p: float) -> Array:
	var rounds := maxi(reload_rounds, 1)
	var t := p * reload_dur
	var t_ins0 := 0.35
	var t_ins1 := t_ins0 + 0.50 * float(rounds)
	var cant := clampf(t / 0.4, 0.0, 1.0) * clampf((reload_dur - t) / 0.3, 0.0, 1.0)
	cant = cant * cant * (3.0 - 2.0 * cant)
	var gpos := Vector3(-0.14, 0.10, -0.02) * cant
	var grot := Vector3(0.10, 0.22, 0.55) * cant
	var sup: Vector3 = SUPPORT_POS[cur]
	var port := Vector3(0, -0.055, 0.06)  # loading port, gun-local
	var hand_abs := sup
	var hand_rot := Vector3.ZERO
	var shell_visible := false
	var shell_pos := Vector3.ZERO
	if t < t_ins0:
		var k := clampf(t / t_ins0, 0.0, 1.0)
		hand_abs = sup.lerp(port + Vector3(0.05, -0.20, -0.06), k * k * (3.0 - 2.0 * k))
		hand_rot = Vector3(-0.6, 0, 0.3) * k
	elif t < t_ins1:
		var beat := clampf((t - t_ins0) / 0.50, 0.0, float(rounds) - 0.001)
		var beat_f: float = beat - floor(beat)
		var low := port + Vector3(0.06, -0.26, -0.08)
		var present := port + Vector3(0.0, -0.075, -0.02)
		var seated := port + Vector3(0, -0.01, 0.035)
		shell_pos = _key(beat_f, [[0.0, low], [0.38, present], [0.62, port + Vector3(0, -0.035, 0.0)], [0.78, seated], [1.0, seated]])
		shell_visible = beat_f < 0.80
		hand_abs = _key(beat_f, [[0.0, low + Vector3(0.02, -0.05, -0.04)],
			[0.38, present + Vector3(0.02, -0.05, -0.04)],
			[0.78, seated + Vector3(0.01, -0.045, -0.05)],
			[0.92, port + Vector3(0.07, -0.20, -0.08)],
			[1.0, low + Vector3(0.02, -0.05, -0.04)]])
		hand_rot = Vector3(-0.7, 0, 0.3)
		while reload_inserted < rounds and t >= t_ins0 + 0.50 * (float(reload_inserted) + 0.78):
			reload_inserted += 1
			if ammo[cur] < _mag_cap() and reserve[cur] > 0:
				ammo[cur] += 1
				reserve[cur] -= 1
				_update_hud()
			game.play_sfx("shotgun_shell", 0.03)
	else:
		# Rack the pump: hand back on the forend, pump slides
		# back then forward with the pump sound.
		var k := clampf((t - t_ins1) / maxf(reload_dur - t_ins1, 0.01), 0.0, 1.0)
		var pk := sin(clampf((k - 0.25) / 0.6, 0.0, 1.0) * PI) if k > 0.25 else 0.0
		if sg_pump_node:
			sg_pump_node.position.z = 0.20 - 0.085 * pk
		if reload_snd == 0 and k >= 0.30:
			reload_snd = 1
			game.play_sfx("shotgun_pump", 0.02)
		hand_abs = (port + Vector3(0.07, -0.20, -0.08)).lerp(sup + Vector3(0, 0, -0.085 * pk), clampf(k / 0.25, 0.0, 1.0))
		hand_rot = Vector3(-0.7, 0, 0.3) * (1.0 - clampf(k / 0.25, 0.0, 1.0))
	_pose_support(hand_abs - sup, hand_rot)
	if mag_prop:
		mag_prop.visible = shell_visible
		if shell_visible:
			mag_prop.position = shell_pos
			mag_prop.rotation = Vector3(0, 0, 0)  # shell axis along tube (+Z)
			mag_prop.scale = Vector3.ONE * 1.35
	return [gpos, grot]

func _near_titan() -> bool:
	var titan := get_tree().get_first_node_in_group("titan")
	return titan != null and titan.deployed and not titan.dropping and not titan.embarked and global_position.distance_to(titan.global_position) < 5.0

func _abilities(delta: float, t: Dictionary) -> void:
	melee_cd -= delta
	tactical_cd -= delta * (1.33 if _kit2() == 0 else 1.0) / maxf(tactical_cd_mult, 0.01)  # Power Cell; Super Charger/Pull Rank halve
	ordnance_cd -= delta
	phase_t = maxf(phase_t - delta, 0.0)
	holo_t = maxf(holo_t - delta, 0.0)
	pulse_t = maxf(pulse_t - delta, 0.0)
	if cloak_t > 0.0:
		cloak_t -= delta
		if cloak_t <= 0.0 and viewmodel:
			viewmodel.visible = true
	# Melee: RS click / F / touch Melee
	var melee_now: bool = Input.is_key_pressed(KEY_F) or game.pad_pressed("melee") or bool(t.get("melee", false))
	if melee_now and not prev_melee and melee_cd <= 0.0:
		melee_cd = 0.55
		if _burn("ghost_squad"): ghost_break_t = 1.2; cloak_t = 0.0
		if viewmodel:
			var tw := create_tween()
			tw.tween_property(viewmodel, "rotation:x", -0.9, 0.09)
			tw.tween_property(viewmodel, "rotation:x", 0.0, 0.18)
		var from := cam.global_position
		var dir := -cam.global_transform.basis.z
		var query := PhysicsRayQueryParameters3D.create(from, from + dir * 2.6)
		query.exclude = [get_rid()]
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if hit and hit.collider.is_in_group("dummy"):
			game.damage_dummy(hit.collider, 100.0, false, "melee", false, hit.position, from)
	prev_melee = melee_now
	# Lethal (RB / Gadget 1): throwing axe x2 or frag, both
	# hold-to-hold, release-to-throw (touch gadget button same).
	var tac_now: bool = Input.is_key_pressed(KEY_G) or game.pad_pressed("ordnance") or bool(t.get("gadget", false))
	var lethal_pick := int(game.settings.get("loadout_lethal", 1))
	var burn_lethal := _burn_lethal_kind()
	if tac_now and not prev_tactical and holding_throw == "" and burn_lethal == "satchel" and (burn_satchel_placed or (burn_satchel_placed or not get_tree().get_nodes_in_group("burn_satchel").is_empty())):
		# Surplus Satchels: pressing lethal again detonates the charge.
		if game and game.has_method("detonate_satchel"):
			game.detonate_satchel()
		for sc in get_tree().get_nodes_in_group("burn_satchel"):
			if is_instance_valid(sc) and sc.has_method("detonate"): sc.detonate()
		burn_satchel_placed = false
		ordnance_cd = 1.2
		get_tree().call_group("hud", "show_message", "Satchel detonated!")
	elif tac_now and not prev_tactical and holding_throw == "":
		if burn_lethal != "":
			if ordnance_cd <= 0.0:
				_start_hold_throw(burn_lethal)  # infinite ordnance card
		elif lethal_pick == 0:
			if axe_count > 0:
				_start_hold_throw("axe")
			else:
				get_tree().call_group("hud", "show_message", "No axes left")
		elif ordnance_cd <= 0.0:
			_start_hold_throw({2:"molotov",3:"arc",4:"gravity"}.get(lethal_pick,"frag"))
	if not tac_now and prev_tactical and holding_throw != "":
		_release_throw()
	prev_tactical = tac_now
	# Tactical (LB / Gadget 2): Cloak / Stim / Grapple Hook
	var ord_now: bool = Input.is_key_pressed(KEY_X) or game.pad_pressed("tactical") or bool(t.get("gadget2", false))
	var eff_tac := _effective_tactical()
	if ord_now and not prev_ordnance and tactical_cd > 0.0 and eff_tac == 2:
		grapple_buffer = _buffer_window()
	if grapple_buffer > 0.0 and tactical_cd <= 0.0 and eff_tac == 2 and grapple_t <= 0.0:
		grapple_buffer = 0.0
		_try_grapple()
	if ord_now and not prev_ordnance and tactical_cd <= 0.0:
		match eff_tac:
			4:  # Pulse Blade: sonar reveal through walls
				tactical_cd = 25.0
				pulse_t = 9.0 if _burn("aural_implant") else 4.5  # Aural Implant: long sonar
				if game and game.has_method("pulse_reveal"): game.pulse_reveal(pulse_t)
				get_tree().call_group("hud", "show_message", "Pulse Blade!")
			5:  # Holo Pilot decoy
				tactical_cd = 12.5
				holo_t = 6.0
				if game and game.has_method("spawn_holo"): game.spawn_holo(global_position, -transform.basis.z)
				get_tree().call_group("hud", "show_message", "Holo out!")
			7:  # A-Wall: deployable energy wall, blocks enemy fire/LOS, amps your shots through it
				tactical_cd = 20.0 if _burn("amped_awall") else 25.0
				if game: game.set("awall_amped", _burn("amped_awall"))  # main reads for bigger/x2/longer wall
				if game and game.has_method("spawn_awall"): game.spawn_awall(global_position + -transform.basis.z * 1.6 + Vector3(0, 1.1, 0), yaw)
				get_tree().call_group("hud", "show_message", "A-Wall deployed!")
			6:  # Phase Shift
				tactical_cd = 20.0
				phase_t = 2.0
				velocity += -transform.basis.z * 6.0
				get_tree().call_group("hud", "show_message", "Phase!")
			3:  # Smoke grenade: cloud blocks enemy line of sight
				tactical_cd = 10.0 if _burn("amped_smoke") else 14.0
				var sdir := -cam.global_transform.basis.z
				var sg := RigidBody3D.new()
				sg.set_script(load("res://scripts/grenade.gd"))
				sg.process_mode = Node.PROCESS_MODE_PAUSABLE
				sg.position = cam.global_position + sdir * 0.6
				sg.smoke = true
				sg.amped_smoke = _burn("amped_smoke")  # damages + reveals inside
				get_parent().add_child(sg)
				sg.add_collision_exception_with(self)
				sg.linear_velocity = sdir * 24.0 + Vector3.UP * 5.0
				get_tree().call_group("hud", "show_message", "Smoke out!")
			1:  # Stim: regenerate health + massive speed + FOV kick
				tactical_cd = 6.0 if _burn("turbo_engine") else 12.0  # Turbo: stim recharges twice as fast
				stim_t = 7.0 if _burn("smuggled_stimulant") else 3.5
				get_tree().call_group("hud", "show_message", "Stim!")
			2:  # Grapple hook (swing physics, round 3)
				_try_grapple()
			_:  # Cloak (default)
				tactical_cd = 10.0 if _burn("active_camo") else 8.0
				cloak_t = 6.0 if _burn("active_camo") else 3.0
				if viewmodel:
					viewmodel.visible = false
				get_tree().call_group("hud", "show_message", "Cloak active")
	prev_ordnance = ord_now
	# Stim regen + grapple pull/rope
	if stim_t > 0.0:
		stim_t -= delta
		hp = minf(hp + 35.0 * delta, 100.0)
	if grapple_t > 0.0:
		grapple_t -= delta
		grapple_age += delta
		var to_anchor := grapple_anchor - global_position
		# Line-of-sight break detach
		var lq := PhysicsRayQueryParameters3D.create(global_position, grapple_anchor)
		lq.exclude = [get_rid()]
		var lhit := get_world_3d().direct_space_state.intersect_ray(lq)
		if not lhit.is_empty() and (lhit.position as Vector3).distance_to(grapple_anchor) > 0.6:
			grapple_los_t += delta
		else:
			grapple_los_t = 0.0
		if grapple_los_t > 0.25:
			grapple_t = 0.0
		elif to_anchor.length() < 1.6:
			grapple_t = 0.0
			# B6 slingshot exit: keep momentum along look/move dir,
			# at least 10 m/s, instead of killing it to 40%.
			# (Toned down 2026-12-18, Logan: grapple propelled too
			# fast — was 14 m/s min exit + 4.0 pop.)
			var exit_dir := -cam.global_transform.basis.z
			exit_dir.y = 0.0
			exit_dir = exit_dir.normalized() if exit_dir.length() > 0.01 else Vector3.FORWARD
			var keep := maxf(Vector3(velocity.x, 0, velocity.z).length(), 10.0)
			velocity = exit_dir * keep + Vector3.UP * 3.0
			jumps = mini(jumps, 1)
		else:
			# Swing: accelerate toward anchor, reel floor, gravity x0.55
			# (counteract 45% here; air steer still bends the pendulum).
			# Toned down 2026-12-18 (Logan): pull 55 -> 28 m/s^2
			# and diminishing above 11 m/s toward the anchor (to
			# 12% by 26 m/s), reel floor 14 -> 9 m/s (about sprint
			# speed), gentler reel-in. Long grapples used to arrive
			# at 40-70 m/s; now ~22-27. Existing momentum is never
			# braked or capped — only the pull's gain tapers.
			var gdir2 := to_anchor.normalized()
			var radial := velocity.dot(gdir2)
			var pull_scale := clampf(1.0 - maxf(radial - 11.0, 0.0) / 15.0, 0.12, 1.0)
			velocity += gdir2 * 28.0 * pull_scale * delta
			velocity.y += GRAVITY * 0.45 * delta
			radial = velocity.dot(gdir2)
			if radial < 9.0:
				velocity += gdir2 * (9.0 - radial) * minf(1.0, 6.0 * delta)
		_update_grapple_line()
	elif grapple_line:
		grapple_line.visible = false
	# Special (D-pad Down / touch Spec / V): Smart Pistol or
	# deployable M2 HMG, per loadout pick.
	var special_now: bool = Input.is_key_pressed(KEY_V) or game.pad_pressed("special") or bool(t.get("special", false))
	if special_now and not prev_special:
		_activate_special()
	prev_special = special_now
	# D-pad Left also activates the special (Logan's mapping).
	var anti_now: bool = game.pad_pressed("anti_titan")
	if anti_now and not prev_anti:
		_activate_special()
	prev_anti = anti_now
	get_tree().call_group("hud", "set_hud_state", _hud_state())

func _update_grapple_line() -> void:
	if grapple_line == null:
		grapple_line = MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.02, 0.02, 1.0)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(0.95, 0.62, 0.18)
		bm.material = m
		grapple_line.mesh = bm
		get_parent().add_child(grapple_line)
	var from := cam.global_position + Vector3(0, -0.15, 0)
	var mid := (from + grapple_anchor) * 0.5
	grapple_line.visible = true
	grapple_line.global_position = mid
	grapple_line.scale = Vector3(1, 1, from.distance_to(grapple_anchor))
	grapple_line.look_at(grapple_anchor, Vector3.UP)

# Hold-to-throw: item appears in hand while the button is held
# (aim with it), release throws it.
# Sci-fi throwing axe: dark tech handle with grip rings + orange
# accents, angular blade with glowing cyan energy edge.
func _build_axe(parent: Node3D) -> void:
	var dark := _vm_mat(Color(0.13, 0.15, 0.18))
	var steel := _vm_mat(Color(0.45, 0.52, 0.60))
	var orange := _vm_mat(Color(0.878, 0.482, 0.165))
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(0.30, 0.95, 1.0)
	var handle := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.013; cm.bottom_radius = 0.016; cm.height = 0.44; cm.radial_segments = 12
	cm.material = dark
	handle.mesh = cm
	parent.add_child(handle)
	for i in 4:  # grip rings
		var ring := MeshInstance3D.new()
		var rm := CylinderMesh.new()
		rm.top_radius = 0.019; rm.bottom_radius = 0.019; rm.height = 0.014; rm.radial_segments = 12
		rm.material = orange if i == 1 else steel
		ring.mesh = rm
		ring.position = Vector3(0, -0.16 + i * 0.055, 0)
		parent.add_child(ring)
	_vm_box(parent, Vector3(0.020, 0.05, 0.020), Vector3(0, -0.24, 0), Vector3.ZERO, orange)  # pommel
	# Angular head: cheek plates + glowing edge + rear spike + top fin
	_vm_box(parent, Vector3(0.030, 0.13, 0.13), Vector3(0, 0.19, -0.035), Vector3(-0.25, 0, 0), steel)
	_vm_box(parent, Vector3(0.034, 0.07, 0.07), Vector3(0, 0.22, 0.0), Vector3.ZERO, dark)
	_vm_box(parent, Vector3(0.012, 0.19, 0.035), Vector3(0, 0.19, -0.115), Vector3(-0.25, 0, 0), glow)  # blade edge forward (-Z)
	_vm_box(parent, Vector3(0.014, 0.05, 0.11), Vector3(0, 0.21, 0.075), Vector3(0.2, 0, 0), steel)  # rear spike toward holder
	_vm_box(parent, Vector3(0.008, 0.035, 0.06), Vector3(0, 0.27, -0.02), Vector3(-0.4, 0, 0), glow)
	_vm_box(parent, Vector3(0.036, 0.018, 0.018), Vector3(0, 0.13, -0.02), Vector3.ZERO, orange)


# Throwing arm built in VIEWMODEL space (not inside the scaled/rotated
# item prop, whose short forearm ended mid-screen = floating arm).
# Dynamic segments wrist -> elbow -> shoulder, shoulder well off the
# bottom-right of the frame so the arm is connected to the body.
func _build_throw_arm(glove: Material, sleeve: Material) -> void:
	throw_arm = Node3D.new()
	viewmodel.add_child(throw_arm)
	throw_arm.set_meta("no_shadow", true)
	throw_arm_parts = []
	var cuff: Material = _arm_mats()[3]
	for spec in [[0.030, 0.042, glove], [0.044, 0.054, sleeve], [0.047, 0.050, cuff], [0.047, 0.058, sleeve]]:
		var mi := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = spec[1]
		cyl.bottom_radius = spec[0]
		cyl.height = 1.0
		cyl.radial_segments = 14
		cyl.material = spec[2]
		mi.mesh = cyl
		throw_arm.add_child(mi)
		throw_arm_parts.append(mi)
	for spec in [[0.040, glove], [0.054, cuff], [0.060, sleeve]]:
		throw_arm_parts.append(_vm_joint(throw_arm, Vector3.ZERO, spec[0], spec[1]))
	_pose_throw_arm(0.0)

func _pose_throw_arm(wk: float) -> void:
	if throw_arm == null or not is_instance_valid(throw_arm) or throw_prop == null or throw_arm_parts.size() != 7:
		return
	var wrist: Vector3 = throw_prop.position + Basis.from_euler(throw_prop.rotation) * (throw_wrist_local * throw_prop.scale.x)
	var elbow := Vector3(0.38, -0.44, -0.38).lerp(Vector3(0.44, -0.35, -0.34), wk)
	var shoulder := Vector3(0.56, -0.88, -0.30)  # off-frame bottom-right = body
	_set_limb(throw_arm_parts[0], wrist, wrist.lerp(elbow, 0.58))
	_set_limb(throw_arm_parts[1], wrist.lerp(elbow, 0.36), elbow + (elbow - wrist).normalized() * 0.06)
	_set_limb(throw_arm_parts[2], wrist.lerp(elbow, 0.38), wrist.lerp(elbow, 0.56))
	_set_limb(throw_arm_parts[3], elbow - (shoulder - elbow).normalized() * 0.05, shoulder)
	throw_arm_parts[4].position = wrist
	throw_arm_parts[5].position = wrist.lerp(elbow, 0.47)
	throw_arm_parts[6].position = elbow

func _start_hold_throw(kind: String) -> void:
	holding_throw = kind
	throw_hold_t = 0.0
	if throw_prop:
		throw_prop.queue_free()
	throw_prop = Node3D.new()
	throw_prop.position = Vector3(0.20, -0.16, -0.58)
	throw_prop.rotation = Vector3(-0.25, 0.15, 0.18)
	throw_prop.scale = Vector3.ONE * 0.60
	viewmodel.add_child(throw_prop)
	# Character hand visibly gripping the item + forearm to bottom-right
	var _am := _arm_mats()
	var glove: Material = _am[0]
	var skin: Material = _am[1]
	var sleeve: Material = _am[2]
	if kind == "axe":
		_build_axe(throw_prop)
		# Right hand gripping the handle, correct way round: back of
		# hand / palm heel on the NEAR side (+Z, toward camera) and
		# right (+X), fingers wrap across the FRONT of the handle
		# (-Z) with fingertips curling round the left side, thumb
		# laid diagonally across the near side over the fingers.
		# (Was backwards: palm on the far side, fingers facing camera.)
		_vm_box(throw_prop, Vector3(0.050, 0.105, 0.040), Vector3(0.020, -0.10, 0.026), Vector3(0, 0, 0.08), glove)
		for i in 4:
			var y := -0.055 - i * 0.027
			_vm_box(throw_prop, Vector3(0.058, 0.022, 0.024), Vector3(-0.004, y, -0.024), Vector3.ZERO, skin)
			_vm_box(throw_prop, Vector3(0.022, 0.021, 0.042), Vector3(-0.033, y, -0.004), Vector3.ZERO, skin)
		_vm_box(throw_prop, Vector3(0.020, 0.075, 0.022), Vector3(0.006, -0.062, 0.034), Vector3(0.15, 0, 0.55), skin)  # thumb across near side
		throw_wrist_local = Vector3(0.045, -0.17, 0.035)
		_build_throw_arm(glove, sleeve)
		get_tree().call_group("hud", "show_message", "Axe ready — release to throw (%d left)" % axe_count)
	elif kind in ["mine", "satchel", "arc"]:
		if kind == "mine":
			var disc := MeshInstance3D.new()
			var dm := CylinderMesh.new()
			dm.top_radius = 0.11; dm.bottom_radius = 0.13; dm.height = 0.05; dm.radial_segments = 16
			dm.material = _vm_mat(Color(0.16, 0.18, 0.20))
			disc.mesh = dm
			throw_prop.add_child(disc)
			_vm_ball(throw_prop, 0.028, Vector3(0, 0.04, 0), Vector3.ONE, Vector3.ZERO, _glow_mat(Color(1.0, 0.2, 0.15)))
		elif kind == "satchel":
			_vm_box(throw_prop, Vector3(0.20, 0.07, 0.14), Vector3.ZERO, Vector3.ZERO, _vm_mat(Color(0.30, 0.32, 0.22)))
			_vm_box(throw_prop, Vector3(0.10, 0.03, 0.06), Vector3(0, 0.05, 0), Vector3.ZERO, _vm_mat(Color(0.85, 0.45, 0.12)))
		else:
			_vm_ball(throw_prop, 0.05, Vector3.ZERO, Vector3.ONE, Vector3.ZERO, _glow_mat(Color(0.35, 0.75, 1.0)))
		_vm_box(throw_prop, Vector3(0.07, 0.05, 0.07), Vector3(0, -0.06, -0.01), Vector3.ZERO, glove)
		for i in 4:
			_vm_box(throw_prop, Vector3(0.02, 0.07, 0.02), Vector3(-0.033 + i * 0.022, -0.02, 0.04), Vector3(0.4, 0, 0), skin)
		throw_wrist_local = Vector3(0.02, -0.10, -0.03)
		_build_throw_arm(glove, sleeve)
		get_tree().call_group("hud", "show_message", {"mine": "Arc Mine ready — release to throw", "satchel": "Satchel ready — release to throw, lethal again detonates", "arc": "Arc Star ready — release to throw"}[kind])
	elif kind == "molotov":
		var bottle := MeshInstance3D.new()
		var bm := CylinderMesh.new()
		bm.top_radius = 0.028; bm.bottom_radius = 0.042; bm.height = 0.20; bm.radial_segments = 12
		bm.material = _vm_mat(Color(0.25, 0.45, 0.25))
		bottle.mesh = bm
		throw_prop.add_child(bottle)
		_vm_ball(throw_prop, 0.032, Vector3(0, 0.13, 0), Vector3.ONE, Vector3.ZERO, _glow_mat(Color(1.0, 0.55, 0.15)))
		_vm_box(throw_prop, Vector3(0.07, 0.05, 0.07), Vector3(0, -0.06, -0.01), Vector3.ZERO, glove)
		for i in 4:
			_vm_box(throw_prop, Vector3(0.02, 0.07, 0.02), Vector3(-0.033 + i * 0.022, -0.02, 0.04), Vector3(0.4, 0, 0), skin)
		throw_wrist_local = Vector3(0.02, -0.10, -0.03)
		_build_throw_arm(glove, sleeve)
		get_tree().call_group("hud", "show_message", "Molotov ready — release to throw")
	else:
		var body := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.045; sm.height = 0.09; sm.radial_segments = 12; sm.rings = 8
		sm.material = _vm_mat(Color(0.30, 0.35, 0.20))
		body.mesh = sm
		throw_prop.add_child(body)
		_vm_box(throw_prop, Vector3(0.02, 0.035, 0.02), Vector3(0, 0.055, 0), Vector3.ZERO, _vm_mat(Color(0.13, 0.14, 0.16)))
		_vm_box(throw_prop, Vector3(0.07, 0.05, 0.07), Vector3(0, -0.045, -0.01), Vector3.ZERO, glove)
		for i in 4:
			_vm_box(throw_prop, Vector3(0.02, 0.07, 0.02), Vector3(-0.033 + i * 0.022, -0.01, 0.04), Vector3(0.4, 0, 0), skin)
		throw_wrist_local = Vector3(0.02, -0.08, -0.03)
		_build_throw_arm(glove, sleeve)
		get_tree().call_group("hud", "show_message", "Frag ready — release to throw" if kind == "frag" else "Ready — release to throw")

func _release_throw() -> void:
	var kind := holding_throw
	holding_throw = ""
	throw_anim_t = 0.22
	if viewmodel:  # throw flick follow-through
		var tw := create_tween()
		tw.tween_property(viewmodel, "rotation:x", -0.55, 0.07)
		tw.tween_property(viewmodel, "rotation:x", 0.0, 0.16)
	if throw_prop:
		throw_prop.queue_free()
		throw_prop = null
	if throw_arm:
		throw_arm.queue_free()
		throw_arm = null
		throw_arm_parts = []
	var dir := -cam.global_transform.basis.z
	if kind == "axe":
		axe_count -= 1
		game.play_sfx("axe_throw", 0.0)
		var a := Node3D.new()
		a.set_script(load("res://scripts/axe.gd"))
		a.position = cam.global_position + dir * 0.5 + Vector3(0, -0.1, 0)
		get_parent().add_child(a)
		a.vel = dir * 30.0 + Vector3.UP * 2.5
		get_tree().call_group("hud", "show_message", "Axes left: %d" % axe_count)
	elif kind == "molotov":
		ordnance_cd = 8.0
		var mg := RigidBody3D.new()
		mg.set_script(load("res://scripts/grenade.gd"))
		mg.process_mode = Node.PROCESS_MODE_PAUSABLE
		mg.position = cam.global_position + dir * 0.6
		get_parent().add_child(mg)
		mg.molotov = true
		mg.source_weapon = "molotov"
		mg.add_collision_exception_with(self)
		mg.linear_velocity = dir * 24.0 + Vector3.UP * 6.0
		mg.angular_velocity = Vector3(6.0, 0, 0)
	elif kind in ["mine", "satchel"] and game and ((kind == "mine" and game.has_method("spawn_burn_mine")) or (kind == "satchel" and game.has_method("spawn_burn_satchel"))):
		# Main-side placed charges: drop at the aim point (or ahead).
		ordnance_cd = 2.0 if kind == "mine" else 1.2
		var mq := PhysicsRayQueryParameters3D.create(cam.global_position, cam.global_position + dir * 14.0)
		mq.exclude = [get_rid()]
		var mhit := get_world_3d().direct_space_state.intersect_ray(mq)
		var mpos: Vector3 = (mhit.position + Vector3(0, 0.08, 0)) if mhit else (global_position + Vector3(dir.x, 0, dir.z).normalized() * 3.5 + Vector3(0, -0.8, 0))
		if kind == "mine":
			game.spawn_burn_mine(mpos)
			get_tree().call_group("hud", "show_message", "Arc Mine placed")
		else:
			game.spawn_burn_satchel(mpos)
			burn_satchel_placed = true
			get_tree().call_group("hud", "show_message", "Satchel placed — lethal again detonates")
	elif kind in ["mine", "satchel"]:
		ordnance_cd = 2.0 if kind == "mine" else 1.2
		var bg := RigidBody3D.new()
		bg.set_script(load("res://scripts/grenade.gd"))
		bg.process_mode = Node.PROCESS_MODE_PAUSABLE
		bg.position = cam.global_position + dir * 0.6
		bg.mine = kind == "mine"
		bg.satchel = kind == "satchel"
		bg.source_weapon = kind
		if kind == "mine":
			bg.blast_radius = 6.0; bg.blast_damage = 110.0; bg.blast_edge_damage = 30.0
		else:
			bg.blast_radius = 7.0; bg.blast_damage = 130.0; bg.blast_edge_damage = 40.0
		get_parent().add_child(bg)
		if kind == "satchel":
			bg.add_to_group("burn_satchel")
			burn_satchel_placed = true
		bg.add_collision_exception_with(self)
		bg.linear_velocity = dir * 24.0 + Vector3.UP * 5.0
		bg.angular_velocity = Vector3(5.0, 0, 0)
	elif kind in ["arc", "gravity"]:
		ordnance_cd = 1.5 if (kind == "arc" and _burn("shock_rocks")) else 10.0
		var sg2 := RigidBody3D.new()
		sg2.set_script(load("res://scripts/grenade.gd"))
		sg2.process_mode = Node.PROCESS_MODE_PAUSABLE
		sg2.position = cam.global_position + dir * 0.6
		get_parent().add_child(sg2)
		sg2.arc_star = kind == "arc"
		sg2.gravity_star = kind == "gravity"
		sg2.source_weapon = kind
		sg2.add_collision_exception_with(self)
		sg2.linear_velocity = dir * 30.0 + Vector3.UP * 3.0
	elif kind == "frag":
		ordnance_cd = 1.2 if _burn("bottomless_frags") else 6.0
		var g := RigidBody3D.new()
		g.set_script(load("res://scripts/grenade.gd"))
		g.process_mode = Node.PROCESS_MODE_PAUSABLE
		g.position = cam.global_position + dir * 0.6
		get_parent().add_child(g)
		g.source_weapon = "frag"
		if _burn("bottomless_frags"):  # stronger frags
			g.blast_radius = 5.5; g.blast_damage = 110.0; g.blast_edge_damage = 30.0
		g.add_collision_exception_with(self)
		g.linear_velocity = dir * 26.0 + Vector3.UP * 5.0

# Smart Pistol MK6: replaces the secondary, two 12-round
# magazines total. Hip: pilots stack THREE locks (0.8s per lock,
# TF2-style; Gauntlet holograms take one), max THREE enemies at
# once. One trigger pull looses one homing round per completed
# lock, so a full pilot lock fires 3. 3 hits kill a player
# (host-fixed 34/hit) or a 100 HP NPC (38/hit); ADS straight
# shots count the same. Ammo exhausted -> revert to secondary.

# A lock may only exist on a real, living, visible opponent:
# never a corpse, a hidden MP NPC, a dead/unseen remote pilot, a
# teammate, or a downed Gauntlet hologram.
func _fire_on_ads_class() -> bool:
	if game and game.pad_mode(): return false
	if bool(_s("fire_on_ads", false)): return true
	return cur in [6, 2, 14, 13]  # shotgun/launchers default fire-on-ADS class
func _smart_target_valid(d: Node) -> bool:
	if d == null or not is_instance_valid(d) or not d.is_in_group("dummy"):
		return false
	var dn := d as Node3D
	if dn == null or not dn.is_visible_in_tree():
		return false
	if dn is CollisionObject3D and (dn as CollisionObject3D).collision_layer == 0:
		return false  # hidden NPCs / dead remote pilots
	if d.has_meta("gauntlet_target"):
		return not bool(d.get_meta("gauntlet_down"))
	if float(d.get_meta("hp", 0.0)) <= 0.0:
		return false
	if bool(d.get_meta("cloaked", false)):
		return false  # cloak hard-counters Smart lock
	if game and bool(game.mp_active) and d.is_in_group("mp_player"):
		var pid := int(d.get_meta("peer_id", -1))
		if pid < 0 or pid == multiplayer.get_unique_id() or not game.mp_peers.has(pid):
			return false
		var e: Dictionary = game.mp_peers[pid]
		if not bool(e.get("alive", false)) or not bool(e.get("seen", false)):
			return false  # dead, or avatar not yet placed by a snapshot
		if int(game.settings.get("gamemode", 0)) > 0 and int(e.get("team", 0)) == game._mp_local_team():
			return false  # teammate: no friendly locks
	return true
func _activate_smart_pistol() -> void:
	if smart_active:
		switch_weapon(7)
		return
	if smart_spent:
		return  # card ammo gone: one life use
	smart_active = true
	smart_prev_secondary = loadout[1]
	loadout[1] = 7
	ammo[7] = 12
	reserve[7] = 12
	smart_locks.clear()
	switch_weapon(7)
	get_tree().call_group("hud", "show_message", "Smart Pistol — hip-fire locks on")

func _smart_check_exhausted() -> void:
	if smart_active and cur == 7 and ammo[7] <= 0 and reserve[7] <= 0:
		smart_active = false
		smart_spent = true
		smart_locks.clear()
		loadout[1] = smart_prev_secondary
		get_tree().call_group("hud", "show_message", "Smart Pistol empty")
		switch_weapon(loadout[1])

func _smart_lock_cap(d: Node) -> float:
	# Every pilot (remote player, crimson AI, bot proxy) needs the
	# full 3-lock stack; only 1-HP Gauntlet holograms take one.
	return 1.0 if d.has_meta("gauntlet_target") else 3.0

func _update_smart_locks(delta: float) -> void:
	smart_warn_t = maxf(smart_warn_t - delta, 0.0)
	if cur != 7 or ads or cam == null:
		if not smart_locks.is_empty():
			smart_locks.clear()
		get_tree().call_group("hud", "set_smart_locks", [], false, cur == 7)
		return
	var fwd := -cam.global_transform.basis.z
	var seen := {}
	for d in get_tree().get_nodes_in_group("dummy"):
		var dn := d as Node3D
		if not _smart_target_valid(dn):
			continue
		var to := _aim_point(dn) - cam.global_position
		var dist := to.length()
		if dist < 1.0 or dist > 38.0:
			continue
		if fwd.angle_to(to / dist) > deg_to_rad(26.0):
			continue
		if not _aim_los(_aim_point(dn), dn):
			continue
		# Max three enemies locked at once: a fourth target does not
		# even start locking until a slot frees up.
		if not smart_locks.has(dn) and smart_locks.size() >= 3:
			continue
		seen[dn] = true
		# Victim warning is MP-only and takes a peer id. Passing the
		# target node here type-errored and aborted lock accumulation
		# before progress was stored (found by harness).
		if smart_warn_t <= 0.0 and dn.is_in_group("mp_player") and game and game.has_method("smart_lock_warning"):
			smart_warn_t = 0.9
			game.smart_lock_warning(int(dn.get_meta("peer_id", -1)))
		var before := int(float(smart_locks.get(dn, 0.0)))
		# Stack locks on the same pilot: each whole lock takes 0.8s,
		# so 1 -> 2 -> 3 over 2.4s (Logan/TF2). The old 1.0 cap here
		# was the bug: pilots could never get locks 2 and 3.
		var cur_prog := float(smart_locks.get(dn, 0.0))
		var v := minf(cur_prog + delta / maxf(smart_lock_time, 0.05), _smart_lock_cap(dn))
		smart_locks[dn] = v
		if int(v) > before:
			game.play_sfx("smart_lock", 0.0)
	for d in smart_locks.keys():
		if not _smart_target_valid(d):
			smart_locks.erase(d)  # died / hid / respawned: gone now, no decay ghost
		elif not seen.has(d):
			var v := float(smart_locks[d]) - delta * 1.5
			if v <= 0.0:
				smart_locks.erase(d)
			else:
				smart_locks[d] = v
	# Boxes only for targets actually seen this frame -- a decaying
	# lock behind a wall must not draw a box on empty scenery.
	var boxes: Array = []
	for d in seen.keys():
		if smart_locks.has(d) and not cam.is_position_behind(_aim_point(d)):
			boxes.append({"pos": cam.unproject_position(_aim_point(d)), "prog": float(smart_locks[d]), "cap": _smart_lock_cap(d)})
	get_tree().call_group("hud", "set_smart_locks", boxes, true, true)

# Procedural Smart Pistol MK6: suppressed slide, underbarrel LAM with
# cyan lens, orange/green accents, rail on top for the red dot.
func _build_smart_pistol() -> Node3D:
	var gun := Node3D.new()
	var gm := _vm_mat(Color(0.20, 0.23, 0.26))
	var dk := _vm_mat(Color(0.10, 0.11, 0.13))
	var olive := _vm_mat(Color(0.36, 0.40, 0.25))
	var orange := _vm_mat(Color(0.878, 0.482, 0.165))
	var cyan := StandardMaterial3D.new()
	cyan.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cyan.albedo_color = Color(0.35, 0.95, 1.0)
	# Slide + frame
	_vm_box(gun, Vector3(0.042, 0.038, 0.24), Vector3(0, 0.038, 0.02), Vector3.ZERO, gm)
	_vm_box(gun, Vector3(0.046, 0.012, 0.20), Vector3(0, 0.052, 0.0), Vector3.ZERO, olive)
	_vm_box(gun, Vector3(0.040, 0.030, 0.20), Vector3(0, 0.005, 0.01), Vector3.ZERO, dk)
	# Suppressor
	_gl_cyl(gun, 0.021, 0.13, Vector3(0, 0.038, 0.20), dk, 14)
	_gl_cyl(gun, 0.023, 0.02, Vector3(0, 0.038, 0.26), orange, 14)
	# Underbarrel LAM (the targeting laser) + cyan lens
	_vm_box(gun, Vector3(0.036, 0.040, 0.11), Vector3(0, -0.028, 0.07), Vector3.ZERO, gm)
	_gl_cyl(gun, 0.011, 0.012, Vector3(0, -0.028, 0.13), cyan, 12)
	# Grip + mag baseplate + trigger guard
	_vm_box(gun, Vector3(0.040, 0.13, 0.055), Vector3(0, -0.085, -0.075), Vector3(deg_to_rad(13), 0, 0), olive)
	_vm_box(gun, Vector3(0.048, 0.024, 0.070), Vector3(0, -0.152, -0.086), Vector3(deg_to_rad(13), 0, 0), orange)
	_vm_box(gun, Vector3(0.012, 0.032, 0.08), Vector3(0, -0.038, -0.005), Vector3.ZERO, dk)
	# Cyan lock indicator strip on the slide side
	_vm_box(gun, Vector3(0.004, 0.010, 0.10), Vector3(-0.023, 0.038, 0.02), Vector3.ZERO, cyan)
	return gun

# --- Deployable M2 Browning HMG (special ability) ---
# Activate special: deploys on tripod in front, facing aim.
# Mount: hold weapon-switch (Y/Q/touch weapon slot) while looking
# at it. Mounted: stationary, limited traverse/elevation, heavy
# slow auto fire. Dismount: hold switch again, or jump/crouch.
func _activate_special() -> void:
	# Card-only specials (Logan): nothing happens without the card.
	match special_kind:
		"hmg":
			_deploy_hmg()
		"shield":
			_toggle_shield()
		"smart":
			_activate_smart_pistol()

func _deploy_hmg() -> void:
	if hmg_mounted:
		return
	if hmg_cd > 0.0:
		return
	var fwd := -transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var spot := global_position + fwd * 1.7
	var query := PhysicsRayQueryParameters3D.create(spot + Vector3.UP * 2.0, spot + Vector3.DOWN * 4.0)
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var ground_y: float = hit.position.y if hit else global_position.y - 0.9
	if hmg_root == null or not is_instance_valid(hmg_root):
		_build_hmg()
	hmg_root.visible = true
	hmg_root.global_position = Vector3(spot.x, ground_y, spot.z)
	hmg_deploy_yaw = yaw
	hmg_root.rotation.y = yaw
	hmg_yaw_node.rotation.y = 0.0
	hmg_pitch_node.rotation.x = 0.0
	hmg_hands.visible = false
	hmg_ammo = 50
	hmg_cd = 60.0
	game.play_sfx("gl_charge", 0.02)
	get_tree().call_group("hud", "show_message", "M2 HMG deployed — hold weapon switch looking at it to mount")

func _build_hmg() -> void:
	hmg_root = Node3D.new()
	hmg_root.name = "DeployedHMG"
	get_parent().add_child(hmg_root)
	var steel := _vm_mat(Color(0.16, 0.17, 0.19))
	var dark := _vm_mat(Color(0.09, 0.10, 0.11))
	var olive := _vm_mat(Color(0.32, 0.36, 0.22))
	var brass := _vm_mat(Color(0.72, 0.55, 0.22))
	var copper := _vm_mat(Color(0.62, 0.36, 0.20))
	# Tripod: head + front leg forward, two rear legs splayed
	_vm_box(hmg_root, Vector3(0.20, 0.14, 0.30), Vector3(0, 0.86, 0), Vector3.ZERO, dark)
	_vm_limb(hmg_root, Vector3(0, 0.86, -0.08), Vector3(0, 0.02, -0.88), 0.035, 0.028, steel)
	_vm_limb(hmg_root, Vector3(0, 0.86, 0.08), Vector3(-0.58, 0.02, 0.68), 0.035, 0.028, steel)
	_vm_limb(hmg_root, Vector3(0, 0.86, 0.08), Vector3(0.58, 0.02, 0.68), 0.035, 0.028, steel)
	_vm_limb(hmg_root, Vector3(-0.40, 0.28, 0.50), Vector3(0.40, 0.28, 0.50), 0.018, 0.018, dark)  # traverse bar
	for foot in [Vector3(0, 0.015, -0.88), Vector3(-0.58, 0.015, 0.68), Vector3(0.58, 0.015, 0.68)]:
		_vm_box(hmg_root, Vector3(0.16, 0.03, 0.16), foot, Vector3.ZERO, dark)
	hmg_yaw_node = Node3D.new()
	hmg_yaw_node.position = Vector3(0, 0.92, 0)
	hmg_root.add_child(hmg_yaw_node)
	hmg_pitch_node = Node3D.new()
	hmg_yaw_node.add_child(hmg_pitch_node)
	var g := hmg_pitch_node
	# Receiver + top cover + rear plate (forward = -Z)
	_vm_box(g, Vector3(0.22, 0.26, 0.88), Vector3(0, 0.02, 0.02), Vector3.ZERO, steel)
	_vm_box(g, Vector3(0.18, 0.06, 0.72), Vector3(0, 0.18, -0.02), Vector3.ZERO, dark)
	_vm_box(g, Vector3(0.24, 0.28, 0.05), Vector3(0, 0.02, 0.47), Vector3.ZERO, dark)
	_vm_box(g, Vector3(0.05, 0.10, 0.30), Vector3(0.135, -0.02, 0.10), Vector3.ZERO, dark)  # charging handle housing
	_vm_box(g, Vector3(0.04, 0.05, 0.16), Vector3(0.16, -0.10, 0.28), Vector3(0.5, 0, 0), steel)  # charging handle
	# Barrel shroud + barrel + muzzle brake
	_gl_cyl(g, 0.058, 0.48, Vector3(0, 0.05, -0.62), dark, 16)
	_gl_cyl(g, 0.034, 0.85, Vector3(0, 0.05, -1.12), steel, 14)
	_gl_cyl(g, 0.052, 0.20, Vector3(0, 0.05, -1.52), dark, 14)
	_gl_cyl(g, 0.030, 0.04, Vector3(0, 0.05, -1.63), _vm_mat(Color(0.02, 0.02, 0.02)), 12)
	# Iron sights, sight line y=0.27: rear notch wings on the receiver
	# rear, front post with ears on the barrel shroud. No top bar.
	for sx in [-1.0, 1.0]:
		_vm_box(g, Vector3(0.020, 0.11, 0.025), Vector3(sx * 0.033, 0.215, 0.40), Vector3.ZERO, dark)
	_vm_box(g, Vector3(0.13, 0.03, 0.08), Vector3(0, 0.145, 0.40), Vector3.ZERO, dark)
	_vm_box(g, Vector3(0.014, 0.16, 0.014), Vector3(0, 0.19, -0.52), Vector3.ZERO, dark)
	for sx in [-1.0, 1.0]:
		_vm_box(g, Vector3(0.012, 0.13, 0.018), Vector3(sx * 0.045, 0.175, -0.52), Vector3.ZERO, dark)
	_vm_box(g, Vector3(0.11, 0.025, 0.06), Vector3(0, 0.115, -0.52), Vector3.ZERO, dark)
	# Spade grips + butterfly trigger
	for sx in [-1.0, 1.0]:
		_vm_limb(g, Vector3(sx * 0.08, 0.02, 0.48), Vector3(sx * 0.17, -0.02, 0.58), 0.022, 0.022, steel)
		var grip := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.028; cm.bottom_radius = 0.028; cm.height = 0.20; cm.radial_segments = 12
		cm.material = dark
		grip.mesh = cm
		grip.position = Vector3(sx * 0.17, -0.02, 0.58)
		g.add_child(grip)
	_vm_box(g, Vector3(0.05, 0.09, 0.03), Vector3(0, 0.0, 0.52), Vector3.ZERO, brass)
	# Ammo box on left + belt feeding into receiver side
	_vm_box(g, Vector3(0.30, 0.36, 0.48), Vector3(-0.42, -0.22, 0.02), Vector3.ZERO, olive)
	_vm_box(g, Vector3(0.32, 0.05, 0.50), Vector3(-0.42, -0.02, 0.02), Vector3.ZERO, dark)
	for i in 7:
		var k := float(i) / 6.0
		var p := Vector3(-0.42, -0.02, 0.02).lerp(Vector3(-0.13, 0.10, 0.02), k)
		p.y += sin(k * PI) * 0.05
		_gl_cyl(g, 0.016, 0.11, p, brass, 8)
		_gl_cyl(g, 0.009, 0.05, p + Vector3(0, 0, -0.075), copper, 8)
		_vm_box(g, Vector3(0.045, 0.02, 0.03), p + Vector3(0, 0.012, 0.03), Vector3.ZERO, dark)
	# Hands on spade grips (visible only while mounted) + forearms
	hmg_hands = Node3D.new()
	g.add_child(hmg_hands)
	var _am := _arm_mats()
	var glove: Material = _am[0]
	var skin: Material = _am[1]
	var sleeve: Material = _am[2]
	for sx in [-1.0, 1.0]:
		_vm_box(hmg_hands, Vector3(0.07, 0.13, 0.07), Vector3(sx * 0.17, -0.02, 0.60), Vector3.ZERO, glove)
		for i in 4:
			_vm_box(hmg_hands, Vector3(0.025, 0.022, 0.06), Vector3(sx * 0.17 + (i - 1.5) * 0.001, 0.035 - i * 0.035, 0.545), Vector3.ZERO, skin)
		_vm_joint(hmg_hands, Vector3(sx * 0.19, -0.10, 0.66), 0.05, glove)
		_vm_limb(hmg_hands, Vector3(sx * 0.19, -0.10, 0.66), Vector3(sx * 0.34, -0.42, 1.15), 0.05, 0.075, sleeve)
	# Muzzle flash (sphere + light, brief)
	hmg_flash = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.16; sm.height = 0.32; sm.radial_segments = 10; sm.rings = 6
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.albedo_color = Color(1.0, 0.62, 0.15)
	sm.material = fm
	hmg_flash.mesh = sm
	hmg_flash.position = Vector3(0, 0.05, -1.72)
	hmg_flash.scale = Vector3(1, 1, 2.2)
	hmg_flash.visible = false
	g.add_child(hmg_flash)
	hmg_flash_light = OmniLight3D.new()
	hmg_flash_light.light_color = Color(1.0, 0.65, 0.25)
	hmg_flash_light.light_energy = 2.5
	hmg_flash_light.omni_range = 7.0
	hmg_flash_light.position = Vector3(0, 0.05, -1.75)
	hmg_flash_light.visible = false
	g.add_child(hmg_flash_light)

func _hmg_look_target() -> bool:
	if hmg_root == null or not is_instance_valid(hmg_root) or hmg_mounted or cam == null:
		return false
	var to := (hmg_root.global_position + Vector3(0, 0.9, 0)) - cam.global_position
	if to.length() > 3.4:
		return false
	return (-cam.global_transform.basis.z).angle_to(to.normalized()) < deg_to_rad(28.0)

func _switch_held(t: Dictionary) -> bool:
	return Input.is_key_pressed(KEY_Q) or game.pad_pressed("weapon_next") or bool(t.get("weapon_hold", false))

func _update_hmg_mount(delta: float, t: Dictionary) -> void:
	if not _switch_held(t):
		hmg_switch_armed = true
	if _hmg_look_target() and _switch_held(t) and hmg_switch_armed and hmg_mount_grace <= 0.0:
		switch_hold += delta
		if switch_hold >= 0.35:
			switch_hold = 0.0
			_mount_hmg()
	else:
		switch_hold = 0.0

func _mount_hmg() -> void:
	hmg_mounted = true
	hmg_switch_armed = false  # mount hold must be released before dismount hold counts
	hmg_mount_age = 0.0
	switch_hold = 0.0
	prev_jump = true  # stale/held inputs at mount never boot you off
	prev_crouch = true
	velocity = Vector3.ZERO
	sliding = 0.0
	reload_t = 0.0
	ads = false
	hmg_ads = false
	hmg_lower_t = 0.0
	# Own weapon stays visible briefly and lowers out of frame while
	# the hands come up onto the spade grips (see mounted process).
	if viewmodel:
		viewmodel.visible = true
	hmg_hands.visible = true
	# Face along the gun's current traverse
	yaw = hmg_deploy_yaw + hmg_yaw_node.rotation.y
	pitch = clampf(hmg_pitch_node.rotation.x, -0.28, 0.38)
	game.play_sfx("gl_charge", 0.02)
	get_tree().call_group("hud", "set_weapon", "M2 Browning HMG", hmg_ammo, 0, -1)
	get_tree().call_group("hud", "set_prompt", "[ADS] Aim · [Hold weapon switch / Jump] Dismount HMG")
	get_tree().call_group("hud", "show_message", "Mounted M2 — %d rounds" % hmg_ammo)

func _dismount_hmg() -> void:
	hmg_mounted = false
	hmg_ads = false
	hmg_lower_t = 0.0
	if viewmodel:
		viewmodel.position = Vector3.ZERO
		viewmodel.rotation = Vector3.ZERO
	hmg_mount_grace = 0.6
	hmg_switch_armed = false
	switch_hold = 0.0
	if hmg_hands:
		hmg_hands.visible = false
	if viewmodel:
		viewmodel.visible = true
	velocity = Vector3.ZERO
	_update_hud()
	get_tree().call_group("hud", "set_prompt", "")
	get_tree().call_group("hud", "show_message", "Dismounted HMG (%d rds left)" % hmg_ammo)

func _hmg_mounted_process(delta: float, t: Dictionary) -> void:
	hmg_mount_age += delta
	# ADS on the HMG: hold ADS to aim down its iron sights (slight
	# zoom, camera moves in behind the rear notch, slower look).
	hmg_ads = (Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED) \
		or game.pad_pressed("ads") or (bool(t.get("ads", false)) and not game.pad_mode())
	# Look (pad + touch; mouse via _unhandled_input), FULL 360 traverse:
	# gun and player rotate together all the way around.
	var look: Vector2 = game.pad_look_vector()
	if look.length() > 0.0:
		var ls: float = 2.2 * float(game.settings["pad_sens"]) * (0.55 if hmg_ads else 1.0)
		yaw -= look.x * ls * delta
		pitch = clamp(pitch - look.y * ls * delta * invert_sign(), -0.28, 0.38)
	if t.has("look_delta"):
		var ld: Vector2 = t["look_delta"]
		var ts: float = 0.004 * float(game.settings["touch_sens"]) * (0.55 if hmg_ads else 1.0)
		yaw -= ld.x * ts
		pitch = clamp(pitch - ld.y * ts * invert_sign(), -0.28, 0.38)
		t["look_delta"] = Vector2.ZERO
	var dyaw := wrapf(yaw - hmg_deploy_yaw, -PI, PI)  # no clamp: 360 traverse
	yaw = hmg_deploy_yaw + dyaw
	pitch = clampf(pitch, -0.28, 0.38)
	rotation.y = yaw
	hmg_kick = move_toward(hmg_kick, 0.0, delta * 0.55)
	cam.rotation.x = pitch + cam_kick + hmg_kick * 0.6
	cam_kick_vel += (-cam_kick * 90.0 - cam_kick_vel * 14.0) * delta
	cam_kick += cam_kick_vel * delta
	cam.fov = lerpf(cam.fov, base_fov() / 1.45 if hmg_ads else base_fov(), delta * 10.0)
	# Stationary behind the gun, hands on spade grips. ADS moves the
	# player in closer and up so the eye sits behind the rear notch
	# (sight line y=0.27 over the 0.92 tripod head = 1.19 world;
	# cam is +0.7 over the player origin, hence the ADS height).
	var back := Vector3(sin(yaw), 0, cos(yaw))
	var back_dist := 0.92 if hmg_ads else 1.30
	var stand_h := 0.50 if hmg_ads else 0.62
	var target_pos := hmg_root.global_position + back * back_dist + Vector3(0, stand_h, 0)
	global_position = global_position.lerp(target_pos, clampf(delta * 10.0, 0.0, 1.0)) if hmg_lower_t > 0.5 else target_pos
	# Own weapon lowers down-left out of frame on mount, then hides;
	# hands are already on the spade grips.
	if viewmodel and viewmodel.visible:
		hmg_lower_t = minf(hmg_lower_t + delta * 2.6, 1.0)
		var lk := hmg_lower_t * hmg_lower_t * (3.0 - 2.0 * hmg_lower_t)
		viewmodel.position = Vector3(-0.22, -0.42, 0.10) * lk
		viewmodel.rotation = Vector3(0.55, 0.25, 0.30) * lk
		if hmg_lower_t >= 1.0:
			viewmodel.visible = false
			viewmodel.position = Vector3.ZERO
			viewmodel.rotation = Vector3.ZERO
	velocity = Vector3.ZERO
	hmg_yaw_node.rotation.y = dyaw
	hmg_pitch_node.rotation.x = pitch + hmg_kick
	hmg_pitch_node.position.z = hmg_kick * 0.35  # recoil travel
	hmg_fire_cd -= delta
	if hmg_flash_t > 0.0:
		hmg_flash_t -= delta
		if hmg_flash_t <= 0.0:
			hmg_flash.visible = false
			hmg_flash_light.visible = false
	# Fire heavy rounds
	var fire_now: bool = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED \
		or game.pad_pressed("fire") or (bool(t.get("fire", false)) and not game.pad_mode()) \
		or (_fire_on_ads_class() and ads and not game.pad_mode())
	if fire_now and hmg_fire_cd <= 0.0:
		if hmg_ammo > 0:
			_hmg_shoot()
		else:
			hmg_fire_cd = 0.35
			game.play_sfx("dry", 0.02)
			get_tree().call_group("hud", "show_message", "HMG empty — redeploy after cooldown")
	# Dismount: hold weapon switch (fresh hold after releasing the
	# mount hold), or jump/crouch tap after a short mount grace.
	# The old code counted the still-held mount press toward the
	# dismount hold, booting the player off ~0.35 s after mounting.
	var jump_now: bool = Input.is_key_pressed(KEY_SPACE) or game.pad_pressed("jump") or bool(t.get("jump", false))
	var crouch_now: bool = Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_C) or game.pad_pressed("crouch") or bool(t.get("crouch", false))
	if hmg_mount_age > 0.45 and ((jump_now and not prev_jump) or (crouch_now and not prev_crouch)):
		prev_jump = jump_now
		prev_crouch = crouch_now
		_dismount_hmg()
		return
	prev_jump = jump_now
	prev_crouch = crouch_now
	if not _switch_held(t):
		hmg_switch_armed = true
		switch_hold = 0.0
	elif hmg_switch_armed and hmg_mount_age > 0.45:
		switch_hold += delta
		if switch_hold >= 0.35:
			_dismount_hmg()
			return
	get_tree().call_group("hud", "set_hud_state", _hud_state())

func _hmg_shoot() -> void:
	hmg_ammo -= 1
	hmg_fire_cd = 0.13  # ~460 rpm, M2 cyclic
	game.play_sfx("hmg", 0.03)
	hmg_kick = 0.045
	cam_kick_vel += 0.55
	pitch = clampf(pitch + 0.006, -0.28, 0.38)
	hmg_flash.visible = true
	hmg_flash_light.visible = true
	hmg_flash.scale = Vector3(1, 1, 2.2) * randf_range(0.85, 1.3)
	hmg_flash_t = 0.055
	var from: Vector3 = hmg_pitch_node.global_transform * Vector3(0, 0.05, -1.65)
	var dir := -cam.global_transform.basis.z
	dir = (dir + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 0.008).normalized()
	var query := PhysicsRayQueryParameters3D.create(from, from + dir * 250.0)
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var end: Vector3 = hit.position if hit else from + dir * 120.0
	_hmg_tracer(from, end)
	if hit:
		_spawn_impact(hit.position)
		if hit.collider.is_in_group("dummy"):
			var hs: bool = hit.position.y > (hit.collider as Node3D).global_position.y + 0.52
			game.damage_dummy(hit.collider, 90.0 if hs else 45.0, hs, "hmg", false, hit.position, from)
	get_tree().call_group("hud", "set_weapon", "M2 Browning HMG", hmg_ammo, 0, -1)
	if hmg_ammo <= 0:
		# Out of ammo: the HMG disappears (Logan) -- dismount and
		# remove it; redeploy after the special cooldown.
		_dismount_hmg()
		if hmg_root and is_instance_valid(hmg_root):
			hmg_root.visible = false
		get_tree().call_group("hud", "show_message", "HMG empty — removed")

func _hmg_tracer(from: Vector3, to: Vector3) -> void:
	var m := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.025, 0.025, 1.0)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.72, 0.25)
	bm.material = mat
	m.mesh = bm
	get_parent().add_child(m)
	m.global_position = (from + to) * 0.5
	m.scale = Vector3(1, 1, from.distance_to(to))
	m.look_at(to, Vector3.UP)
	var tw := create_tween()
	tw.tween_interval(0.07)
	tw.tween_callback(m.queue_free)

# Ballistic/riot shield: equipped on special activate, secondary
# (pistol/revolver) stays usable in the other hand beside it.
# Blocks the front view except a horizontal viewing slit.
# Slower movement, no slide / wall-run while out. Shield+pistol
# occupy the secondary slot until toggled off while out.
# Shield is unblocked (Logan, 2026-12-17): usable with any
# primary (including RPG-7) and any secondary.
func _shield_allowed() -> bool:
	return true

func _toggle_shield() -> void:
	if not _shield_allowed():
		shield_active = false
		shield_in_slot = false
		return
	# CoD-style: shield+pistol live in the SECONDARY slot. Activating
	# equips them there; swapping to primary does NOT stow/remove the
	# shield -- swapping back to secondary brings shield+pistol back.
	# Activating again while shield+pistol are out removes it from
	# the slot (plain secondary again).
	if shield_in_slot and cur == loadout[1]:
		shield_in_slot = false
		shield_active = false
		return
	if shield_broken:
		return  # shield card spent this life
	if shield_node == null or not is_instance_valid(shield_node):
		_build_shield()
	if not shield_in_slot:
		shield_hp = shield_max_hp
		_update_shield_cracks()
	shield_in_slot = true
	sliding = 0.0
	if cur != loadout[1]:
		switch_weapon(loadout[1])  # brings shield+pistol out together
	shield_active = true
	game.play_sfx("gl_charge", 0.02)
	get_tree().call_group("hud", "show_message", "Ballistic shield + pistol out")


# --- Shield HP / damage / break ---
func _update_shield_cracks() -> void:
	var frac := shield_hp / maxf(shield_max_hp, 1.0)
	for i in shield_cracks.size():
		var g: Node3D = shield_cracks[i]
		if is_instance_valid(g):
			g.visible = frac < [0.75, 0.50, 0.25][i]

func damage_shield(amount: float) -> void:
	if not shield_active or shield_hp <= 0.0:
		return
	shield_hp = maxf(shield_hp - amount, 0.0)
	shield_hit_t = 0.18
	game.play_sfx("hit", 0.08, -4.0, 0.55)  # metallic clang-ish
	_update_shield_cracks()
	if shield_hp <= 0.0:
		_break_shield()

func _break_shield() -> void:
	# Operator throws the broken shield away; slot clears, special
	# goes on its 60 s recharge (HUD card counts down).
	shield_active = false
	shield_in_slot = false
	shield_pose = 0.0
	shield_ads_pose = 0.0
	shield_throw_t = 0.65
	shield_broken = true
	game.play_sfx("explosion", 0.05, -14.0, 1.6)
	if shield_node and is_instance_valid(shield_node):
		shield_node.visible = true

# Health regenerates after 3 s without taking damage (Logan).
# Any hit resets the timer, including one absorbed by the shield.
# In multiplayer the host owns HP, so main.gd runs the same rule
# host-side for every peer and replicates the result.
func _update_health_regen(delta: float) -> void:
	time_since_damage += delta
	if game and game.get("mp_active"):
		return
	if hp > 0.0 and hp < 100.0 and time_since_damage >= HEALTH_REGEN_DELAY * (0.65 if _kit2() == 1 else 1.0):
		hp = minf(hp + HEALTH_REGEN_RATE * (1.6 if _kit2() == 1 else 1.0) * delta, 100.0)

# Enemy fire / splash entry point. Shield absorbs frontal hits
# while out; otherwise the player takes it. Death -> respawn.
func take_damage(amount: float, from_pos: Vector3) -> void:
	if phase_t > 0.0:
		return
	if amount > 0.0:
		time_since_damage = 0.0
	if shield_active:
		var to_src := from_pos - global_position
		to_src.y = 0.0
		var fwd := -transform.basis.z
		fwd.y = 0.0
		if to_src.length() > 0.1 and fwd.normalized().dot(to_src.normalized()) > 0.05:
			damage_shield(amount * 2.2)  # shield HP pool is bigger than player HP
			if _burn("amped_shield") and game:
				# Amped Shield fires caught bullets back at the attacker
				# (nearest dummy to the shot origin; skip if none found).
				var best: Node = null
				var best_d := 3.0
				for d in get_tree().get_nodes_in_group("dummy"):
					var dd: float = from_pos.distance_to((d as Node3D).global_position)
					if dd < best_d:
						best_d = dd; best = d
				if best:
					game.damage_dummy(best, amount, false, "shield_reflect", false, (best as Node3D).global_position, global_position)
			return
	if game and game.get("mp_active"):
		# Host owns HP/death/respawn in multiplayer.
		game.mp_self_damage(amount)
		return
	hp -= amount
	if hp <= 0.0:
		_respawn_player()

func _respawn_player() -> void:
	if game and game.has_method("on_player_death"):
		game.on_player_death()
	# Death opens the loadout menu first (Logan): change loadout,
	# then RESPAWN. Dev mode respawns instantly.
	if game and not bool(game.get("dev_mode")) and game.has_method("begin_death_loadout"):
		visible = false
		game.begin_death_loadout()
		return
	_do_respawn()

func _do_respawn() -> void:
	hp = 100.0
	time_since_damage = 999.0
	visible = true
	if hmg_mounted:
		_dismount_hmg()
	global_position = game.player_spawn if game else Vector3(-78, 2, 0)
	velocity = Vector3.ZERO
	yaw = game.player_yaw if game else -PI / 2.0
	pitch = 0.0
	sliding = 0.0
	wall_hanging = false
	for i in weapons.size():
		ammo[i] = _mag_cap(i)
		reserve[i] = weapons[i]["reserve"]
	_update_hud()

# Extruded, gently curved plate from a 2D outline (shield silhouette:
# chamfered top corners, sides tapering toward a narrower bottom).
func _shield_plate(parent: Node3D, pts: PackedVector2Array, mat: Material) -> void:
	var tris := Geometry2D.triangulate_polygon(pts)
	if tris.is_empty():
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var depth := 0.034
	# Camera-facing (+Z) and front (-Z) faces, curved: centre proud,
	# edges swept back like a real ballistic shield.
	for side in [1.0, -1.0]:
		for i in range(0, tris.size(), 3):
			var idx := [tris[i], tris[i + 1], tris[i + 2]]
			if side < 0.0:
				idx.reverse()
			for j in idx:
				var q := pts[j]
				st.add_vertex(Vector3(q.x, q.y, side * depth * 0.5 + 0.55 * q.x * q.x))
	# Rim around the outline.
	for i in pts.size():
		var a := pts[i]
		var b := pts[(i + 1) % pts.size()]
		var za := 0.55 * a.x * a.x
		var zb := 0.55 * b.x * b.x
		var v := [Vector3(a.x, a.y, depth * 0.5 + za), Vector3(b.x, b.y, depth * 0.5 + zb),
			Vector3(b.x, b.y, -depth * 0.5 + zb), Vector3(a.x, a.y, -depth * 0.5 + za)]
		for j in [0, 1, 2, 0, 2, 3]:
			st.add_vertex(v[j])
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	parent.add_child(mi)

func _build_shield() -> void:
	shield_node = Node3D.new()
	shield_node.position = Vector3(-0.26, -0.10, -0.55)
	cam.add_child(shield_node)  # not viewmodel: that is rebuilt per weapon switch
	# CoD ballistic shield: tall curved plate filling the left/centre,
	# wide chamfered top, narrower tapered bottom running off-screen,
	# small horizontal viewport window in the UPPER part of the shield
	# (above the crosshair), pistol working to its right.
	var steel := _vm_mat(Color(0.36, 0.41, 0.48))
	var steel_light := _vm_mat(Color(0.47, 0.52, 0.59))
	var dark := _vm_mat(Color(0.07, 0.08, 0.10))
	var trim := _vm_mat(Color(0.55, 0.60, 0.66))
	var orange := _vm_mat(Color(0.80, 0.42, 0.13))
	for m in [steel, steel_light, trim]:
		m.emission_enabled = true
		m.emission = m.albedo_color * 0.38
	# Main plate below the viewport, tapering to the bottom.
	_shield_plate(shield_node, PackedVector2Array([
		Vector2(-0.35, 0.09), Vector2(0.35, 0.09), Vector2(0.32, -0.18),
		Vector2(0.25, -0.52), Vector2(0.17, -0.66), Vector2(-0.17, -0.66),
		Vector2(-0.25, -0.52), Vector2(-0.30, -0.18)]), steel)
	# Top plate above the viewport, chamfered top corners.
	_shield_plate(shield_node, PackedVector2Array([
		Vector2(-0.35, 0.25), Vector2(0.35, 0.25), Vector2(0.35, 0.34),
		Vector2(0.27, 0.42), Vector2(-0.27, 0.42), Vector2(-0.35, 0.34)]), steel)
	# Pillars either side of the viewport window.
	_shield_plate(shield_node, PackedVector2Array([
		Vector2(-0.35, 0.09), Vector2(-0.24, 0.09),
		Vector2(-0.24, 0.25), Vector2(-0.35, 0.25)]), steel)
	_shield_plate(shield_node, PackedVector2Array([
		Vector2(0.24, 0.09), Vector2(0.35, 0.09),
		Vector2(0.35, 0.25), Vector2(0.24, 0.25)]), steel)
	# Viewport: armoured glass, pale blue, thick dark frame.
	var glass := StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color = Color(0.70, 0.88, 0.92, 0.18)
	glass.metallic = 0.4
	glass.roughness = 0.12
	_vm_box(shield_node, Vector3(0.48, 0.16, 0.010), Vector3(0, 0.17, 0.0), Vector3.ZERO, glass)
	_vm_box(shield_node, Vector3(0.54, 0.030, 0.050), Vector3(0, 0.257, 0.0), Vector3.ZERO, dark)
	_vm_box(shield_node, Vector3(0.54, 0.030, 0.050), Vector3(0, 0.083, 0.0), Vector3.ZERO, dark)
	_vm_box(shield_node, Vector3(0.030, 0.20, 0.050), Vector3(-0.255, 0.17, 0.0), Vector3.ZERO, dark)
	_vm_box(shield_node, Vector3(0.030, 0.20, 0.050), Vector3(0.255, 0.17, 0.0), Vector3.ZERO, dark)
	# Raised centre panel + reinforcement band under the viewport.
	_shield_plate(shield_node, PackedVector2Array([
		Vector2(-0.20, 0.055), Vector2(0.20, 0.055), Vector2(0.175, -0.34),
		Vector2(0.12, -0.50), Vector2(-0.12, -0.50), Vector2(-0.175, -0.34)]), steel_light)
	# The raised panel sits proud of the main plate toward the camera.
	var panel := shield_node.get_child(shield_node.get_child_count() - 1) as Node3D
	panel.position.z = 0.012
	_vm_box(shield_node, Vector3(0.64, 0.035, 0.020), Vector3(0, 0.045, 0.030), Vector3.ZERO, dark)
	# Subtle vertical ribs on the raised panel (same family of tones,
	# not black bars), edge trim, muted hazard stripe, stencil marks.
	for rx in [-0.11, 0.0, 0.11]:
		_vm_box(shield_node, Vector3(0.018, 0.42, 0.012), Vector3(rx, -0.20, 0.040), Vector3.ZERO, dark)
	_vm_box(shield_node, Vector3(0.40, 0.030, 0.014), Vector3(0, -0.44, 0.032), Vector3.ZERO, orange)
	for mx in [-0.055, 0.0, 0.055]:
		_vm_box(shield_node, Vector3(0.032, 0.012, 0.006), Vector3(mx, -0.055, 0.045), Vector3.ZERO, trim)
	# Light edge trim down both sides + a bold stencil marking so the
	# plate reads as armour, not a flat slab.
	_vm_box(shield_node, Vector3(0.018, 0.62, 0.016), Vector3(-0.305, -0.24, 0.055), Vector3(0, 0, 0.05), trim)
	_vm_box(shield_node, Vector3(0.018, 0.62, 0.016), Vector3(0.305, -0.24, 0.055), Vector3(0, 0, -0.05), trim)
	_vm_box(shield_node, Vector3(0.52, 0.018, 0.016), Vector3(0, 0.375, 0.030), Vector3.ZERO, trim)
	_vm_box(shield_node, Vector3(0.24, 0.055, 0.010), Vector3(0, -0.30, 0.052), Vector3.ZERO, orange)
	_vm_box(shield_node, Vector3(0.15, 0.030, 0.010), Vector3(0, -0.215, 0.048), Vector3.ZERO, orange)
	# Bolts around the viewport frame and lower corners.
	for bx in [-0.19, 0.19]:
		for by in [0.235, 0.085, -0.48]:
			_vm_joint(shield_node, Vector3(bx, by, 0.028), 0.011, dark)
	# CoD viewport dressing, readable when ADS fills the screen:
	# rivet rows on the frame, yellow/black hazard stripe above the
	# window, pale stencil text bars below it.
	var hazard := _vm_mat(Color(0.85, 0.65, 0.10))
	for i in range(-3, 4):
		_vm_joint(shield_node, Vector3(i * 0.075, 0.257, 0.032), 0.006, trim)
		_vm_joint(shield_node, Vector3(i * 0.075, 0.083, 0.032), 0.006, trim)
		_vm_box(shield_node, Vector3(0.055, 0.030, 0.014), Vector3(i * 0.070, 0.278, 0.055), Vector3(0, 0, -0.65), hazard if i % 2 == 0 else dark)
	for i in range(-2, 3):
		_vm_box(shield_node, Vector3(0.055, 0.014, 0.008), Vector3(i * 0.085, 0.020, 0.062), Vector3.ZERO, trim)
	# Handle + holding arm behind the plate: vertical grip on the
	# back of the shield, gloved hand wrapped round it, forearm
	# running down-right toward the body and upper arm continuing
	# off the bottom of the frame -- visibly holding it in the hip
	# carry, connected hand-to-body, clear of the ADS viewport.
	var _am := _arm_mats()
	var glove: Material = _am[0]
	var sleeve: Material = _am[2]
	shield_arm = Node3D.new()
	shield_node.add_child(shield_arm)
	# Grip mounts + vertical handle bar behind the plate.
	_vm_box(shield_arm, Vector3(0.030, 0.030, 0.070), Vector3(0.06, -0.06, 0.055), Vector3.ZERO, dark)
	_vm_box(shield_arm, Vector3(0.030, 0.030, 0.070), Vector3(0.06, -0.26, 0.055), Vector3.ZERO, dark)
	_vm_box(shield_arm, Vector3(0.034, 0.24, 0.034), Vector3(0.06, -0.16, 0.065), Vector3.ZERO, dark)
	# Hand gripping the handle: palm block + fingers curled round it.
	_vm_box(shield_arm, Vector3(0.080, 0.110, 0.065), Vector3(0.075, -0.16, 0.080), Vector3(0, 0, -0.15), glove)
	for fy in [-0.205, -0.175, -0.145, -0.115]:
		_vm_box(shield_arm, Vector3(0.075, 0.024, 0.030), Vector3(0.045, fy, 0.055), Vector3.ZERO, glove)
	_vm_joint(shield_arm, Vector3(0.11, -0.21, 0.06), 0.042, glove)  # wrist
	# Forearm from wrist down toward the body, then upper arm off-frame.
	_vm_limb(shield_arm, Vector3(0.11, -0.21, 0.06), Vector3(0.36, -0.74, -0.30), 0.048, 0.062, sleeve)
	_vm_joint(shield_arm, Vector3(0.36, -0.74, -0.30), 0.060, sleeve)  # elbow
	_vm_limb(shield_arm, Vector3(0.36, -0.74, -0.30), Vector3(0.64, -1.08, -0.40), 0.062, 0.080, sleeve)
	# Crack lines (3 stages, shown as shield HP falls): jagged dark
	# polylines of thin boxes across plate + viewport corners.
	shield_cracks.clear()
	var crack_mat := _vm_mat(Color(0.05, 0.05, 0.06))
	var crack_sets := [
		[[Vector2(-0.20, 0.05), Vector2(-0.10, -0.08), Vector2(-0.16, -0.22)], [Vector2(-0.10, -0.08), Vector2(0.02, -0.14)]],
		[[Vector2(0.22, 0.02), Vector2(0.12, -0.12), Vector2(0.18, -0.30)], [Vector2(0.12, -0.12), Vector2(0.0, -0.20)], [Vector2(-0.22, 0.24), Vector2(-0.12, 0.17), Vector2(-0.05, 0.22)]],
		[[Vector2(0.0, 0.06), Vector2(-0.06, -0.16), Vector2(0.04, -0.36), Vector2(-0.02, -0.52)], [Vector2(0.20, 0.24), Vector2(0.10, 0.16), Vector2(0.14, 0.10)], [Vector2(-0.06, -0.16), Vector2(-0.20, -0.28)]],
	]
	for stage in crack_sets:
		var grp := Node3D.new()
		shield_node.add_child(grp)
		for line in stage:
			for i in range(line.size() - 1):
				_vm_limb(grp, Vector3(line[i].x, line[i].y, 0.058), Vector3(line[i + 1].x, line[i + 1].y, 0.058), 0.004, 0.004, crack_mat)
		grp.visible = false
		shield_cracks.append(grp)
	_update_shield_cracks()
	shield_node.visible = false

# Double-barrel sniper (Diesel Knights-inspired, dieselpunk):
# twin side-by-side barrels with a top rib, break-action breech,
# wood stock/forend, brass fittings, twin hammers, big scope.
# Two shots (one per barrel), then break it open and reload.
func _build_double_sniper() -> Node3D:
	var gun := Node3D.new()
	var steel := _vm_mat(Color(0.30, 0.32, 0.35))
	var dark := _vm_mat(Color(0.09, 0.10, 0.11))
	var wood := _vm_mat(Color(0.48, 0.31, 0.17))
	var wood_dk := _vm_mat(Color(0.36, 0.22, 0.12))
	var brass := _vm_mat(Color(0.78, 0.58, 0.22))
	var bore_mat := _vm_mat(Color(0.03, 0.03, 0.035))
	# Receiver / standing breech + stock + grip (forward +Z local)
	_vm_box(gun, Vector3(0.105, 0.105, 0.30), Vector3(0, 0.005, -0.06), Vector3.ZERO, steel)
	_vm_box(gun, Vector3(0.11, 0.035, 0.20), Vector3(0, -0.045, -0.04), Vector3.ZERO, brass)  # brass belly plate
	_vm_box(gun, Vector3(0.045, 0.13, 0.06), Vector3(0, -0.105, -0.10), Vector3(deg_to_rad(-14), 0, 0), wood_dk)  # grip
	_vm_box(gun, Vector3(0.012, 0.035, 0.09), Vector3(0, -0.055, 0.0), Vector3.ZERO, dark)  # trigger guard
	# Twin external hammers at the rear of the receiver
	for sx in [-1.0, 1.0]:
		_vm_box(gun, Vector3(0.016, 0.045, 0.020), Vector3(sx * 0.042, 0.065, -0.20), Vector3(deg_to_rad(28), 0, 0), dark)
		_vm_box(gun, Vector3(0.020, 0.010, 0.032), Vector3(sx * 0.042, 0.088, -0.215), Vector3(deg_to_rad(38), 0, 0), brass)
	# Wood buttstock + buttplate + cheek riser
	_vm_limb(gun, Vector3(0, -0.01, -0.20), Vector3(0, -0.035, -0.34), 0.030, 0.034, wood)
	_vm_box(gun, Vector3(0.052, 0.115, 0.22), Vector3(0, -0.050, -0.44), Vector3(deg_to_rad(-6), 0, 0), wood)
	_vm_ball(gun, 0.042, Vector3(0, -0.075, -0.50), Vector3(0.60, 1.05, 1.30), Vector3(deg_to_rad(-6), 0, 0), wood)
	_vm_box(gun, Vector3(0.056, 0.145, 0.020), Vector3(0, -0.068, -0.555), Vector3(deg_to_rad(-6), 0, 0), dark)
	_vm_box(gun, Vector3(0.050, 0.028, 0.16), Vector3(0, 0.012, -0.38), Vector3(deg_to_rad(-6), 0, 0), wood_dk)  # cheek riser
	# Scope on the receiver (sight line SIGHT_POS y), brass rings
	_gl_cyl(gun, 0.026, 0.30, Vector3(0, 0.124, -0.02), dark, 16)
	_gl_cyl(gun, 0.040, 0.075, Vector3(0, 0.124, 0.14), dark, 16)
	_gl_cyl(gun, 0.035, 0.06, Vector3(0, 0.124, -0.19), dark, 16)
	var lens := StandardMaterial3D.new()
	lens.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lens.albedo_color = Color(0.25, 0.55, 0.75)
	_gl_cyl(gun, 0.034, 0.008, Vector3(0, 0.124, 0.180), lens, 16)
	for mz in [0.06, -0.11]:
		_gl_cyl(gun, 0.031, 0.022, Vector3(0, 0.124, mz), brass, 16)
		_vm_box(gun, Vector3(0.030, 0.055, 0.035), Vector3(0, 0.088, mz), Vector3.ZERO, dark)
	_vm_box(gun, Vector3(0.038, 0.048, 0.05), Vector3(0, 0.168, -0.02), Vector3.ZERO, dark)  # turret
	_gl_cyl(gun, 0.016, 0.014, Vector3(0, 0.196, -0.02), brass, 12)  # turret cap
	# Break-action barrel assembly: hinge low at the front of the
	# receiver; rotating pivot.x > 0 drops the muzzles and opens
	# the twin chambers at the rear for reloading.
	ds_breech = Node3D.new()
	ds_breech.position = Vector3(0, -0.045, 0.10)
	gun.add_child(ds_breech)
	var b := ds_breech
	# Chamber block + breech faces + chamber mouths
	_vm_box(b, Vector3(0.115, 0.095, 0.16), Vector3(0, 0.062, -0.02), Vector3.ZERO, steel)
	for sx in [-1.0, 1.0]:
		_gl_cyl(b, 0.031, 0.025, Vector3(sx * 0.042, 0.080, -0.105), dark, 16)
		_gl_cyl(b, 0.016, 0.008, Vector3(sx * 0.042, 0.080, -0.120), bore_mat, 12)
	# Twin side-by-side barrels, top rib between/above them
	for sx in [-1.0, 1.0]:
		_gl_cyl(b, 0.027, 0.62, Vector3(sx * 0.042, 0.080, 0.36), steel, 16)
		_gl_cyl(b, 0.021, 0.30, Vector3(sx * 0.042, 0.080, 0.78), dark, 14)
		# Muzzle ring / brake + bore
		_gl_cyl(b, 0.034, 0.09, Vector3(sx * 0.042, 0.080, 0.95), dark, 16)
		_gl_cyl(b, 0.037, 0.020, Vector3(sx * 0.042, 0.080, 0.915), brass, 16)
		_gl_cyl(b, 0.015, 0.008, Vector3(sx * 0.042, 0.080, 0.998), bore_mat, 12)
	_vm_box(b, Vector3(0.026, 0.016, 0.78), Vector3(0, 0.108, 0.48), Vector3.ZERO, dark)  # top rib
	_vm_ball(b, 0.007, Vector3(0, 0.120, 0.88), Vector3.ONE, Vector3.ZERO, brass)  # bead
	# Barrel bands joining the pair
	for bz in [0.18, 0.55]:
		_vm_box(b, Vector3(0.125, 0.075, 0.035), Vector3(0, 0.080, bz), Vector3.ZERO, brass)
	# Wood forend under the barrels (support hand holds here)
	_vm_box(b, Vector3(0.095, 0.055, 0.34), Vector3(0, 0.018, 0.24), Vector3.ZERO, wood)
	_vm_ball(b, 0.040, Vector3(0, 0.012, 0.40), Vector3(1.15, 0.70, 1.6), Vector3.ZERO, wood)
	for i in 4:  # forend checkering grooves
		_vm_box(b, Vector3(0.098, 0.010, 0.012), Vector3(0, 0.002, 0.14 + i * 0.07), Vector3.ZERO, wood_dk)
	# Folded bipod legs under the forend
	for sx in [-1.0, 1.0]:
		_vm_limb(b, Vector3(sx * 0.035, -0.005, 0.38), Vector3(sx * 0.055, -0.10, 0.52), 0.009, 0.007, dark)
	# Hinge pin
	_vm_limb(gun, Vector3(-0.065, -0.045, 0.10), Vector3(0.065, -0.045, 0.10), 0.010, 0.010, brass)
	return gun

# Double-barrel sniper reload: break the barrels down, spent
# cases out, support hand thumbs in two fresh rounds side by
# side, snap shut. Sounds: Logan's natural-speed segments.
func _double_sniper_reload_pose(p: float) -> Array:
	var beats := [0.18, 0.55, 0.85]
	while reload_snd < 3 and p >= beats[reload_snd]:
		game.play_sfx(["sniper_mag_out", "sniper_mag_in", "sniper_chamber"][reload_snd], 0.0)
		reload_snd += 1
	var open_amt := _key(p, [[0.0, Vector3.ZERO], [0.22, Vector3(0.50, 0, 0)],
		[0.72, Vector3(0.50, 0, 0)], [0.88, Vector3.ZERO], [1.0, Vector3.ZERO]]).x
	if ds_breech:
		ds_breech.rotation.x = open_amt
	var gpos := _key(p, [[0.0, Vector3.ZERO], [0.15, Vector3(-0.10, 0.09, 0.02)],
		[0.75, Vector3(-0.11, 0.10, 0.025)], [1.0, Vector3.ZERO]])
	var grot := _key(p, [[0.0, Vector3.ZERO], [0.15, Vector3(0.18, 0.28, 0.28)],
		[0.75, Vector3(0.18, 0.28, 0.28)], [1.0, Vector3.ZERO]])
	var hand := _key(p, [
		[0.0, Vector3.ZERO],
		[0.25, Vector3(0.04, -0.30, -0.04)],
		[0.42, Vector3(0.03, -0.26, -0.02)],
		[0.58, Vector3(0.0, 0.06, -0.10)],
		[0.66, Vector3(0.0, 0.02, -0.12)],
		[0.80, Vector3(0.03, -0.08, -0.04)],
		[1.0, Vector3.ZERO]])
	var hrot := _key(p, [
		[0.0, Vector3.ZERO], [0.42, Vector3(-0.5, 0, 0.3)],
		[0.58, Vector3(-0.9, 0, 0.15)], [0.80, Vector3(-0.2, 0, 0.1)],
		[1.0, Vector3.ZERO]])
	_pose_support(hand, hrot)
	if mag_prop:
		if p < 0.42 or p > 0.66:
			mag_prop.visible = false
		else:
			mag_prop.visible = true
			mag_prop.position = SUPPORT_POS[cur] + hand + Vector3(0, 0.05, 0.0)
			mag_prop.rotation = Vector3(deg_to_rad(-55), 0, 0)
	return [gpos, grot]

# Loadout: primary + secondary, picked in main-menu LOADOUT.
# RPG-7 13, Auto GL 14 are PRIMARIES (Logan).
# Thunder 9 stays a second-slot heavy.
func _settings_loadout() -> Array:
	var prim := 0
	var sec := 3
	if game:
		prim = int(game.settings.get("loadout_primary", 0))
		sec = int(game.settings.get("loadout_secondary", 3))
	if prim not in [0, 1, 2, 4, 6, 8, 11, 12, 13, 14, 15]:
		prim = 0
	if sec not in [3, 5, 9, 10]:
		sec = 3
	return [prim, sec]

func apply_loadout() -> void:
	# Fresh life: restore base weapons, clear last life's burn card.
	if not base_weapons.is_empty():
		weapons = base_weapons.duplicate(true)
	amped_weapon = -1
	burn_id = ""
	dice_id = ""
	dice_t = 0.0
	special_kind = ""
	special_cd = 0.0
	tactical_cd_mult = 1.0
	smart_lock_time = 0.8
	ghost_break_t = 0.0
	booster_extra = false
	shield_max_hp = SHIELD_MAX_HP
	shield_broken = false
	smart_spent = false
	spectre_camo_on = false
	burn_satchel_placed = false
	dice_amped = false
	cloak_t = 0.0
	tactical_cd = 0.0
	ordnance_cd = 0.0
	if game:
		game.set("awall_amped", false)
		game.set("spectre_camo", false)
	loadout = _settings_loadout()
	axe_count = 2
	hp = 100.0
	time_since_damage = 999.0
	stim_t = 0.0
	grapple_t = 0.0
	smart_active = false
	smart_locks.clear()
	hmg_mounted = false
	shield_active = false
	shield_in_slot = false
	shield_pose = 0.0
	shield_ads_pose = 0.0
	if shield_node and is_instance_valid(shield_node):
		shield_node.visible = false
	hmg_cd = 0.0
	hmg_ammo = 0
	burn_card_active = false
	booster_cd = 0.0
	shield_hp = shield_max_hp
	shield_throw_t = 0.0
	wall_hanging = false
	wall_hang_used = false
	_update_shield_cracks()
	if hmg_root:
		hmg_root.queue_free()
		hmg_root = null
	if viewmodel:
		viewmodel.visible = true
	ammo[7] = 12
	reserve[7] = 12
	for wi in loadout:
		ammo[wi] = _mag_cap(wi)  # attachment changes refill to new capacity
	switch_weapon(loadout[0], true)

# Called by main after apply_loadout() on spawn with the burned
# card id ("" = no card). Intel/AI/economy/rematch/payload cards
# are main-side; here we only expose burn_id for them.
func apply_burn_card(id: String) -> void:
	# Roll the Dice: main re-calls apply_burn_card(dice_id) every
	# 20s. Treat as a sub-effect: keep burn_id/loadout, revert any
	# dice-granted amp, never wipe the life's card state.
	if burn_id == "roll_dice" and id != "roll_dice" and id != "":
		_apply_dice_effect(id)
		_update_hud()
		return
	burn_id = id
	burn_card_active = id != ""
	if id == "":
		_update_hud()
		return
	if AMPED_MAP.has(id):
		_apply_amped(id)
		_update_hud()
		return
	match id:
		"active_camo":
			cloak_t = 6.0
			if viewmodel: viewmodel.visible = false
		"ghost_squad":
			cloak_t = 0.6  # refreshed by _burn_tick; firing breaks it
		"smuggled_stimulant":
			stim_t = 7.0
		"aural_implant":
			pulse_t = 9.0
			if game and game.has_method("pulse_reveal"): game.pulse_reveal(9.0)
		"super_charger":
			tactical_cd = 0.0
			tactical_cd_mult = 0.5
		"decisive_action":
			tactical_cd = 0.0
		"pull_rank":
			tactical_cd = 0.0
			tactical_cd_mult = 0.5
		"atlas_hmg":
			special_kind = "hmg"
			hmg_cd = 0.0
		"ogre_shield":
			special_kind = "shield"
			hp = 125.0  # bonus HP this life (regen still caps at 100)
		"stryder_smart":
			special_kind = "smart"
			stim_t = 3.5  # stim burst on spawn
		"amped_shield":
			special_kind = "shield"
			shield_max_hp = SHIELD_MAX_HP * 1.6
			shield_hp = shield_max_hp
		"amped_awall":
			if game: game.set("awall_amped", true)
			tactical_cd = 0.0
		"amped_smoke":
			tactical_cd = 0.0
		"turbo_engine":
			booster_cd = 0.0
			booster_extra = true
		"spectre_camo":
			spectre_camo_on = true
			if game: game.set("spectre_camo", true)  # main: remote look/no nametag
			_build_shadow_body()  # local shadow swaps to crimson enemy pilot
		"roll_dice":
			dice_id = ""  # main rolls every 20s via apply_burn_card(dice_id)
	_update_hud()

func _apply_amped(id: String) -> void:
	var wi := int(AMPED_MAP[id])
	if amped_weapon == wi:
		if wi != 7 and wi in loadout:
			switch_weapon(wi)
		return  # already amped: re-entrant call, don't compound stats
	amped_weapon = wi
	var w: Dictionary = weapons[wi]
	match wi:
		0: w["damage"] = float(w["damage"]) * 1.25; w["mag"] = 40; w["spread"] = float(w["spread"]) * 0.65; w["reload"] = float(w["reload"]) * 0.85; w["rate"] = float(w["rate"]) * 0.95
		1: w["damage"] = float(w["damage"]) * 1.25; w["mag"] = 42; w["spread"] = float(w["spread"]) * 0.7; w["reload"] = float(w["reload"]) * 0.65
		2: w["mag"] = 8; w["rate"] = float(w["rate"]) * 0.6; w["reload"] = float(w["reload"]) * 0.6; w["reserve"] = 32  # bigger blast in _shoot; shoots+reloads faster (Logan)
		3: w["auto"] = true; w["rate"] = 0.12; w["mag"] = 18; w["damage"] = float(w["damage"]) * 1.15; w["reload"] = float(w["reload"]) * 0.8
		4: w["damage"] = float(w["damage"]) * 1.2; w["mag"] = 150; w["spread"] = float(w["spread"]) * 0.85; w["reload"] = float(w["reload"]) * 0.8
		5: w["rate"] = 0.18; w["mag"] = 6; w["damage"] = float(w["damage"]) * 1.15; w["reload"] = float(w["reload"]) * 0.8  # fan-fire
		6: w["auto"] = true; w["rate"] = 0.45; w["mag"] = 8; w["reload"] = float(w["reload"]) * 0.7  # full-auto; pellet +15% in _shotgun_pellet_damage
		7: w["rate"] = 0.25  # lock 0.45s below; damage/3-shot unchanged
		8: w["rate"] = 0.4; w["reload"] = float(w["reload"]) * 0.8  # sonar ADS in _weapons; direct instant unchanged
		9: w["mag"] = 2; w["rate"] = float(w["rate"]) * 0.7; w["reload"] = float(w["reload"]) * 0.6
		10: w["damage"] = float(w["damage"]) * 1.2; w["mag"] = 25; w["reload"] = float(w["reload"]) * 0.85  # 5-round burst in _weapons
		11: w["damage"] = float(w["damage"]) * 1.2; w["mag"] = 40; w["kick"] = float(w["kick"]) * 0.6; w["spread"] = float(w["spread"]) * 0.8; w["reload"] = float(w["reload"]) * 0.85
		12: w["damage"] = float(w["damage"]) * 1.15; w["rate"] = float(w["rate"]) * 0.65; w["reload"] = float(w["reload"]) * 0.8  # small splash in _shoot
		13: w["rate"] = float(w["rate"]) * 0.6; w["reload"] = float(w["reload"]) * 0.6; w["reserve"] = int(w["reserve"]) + 2  # bigger splash/faster rocket in _shoot
		14: w["rate"] = float(w["rate"]) * 0.6; w["reload"] = float(w["reload"]) * 0.6; w["mag"] = 24  # magnetised grenades in grenade.gd
		15: w["damage"] = float(w["damage"]) * 1.15; w["rate"] = float(w["rate"]) * 0.7; w["reload"] = float(w["reload"]) * 0.85
	if wi == 7:
		special_kind = "smart"
		smart_lock_time = 0.45
		_activate_smart_pistol()  # replaces secondary, 12+12 cap, switches to it
		return
	# TF1 style: card gives the gun, replacing its loadout slot.
	if wi in [3, 5, 9, 10]:
		loadout[1] = wi
	else:
		loadout[0] = wi
	ammo[wi] = _mag_cap(wi)
	reserve[wi] = int(w["reserve"])
	switch_weapon(wi)

func _apply_dice_effect(id: String) -> void:
	# Revert a dice-granted amp before the new sub-effect lands.
	if dice_amped:
		dice_amped = false
		amped_weapon = -1
		if not base_weapons.is_empty():
			weapons = base_weapons.duplicate(true)
		loadout = _settings_loadout()
		if cur not in loadout:
			switch_weapon(loadout[0])
	dice_id = id
	tactical_cd_mult = 1.0
	match id:
		"active_camo":
			cloak_t = 6.0
			if viewmodel: viewmodel.visible = false
		"ghost_squad":
			cloak_t = 0.6
			if viewmodel: viewmodel.visible = true
		"smuggled_stimulant":
			stim_t = 7.0
		"aural_implant":
			pulse_t = 9.0
			if game and game.has_method("pulse_reveal"): game.pulse_reveal(9.0)
		"super_charger":
			tactical_cd = 0.0
			tactical_cd_mult = 0.5
		"turbo_engine":
			booster_cd = 0.0
			booster_extra = true
		"amped_ar":
			dice_amped = true
			_apply_amped(id)
		# prosthetic_legs / bottomless_frags / shock_rocks /
		# personal_alarm / surplus_satchel / adrenaline act via
		# _burn(); fast_learner / echo_vision / spider_sense /
		# double_agent are main-side.

func _burn_tick(delta: float) -> void:
	ghost_break_t = maxf(ghost_break_t - delta, 0.0)
	if _burn("ghost_squad") and ghost_break_t <= 0.0:
		cloak_t = maxf(cloak_t, 0.6)  # always-on cloak; own gun stays visible

func switch_weapon(i: int, instant := false) -> void:
	if i not in loadout:
		return  # not carried in this loadout
	var changed := i != cur
	cur = i
	# Draw time: brief raise before you can fire. Gun Ready mod on
	# the weapon being drawn cuts it from 0.22s to 0.08s.
	swap_dur = 0.08 if _mod_is(2) else 0.22
	swap_t = swap_dur if changed and not instant else 0.0
	# Shield stays in the secondary slot: out only with the secondary,
	# back automatically when swapping to it, gone on primary.
	shield_active = shield_in_slot and i == loadout[1] and _shield_allowed()
	holding_throw = ""  # switching cancels a held lethal
	throw_prop = null
	throw_arm = null
	throw_arm_parts = []
	recoil_pos = Vector3.ZERO
	recoil_vel = Vector3.ZERO
	recoil_rot = Vector3.ZERO
	recoil_rot_vel = Vector3.ZERO
	flash_t = 0.0
	reload_t = 0.0  # cancels reload anim; _build_viewmodel resets pose/mag
	reload_dur = 0.0
	_build_viewmodel()
	_update_hud()

# Per-pellet shotgun damage by distance (meters): full 20 up
# close, steep falloff through mid range, chip damage far out.
# All 10 pellets connecting: 200 at <=6 m, 140 at 12 m,
# 90 at 20 m, 45 at >=30 m (spread means fewer connect far).
func _shotgun_pellet_damage(dist: float) -> float:
	var amp := 1.15 if amped_weapon == 6 else 1.0
	var pts := [[6.0, 20.0 * amp], [12.0, 14.0 * amp], [20.0, 9.0 * amp], [30.0, 4.5 * amp]]
	if dist <= pts[0][0]:
		return pts[0][1]
	for i in range(1, pts.size()):
		if dist <= pts[i][0]:
			var t: float = (dist - pts[i - 1][0]) / (pts[i][0] - pts[i - 1][0])
			return lerpf(pts[i - 1][1], pts[i][1], t)
	return 4.5 * amp

func _shoot() -> void:
	if _burn("ghost_squad"):
		ghost_break_t = 1.2  # firing breaks Ghost Squad cloak briefly
		cloak_t = 0.0
	var w: Dictionary = weapons[cur]
	var snd: String = ["ar", "smg", "gl", "pistol", "lmg", "revolver", "shotgun", "smart_fire", "sniper", "sniper", "pistol", "ar", "revolver", "rpg_launch", "agl_fire", "sniper"][cur]
	if _suppressed():
		game.play_sfx(snd, 0.03, -16.0, 0.82)  # suppressed: much quieter, lower thump
	else:
		game.play_sfx(snd)
	ammo[cur] -= 1
	fire_cd = w["rate"]
	if game and game.get("mp_active"):
		game.mp_on_shoot(cur, muzzle.global_position, -cam.global_transform.basis.z)
	# Firing animation impulse. ADS: reduced kick, sight stays aligned.
	var r: Dictionary = RECOIL[cur]
	var k := 0.45 if ads else 1.0
	recoil_vel += Vector3(randf_range(-0.012, 0.012) * k, float(r["up"]) * 10.0 * k, float(r["back"]) * 10.0 * k)
	recoil_rot_vel += Vector3(float(r["rise"]) * 10.0 * k,
		randf_range(-0.35, 0.35) * float(r["roll"]) * 10.0 * k,
		randf_range(-1.0, 1.0) * float(r["roll"]) * 10.0 * k)
	# Camera kick: mostly recoverable spring, small permanent climb
	cam_kick_vel += float(r["cam"]) * 9.0 * k
	pitch = clamp(pitch + float(w["kick"]) * 0.35, -1.45, 1.45)
	# Muzzle flash: random roll/scale each shot, ~45 ms
	if flash:
		var fs: float = float(r["flash"]) * randf_range(0.85, 1.25) * (0.3 if _suppressed() else 1.0)
		flash.scale = Vector3(fs, fs, fs)
		flash.rotation.z = randf() * TAU
		flash.visible = true
		flash_t = 0.06
		if flash_light:
			flash_light.light_energy = 0.5 if _suppressed() else 2.2
	action_dur = 0.13 if cur in [1, 4] else 0.20
	action_t = action_dur
	_eject_casing()
	if cur == 5 or cur == 12:
		rev_spin_target -= TAU / 5.0  # cylinder indexes to next chamber
		_rev_update_bases(ammo[cur])
	if cur == 6:
		pump_t = 0.55  # pump action between shots
		pump_snd_t = 0.22
	if cur == 7 and not ads and not smart_locks.is_empty():
		# Homing volley: one trigger pull looses one round per
		# COMPLETED lock on targets STILL real/visible in cone/
		# range/LOS right now -- a full 3-lock pilot gets 3 homing
		# rounds. Stale locks (died/hid/left view) never fire at
		# nothing; with no complete lock the shot falls through
		# straight. Partial progress past the last whole lock is
		# kept, and rounds are limited by ammo actually loaded
		# (the first round was already deducted above).
		var volley: Array = []  # [target, whole_locks, dist]
		var fwd7 := -cam.global_transform.basis.z
		for d in smart_locks.keys():
			if not _smart_target_valid(d):
				smart_locks.erase(d)
				continue
			var whole := int(floor(float(smart_locks[d]) + 0.0001))
			if whole < 1:
				continue
			var to7 := _aim_point(d) - cam.global_position
			var dist7 := to7.length()
			if dist7 < 1.0 or dist7 > 38.0 or fwd7.angle_to(to7 / dist7) > deg_to_rad(30.0):
				continue
			if not _aim_los(_aim_point(d), d):
				continue
			volley.append([d, whole, dist7])
		if not volley.is_empty():
			# Strongest stack first if ammo cannot cover every lock.
			volley.sort_custom(func(a, b): return int(a[1]) > int(b[1]) or (int(a[1]) == int(b[1]) and float(a[2]) < float(b[2])))
			var rounds_left: int = int(ammo[cur]) + 1  # +1: first round deducted above
			var fired := 0
			for entry in volley:
				if rounds_left <= 0:
					break
				var tgt: Node3D = entry[0]
				var shots := mini(int(entry[1]), rounds_left)
				rounds_left -= shots
				var left := float(smart_locks[tgt]) - float(shots)
				if left < 0.05:
					smart_locks.erase(tgt)
				else:
					smart_locks[tgt] = left
				for i in shots:
					var sr := Node3D.new()
					sr.set_script(load("res://scripts/smart_round.gd"))
					# Fan the volley slightly so all 3 tracers read on
					# screen instead of overlapping into one.
					var side := float(fired % 3 - 1)
					sr.position = muzzle.global_position + cam.global_transform.basis.x * side * 0.05 + Vector3.UP * absf(side) * 0.03
					get_parent().add_child(sr)
					sr.target = tgt
					sr.vel = (-cam.global_transform.basis.z + cam.global_transform.basis.x * side * 0.06 + Vector3.UP * 0.03).normalized() * (40.0 + float(fired) * 2.0)
					fired += 1
			ammo[cur] -= maxi(fired - 1, 0)  # extra volley rounds
			if fired > 1 and game:
				for i in range(1, fired):
					game.play_sfx("smart_fire", 0.06, -3.0, 1.0 + float(i) * 0.05)
			_update_hud()
			_smart_check_exhausted()
			return
	if cur in [2, 13, 14]:
		if cur == 2:
			gl_drum_spin_target -= PI / 3.0  # drum indexes to next chamber
			_gl_update_bases(ammo[cur])
		var g := RigidBody3D.new()
		g.set_script(load("res://scripts/grenade.gd"))
		g.process_mode = Node.PROCESS_MODE_PAUSABLE
		# Position before entering the tree so the physics body never
		# exists at the world origin; never collide with the shooter
		# (hip muzzle sits at the capsule's edge).
		g.position = muzzle.global_position
		get_parent().add_child(g)
		# Blast tuning per launcher: GL big AOE (7.5 m, 115->30),
		# RPG biggest (10 m, 195->65; Logan: splash up -- PvP
		# splash 97.5->32.5 after x0.5, direct hit still instant),
		# Auto GL smaller explosions
		# (3.2 m, 50->14) at full-auto rate.
		match cur:
			13:
				g.rocket = true
				g.blast_radius = 10.0; g.blast_damage = 195.0; g.blast_edge_damage = 65.0
				if amped_weapon == 13:  # bigger splash; direct hit still instant, no more
					g.blast_radius = 12.0; g.blast_damage = 220.0; g.blast_edge_damage = 80.0
			14:
				g.blast_radius = 3.2; g.blast_damage = 50.0; g.blast_edge_damage = 14.0
				if amped_weapon == 14:  # magnetised grenades (slight homing)
					g.homing = true
					g.blast_radius = 3.8; g.blast_damage = 58.0; g.blast_edge_damage = 18.0
			_:
				g.blast_radius = 7.5; g.blast_damage = 115.0; g.blast_edge_damage = 30.0
				if amped_weapon == 2:  # bigger blast; direct hit still instant
					g.blast_radius = 9.5; g.blast_damage = 130.0; g.blast_edge_damage = 40.0
		g.add_collision_exception_with(self)
		# Converge on the crosshair: the muzzle sits right of the
		# camera, so firing parallel to the camera ray landed every
		# grenade right of the crosshair. Aim from the muzzle at the
		# crosshair ray's target point, with drop compensation so it
		# arrives at crosshair height at that distance.
		var cdir := -cam.global_transform.basis.z
		var cq := PhysicsRayQueryParameters3D.create(cam.global_position, cam.global_position + cdir * 120.0)
		cq.exclude = [get_rid()]
		var chit := get_world_3d().direct_space_state.intersect_ray(cq)
		var target: Vector3 = chit.position if chit else cam.global_position + cdir * 60.0
		var to_t := target - muzzle.global_position
		var dist := maxf(to_t.length(), 1.0)
		var dir := to_t / dist
		var speed := 34.0
		g.source_weapon = str(cur)
		match cur:
			13: speed = 110.0 if amped_weapon == 13 else 90.0   # RPG rocket: fast, straight, no arc (amped: faster)
			14: speed = 42.0   # Auto GL: flatter than GL
		var tof := dist / speed
		var drop_comp := 0.0 if cur == 13 else minf(0.5 * 9.8 * tof, 6.0)  # rocket flies straight
		g.linear_velocity = dir * speed + Vector3.UP * drop_comp
		if cur == 13:
			_spawn_backblast(dir)
	else:
		# Shotgun: 10 pellets, each its own ray + damage. Wide
		# spread plus steep per-pellet falloff: devastating point
		# blank, weak at range. Others: 1 ray, flat damage.
		var pellets := 10 if cur == 6 else 1
		for pi in pellets:
			var from := cam.global_position
			var dir := -cam.global_transform.basis.z
			var spread_mult := 0.45 if ads else 1.0
			# Gunrunner: tight hip-fire while sprinting/moving fast
			if not ads and _mod_is(1) and Vector2(velocity.x, velocity.z).length() > 7.0:
				spread_mult *= 0.55
			dir = (dir + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * float(w["spread"]) * spread_mult).normalized()
			var query := PhysicsRayQueryParameters3D.create(from, from + dir * 200.0)
			query.exclude = [get_rid()]
			var hit := get_world_3d().direct_space_state.intersect_ray(query)
			if hit and hit.collider.is_in_group("dummy"):
				_spawn_impact(hit.position)
				var dmg := float(w["damage"]) * (float(game.awall_amp_mult(global_position, -cam.global_transform.basis.z)) if game and game.has_method("awall_amp_mult") else 1.0)
				if cur == 6:
					dmg = _shotgun_pellet_damage(from.distance_to(hit.position))
				else:
					# Range falloff: full damage to the weapon's optimal
					# range, easing to a 60% floor far beyond it (the
					# old 45% floor made long-range PvP TTK crawl).
					var dist := from.distance_to(hit.position)
					var opt := float(w.get("range", 30.0))
					if dist > opt:
						dmg *= maxf(0.60, 1.0 - (dist - opt) / 90.0 * 0.40)
				var hs: bool = hit.position.y > (hit.collider as Node3D).global_position.y + 0.52
				if hs:
					dmg *= 2.0  # headshot multiplier
				# Sniper (8) / Triple Action Thunder (9) direct hit:
				# instant kill vs players (host-validated, any range --
				# falloff bypassed); NPCs take normal damage (150/175).
				game.damage_dummy(hit.collider, dmg, hs, str(cur), cur in [8, 9], hit.position, from)
				if cur == 12 and amped_weapon == 12:
					_hp_splash(hit.position, hit.collider)
			elif hit:
				_spawn_impact(hit.position)
				if cur == 12 and amped_weapon == 12:
					_hp_splash(hit.position, null)
	_update_hud()
	_smart_check_exhausted()

# RPG backblast: cone of smoke/flame venting BACKWARD from the
# tube on launch (what makes it a rocket, not a grenade launcher).
# Amped HP Revolver explosive rounds: small splash around impact,
# never instant vs players (flat chip damage only).
func _hp_splash(pos: Vector3, exclude: Node) -> void:
	if not game:
		return
	for d in get_tree().get_nodes_in_group("dummy"):
		if d == exclude:
			continue
		var dist: float = pos.distance_to((d as Node3D).global_position)
		if dist < 2.5:
			game.damage_dummy(d, lerpf(28.0, 10.0, dist / 2.5), false, "12", false, pos, cam.global_position)

func _spawn_backblast(dir: Vector3) -> void:
	var fx := Node3D.new()
	get_parent().add_child(fx)
	fx.global_position = cam.global_position - dir * 0.7 + Vector3(0, -0.05, 0)
	fx.look_at(fx.global_position - dir, Vector3.UP)
	var parts := CPUParticles3D.new()
	parts.amount = 42
	parts.lifetime = 0.55
	parts.one_shot = true
	parts.explosiveness = 0.95
	parts.direction = Vector3(0, 0, -1)
	parts.spread = 16.0
	parts.initial_velocity_min = 5.0
	parts.initial_velocity_max = 10.0
	parts.gravity = Vector3(0, 0.8, 0)
	parts.scale_amount_min = 0.06
	parts.scale_amount_max = 0.16
	parts.color = Color(0.88, 0.86, 0.82, 0.6)
	var quad := QuadMesh.new()
	quad.size = Vector2(1, 1)
	var qm := StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.albedo_color = Color(0.88, 0.86, 0.82, 0.6)
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	quad.material = qm
	parts.mesh = quad
	fx.add_child(parts)
	parts.emitting = true
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.65, 0.3)
	light.light_energy = 2.5
	light.omni_range = 5.0
	fx.add_child(light)
	var tw := fx.create_tween()
	tw.tween_property(light, "light_energy", 0.0, 0.25)
	fx.get_tree().create_timer(0.9).timeout.connect(func() -> void:
		if is_instance_valid(fx):
			fx.queue_free())

func _spawn_impact(pos: Vector3) -> void:
	var m := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.06
	sm.height = 0.12
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1, 0.8, 0.3)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.material = mat
	m.mesh = sm
	m.position = pos
	get_parent().add_child(m)
	var tw := create_tween()
	tw.tween_property(m, "scale", Vector3.ZERO, 0.25)
	tw.tween_callback(m.queue_free)

func _hud_state() -> Dictionary:
	var lethal_pick := int(game.settings.get("loadout_lethal", 1)) if game else 1
	var d := {"primary": loadout[0], "secondary": loadout[1], "cur": cur,
		"ammo": [ammo[loadout[0]], ammo[loadout[1]]],
		"reserve": [reserve[loadout[0]], reserve[loadout[1]]],
		"ammo_short": [str(weapons[loadout[0]].get("ammo_short", "")), str(weapons[loadout[1]].get("ammo_short", ""))],
		"hp": int(hp)}
	if smart_active:
		d["secondary"] = 7
		d["ammo"] = [ammo[loadout[0]], ammo[7]]
		d["reserve"] = [reserve[loadout[0]], reserve[7]]
		d["ammo_short"] = [str(weapons[loadout[0]].get("ammo_short", "")), ""]
	elif shield_in_slot:
		d["secondary_icon"] = "shield"
		d["secondary_title"] = "SHIELD+PISTOL"
	if hmg_mounted:
		d["cur"] = -1
	var burn_lethal := _burn_lethal_kind()
	d["lethal_kind"] = burn_lethal if burn_lethal != "" else ["axe", "frag", "molotov", "arc", "gravity"][clampi(lethal_pick, 0, 4)]
	if burn_lethal != "":
		d["lethal_ready"] = ordnance_cd <= 0.0 or holding_throw == burn_lethal or (burn_lethal == "satchel" and (burn_satchel_placed or not get_tree().get_nodes_in_group("burn_satchel").is_empty()))
		d["lethal_status"] = "DETONATE" if (burn_lethal == "satchel" and (burn_satchel_placed or not get_tree().get_nodes_in_group("burn_satchel").is_empty()) and holding_throw == "") else ("READY" if d["lethal_ready"] else "%.0fs" % ordnance_cd)
	elif lethal_pick == 0:
		d["lethal_status"] = "x%d" % axe_count
		d["lethal_ready"] = axe_count > 0
	else:
		d["lethal_ready"] = ordnance_cd <= 0.0 or holding_throw in ["frag", "molotov", "arc", "gravity", "mine", "satchel"]
		d["lethal_status"] = "READY" if d["lethal_ready"] else "%.0fs" % ordnance_cd
	d["tactical_kind"] = ["cloak", "stim", "grapple", "smoke", "pulse", "holo", "phase", "awall"][clampi(_effective_tactical(), 0, 7)]
	d["tactical_ready"] = tactical_cd <= 0.0
	d["tactical_status"] = "ACTIVE" if (stim_t > 0.0 or cloak_t > 0.0 or grapple_t > 0.0 or phase_t > 0.0 or pulse_t > 0.0) else ("READY" if tactical_cd <= 0.0 else "%.0fs" % tactical_cd)
	d["special_kind"] = special_kind  # "" unless a card grants a special
	d["burn_id"] = burn_id
	d["burn_name"] = String(BURN_NAMES.get(burn_id, ""))
	d["amped_weapon"] = amped_weapon
	d["special_cd"] = 0.0  # specials are card-only; no cooldown
	d["passive_kind"] = ["slide_boost", "jump_boost", "wall_hang", "booster_pack"][_passive()]
	d["passive_ready"] = not (_passive() == 3 and ((booster_cd > 0.0 and not booster_extra) or jumps >= 2))
	if wall_hanging:
		d["passive_status"] = "HANG %.1fs" % wall_hang_t
	elif _passive() == 3:
		if booster_cd > 0.0 and booster_extra:
			d["passive_status"] = "BOOST READY +1"
		elif booster_cd > 0.0:
			d["passive_status"] = "BOOST %.0fs" % ceilf(booster_cd)
		else:
			d["passive_status"] = "BOOST READY" if jumps < 2 else "BOOST USED"
	else:
		d["passive_status"] = "PASSIVE"
	d["wave"] = int(game.get("wave")) if game else 1
	# Card-only special: status is the burned card's name.
	d["special_status"] = String(BURN_NAMES.get(burn_id, "NO CARD")) if burn_id != "" else "NO CARD"
	match special_kind:
		"hmg":
			d["special_ready"] = hmg_cd <= 0.0 and not hmg_mounted
		"shield":
			d["special_ready"] = shield_active or (not shield_broken and not shield_in_slot)
		"smart":
			d["special_ready"] = not smart_spent
		_:
			d["special_ready"] = false
	return d

func _update_hud() -> void:
	get_tree().call_group("hud", "set_loadout", loadout)
	get_tree().call_group("hud", "set_hud_state", _hud_state())

# Triple Action Thunder: Logan's mod gun -- single-shot
# breech-loading .50 BMG pistol. One huge barrel, swing-down
# breech block (thunder_breech pivot), oversized muzzle brake,
# exposed hammer, wood pistol grip. NOT triple-barrel.
func _build_thunder() -> Node3D:
	var gun := Node3D.new()
	var steel := _vm_mat(Color(0.72, 0.74, 0.76))  # silver, per reference photos
	var dk := _vm_mat(Color(0.09, 0.10, 0.11))
	var wood := _vm_mat(Color(0.50, 0.33, 0.19))
	var wood_dk := _vm_mat(Color(0.34, 0.21, 0.11))
	var bore_mat := _vm_mat(Color(0.03, 0.03, 0.035))
	var brass := _vm_mat(Color(0.85, 0.65, 0.25))
	# Huge silver cylindrical breech housing (reference photos):
	# fat tube at the rear with a round breech-lock cap disc.
	_gl_cyl(gun, 0.058, 0.24, Vector3(0, 0.02, -0.10), steel, 24)
	_gl_cyl(gun, 0.062, 0.025, Vector3(0, 0.02, -0.225), steel, 24)  # breech cap
	_gl_cyl(gun, 0.020, 0.012, Vector3(0, 0.02, -0.242), dk, 16)  # cap centre
	_gl_cyl(gun, 0.060, 0.03, Vector3(0, 0.02, -0.005), dk, 24)  # black band
	_vm_box(gun, Vector3(0.05, 0.045, 0.16), Vector3(0, -0.045, -0.08), Vector3.ZERO, dk)  # frame under breech
	_vm_limb(gun, Vector3(0.055, 0.05, -0.20), Vector3(0.075, 0.10, -0.23), 0.009, 0.009, steel)  # breech lever
	_vm_ball(gun, 0.014, Vector3(0.077, 0.105, -0.232), Vector3.ONE, Vector3.ZERO, dk)
	# Exposed hammer + breech release lever on top
	hammer_node = Node3D.new()
	hammer_node.position = Vector3(0, 0.018, -0.165)
	gun.add_child(hammer_node)
	_vm_box(hammer_node, Vector3(0.018, 0.045, 0.022), Vector3(0, 0.018, -0.012), Vector3(deg_to_rad(22), 0, 0), dk)
	_vm_box(hammer_node, Vector3(0.024, 0.010, 0.036), Vector3(0, 0.040, -0.030), Vector3(deg_to_rad(32), 0, 0), dk)
	_vm_box(gun, Vector3(0.016, 0.010, 0.065), Vector3(0, 0.052, -0.10), Vector3(deg_to_rad(-8), 0, 0), dk)
	# Trigger + guard
	_vm_limb(gun, Vector3(0, -0.055, -0.075), Vector3(0, -0.082, -0.082), 0.005, 0.004, dk)
	_vm_ring(gun, 0.026, 0.033, Vector3(0, -0.070, -0.062), Vector3(0, PI * 0.5, 0), steel)
	# Wood pistol grip (two-hand hold) with palm swell + cap
	_vm_limb(gun, Vector3(0, -0.055, -0.115), Vector3(0, -0.165, -0.150), 0.027, 0.031, wood)
	_vm_ball(gun, 0.032, Vector3(-0.019, -0.118, -0.134), Vector3(0.38, 1.5, 0.95), Vector3(deg_to_rad(17), 0, 0), wood)
	_vm_ball(gun, 0.032, Vector3(0.019, -0.118, -0.134), Vector3(0.38, 1.5, 0.95), Vector3(deg_to_rad(17), 0, 0), wood)
	for i in 3:
		_vm_box(gun, Vector3(0.052, 0.007, 0.010), Vector3(0, -0.095 - i * 0.026, -0.158 - i * 0.008), Vector3(deg_to_rad(17), 0, 0), wood_dk)
	_vm_ball(gun, 0.031, Vector3(0, -0.172, -0.152), Vector3(0.95, 0.48, 1.0), Vector3(deg_to_rad(17), 0, 0), dk)
	# Swing-down breech + single barrel assembly on the hinge.
	# Reload rotates thunder_breech.x > 0: muzzle drops, chamber
	# mouth at the rear opens up for one .50 BMG cartridge.
	thunder_breech = Node3D.new()
	thunder_breech.position = Vector3(0, -0.035, 0.0)
	gun.add_child(thunder_breech)
	var b := thunder_breech
	# Breech block + chamber swell (barrel axis local y=0.065)
	_vm_box(b, Vector3(0.062, 0.085, 0.10), Vector3(0, 0.030, 0.015), Vector3.ZERO, steel)
	_gl_cyl(b, 0.036, 0.10, Vector3(0, 0.065, 0.075), steel, 20)  # chamber
	_gl_cyl(b, 0.017, 0.008, Vector3(0, 0.065, -0.038), bore_mat, 14)  # chamber mouth
	_gl_cyl(b, 0.018, 0.006, Vector3(0, 0.065, -0.033), brass, 14)  # cartridge rim
	# One fat barrel + top rib
	_gl_cyl(b, 0.027, 0.40, Vector3(0, 0.065, 0.30), steel, 20)
	_gl_cyl(b, 0.021, 0.16, Vector3(0, 0.065, 0.46), steel, 18)
	_vm_box(b, Vector3(0.014, 0.009, 0.42), Vector3(0, 0.096, 0.29), Vector3.ZERO, dk)
	# Huge muzzle brake with side/top slots + .50 bore
	_gl_cyl(b, 0.043, 0.15, Vector3(0, 0.065, 0.565), steel, 20)
	for i in 3:
		for sx in [-1.0, 1.0]:
			_vm_box(b, Vector3(0.014, 0.034, 0.026), Vector3(sx * 0.040, 0.065, 0.525 + i * 0.042), Vector3.ZERO, bore_mat)
		_vm_box(b, Vector3(0.026, 0.014, 0.026), Vector3(0, 0.104, 0.525 + i * 0.042), Vector3.ZERO, bore_mat)
	_gl_cyl(b, 0.013, 0.008, Vector3(0, 0.065, 0.642), bore_mat, 14)
	# Hinge pin
	_vm_limb(gun, Vector3(-0.038, -0.035, 0.0), Vector3(0.038, -0.035, 0.0), 0.010, 0.010, dk)
	return gun

# Thunder reload: lever, breech swings down, spent .50 case out,
# support hand thumbs in ONE fresh .50 BMG cartridge, breech
# snaps shut, hammer cocked.
func _thunder_reload_pose(p: float) -> Array:
	var beats := [0.18, 0.55, 0.85]
	while reload_snd < 3 and p >= beats[reload_snd]:
		game.play_sfx(["sniper_mag_out", "sniper_mag_in", "sniper_chamber"][reload_snd], 0.0)
		reload_snd += 1
	var open_amt := _key(p, [[0.0, Vector3.ZERO], [0.22, Vector3(0.50, 0, 0)],
		[0.72, Vector3(0.50, 0, 0)], [0.88, Vector3.ZERO], [1.0, Vector3.ZERO]]).x
	if thunder_breech:
		thunder_breech.rotation.x = open_amt
	var gpos := _key(p, [[0.0, Vector3.ZERO], [0.15, Vector3(-0.08, 0.13, 0.02)],
		[0.75, Vector3(-0.08, 0.13, 0.02)], [1.0, Vector3.ZERO]])
	var grot := _key(p, [[0.0, Vector3.ZERO], [0.15, Vector3(0.06, 0.26, 0.24)],
		[0.75, Vector3(0.06, 0.26, 0.24)], [1.0, Vector3.ZERO]])
	# Support hand: off the grip, down for a cartridge, up to the
	# open chamber mouth, seat it, back to the two-hand grip.
	var hand := _key(p, [
		[0.0, Vector3.ZERO],
		[0.25, Vector3(0.04, -0.32, -0.10)],
		[0.42, Vector3(0.03, -0.28, -0.08)],
		[0.58, Vector3(0.0, 0.02, -0.20)],
		[0.66, Vector3(0.0, -0.02, -0.18)],
		[0.80, Vector3(0.02, -0.10, -0.06)],
		[1.0, Vector3.ZERO]])
	var hrot := _key(p, [
		[0.0, Vector3.ZERO], [0.42, Vector3(-0.5, 0, 0.3)],
		[0.58, Vector3(-0.9, 0, 0.15)], [0.80, Vector3(-0.2, 0, 0.1)],
		[1.0, Vector3.ZERO]])
	_pose_support(hand, hrot)
	if mag_prop:
		if p < 0.42 or p > 0.66:
			mag_prop.visible = false
		else:
			mag_prop.visible = true
			mag_prop.position = SUPPORT_POS[cur] + hand + Vector3(0, 0.05, 0.02)
			mag_prop.rotation = Vector3(deg_to_rad(-55), 0, 0)
	return [gpos, grot]

# Burst pistol: machine-pistol style (93R-like) -- long slide,
# compensator, folding front grip the support hand holds,
# extended magazine. Distinct from the regular pistol model.
func _build_burst_pistol() -> Node3D:
	var gun := Node3D.new()
	var gm := _vm_mat(Color(0.26, 0.28, 0.32))
	var dk := _vm_mat(Color(0.12, 0.13, 0.15))
	var orange := _vm_mat(Color(0.878, 0.482, 0.165))
	var bore_mat := _vm_mat(Color(0.03, 0.03, 0.035))
	# Long slide + frame (rail top y=0.058)
	_vm_box(gun, Vector3(0.042, 0.052, 0.30), Vector3(0, 0.026, 0.02), Vector3.ZERO, gm)
	_vm_box(gun, Vector3(0.046, 0.030, 0.24), Vector3(0, -0.012, 0.0), Vector3.ZERO, dk)
	_vm_box(gun, Vector3(0.036, 0.008, 0.20), Vector3(0, 0.054, 0.0), Vector3.ZERO, dk)
	for i in 5:  # slide serrations, rear
		_vm_box(gun, Vector3(0.045, 0.036, 0.006), Vector3(0, 0.026, -0.115 + i * 0.014), Vector3(deg_to_rad(12), 0, 0), dk)
	# Compensator with top ports at the muzzle
	_vm_box(gun, Vector3(0.044, 0.050, 0.070), Vector3(0, 0.024, 0.195), Vector3.ZERO, dk)
	for i in 3:
		_vm_box(gun, Vector3(0.030, 0.008, 0.010), Vector3(0, 0.052, 0.175 + i * 0.020), Vector3.ZERO, bore_mat)
	_gl_cyl(gun, 0.009, 0.006, Vector3(0, 0.024, 0.232), bore_mat, 12)
	# Selector lever + orange burst marking on the side
	_vm_box(gun, Vector3(0.008, 0.012, 0.040), Vector3(-0.026, 0.005, -0.06), Vector3(deg_to_rad(-20), 0, 0), orange)
	_vm_box(gun, Vector3(0.004, 0.010, 0.060), Vector3(-0.024, 0.030, 0.03), Vector3.ZERO, orange)
	# Folding front grip (support hand holds this)
	_vm_limb(gun, Vector3(0, -0.025, 0.15), Vector3(0, -0.115, 0.16), 0.017, 0.019, dk)
	_vm_ball(gun, 0.020, Vector3(0, -0.118, 0.161), Vector3(0.9, 0.55, 0.9), Vector3.ZERO, dk)
	# Trigger + guard, grip with extended magazine below
	_vm_limb(gun, Vector3(0, -0.028, -0.035), Vector3(0, -0.055, -0.042), 0.005, 0.004, dk)
	_vm_ring(gun, 0.022, 0.028, Vector3(0, -0.045, -0.022), Vector3(0, PI * 0.5, 0), gm)
	_vm_limb(gun, Vector3(0, -0.028, -0.065), Vector3(0, -0.125, -0.092), 0.023, 0.026, dk)
	_vm_box(gun, Vector3(0.036, 0.075, 0.052), Vector3(0, -0.155, -0.098), Vector3(deg_to_rad(10), 0, 0), gm)  # extended mag
	_vm_box(gun, Vector3(0.040, 0.014, 0.056), Vector3(0, -0.192, -0.105), Vector3(deg_to_rad(10), 0, 0), orange)
	return gun

# AK-style assault rifle: wood furniture, curved mag, gas tube,
# tall front-sight ears, slant brake, big selector lever.
func _build_ak() -> Node3D:
	var gun := Node3D.new()
	var gm := _vm_mat(Color(0.28, 0.29, 0.32))
	var dk := _vm_mat(Color(0.13, 0.14, 0.16))
	var wood := _vm_mat(Color(0.55, 0.36, 0.20))
	var wood_dk := _vm_mat(Color(0.42, 0.27, 0.15))
	var orange := _vm_mat(Color(0.878, 0.482, 0.165))
	var bore_mat := _vm_mat(Color(0.03, 0.03, 0.035))
	# Receiver (rail/top y~0.065) + dust cover
	_vm_box(gun, Vector3(0.048, 0.075, 0.30), Vector3(0, 0.0, -0.02), Vector3.ZERO, gm)
	_vm_box(gun, Vector3(0.042, 0.022, 0.28), Vector3(0, 0.045, -0.02), Vector3.ZERO, dk)
	_vm_box(gun, Vector3(0.036, 0.010, 0.18), Vector3(0, 0.060, -0.03), Vector3.ZERO, dk)  # top rail
	# Big selector lever, right side (local -X)
	_vm_box(gun, Vector3(0.008, 0.018, 0.11), Vector3(-0.028, 0.005, -0.05), Vector3(deg_to_rad(18), 0, 0), dk)
	_vm_ball(gun, 0.011, Vector3(-0.030, -0.008, -0.095), Vector3.ONE, Vector3.ZERO, orange)
	# Wood stock + buttplate
	_vm_limb(gun, Vector3(0, -0.01, -0.16), Vector3(0, -0.035, -0.30), 0.026, 0.030, wood)
	_vm_box(gun, Vector3(0.044, 0.105, 0.16), Vector3(0, -0.045, -0.36), Vector3(deg_to_rad(-6), 0, 0), wood)
	_vm_box(gun, Vector3(0.048, 0.125, 0.018), Vector3(0, -0.055, -0.445), Vector3(deg_to_rad(-6), 0, 0), dk)
	# Pistol grip (wood) + trigger guard
	_vm_limb(gun, Vector3(0, -0.035, -0.085), Vector3(0, -0.135, -0.115), 0.022, 0.025, wood_dk)
	_vm_ring(gun, 0.024, 0.030, Vector3(0, -0.055, -0.035), Vector3(0, PI * 0.5, 0), gm)
	_vm_limb(gun, Vector3(0, -0.038, -0.045), Vector3(0, -0.062, -0.052), 0.005, 0.004, dk)
	# Curved magazine (3 segments, forward rake)
	_vm_box(gun, Vector3(0.040, 0.10, 0.062), Vector3(0, -0.085, 0.045), Vector3(deg_to_rad(-14), 0, 0), dk)
	_vm_box(gun, Vector3(0.038, 0.09, 0.058), Vector3(0, -0.160, 0.075), Vector3(deg_to_rad(-28), 0, 0), dk)
	_vm_box(gun, Vector3(0.040, 0.028, 0.062), Vector3(0, -0.205, 0.105), Vector3(deg_to_rad(-28), 0, 0), orange)
	# Wood handguard + gas tube above barrel
	_vm_box(gun, Vector3(0.052, 0.055, 0.20), Vector3(0, -0.005, 0.22), Vector3.ZERO, wood)
	for i in 4:
		_vm_box(gun, Vector3(0.054, 0.040, 0.010), Vector3(0, -0.005, 0.155 + i * 0.045), Vector3.ZERO, wood_dk)
	_gl_cyl(gun, 0.013, 0.24, Vector3(0, 0.045, 0.24), gm, 14)  # gas tube
	_vm_box(gun, Vector3(0.040, 0.045, 0.06), Vector3(0, 0.045, 0.14), Vector3.ZERO, wood_dk)  # upper handguard
	# Barrel + gas block + tall front sight with ears + slant brake
	_gl_cyl(gun, 0.011, 0.34, Vector3(0, 0.012, 0.36), gm, 14)
	_vm_box(gun, Vector3(0.030, 0.055, 0.035), Vector3(0, 0.032, 0.36), Vector3.ZERO, dk)  # gas block
	_vm_box(gun, Vector3(0.034, 0.075, 0.028), Vector3(0, 0.055, 0.50), Vector3.ZERO, dk)  # front sight block
	_gl_cyl(gun, 0.016, 0.055, Vector3(0, 0.012, 0.555), dk, 14)  # slant brake
	_vm_box(gun, Vector3(0.034, 0.020, 0.030), Vector3(0, 0.026, 0.565), Vector3(deg_to_rad(24), 0, 0), dk)
	_gl_cyl(gun, 0.007, 0.006, Vector3(0, 0.012, 0.585), bore_mat, 10)
	# Cleaning rod under barrel
	_gl_cyl(gun, 0.004, 0.30, Vector3(0, -0.018, 0.36), dk, 8)
	return gun

# High-powered revolver primary: big-frame .500-style -- huge
# cylinder, long ported barrel, wood grip. Distinct from the
# secondary revolver (bigger everywhere, compensator, wood).
# Reuses rev_cyl_pivot/spin/bases so swing-out reload + indexing work.
func _build_big_revolver() -> Node3D:
	var gun := Node3D.new()
	var gm := _vm_mat(Color(0.38, 0.40, 0.44))
	var cyl_mat := _vm_mat(Color(0.26, 0.28, 0.32))
	var dk := _vm_mat(Color(0.13, 0.14, 0.16))
	var wood := _vm_mat(Color(0.55, 0.36, 0.20))
	var bore_mat := _vm_mat(Color(0.03, 0.03, 0.035))
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color(0.85, 0.65, 0.25)
	brass.metallic = 0.65
	brass.roughness = 0.35
	# Barrel axis y=0.028 (top chamber), cylinder center y=0.004 r=0.042
	_vm_box(gun, Vector3(0.034, 0.016, 0.19), Vector3(0, 0.060, 0.01), Vector3.ZERO, gm)  # top strap, top y=0.068
	_vm_box(gun, Vector3(0.026, 0.008, 0.17), Vector3(0, 0.064, 0.01), Vector3.ZERO, dk)
	_vm_box(gun, Vector3(0.042, 0.105, 0.050), Vector3(0, 0.0, -0.065), Vector3.ZERO, gm)  # rear frame
	_vm_ball(gun, 0.038, Vector3(-0.026, 0.004, -0.045), Vector3(0.35, 1.05, 0.55), Vector3.ZERO, gm)
	_vm_ball(gun, 0.038, Vector3(0.026, 0.004, -0.045), Vector3(0.35, 1.05, 0.55), Vector3.ZERO, gm)
	_vm_box(gun, Vector3(0.036, 0.030, 0.14), Vector3(0, -0.052, -0.01), Vector3.ZERO, gm)  # bottom frame
	# Long heavy barrel + compensator ports + underlug
	_gl_cyl(gun, 0.021, 0.07, Vector3(0, 0.028, 0.07), gm, 20)
	_gl_cyl(gun, 0.019, 0.22, Vector3(0, 0.028, 0.20), gm, 20)
	_gl_cyl(gun, 0.023, 0.055, Vector3(0, 0.028, 0.325), dk, 20)  # compensator
	for i in 3:
		_vm_box(gun, Vector3(0.030, 0.010, 0.012), Vector3(0, 0.050, 0.305 + i * 0.018), Vector3.ZERO, bore_mat)
	_gl_cyl(gun, 0.010, 0.006, Vector3(0, 0.028, 0.355), bore_mat, 14)
	_vm_box(gun, Vector3(0.020, 0.009, 0.24), Vector3(0, 0.048, 0.18), Vector3.ZERO, dk)  # top rib
	_gl_cyl(gun, 0.015, 0.20, Vector3(0, -0.006, 0.16), gm, 16)  # underlug
	# Hammer, trigger, wood grip
	hammer_node = Node3D.new()
	hammer_node.position = Vector3(0, 0.024, -0.082)
	gun.add_child(hammer_node)
	_vm_box(hammer_node, Vector3(0.016, 0.038, 0.020), Vector3(0, 0.016, -0.010), Vector3(deg_to_rad(20), 0, 0), dk)
	_vm_box(hammer_node, Vector3(0.020, 0.009, 0.032), Vector3(0, 0.032, -0.026), Vector3(deg_to_rad(30), 0, 0), dk)
	_vm_limb(gun, Vector3(0, -0.060, -0.038), Vector3(0, -0.088, -0.046), 0.006, 0.005, dk)
	_vm_ring(gun, 0.028, 0.035, Vector3(0, -0.076, -0.026), Vector3(0, PI * 0.5, 0), gm)
	_vm_limb(gun, Vector3(0, -0.060, -0.072), Vector3(0, -0.175, -0.110), 0.028, 0.032, wood)
	_vm_ball(gun, 0.033, Vector3(-0.020, -0.122, -0.094), Vector3(0.38, 1.55, 0.95), Vector3(deg_to_rad(18), 0, 0), wood)
	_vm_ball(gun, 0.033, Vector3(0.020, -0.122, -0.094), Vector3(0.38, 1.55, 0.95), Vector3(deg_to_rad(18), 0, 0), wood)
	_vm_ball(gun, 0.032, Vector3(0, -0.180, -0.113), Vector3(0.95, 0.50, 1.05), Vector3(deg_to_rad(18), 0, 0), dk)
	# Huge swing-out cylinder (pentagon, 5 chambers)
	rev_cyl_pivot = Node3D.new()
	rev_cyl_pivot.position = Vector3(0, -0.048, 0.052)
	gun.add_child(rev_cyl_pivot)
	_vm_box(rev_cyl_pivot, Vector3(0.026, 0.055, 0.022), Vector3(0, 0.022, 0.002), Vector3.ZERO, gm)
	rev_cyl_spin = Node3D.new()
	rev_cyl_spin.position = Vector3(0, 0.052, -0.052)  # center (0, 0.004, 0)
	rev_cyl_spin.rotation.z = rev_spin
	rev_cyl_pivot.add_child(rev_cyl_spin)
	var cyl := rev_cyl_spin
	_gl_cyl(cyl, 0.042, 0.072, Vector3.ZERO, cyl_mat, 5)
	_gl_cyl(cyl, 0.043, 0.007, Vector3(0, 0, 0.034), gm, 5)
	_gl_cyl(cyl, 0.043, 0.007, Vector3(0, 0, -0.034), gm, 5)
	_gl_cyl(cyl, 0.007, 0.095, Vector3(0, 0, 0.004), dk, 10)
	rev_bases = []
	for i in 5:
		var a := deg_to_rad(90.0 + i * 72.0)
		var cp := Vector3(cos(a), sin(a), 0) * 0.024
		_gl_cyl(cyl, 0.011, 0.004, cp + Vector3(0, 0, 0.037), bore_mat, 12)
		var bg := Node3D.new()
		bg.position = cp
		cyl.add_child(bg)
		_gl_cyl(bg, 0.010, 0.005, Vector3(0, 0, -0.037), brass, 12)
		rev_bases.append(bg)
	_rev_update_bases(ammo[cur] if ammo.size() > cur else 5)
	return gun

# ---- Heavy weapons (second-slot choices) ----
func _glow_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	return m

# RPG-7: long tube, flared rear venturi, warhead loaded in front,
# wood heat shields, two grips, flip sight.
func _build_rpg() -> Node3D:
	var gun := Node3D.new()
	var olive := _vm_mat(Color(0.34, 0.40, 0.24))
	var dk := _vm_mat(Color(0.15, 0.16, 0.17))
	var wood := _vm_mat(Color(0.52, 0.36, 0.20))
	_gl_cyl(gun, 0.036, 0.95, Vector3(0, 0.03, 0.05), olive, 20)  # main tube
	_gl_cyl(gun, 0.052, 0.16, Vector3(0, 0.03, -0.46), dk, 20)  # rear venturi flare
	_gl_cyl(gun, 0.040, 0.02, Vector3(0, 0.03, -0.55), _vm_mat(Color(0.03, 0.03, 0.03)), 20)
	for i in 3:  # wood heat-shield bands
		_gl_cyl(gun, 0.042, 0.11, Vector3(0, 0.03, -0.18 + i * 0.15), wood, 18)
	# Loaded warhead poking out the front -- BIG head (Logan): fat
	# 170 mm body + long cone, in its own node so it can hide when
	# the tube is empty / while a fresh rocket is front-loaded.
	rpg_warhead_node = Node3D.new()
	gun.add_child(rpg_warhead_node)
	_gl_cyl(rpg_warhead_node, 0.098, 0.34, Vector3(0, 0.03, 0.68), olive, 18)
	var tip := MeshInstance3D.new()
	var tm := CylinderMesh.new()
	tm.top_radius = 0.004; tm.bottom_radius = 0.098; tm.height = 0.24; tm.radial_segments = 18
	tm.material = olive
	tip.mesh = tm
	tip.position = Vector3(0, 0.03, 0.97)
	tip.rotation.x = PI / 2.0
	rpg_warhead_node.add_child(tip)
	_gl_cyl(rpg_warhead_node, 0.102, 0.035, Vector3(0, 0.03, 0.525), dk, 18)
	rpg_warhead_node.visible = ammo.size() > 13 and ammo[13] > 0
	# Grips + trigger + sight
	_vm_limb(gun, Vector3(0, -0.01, -0.02), Vector3(0, -0.15, -0.06), 0.023, 0.026, wood)
	_vm_limb(gun, Vector3(0, -0.01, 0.22), Vector3(0, -0.13, 0.20), 0.021, 0.024, wood)
	_vm_ring(gun, 0.020, 0.026, Vector3(0, -0.045, 0.03), Vector3(0, PI * 0.5, 0), dk)
	_vm_box(gun, Vector3(0.03, 0.05, 0.09), Vector3(0, 0.075, 0.10), Vector3.ZERO, dk)
	_vm_box(gun, Vector3(0.012, 0.04, 0.012), Vector3(0, 0.085, 0.38), Vector3.ZERO, dk)
	return gun

# Auto Grenade Launcher, matched to Logan's reference: chunky sci-fi
# launcher, vented barrel shroud with slots, muzzle ring, foregrip
# under the shroud, ribbed box mag under receiver, angular grip,
# skeleton triangular stock, flip-up rear sight.
func _build_auto_gl() -> Node3D:
	var gun := Node3D.new()
	var gm := _vm_mat(Color(0.30, 0.32, 0.35))
	var dk := _vm_mat(Color(0.13, 0.14, 0.16))
	var bore := _vm_mat(Color(0.03, 0.03, 0.035))
	# Receiver block
	_vm_box(gun, Vector3(0.075, 0.105, 0.30), Vector3(0, 0.0, -0.02), Vector3.ZERO, gm)
	_vm_box(gun, Vector3(0.082, 0.035, 0.20), Vector3(0, -0.045, 0.0), Vector3.ZERO, dk)
	_vm_box(gun, Vector3(0.045, 0.016, 0.24), Vector3(0, 0.064, -0.02), Vector3.ZERO, dk)  # rail top 0.072
	_vm_box(gun, Vector3(0.006, 0.045, 0.14), Vector3(-0.039, 0.01, 0.02), Vector3.ZERO, dk)
	_vm_box(gun, Vector3(0.006, 0.045, 0.14), Vector3(0.039, 0.01, 0.02), Vector3.ZERO, dk)
	# Flip-up rear sight (reference: raised loop sight at rear top)
	_vm_box(gun, Vector3(0.035, 0.02, 0.05), Vector3(0, 0.078, -0.13), Vector3.ZERO, dk)
	_vm_ring(gun, 0.016, 0.024, Vector3(0, 0.105, -0.13), Vector3(0, 0, 0), dk)
	# Vented barrel shroud: fat cylinder + slot vents both sides
	_gl_cyl(gun, 0.052, 0.34, Vector3(0, 0.025, 0.30), gm, 20)
	_gl_cyl(gun, 0.056, 0.05, Vector3(0, 0.025, 0.14), dk, 20)
	for i in 4:
		for sx in [-1.0, 1.0]:
			_vm_box(gun, Vector3(0.012, 0.028, 0.045), Vector3(sx * 0.050, 0.038, 0.20 + i * 0.075), Vector3(0, 0, sx * 0.5), bore)
			_vm_box(gun, Vector3(0.012, 0.022, 0.040), Vector3(sx * 0.052, 0.0, 0.20 + i * 0.075), Vector3.ZERO, bore)
	# Muzzle ring + bore
	_gl_cyl(gun, 0.058, 0.06, Vector3(0, 0.025, 0.49), dk, 20)
	_gl_cyl(gun, 0.034, 0.012, Vector3(0, 0.025, 0.525), bore, 18)
	# Foregrip under shroud (support hand here)
	_vm_box(gun, Vector3(0.04, 0.05, 0.07), Vector3(0, -0.045, 0.28), Vector3.ZERO, dk)
	_vm_limb(gun, Vector3(0, -0.06, 0.28), Vector3(0, -0.165, 0.27), 0.024, 0.027, dk)
	_vm_ball(gun, 0.028, Vector3(0, -0.17, 0.27), Vector3(0.9, 0.55, 1.0), Vector3.ZERO, dk)
	# Ribbed box magazine under receiver
	_vm_box(gun, Vector3(0.085, 0.16, 0.11), Vector3(0, -0.135, 0.02), Vector3.ZERO, dk)
	for i in 4:
		_vm_box(gun, Vector3(0.09, 0.014, 0.115), Vector3(0, -0.085 - i * 0.035, 0.02), Vector3.ZERO, gm)
	# Angular pistol grip + trigger guard
	_vm_limb(gun, Vector3(0, -0.05, -0.10), Vector3(0, -0.175, -0.155), 0.026, 0.030, dk)
	_vm_ring(gun, 0.024, 0.031, Vector3(0, -0.072, -0.055), Vector3(0, PI * 0.5, 0), gm)
	# Skeleton triangular stock
	_vm_box(gun, Vector3(0.038, 0.028, 0.26), Vector3(0, 0.038, -0.29), Vector3.ZERO, gm)
	_vm_limb(gun, Vector3(0, -0.045, -0.16), Vector3(0, -0.075, -0.40), 0.017, 0.017, gm)
	_vm_box(gun, Vector3(0.042, 0.145, 0.028), Vector3(0, -0.018, -0.42), Vector3(deg_to_rad(6), 0, 0), dk)
	_vm_box(gun, Vector3(0.05, 0.03, 0.09), Vector3(0, 0.045, -0.38), Vector3.ZERO, dk)  # cheek rest
	return gun

# DMR primary: semi-auto marksman rifle, long barrel, scope tube,
# bipod folded under handguard, straight magazine.
func _build_dmr() -> Node3D:
	var gun := Node3D.new()
	var gm := _vm_mat(Color(0.30, 0.33, 0.37))
	var dk := _vm_mat(Color(0.13, 0.14, 0.16))
	var olive := _vm_mat(Color(0.36, 0.40, 0.25))
	_vm_box(gun, Vector3(0.052, 0.080, 0.30), Vector3(0, 0.005, -0.02), Vector3.ZERO, gm)
	_vm_box(gun, Vector3(0.038, 0.014, 0.28), Vector3(0, 0.063, -0.02), Vector3.ZERO, dk)  # rail top 0.070
	# Scope tube on mounts (visual; ADS zoom 2.2x)
	_gl_cyl(gun, 0.021, 0.20, Vector3(0, 0.105, -0.02), dk, 18)
	_gl_cyl(gun, 0.026, 0.045, Vector3(0, 0.105, 0.085), dk, 18)
	_gl_cyl(gun, 0.016, 0.006, Vector3(0, 0.105, 0.11), _glow_mat(Color(0.35, 0.75, 0.95)), 14)
	_vm_box(gun, Vector3(0.03, 0.035, 0.03), Vector3(0, 0.082, -0.08), Vector3.ZERO, dk)
	_vm_box(gun, Vector3(0.03, 0.035, 0.03), Vector3(0, 0.082, 0.04), Vector3.ZERO, dk)
	# Long handguard + barrel + muzzle brake
	_vm_box(gun, Vector3(0.048, 0.055, 0.30), Vector3(0, 0.005, 0.27), Vector3.ZERO, olive)
	for i in 5:
		_vm_box(gun, Vector3(0.052, 0.012, 0.03), Vector3(0, 0.005, 0.16 + i * 0.055), Vector3.ZERO, dk)
	_gl_cyl(gun, 0.013, 0.30, Vector3(0, 0.022, 0.55), gm, 14)
	_gl_cyl(gun, 0.020, 0.07, Vector3(0, 0.022, 0.70), dk, 16)
	_gl_cyl(gun, 0.009, 0.006, Vector3(0, 0.022, 0.74), _vm_mat(Color(0.03, 0.03, 0.03)), 12)
	# Folded bipod legs under handguard
	_vm_limb(gun, Vector3(-0.02, -0.03, 0.36), Vector3(-0.02, -0.045, 0.16), 0.007, 0.007, dk)
	_vm_limb(gun, Vector3(0.02, -0.03, 0.36), Vector3(0.02, -0.045, 0.16), 0.007, 0.007, dk)
	# Straight mag, grip, stock
	_vm_box(gun, Vector3(0.042, 0.15, 0.06), Vector3(0, -0.105, 0.04), Vector3(deg_to_rad(-6), 0, 0), dk)
	_vm_box(gun, Vector3(0.046, 0.026, 0.064), Vector3(0, -0.182, 0.048), Vector3(deg_to_rad(-6), 0, 0), _vm_mat(Color(0.878, 0.482, 0.165)))
	_vm_limb(gun, Vector3(0, -0.035, -0.10), Vector3(0, -0.155, -0.14), 0.024, 0.027, dk)
	_vm_ring(gun, 0.022, 0.028, Vector3(0, -0.058, -0.055), Vector3(0, PI * 0.5, 0), gm)
	_vm_box(gun, Vector3(0.042, 0.085, 0.24), Vector3(0, -0.015, -0.28), Vector3(deg_to_rad(-4), 0, 0), olive)
	_vm_box(gun, Vector3(0.046, 0.12, 0.025), Vector3(0, -0.025, -0.40), Vector3.ZERO, dk)
	return gun

# --- Full-body shadow (shadows-only pilot) ---
func _no_shadow(n: Node) -> void:
	if n is GeometryInstance3D:
		(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in n.get_children():
		_no_shadow(c)

func _build_shadow_body() -> void:
	var skin := -2 if spectre_camo_on else (clampi(int(game.settings.get("loadout_pilot", 0)), 0, 3) if game else 0)
	if shadow_body and is_instance_valid(shadow_body) and shadow_skin == skin:
		return
	shadow_skin = skin
	if shadow_body and is_instance_valid(shadow_body):
		shadow_body.queue_free()
	shadow_body = Node3D.new()
	shadow_body.name = "ShadowBody"
	add_child(shadow_body)
	var pilot: Node3D = (ENEMY_PILOT_SCENE if skin == -2 else SHADOW_PILOT_SCENES[skin]).instantiate()  # Spectre Camo: crimson AI look
	pilot.scale = Vector3.ONE * 0.93
	pilot.position = Vector3(0, -0.90, 0)
	shadow_body.add_child(pilot)
	PilotRigid.make_rigid(pilot, true)
	shadow_anim = pilot.find_child("AnimationPlayer", true, false)
	if shadow_anim:
		for a_name in shadow_anim.get_animation_list():
			shadow_anim.get_animation(a_name).loop_mode = Animation.LOOP_LINEAR
		shadow_anim.play("idle")
	shadow_anim_state = "idle"
	# Rifle in hand so the shadow holds a gun too
	var skel: Skeleton3D = pilot.find_child("Skeleton3D", true, false)
	if skel and skel.find_bone("Hand_R") >= 0:
		var attach := BoneAttachment3D.new()
		attach.bone_name = "Hand_R"
		skel.add_child(attach)
		var rifle: Node3D = (load("res://assets/models/weapon_assault_rifle.glb") as PackedScene).instantiate()
		rifle.scale = Vector3.ONE * 0.9
		rifle.rotation = Vector3(0, PI, 0)
		attach.add_child(rifle)
	# Every mesh: cast shadow, render nothing to camera
	var stack: Array = [shadow_body]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is GeometryInstance3D:
			(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		for c in n.get_children():
			stack.append(c)

func _update_shadow_body() -> void:
	if shadow_body == null or not is_instance_valid(shadow_body):
		_build_shadow_body()
		return
	# Rebuild if skin changed in menu/loadout (or Spectre Camo toggled)
	var skin := -2 if spectre_camo_on else (clampi(int(game.settings.get("loadout_pilot", 0)), 0, 3) if game else 0)
	if skin != shadow_skin:
		_build_shadow_body()
		return
	if throw_arm and is_instance_valid(throw_arm):
		_no_shadow(throw_arm)
	if shield_node and is_instance_valid(shield_node):
		_no_shadow(shield_node)
	if hmg_hands and is_instance_valid(hmg_hands):
		_no_shadow(hmg_hands)
	var want := "idle"
	var sp := Vector2(velocity.x, velocity.z).length()
	if sliding > 0.0:
		want = "slide"
	elif wallrun_t > 0.0:
		# wall_side < 0 means the wall is on the right
		want = "wallrun_right" if wall_side < 0.0 else "wallrun_left"
	elif not is_on_floor():
		want = "fall" if velocity.y < 0.5 else "jump"
	elif sp > 6.2 or (sp > 5.4 and shadow_anim_state == "sprint"):
		want = "sprint"
	elif sp > 1.0 or (sp > 0.55 and shadow_anim_state in ["run", "sprint"]):
		want = "run"
	if shadow_anim and want != shadow_anim_state and shadow_anim.has_animation(want):
		shadow_anim_state = want
		shadow_anim.play(want, 0.14 if want in ["slide", "jump"] or want.begins_with("wallrun") else 0.24)
	if shadow_anim:
		var ts := 1.0
		match want:
			"run":
				ts = clampf(sp / 4.4, 0.8, 1.25)
			"sprint":
				ts = clampf(sp / 6.8, 0.85, 1.2)
			"slide":
				ts = 0.9
			_:
				if want.begins_with("wallrun"):
					ts = clampf(sp / 8.0, 0.9, 1.12)
		shadow_anim.speed_scale = lerpf(shadow_anim.speed_scale, ts, clampf(get_physics_process_delta_time() * 5.0, 0.0, 1.0))


# --- Round 3: move audio, grapple fire ---
func _try_grapple() -> void:
	var gfrom := cam.global_position
	var gdir := -cam.global_transform.basis.z
	var gq := PhysicsRayQueryParameters3D.create(gfrom, gfrom + gdir * 50.0)
	gq.exclude = [get_rid()]
	var ghit := get_world_3d().direct_space_state.intersect_ray(gq)
	if ghit:
		tactical_cd = 10.0  # grapple cooldown (was 7s; Logan: slightly longer)
		grapple_anchor = ghit.position
		grapple_t = 2.6  # slower pull needs longer to reel in far anchors
		grapple_age = 0.0
		grapple_los_t = 0.0
		_net_event("grapple")
		get_tree().call_group("hud", "show_message", "Grapple!")
	else:
		get_tree().call_group("hud", "show_message", "Grapple: no anchor")

func _update_move_audio(delta: float) -> void:
	var vol := clampf(float(_s("move_audio_vol", 0.7)), 0.0, 1.0)
	var sp := Vector3(velocity.x, 0, velocity.z).length()
	if wind_player:
		var wtarget := clampf((sp - 10.0) / 12.0, 0.0, 1.0)
		var wdb := lerpf(-60.0, -16.0, wtarget) if vol > 0.01 else -60.0
		wind_player.volume_db = lerpf(wind_player.volume_db, wdb + (vol - 0.7) * 12.0, clampf(delta * 4.0, 0.0, 1.0))
		wind_player.pitch_scale = lerpf(0.8, 1.25, wtarget)
	if slide_player:
		var st := clampf(sp / 14.0, 0.0, 1.0) if is_slide_now else 0.0
		var sdb := lerpf(-60.0, -20.0, st) if vol > 0.01 else -60.0
		slide_player.volume_db = lerpf(slide_player.volume_db, sdb + (vol - 0.7) * 12.0, clampf(delta * 8.0, 0.0, 1.0))
		slide_player.pitch_scale = lerpf(0.9, 1.3, st)
	if wall_player:
		var wt := clampf(sp / 14.0, 0.0, 1.0) * 0.7 if is_wall_running_now else 0.0
		var wdb2 := lerpf(-60.0, -24.0, wt) if vol > 0.01 else -60.0
		wall_player.volume_db = lerpf(wall_player.volume_db, wdb2 + (vol - 0.7) * 12.0, clampf(delta * 8.0, 0.0, 1.0))
		wall_player.pitch_scale = lerpf(0.85, 1.2, wt)

