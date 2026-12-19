extends Node
## EOS online lobbies (Epic Online Services via the EOSG plugin).
## Autoload "EosService". Lazy: nothing touches EOS until a player
## presses an online button, and nothing at all happens while
## EosConfig still has placeholder credentials.
##
## Flow: anonymous device-ID login (no Epic account needed) ->
## HLobbies create/search/join -> main.gd starts EOSGMultiplayerPeer
## against the lobby owner and the existing RPC lobby/match flow
## takes over. This service only owns the EOS lobby, not the match.

signal status_changed(text: String)
signal browse_updated(results: Array)
signal lobby_lost(reason: String)

const NOT_SET_UP := "Online lobbies aren't set up yet — Epic IDs still needed. LAN / IP play below works."
const CODE_ALPHABET := "ABCDEFGHJKMNPQRSTUVWXYZ23456789"
const CODE_LENGTH := 6
# Per-phase ceilings so a hung EOS call can never wedge the menu
# (busy stuck true made every later tap silently do nothing).
const SETUP_TIMEOUT := 15.0
const LOGIN_TIMEOUT := 20.0
const CREATE_TIMEOUT := 20.0

var status := ""
var busy := false
var lobby: HLobby = null
var join_code := ""
var is_host := false

var _browse_lobbies: Array = []  # Array[HLobby] search results
var _leaving_intentionally := false
var _gen := 0  # bumped by cancel_pending(); stale awaits bail out
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	# The menu pauses the tree; EOS calls must still complete.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()


func is_configured() -> bool:
	return EosConfig.is_configured()


func in_lobby() -> bool:
	return lobby != null and lobby.is_active()


func host_product_user_id() -> String:
	return lobby.owner_product_user_id if in_lobby() else ""


func _set_status(text: String) -> void:
	status = text
	status_changed.emit(text)


func _fail(prefix: String, result_code: int) -> bool:
	var name := EOS.result_str(result_code)
	var hint := "Check your connection and try again."
	match name:
		"NotConfigured", "InvalidCredentials", "InvalidParameters", "AccessDenied", "MissingPermissions", "LobbyNoPermission", "InvalidUser", "InvalidSandboxId", "InvalidSandbox", "InvalidDeployment", "InvalidProduct", "LobbySandboxNotAllowed", "LobbyNotAllowed":
			hint = "This is an Epic portal setup problem, not your connection. Portal fix: dev.epicgames.com/portal > Frontier Pilot > Product Settings > Clients > your client must have the Peer2Peer policy attached, and the sandbox/deployment must be the Live ones the IDs came from. Screenshot this message."
		"NetworkDisconnected", "TimedOut", "OperationWillRetry", "NoConnection", "ServiceFailure":
			hint = "Epic couldn't be reached — check Wi-Fi/mobile data and try again."
		"LobbyLobbyAlreadyExists", "LobbyPresenceLobbyExists", "DuplicateNotAllowed":
			hint = "You're already in a lobby — leave it first."
		"NotFound", "LobbyInviteNotFound":
			hint = "That lobby no longer exists — ask the host for a fresh code."
		"TooManyRequests":
			hint = "Too many tries — wait a minute and retry."
	_set_status("%s (%s). %s" % [prefix, name, hint])
	return false

## Run an async EOS call with a ceiling. The underlying call may
## still finish later; callers check _gen so a late lobby is
## destroyed instead of adopted after a timeout/cancel.
func _with_timeout(fn: Callable, seconds: float) -> Dictionary:
	var box := {"done": false, "value": null}
	var run := func() -> void:
		box.value = await fn.call()
		box.done = true
	run.call()
	var waited := 0.0
	while not box.done and waited < seconds:
		await get_tree().create_timer(0.1).timeout
		waited += 0.1
	return box


func _timeout_fail(stage: String, seconds: float) -> bool:
	_set_status("%s timed out after %ds — Epic didn't answer. Check Wi-Fi/mobile data, then tap CREATE again. If it keeps timing out at this step, screenshot this message." % [stage, int(seconds)])
	return false


## Cancel a pending login/search/join; the in-flight await bails
## out when it returns instead of joining anyway.
func cancel_pending() -> void:
	_gen += 1
	busy = false
	_set_status("Cancelled.")


