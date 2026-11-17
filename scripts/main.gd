extends Control
## Menu, lobby and networking. The host is peer 1 and plays too.
##
## Command line (after --): --host, --join=IP, --port=N, --name=NAME, --no-steam

const MatchScene := preload("res://scenes/match.tscn")
const GolferScene := preload("res://scenes/golfer.tscn")
const LocalGameScene := preload("res://scenes/local_game.tscn")

var players := {}       # peer -> {"name", "color", "character", "hat"}
var match_node: Match
var args := {}

var _preview: Golfer
var _quitting := false

@onready var steam: SteamNet = $Steam
@onready var menu: Control = $TitleRoot/Menu
@onready var lobby: Control = $Lobby
@onready var name_edit: LineEdit = $TitleRoot/Menu/NameEdit
@onready var ip_edit: LineEdit = $TitleRoot/Menu/IPEdit
@onready var port_edit: LineEdit = $TitleRoot/Menu/PortEdit
@onready var status: Label = $TitleRoot/Menu/Status
@onready var player_list: Label = $Lobby/PlayerList
@onready var lobby_note: Label = $Lobby/Note
@onready var start_button: Button = $Lobby/Buttons/StartButton
@onready var invite_button: Button = $Lobby/Buttons/InviteButton
@onready var look_label: Label = $Lobby/Look/Pickers/LookLabel
@onready var preview_world: Node3D = $Lobby/Look/Preview/SubViewport/PreviewWorld
@onready var settings_panel: Control = $SettingsPanel
@onready var pause_panel: Control = $PausePanel
@onready var logo: Control = $TitleRoot/Logo
@onready var title_root: Control = $TitleRoot
@onready var stage_view: SubViewport = $TitleRoot/Stage/SubViewport

const TitleStageScene := preload("res://scenes/title_stage.tscn")


func _ready() -> void:
	# closing the window goes through quit_cleanly()
	get_tree().auto_accept_quit = false
	for a in OS.get_cmdline_user_args():
		var s := str(a).trim_prefix("--")
		var eq := s.find("=")
		if eq >= 0:
			args[s.substr(0, eq)] = s.substr(eq + 1)
		else:
			args[s] = true
	if Settings.player_name == "":
		Settings.player_name = steam.player_name().substr(0, 16) if steam.ready_ok else "Player %d" % (randi() % 900 + 100)
	if args.has("name"):
		Settings.player_name = str(args["name"])
	name_edit.text = Settings.player_name
	port_edit.text = str(Tuning.DEFAULT_PORT)
	_init_settings_panel()
	get_viewport().size_changed.connect(_fit_title)
	_fit_title()
	_show_title(true)

	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(func(): _status("Could not connect."))
	multiplayer.server_disconnected.connect(func(): leave("The host left."))
	var port := int(args.get("port", Tuning.DEFAULT_PORT))
	if args.has("host"):
		host(port)
	elif args.has("join"):
		join(str(args["join"]), port)


func _process(delta: float) -> void:
	if _preview != null and lobby.visible:
		_preview.rotation.y += delta * 0.7


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		quit_cleanly()


#region Networking

func host(port: int) -> void:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, Tuning.MAX_PLAYERS)
	if err != OK:
		_status("Could not host on port %d (%s). Is another copy already hosting?" % [port, error_string(err)])
		return
	multiplayer.multiplayer_peer = peer
	players = {1: _my_info(0)}
	_show_lobby()


func join(ip: String, port: int) -> void:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, port)
	if err != OK:
		_status("Could not start connecting (%s)." % error_string(err))
		return
	multiplayer.multiplayer_peer = peer
	_status("Connecting to %s:%d..." % [ip, port])


func host_steam() -> void:
	_status("Creating a Steam lobby...")
	steam.host_lobby(Tuning.MAX_PLAYERS)


func leave(reason: String = "") -> void:
	_retire_match()
	steam.leave_lobby()
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = null
	players = {}
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	menu.visible = true
	lobby.visible = false
	_show_title(true)
	_status(reason)


func quit_cleanly() -> void:
	_quitting = true
	# give the last reliable messages a moment to actually go out
	await get_tree().create_timer(0.3).timeout
	leave("")
	for i in 5:
		await get_tree().process_frame
	get_tree().quit()


# Don't free the match straight away: packets other peers already sent are
# addressed to it and would turn into "node not found" errors.
func _retire_match() -> void:
	if match_node == null:
		return
	var old := match_node
	match_node = null
	old.process_mode = Node.PROCESS_MODE_DISABLED
	old.visible = false
	get_tree().create_timer(2.0).timeout.connect(old.queue_free)


func _my_info(color: int) -> Dictionary:
	return {"name": Settings.player_name, "color": color, "character": Settings.character, "hat": Settings.hat}


