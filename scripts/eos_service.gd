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

var status := ""
var busy := false
var lobby: HLobby = null
var join_code := ""
var is_host := false

var _browse_lobbies: Array = []  # Array[HLobby] search results
var _leaving_intentionally := false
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
	_set_status("%s (%s). Check your connection and try again." % [prefix, EOS.result_str(result_code)])
	return false


## Set up the EOS platform (once) and log in anonymously.
## Same product user id on this device every time; no account.
func ensure_login(pilot_name: String) -> bool:
	if not is_configured():
		_set_status(NOT_SET_UP)
		return false
	if HAuth.is_logged_in():
		return true
	_set_status("Connecting to Epic Online Services...")
	if not HPlatform.is_ready():
		if not await HPlatform.setup_eos_async(EosConfig.make_credentials()):
			return _fail("Could not start Epic Online Services", HPlatform.last_result)
	if not await HAuth.login_anonymous_async(pilot_name):
		return _fail("Epic login failed", HAuth.last_result)
	return true


func host_lobby(pilot_name: String, map_id: int, gamemode_id: int, max_players: int) -> bool:
	if busy:
		return false
	busy = true
	var ok := await _host_lobby(pilot_name, map_id, gamemode_id, max_players)
	busy = false
	return ok


func _host_lobby(pilot_name: String, map_id: int, gamemode_id: int, max_players: int) -> bool:
	if not await ensure_login(pilot_name):
		return false
	await leave_lobby()
	var code := _make_code()
	_set_status("Creating online lobby...")
	var created := await HLobbies.create_lobby_async({
		max_players = max_players,
		bucket_id = EosConfig.BUCKET_ID,
		permission_level = EOS.Lobby.LobbyPermissionLevel.PublicAdvertised,
		allow_invites = false,
		presence_enabled = false,
		rtc_room_enabled = false,
		# v1: if the host leaves, the lobby/match ends (same as LAN).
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
	})
	if created == null:
		return _fail("Could not create the online lobby", HLobbies.last_result)
	lobby = created
	is_host = true
	join_code = code
	lobby.left.connect(_on_lobby_left)
	_set_status("Online lobby open — join code %s. Share it with your pilots." % code)
	return true


func join_by_code(code: String, pilot_name: String) -> bool:
	if busy:
		return false
	busy = true
	var ok := await _join_by_code(code, pilot_name)
	busy = false
	return ok


func _join_by_code(code: String, pilot_name: String) -> bool:
	code = code.strip_edges().to_upper()
	if code.length() != CODE_LENGTH:
		_set_status("Enter the %d-letter join code from the host." % CODE_LENGTH)
		return false
	if not await ensure_login(pilot_name):
		return false
	# A brand-new lobby can take a few seconds to appear in search.
	var found: Array = []
	for attempt in 3:
		_set_status("Looking for lobby %s..." % code)
		found = await HLobbies.search_by_attribute_async({
			game_id = EosConfig.GAME_ID,
			join_code = code,
		})
		if not found.is_empty():
			break
		if attempt < 2:
			await get_tree().create_timer(2.0).timeout
	if found.is_empty():
		_set_status("No online lobby with code %s. Check the code, and that the host is still waiting." % code)
		return false
	return await _join_result(found[0], pilot_name)


func browse(pilot_name: String) -> bool:
	if busy:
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
	var found := await HLobbies.search_by_bucket_id_async(EosConfig.BUCKET_ID)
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
		})
	browse_updated.emit(results)
	_set_status("%d online %s found." % [results.size(), "lobby" if results.size() == 1 else "lobbies"])
	return true


func join_browse(index: int, pilot_name: String) -> bool:
	if busy:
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
		_set_status("That lobby is on a different game version. Everyone needs the same build.")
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