## Set up the EOS platform (once) and log in anonymously.
## Same product user id on this device every time; no account.
func ensure_login(pilot_name: String) -> bool:
	if not is_configured():
		_set_status(NOT_SET_UP)
		return false
	if HAuth.is_logged_in():
		return true
	var name := pilot_name.strip_edges().substr(0, 16)
	if name == "":
		name = "Pilot"
	if not HPlatform.is_ready():
		_set_status("Step 1/3: starting Epic Online Services...")
		var setup := await _with_timeout(
			func() -> bool: return await HPlatform.setup_eos_async(EosConfig.make_credentials()),
			SETUP_TIMEOUT)
		if not setup.done:
			return _timeout_fail("Step 1/3 (starting Epic)", SETUP_TIMEOUT)
		if not setup.value:
			return _fail("Step 1/3 failed: could not start Epic Online Services", HPlatform.last_result)
	_set_status("Step 2/3: logging in to Epic...")
	var login := await _with_timeout(
		func() -> bool: return await HAuth.login_auto_async(name),
		LOGIN_TIMEOUT)
	if not login.done:
		return _timeout_fail("Step 2/3 (Epic login)", LOGIN_TIMEOUT)
	if not login.value:
		return _fail("Step 2/3 failed: Epic login", HAuth.last_result)
	return true


func host_lobby(pilot_name: String, map_id: int, gamemode_id: int, max_players: int) -> bool:
	if busy:
		_set_status("Already working on it — wait for it to finish or tap CANCEL.")
		return false
	busy = true
	var ok := await _host_lobby(pilot_name, map_id, gamemode_id, max_players)
	busy = false
	return ok


func _host_lobby(pilot_name: String, map_id: int, gamemode_id: int, max_players: int) -> bool:
	var gen := _gen
	if not await ensure_login(pilot_name):
		return false
	if gen != _gen:
		_set_status("Create cancelled.")
		return false
	# Clear any lobby we still hold (incl. orphans from an earlier
	# timed-out create) so EOS doesn't reject with AlreadyExists.
	await _with_timeout(func() -> void: await leave_lobby(), 5.0)
	for joined in HLobbies.get_joined_lobbies():
		if joined.is_active():
			await _with_timeout(func() -> void: await joined.destroy_async(), 5.0)
	var code := _make_code()
	for attempt in 2:
		_set_status("Step 3/3: creating online lobby...")
		var created_box := await _with_timeout(func() -> HLobby:
			return await HLobbies.create_lobby_async({
				max_players = max_players,
				bucket_id = EosConfig.BUCKET_ID,
				permission_level = EOS.Lobby.LobbyPermissionLevel.PublicAdvertised,
				allow_invites = false,
				presence_enabled = false,
				rtc_room_enabled = false,
				allow_host_migration = false,
				attributes = {
					game_id = EosConfig.GAME_ID,
					join_code = code,
					map_id = map_id,
					gamemode_id = gamemode_id,
					game_version = EosConfig.GAME_VERSION,
					host_name = pilot_name,
				},
				member_attributes = {name = pilot_name},
			}), CREATE_TIMEOUT)
		if not created_box.done:
			# Late completion must not leave a ghost lobby behind.
			_gen += 1
			return _timeout_fail("Step 3/3 (creating lobby)", CREATE_TIMEOUT)
		var created: HLobby = created_box.value
		if created == null:
			if HLobbies.last_result in [EOS.Result.LobbyLobbyAlreadyExists, EOS.Result.LobbyPresenceLobbyExists, EOS.Result.DuplicateNotAllowed] and attempt == 0:
				for joined in HLobbies.get_joined_lobbies():
					if joined.is_active():
						await _with_timeout(func() -> void: await joined.destroy_async(), 5.0)
				continue
			return _fail("Step 3/3 failed: could not create the online lobby", HLobbies.last_result)
		if gen != _gen:
			await _with_timeout(func() -> void: await created.destroy_async(), 5.0)
			_set_status("Create cancelled — lobby closed.")
			return false
		lobby = created
		is_host = true
		join_code = code
		lobby.left.connect(_on_lobby_left)
		_set_status("Online lobby open — join code %s. Share it with your pilots." % code)
		return true
	return false