func _on_connected() -> void:
	_register.rpc_id(1, Settings.player_name, Settings.character, Settings.hat)


func _on_steam_hosted(peer: MultiplayerPeer, _lobby_id: int) -> void:
	multiplayer.multiplayer_peer = peer
	players = {1: _my_info(0)}
	_show_lobby()


func _on_steam_joined(peer: MultiplayerPeer, _lobby_id: int) -> void:
	multiplayer.multiplayer_peer = peer
	_status("Joining through Steam...")


func _on_steam_failed(reason: String) -> void:
	_status(reason)


@rpc("any_peer", "call_local", "reliable")
func _register(player_name: String, character: int = 0, hat: int = 0) -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if match_node != null or players.size() >= Tuning.MAX_PLAYERS:
		multiplayer.multiplayer_peer.disconnect_peer(id)   # no joining mid-match
		return
	var used := []
	for p in players:
		used.append(players[p]["color"])
	var c := 0
	while used.has(c):
		c += 1
	players[id] = {"name": player_name.strip_edges().substr(0, 16), "color": c,
		"character": posmod(character, Bean.STYLES.size()), "hat": posmod(hat, Hats.NAMES.size())}
	_lobby.rpc(players)


@rpc("any_peer", "call_local", "reliable")
func _set_look(character: int, hat: int) -> void:
	if not multiplayer.is_server() or match_node != null:
		return
	var id := multiplayer.get_remote_sender_id()
	if id == 0:
		id = 1
	if players.has(id):
		players[id]["character"] = posmod(character, Bean.STYLES.size())
		players[id]["hat"] = posmod(hat, Hats.NAMES.size())
		_lobby.rpc(players)


@rpc("authority", "call_local", "reliable")
func _lobby(p: Dictionary) -> void:
	players = p
	_show_lobby()


func _on_peer_disconnected(id: int) -> void:
	if multiplayer.is_server() and players.has(id):
		players.erase(id)
		if not _quitting and not multiplayer.get_peers().is_empty():
			_lobby.rpc(players)


func start_match() -> void:
	if not multiplayer.is_server() or players.size() < 2 or match_node != null:
		return
	var seed_value := randi()
	_start_match.rpc(seed_value, players, 0)


@rpc("authority", "call_local", "reliable")
func _start_match(seed_value: int, p: Dictionary, first_hole: int) -> void:
	players = p
	var stale := get_node_or_null("Match")
	if stale != null:
		stale.free()
	match_node = MatchScene.instantiate()
	match_node.setup(p, seed_value, multiplayer.is_server(), first_hole)
	add_child(match_node)
	move_child(match_node, settings_panel.get_index())
	match_node.pause_requested.connect(open_pause)
	if multiplayer.is_server():
		match_node.finished.connect(func(): _end_match.rpc())
	menu.visible = false
	lobby.visible = false
	_show_title(false)


@rpc("authority", "call_local", "reliable")
func _end_match() -> void:
	_retire_match()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_show_lobby()

#endregion

#region Menu

## The title screen: the logo, menu and how-to card on the green, with a
## golfer lining up on a very nervous ball off to one side.
func _show_title(on: bool) -> void:
	for n in [logo, $TitleRoot/Stage, $Footer]:
		n.visible = on
	for c in stage_view.get_children():
		c.queue_free()
	if on:
		stage_view.add_child(TitleStageScene.instantiate())
		logo.drop_in()
		$TitleRoot/Menu/LocalRow/LocalButton.grab_focus.call_deferred()

## The title is laid out at 1600x900 and shrinks to fit smaller windows.
func _fit_title() -> void:
	var s := get_viewport_rect().size
	title_root.scale = Vector2.ONE * minf(minf(s.x / 1600.0, s.y / 900.0), 1.0)


func _show_lobby() -> void:
	if match_node != null:
		return
	menu.visible = false
	lobby.visible = true
	_show_title(false)
	if _preview == null:
		_refresh_preview()
	var lines := PackedStringArray()
	var ids := players.keys()
	ids.sort()
	for p in ids:
		var hat_name: String = Hats.NAMES[int(players[p].get("hat", 0))]
		lines.append("%s%s%s" % [players[p]["name"], "  (host)" if p == 1 else "", "" if hat_name == "No hat" else "  -  " + hat_name])
	player_list.text = "\n".join(lines)
	var is_host := multiplayer.multiplayer_peer != null and multiplayer.is_server()
	start_button.visible = is_host
	start_button.disabled = players.size() < 2
	var on_steam := steam.lobby_id != 0
	invite_button.visible = on_steam and is_host
	if on_steam and is_host:
		lobby_note.text = "Steam lobby %d. Invite friends with the button (Shift+Tab opens the overlay). Need at least 2 players." % steam.lobby_id
	elif is_host:
		lobby_note.text = "Friends join with your IP address, port %d. Need at least 2 players." % int(args.get("port", Tuning.DEFAULT_PORT))
	else:
		lobby_note.text = "Waiting for the host to start..."