func join_by_code(code: String, pilot_name: String) -> bool:
	if busy:
		_set_status("Already working on it — wait or tap CANCEL.")
		return false
	busy = true
	var ok := await _join_by_code(code, pilot_name)
	busy = false
	return ok


func _join_by_code(code: String, pilot_name: String) -> bool:
	code = code.strip_edges().to_upper().replace(" ", "").replace("-", "")
	if code.length() != CODE_LENGTH:
		_set_status("Enter the %d-letter join code from the host." % CODE_LENGTH)
		return false
	var gen := _gen
	if not await ensure_login(pilot_name):
		return false
	if gen != _gen:
		return false
	# A brand-new lobby can take a few seconds to appear in search.
	var found: Array = []
	for attempt in 3:
		_set_status("Looking for lobby %s..." % code)
		found = await HLobbies.search_by_attribute_async({
			game_id = EosConfig.GAME_ID,
			join_code = code,
		})
		if gen != _gen:
			return false
		if found.is_empty() and HLobbies.last_result != EOS.Result.Success:
			return _fail("Lobby search failed", HLobbies.last_result)
		if not found.is_empty():
			break
		if attempt < 2:
			await get_tree().create_timer(2.0).timeout
	if found.is_empty():
		_set_status("No online lobby with code %s. Check the code, that the host is still waiting, and that you're both on version %s — older builds' lobbies don't show up here." % [code, EosConfig.PRODUCT_VERSION])
		return false
	return await _join_result(found[0], pilot_name)


func browse(pilot_name: String) -> bool:
	if busy:
		_set_status("Already working on it — wait or tap CANCEL.")
		return false
	busy = true
	var ok := await _browse(pilot_name)
	busy = false
	return ok


func _browse(pilot_name: String) -> bool:
	if not await ensure_login(pilot_name):
		browse_updated.emit([])
		return false
	_set_status("Searching for online lobbies...")
	var gen := _gen
	var found := await HLobbies.search_by_bucket_id_async(EosConfig.BUCKET_ID)
	if gen != _gen:
		return false
	if found.is_empty() and HLobbies.last_result != EOS.Result.Success:
		browse_updated.emit([])
		return _fail("Lobby search failed", HLobbies.last_result)
	_browse_lobbies = found
	var results: Array = []
	for i in found.size():
		var result: HLobby = found[i]
		results.append({
			index = i,
			host_name = String(result.get_attribute_value("host_name", "Pilot")),
			join_code = String(result.get_attribute_value("join_code", "")),
			map_id = int(result.get_attribute_value("map_id", 0)),
			gamemode_id = int(result.get_attribute_value("gamemode_id", 0)),
			players = maxi(0, result.max_members - result.open_slots),
			max_players = result.max_members,
			version_ok = _version_ok(result),
			version = String(result.get_attribute_value("game_version", "?")),
		})
	browse_updated.emit(results)
	_set_status("%d online %s found." % [results.size(), "lobby" if results.size() == 1 else "lobbies"])
	return true


func join_browse(index: int, pilot_name: String) -> bool:
	if busy:
		_set_status("Already working on it — wait or tap CANCEL.")
		return false
	if index < 0 or index >= _browse_lobbies.size():
		_set_status("That lobby is gone — browse again.")
		return false
	busy = true
	var ok := await _join_result(_browse_lobbies[index], pilot_name)
	busy = false
	return ok


func _join_result(result: HLobby, pilot_name: String) -> bool:
	if not _version_ok(result):
		_set_status("Version mismatch — that lobby is on gate %s, you're on %s (game %s). Everyone must update to the same build." % [String(result.get_attribute_value("game_version", "?")), EosConfig.GAME_VERSION, EosConfig.PRODUCT_VERSION])
		return false
	if result.owner_product_user_id == "":
		_set_status("The host is reconnecting — wait a few seconds and try again.")
		return false
	if result.owner_product_user_id == HAuth.product_user_id:
		_set_status("That's your own lobby.")
		return false
	if result.open_slots <= 0:
		_set_status("That lobby is full.")
		return false
	await leave_lobby()
	_set_status("Joining online lobby...")
	var joined := await HLobbies.join_async(result)
	if joined == null:
		return _fail("Could not join the online lobby", HLobbies.last_result)
	lobby = joined
	is_host = false
	join_code = String(lobby.get_attribute_value("join_code", ""))
	lobby.left.connect(_on_lobby_left)
	# Anonymous players have no EOS display name; send ours.
	lobby.set_current_member_attribute("name", pilot_name)
	await lobby.update_async()
	_set_status("In online lobby %s — connecting to the host..." % join_code)
	return true


## Host changed map/gamemode in the lobby: keep the searchable
## lobby attributes in step (the P2P roster sync is separate).
func update_lobby_settings(map_id: int, gamemode_id: int) -> void:
	if not in_lobby() or not is_host:
		return
	lobby.set_attribute("map_id", map_id)
	lobby.set_attribute("gamemode_id", gamemode_id)
	await lobby.update_async()


## Leave the EOS lobby; the host destroys it so it stops showing
## in searches and joiners see it close. Safe to call when not in
## a lobby, and safe to fire-and-forget from sync code: local
## state is cleared before the first await.
func leave_lobby() -> void:
	if lobby == null:
		return
	var leaving := lobby
	var destroy := is_host
	lobby = null
	is_host = false
	join_code = ""
	_leaving_intentionally = true
	if leaving.is_active():
		if destroy:
			await leaving.destroy_async()
		else:
			await leaving.leave_async()
	_leaving_intentionally = false


func _on_lobby_left(reason: HLobby.LeaveReason) -> void:
	if _leaving_intentionally:
		return
	lobby = null
	is_host = false
	join_code = ""
	var text := "The online lobby closed."
	match reason:
		HLobby.LeaveReason.KICKED:
			text = "You were removed from the online lobby."
		HLobby.LeaveReason.DISCONNECTED:
			text = "Lost the connection to the online lobby."
	_set_status(text)
	lobby_lost.emit(text)


func _version_ok(result: HLobby) -> bool:
	return String(result.get_attribute_value("game_version", "")) == EosConfig.GAME_VERSION


func _make_code() -> String:
	var code := ""
	for i in CODE_LENGTH:
		code += CODE_ALPHABET[_rng.randi_range(0, CODE_ALPHABET.length() - 1)]
	return code


# --- Gauntlet global leaderboard ---
# Stat GAUNTLET_TIME_MS (portal aggregation MIN, so EOS itself keeps
# only each player's fastest time) ranked by leaderboard
# GAUNTLET_BEST_TIME (aggregation MIN, ascending). Both must be
# created in the Epic Developer Portal (see EOS_NOTES.md); until
# then every call returns state "not_set_up" and the game falls
# back to the local personal best. Never blocks or crashes.
# Returns {state, entries:[{rank, score_ms, name, is_me}],
# my_rank, my_score_ms, message}. submit_ms > 0 ingests that time
# first (every finish is ingested; MIN aggregation keeps the best,
# which also restores a PB after a reinstall).
func gauntlet_leaderboard(pilot_name: String, submit_ms: int = 0) -> Dictionary:
	return await _gauntlet_board(pilot_name, submit_ms, EosConfig.GAUNTLET_STAT_NAME, EosConfig.GAUNTLET_LEADERBOARD_ID)

func gauntlet_raw_leaderboard(pilot_name: String, submit_ms: int = 0) -> Dictionary:
	return await _gauntlet_board(pilot_name, submit_ms, EosConfig.GAUNTLET_RAW_STAT_NAME, EosConfig.GAUNTLET_RAW_LEADERBOARD_ID)