func _refresh_preview() -> void:
	if _preview != null:
		_preview.queue_free()
	_preview = GolferScene.instantiate()
	_preview.character_idx = Settings.character
	var mine: Dictionary = players.get(multiplayer.get_unique_id(), {}) if multiplayer.multiplayer_peer != null else {}
	_preview.shirt = Match.COLORS[int(mine.get("color", 0)) % Match.COLORS.size()]
	_preview.hat = Settings.hat
	preview_world.add_child(_preview)
	_preview.rotation.y = PI      # face the camera
	look_label.text = "%s face\n%s" % [Bean.style_name(Settings.character), Hats.NAMES[Settings.hat]]


func change_look(character_step: int, hat_step: int) -> void:
	Settings.character = posmod(Settings.character + character_step, Bean.STYLES.size())
	Settings.hat = posmod(Settings.hat + hat_step, Hats.NAMES.size())
	Settings.save_settings()
	_refresh_preview()
	if multiplayer.multiplayer_peer != null and players.has(multiplayer.get_unique_id()):
		_set_look.rpc_id(1, Settings.character, Settings.hat)


func _status(text: String) -> void:
	status.text = text


func _take_name() -> void:
	if name_edit.text.strip_edges() != "":
		Settings.player_name = name_edit.text.strip_edges().substr(0, 16)
	Settings.save_settings()


func _on_host_pressed() -> void:
	_take_name()
	host(int(port_edit.text))


func _on_join_pressed() -> void:
	_take_name()
	join(ip_edit.text.strip_edges(), int(port_edit.text))


func _on_steam_host_pressed() -> void:
	_take_name()
	host_steam()


func _on_steam_join_pressed() -> void:
	_take_name()
	steam.join_lobby(int($TitleRoot/Menu/SteamRow/LobbyIdEdit.text.strip_edges()))


func _on_local_pressed() -> void:
	_take_name()
	# the title's backyard goes first, so the browser isn't drawing two worlds
	_show_title(false)
	var game := LocalGameScene.instantiate()
	add_child(game)
	move_child(game, settings_panel.get_index())
	menu.visible = false
	game.closed.connect(func():
		menu.visible = true
		_show_title(true))
	game.start($TitleRoot/Menu/LocalRow/PlayerCount.get_selected_id())


func _on_invite_pressed() -> void:
	steam.invite_friends()


func _on_leave_pressed() -> void:
	leave()


func _on_prev_character_pressed() -> void:
	change_look(-1, 0)


func _on_next_character_pressed() -> void:
	change_look(1, 0)


func _on_prev_hat_pressed() -> void:
	change_look(0, -1)


func _on_next_hat_pressed() -> void:
	change_look(0, 1)

#endregion

#region Settings and pause

func _init_settings_panel() -> void:
	var rows := $SettingsPanel/VBox
	rows.get_node("MasterRow/Slider").set_value_no_signal(Settings.volume["Master"])
	rows.get_node("MusicRow/Slider").set_value_no_signal(Settings.volume["Music"])
	rows.get_node("EffectsRow/Slider").set_value_no_signal(Settings.volume["SFX"])
	rows.get_node("SensitivityRow/Slider").set_value_no_signal(Settings.sensitivity)
	rows.get_node("Fullscreen").set_pressed_no_signal(Settings.fullscreen)
	rows.get_node("Tips").set_pressed_no_signal(Settings.show_tips)


func open_settings() -> void:
	settings_panel.visible = true
	settings_panel.move_to_front()


func open_pause() -> void:
	if match_node == null:
		return
	match_node.local_input = false
	$PausePanel/VBox/Note.text = "You're the host: leaving ends the match for everyone." if multiplayer.is_server() else ""
	pause_panel.visible = true
	pause_panel.move_to_front()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close_pause() -> void:
	pause_panel.visible = false
	settings_panel.visible = false
	if match_node != null:
		match_node.local_input = true
		match_node.swallow_click()


func _on_volume_changed(value: float, bus_name: String) -> void:
	Settings.volume[bus_name] = value
	Settings.apply()
	Settings.save_settings()


func _on_sensitivity_changed(value: float) -> void:
	Settings.sensitivity = value
	Settings.save_settings()


func _on_fullscreen_toggled(on: bool) -> void:
	Settings.fullscreen = on
	Settings.apply()
	Settings.save_settings()


func _on_tips_toggled(on: bool) -> void:
	Settings.show_tips = on
	Settings.save_settings()


func _on_settings_close_pressed() -> void:
	settings_panel.visible = false


func _on_leave_match_pressed() -> void:
	pause_panel.visible = false
	leave("You left the match.")

#endregion