func _gauntlet_board(pilot_name: String, submit_ms: int, stat_name: String, leaderboard_id: String) -> Dictionary:
	var out := {"state": "error", "entries": [], "my_rank": 0,
		"my_score_ms": 0, "message": ""}
	if not is_configured():
		out.state = "not_set_up"
		out.message = "Global leaderboard not set up yet (Epic IDs missing)."
		return out
	if not await ensure_login(pilot_name):
		out.state = "offline"
		out.message = "Global leaderboard unavailable — could not reach Epic. Your personal best is saved on this device."
		return out
	# Is the leaderboard defined in the portal yet?
	var definitions := await HLeaderboards.get_leaderboard_definitions_async()
	var found := false
	for d in definitions:
		if d.leaderboard_id == leaderboard_id:
			found = true
	if not found:
		out.state = "not_set_up"
		out.message = "Global leaderboard not set up yet — create stat %s (MIN) + leaderboard %s in the Epic Developer Portal. Your personal best is saved on this device." % [stat_name, leaderboard_id]
		return out
	if submit_ms > 0:
		var ok := await HStats.ingest_stat_async(stat_name, submit_ms)
		if not ok:
			out.state = "error"
			out.message = "Could not submit your time to Epic (%s). Personal best saved on this device." % EOS.result_str(HStats.last_result)
			return out
	var records := await HLeaderboards.get_leaderboard_records_async(leaderboard_id, 25)
	if HLeaderboards.last_result != EOS.Result.Success:
		out.state = "error"
		out.message = "Global leaderboard unavailable (%s). Personal best saved on this device." % EOS.result_str(HLeaderboards.last_result)
		return out
	var entries: Array = []
	for r in records:
		var is_me: bool = r.product_user_id == HAuth.product_user_id
		entries.append({"rank": r.rank, "score_ms": r.score,
			"name": r.display_name if r.display_name != "" else (pilot_name if is_me else "Pilot"),
			"is_me": is_me})
		if is_me:
			out.my_rank = r.rank
			out.my_score_ms = r.score
	out.entries = entries
	if int(out.my_rank) == 0:
		# Outside the returned ranks (or score not recalculated yet):
		# still show own score if EOS has one.
		var mine := await HLeaderboards.get_user_rank_async(leaderboard_id)
		if mine != null:
			out.my_rank = mine.rank
			out.my_score_ms = mine.score
	out.state = "ok"
	out.message = "Global leaderboard (top %d). New times can take a little while to appear." % entries.size()
	return out

# --- Pilot XP global leaderboard ---
# Stat PLAYER_XP (portal aggregation MAX, so EOS itself keeps each
# player's highest lifetime XP) ranked by leaderboard
# PLAYER_XP_LEADERBOARD (aggregation MAX, descending, never
# expire). Both must be created in the Epic Developer Portal (see
# EOS_NOTES.md); until then every call returns state "not_set_up"
# and the game falls back to local level/XP. Never blocks/crashes.
# Returns {state, entries:[{rank, score, name, is_me}], my_rank,
# my_score, message}; score = lifetime XP. submit_xp > 0 ingests
# that total first (MAX aggregation keeps the highest, which also
# restores a total after a reinstall).
func player_leaderboard(pilot_name: String, submit_xp: int = 0) -> Dictionary:
	var out := {"state": "error", "entries": [], "my_rank": 0,
		"my_score": 0, "message": ""}
	if not is_configured():
		out.state = "not_set_up"
		out.message = "Global leaderboard not set up yet (Epic IDs missing)."
		return out
	if not await ensure_login(pilot_name):
		out.state = "offline"
		out.message = "Global leaderboard unavailable — could not reach Epic. Your level/XP are saved on this device."
		return out
	# Is the leaderboard defined in the portal yet?
	var definitions := await HLeaderboards.get_leaderboard_definitions_async()
	var found := false
	for d in definitions:
		if d.leaderboard_id == EosConfig.PLAYER_LEADERBOARD_ID:
			found = true
	if not found:
		out.state = "not_set_up"
		out.message = "Global leaderboard not set up yet — create stat %s (MAX) + leaderboard %s (MAX, descending, never expire) in the Epic Developer Portal. Your level/XP are saved on this device." % [EosConfig.PLAYER_XP_STAT, EosConfig.PLAYER_LEADERBOARD_ID]
		return out
	if submit_xp > 0:
		var ok := await HStats.ingest_stat_async(EosConfig.PLAYER_XP_STAT, submit_xp)
		if not ok:
			out.state = "error"
			out.message = "Could not submit your XP to Epic (%s). Level/XP saved on this device." % EOS.result_str(HStats.last_result)
			return out
	var records := await HLeaderboards.get_leaderboard_records_async(EosConfig.PLAYER_LEADERBOARD_ID, 25)
	if HLeaderboards.last_result != EOS.Result.Success:
		out.state = "error"
		out.message = "Global leaderboard unavailable (%s). Level/XP saved on this device." % EOS.result_str(HLeaderboards.last_result)
		return out
	var entries: Array = []
	for r in records:
		var is_me: bool = r.product_user_id == HAuth.product_user_id
		entries.append({"rank": r.rank, "score": r.score,
			"name": r.display_name if r.display_name != "" else (pilot_name if is_me else "Pilot"),
			"is_me": is_me})
		if is_me:
			out.my_rank = r.rank
			out.my_score = r.score
	out.entries = entries
	if int(out.my_rank) == 0:
		# Outside the returned ranks (or score not recalculated yet):
		# still show own score if EOS has one.
		var mine := await HLeaderboards.get_user_rank_async(EosConfig.PLAYER_LEADERBOARD_ID)
		if mine != null:
			out.my_rank = mine.rank
			out.my_score = mine.score
	out.state = "ok"
	out.message = "Global leaderboard (top %d). New XP can take a little while to appear." % entries.size()
	return out

# --- Achievements sync (portal definitions: EOS_NOTES.md) ---
# Returns the ids EOS accepted; [] keeps them queued locally.
func unlock_achievements(pilot_name: String, ids: Array) -> Array:
	if ids.is_empty() or not is_configured():
		return []
	if not await ensure_login(pilot_name):
		return []
	var packed := PackedStringArray()
	for id in ids:
		packed.append(String(id))
	var ok: bool = await HAchievements.unlock_achievements_async(packed)
	return ids.duplicate() if ok else []

# --- Account recovery: Epic account link + cloud profile ---
# Linking attaches the Epic account (email sign-in) to THIS
# device's anonymous product user via EOS_Connect_LinkAccount,
# so leaderboards/achievements/cloud backup survive a new
# phone: sign in with Epic there and the same product user
# comes back. Prerequisites (portal, EOS_NOTES.md): Epic
# Account Services application + brand settings, and a
# GameClient policy linked to it — the Peer2Peer policy alone
# cannot do Auth login, so until that exists this returns a
# plain portal-setup message and nothing is changed.
const PROFILE_CLOUD_FILE := "frontier_pilot_profile.dat"

func _account_fail(msg: String) -> Dictionary:
	_set_status(msg)
	return {"ok": false, "message": msg}

func link_epic_account(pilot_name: String) -> Dictionary:
	if busy:
		return _account_fail("Already working on it — wait for it to finish.")
	if not is_configured():
		return _account_fail(NOT_SET_UP)
	busy = true
	var out := await _link_epic_account(pilot_name)
	busy = false
	return out

func _link_epic_account(pilot_name: String) -> Dictionary:
	if not await ensure_login(pilot_name):
		return _account_fail(status)
	var device_puid := HAuth.product_user_id
	if HAuth.has_epic_account():
		return {"ok": true, "message": "Epic account already linked to this pilot. Sign in with Epic on a new phone to recover."}
	_set_status("Opening Epic sign-in in your browser — sign in with your email there, then come back.")
	var opts := EOS.Auth.LoginOptions.new()
	opts.credentials = EOS.Auth.Credentials.new()
	opts.credentials.type = EOS.Auth.LoginCredentialType.AccountPortal
	opts.scope_flags = EOS.Auth.AuthScopeFlags.BasicProfile
	var auth_ret: Dictionary = await EOS.Auth.AuthInterface.login(opts).completed
	if not EOS.is_success(auth_ret):
		return _account_fail("Epic sign-in failed (%s). If it keeps failing, Epic Account Services probably isn't set up in the portal yet (see EOS_NOTES.md) — your pilot is unchanged; the recovery code below works today." % EOS.result_str(auth_ret.result_code))
	var epic_id := String(auth_ret.get("local_user_id", ""))
	var token_ret: Dictionary = EOS.Auth.AuthInterface.copy_user_auth_token(
		EOS.Auth.CopyUserAuthTokenOptions.new(), epic_id)
	if not EOS.is_success(token_ret):
		return _account_fail("Epic sign-in worked but no token came back (%s). Pilot unchanged." % EOS.result_str(token_ret.result_code))
	var login_opts := EOS.Connect.LoginOptions.new()
	login_opts.credentials = EOS.Connect.Credentials.new()
	login_opts.credentials.type = EOS.ExternalCredentialType.Epic
	login_opts.credentials.token = token_ret.user_auth_token.access_token
	var connect_ret: Dictionary = await EOS.Connect.ConnectInterface.login(login_opts).completed
	if EOS.is_success(connect_ret):
		if String(connect_ret.get("local_user_id", "")) == device_puid:
			return {"ok": true, "message": "Epic account linked! Sign in with Epic on a new phone to recover this pilot."}
		# Epic account already owns a different product user.
		# Never merge/delete either side silently: restore the
		# device login and explain. (TransferDeviceIdAccount is
		# destructive, so it is deliberately not used.)
		await _restore_device_login(pilot_name)
		return _account_fail("That Epic account already has its own Frontier Pilot identity, so it can't also link this device's pilot. Nothing was merged or deleted. Use the recovery code to move this profile, or sign in with Epic to play as that identity.")
	if connect_ret.result_code == EOS.Result.InvalidUser and connect_ret.get("continuance_token") != null:
		var link_opts := EOS.Connect.LinkAccountOptions.new()
		link_opts.local_user_id = device_puid
		link_opts.continuance_token = connect_ret.continuance_token
		var link_ret: Dictionary = await EOS.Connect.ConnectInterface.link_account(link_opts).completed
		if EOS.is_success(link_ret):
			_set_status("Epic account linked.")
			return {"ok": true, "message": "Epic account linked! Sign in with Epic on a new phone to recover this pilot (leaderboards, achievements, cloud profile)."}
		return _account_fail("Linking failed (%s). Pilot unchanged; recovery code below still works." % EOS.result_str(link_ret.result_code))
	return _account_fail("Epic link check failed (%s). Pilot unchanged." % EOS.result_str(connect_ret.result_code))

func _restore_device_login(pilot_name: String) -> void:
	await HAuth.logout_async()
	await ensure_login(pilot_name)

# New-phone recovery: sign in with Epic (email). If that Epic
# account was linked, the same product user returns.
func sign_in_epic_account() -> Dictionary:
	if busy:
		return _account_fail("Already working on it — wait for it to finish.")
	if not is_configured():
		return _account_fail(NOT_SET_UP)
	busy = true
	if HAuth.is_logged_in() and not HAuth.has_epic_account():
		await HAuth.logout_async()
	if not HPlatform.is_ready():
		var setup := await _with_timeout(
			func() -> bool: return await HPlatform.setup_eos_async(EosConfig.make_credentials()),
			SETUP_TIMEOUT)
		if not setup.done or not setup.value:
			busy = false
			return _account_fail("Could not start Epic Online Services. Check your connection and try again.")
	_set_status("Opening Epic sign-in in your browser — sign in with your email there, then come back.")
	var ok: bool = await HAuth.login_account_portal_async()
	busy = false
	if ok and HAuth.has_epic_account():
		return {"ok": true, "message": "Signed in with Epic as %s. Tap CLOUD RESTORE to pull your backed-up profile." % HAuth.display_name}
	return _account_fail("Epic sign-in failed (%s). If it keeps failing, Epic Account Services probably isn't set up in the portal yet (see EOS_NOTES.md). A recovery code still works." % EOS.result_str(HAuth.last_result))

func backup_profile(pilot_name: String, data: Dictionary) -> bool:
	if not is_configured():
		_set_status(NOT_SET_UP)
		return false
	if not await ensure_login(pilot_name):
		return false
	var ok: bool = await HStorage.save_async(PROFILE_CLOUD_FILE, data)
	if not ok:
		_set_status("Cloud backup failed (%s). Recovery code below still works." % EOS.result_str(HStorage.last_result))
	return ok

func restore_profile(pilot_name: String) -> Dictionary:
	if not is_configured():
		_set_status(NOT_SET_UP)
		return {}
	if not await ensure_login(pilot_name):
		return {}
	var data = await HStorage.load_async(PROFILE_CLOUD_FILE)
	if data is Dictionary:
		return data
	_set_status("No cloud profile found for this identity (%s). Back up first on the old phone, or use a recovery code." % EOS.result_str(HStorage.last_result))
	return {}
