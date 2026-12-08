extends Control
## Split screen on one PC. Each player is their own peer (with their own
## SceneMultiplayer) and they all talk to player 1 through a LocalPeer, so
## the match code is exactly the same as online.

signal closed

const MatchScene := preload("res://scenes/match.tscn")

# two players get a tall half of the screen each, three or four get a quarter
var screen_size := Vector2i(1280, 720)

var _slots := []        # [{"branch", "viewport", "view", "match"}]
var _closing := false
var _shared := false    # one keyboard and mouse between two (LocalControls.follow_roles)
var _ball_slot := -1

@onready var screens: GridContainer = $Screens
@onready var pause_panel: Control = $PausePanel
@onready var free_cam_box: CheckButton = $PausePanel/VBox/FreeCam


func start(count: int) -> void:
	LocalControls.install(count)
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	if count == 2:
		screen_size = Vector2i(960, 1080)
	var host_peer := LocalPeer.new()
	for i in count:
		var vp := SubViewport.new()
		vp.size = screen_size
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(vp)
		var view := TextureRect.new()
		view.texture = vp.get_texture()
		view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		view.size_flags_vertical = Control.SIZE_EXPAND_FILL
		screens.add_child(view)
		var branch := Node.new()
		branch.name = "Player%d" % (i + 1)
		vp.add_child(branch)
		get_tree().set_multiplayer(SceneMultiplayer.new(), branch.get_path())
		if i == 0:
			branch.multiplayer.multiplayer_peer = host_peer
		else:
			branch.multiplayer.multiplayer_peer = LocalPeer.new(host_peer)
		_slots.append({"branch": branch, "viewport": vp, "view": view, "match": null})
	if count == 3:
		var spare := ColorRect.new()
		spare.color = Color(0.16, 0.36, 0.2)
		screens.add_child(spare)

	# wait for everyone to connect to player 1
	var host_mp: MultiplayerAPI = _slots[0]["branch"].multiplayer
	while host_mp.get_peers().size() < count - 1:
		await get_tree().process_frame

	var players := {}
	for i in count:
		var id: int = _slots[i]["branch"].multiplayer.get_unique_id()
		players[id] = {"name": "Player %d" % (i + 1), "color": i,
			"character": posmod(Settings.character + i * 2, Bean.STYLES.size()),
			"hat": Settings.hat if i == 0 else randi() % Hats.NAMES.size()}
	var seed_value := randi()
	for i in count:
		var m: Match = MatchScene.instantiate()
		m.name = "Match"
		m.controls = LocalControls.prefix(i)
		m.use_mouse = i == 0
		m.plays_music = i == 0
		m.host_swings_first = count == 2
		m.setup(players, seed_value, i == 0, 0)
		m.pause_requested.connect(_on_pause_requested)
		_slots[i]["branch"].add_child(m)
		_slots[i]["match"] = m
	_slots[0]["match"].finished.connect(close)
	_update_controls()


func _process(_delta: float) -> void:
	if _slots.size() == 2 and _ball_slot != _find_ball_slot():
		_update_controls()


## In the browser two players share the keyboard and mouse unless player 2
## has a gamepad. Then the ball gets the keyboard and the striker the mouse,
## which swap every round.
func _update_controls() -> void:
	if _slots.is_empty() or _slots[0]["match"] == null:
		return
	var web := OS.has_feature("web") or OS.get_cmdline_user_args().has("--shared-keyboard")
	_shared = _slots.size() == 2 and (Tuning.SHARED_KEYBOARD or (web and not Input.get_connected_joypads().has(0)))
	_ball_slot = _find_ball_slot()
	if _shared:
		LocalControls.follow_roles(2, _ball_slot)
	else:
		LocalControls.install(_slots.size())
	for i in _slots.size():
		var m: Match = _slots[i]["match"]
		m.use_mouse = i != _ball_slot if _shared else i == 0
		m.hint_scheme = _hint_scheme(i)


func _find_ball_slot() -> int:
	for i in _slots.size():
		var m: Match = _slots[i]["match"]
		if m != null and m.ball_peer != 0 and m.me == m.ball_peer:
			return i
	return 1


## Player 2 shows gamepad hints if a pad is plugged in, and PlayStation
## button names if it's a Sony pad.
func _hint_scheme(player: int) -> String:
	if _shared:
		return "shared"
	if player == 0:
		return "keyboard"
	var device := player - 1
	if not Input.get_connected_joypads().has(device):
		return "arrows" if player == 1 else "pad"
	var pad_name := Input.get_joy_name(device).to_lower()
	for sony in ["dualsense", "dualshock", "ps5", "ps4", "playstation", "sony"]:
		if pad_name.contains(sony):
			return "playstation"
	return "pad"


func _on_joy_connection_changed(_device: int, _connected: bool) -> void:
	_update_controls()


## Input doesn't reach the screens by itself because they're drawn as
## textures, so pass it on. Clicks go to whichever screen is under the mouse.
func _input(event: InputEvent) -> void:
	if pause_panel.visible:
		return
	if event is InputEventMouse and _shared and not _shopping():
		# the mouse belongs to whoever's swinging, wherever it is on screen
		for s in _slots:
			if s["match"] != null and s["match"].use_mouse:
				s["viewport"].push_input(event, true)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		for s in _slots:
			var view: TextureRect = s["view"]
			var rect := _picture_rect(view)
			if rect.has_point(event.position):
				var e: InputEventMouseButton = event.duplicate()
				e.position = (event.position - rect.position) / rect.size * Vector2(screen_size)
				s["viewport"].push_input(e, true)
				get_viewport().set_input_as_handled()
				return
	elif not (event is InputEventMouseMotion and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED):
		for s in _slots:
			s["viewport"].push_input(event, true)


# in the shop everyone clicks their own buttons
func _shopping() -> bool:
	return _slots[0]["match"] != null and _slots[0]["match"].phase == Match.Phase.SHOP


# where the picture actually sits inside its (letterboxed) TextureRect
func _picture_rect(view: TextureRect) -> Rect2:
	var k := minf(view.size.x / screen_size.x, view.size.y / screen_size.y)
	var size := Vector2(screen_size) * k
	return Rect2(view.global_position + (view.size - size) / 2.0, size)


func _on_pause_requested() -> void:
	for s in _slots:
		if s["match"] != null:
			s["match"].local_input = false
	pause_panel.visible = true
	free_cam_box.set_pressed_no_signal(Settings.free_ball_cam)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _on_free_cam_toggled(on: bool) -> void:
	Settings.free_ball_cam = on
	Settings.save_settings()


func _on_resume_pressed() -> void:
	pause_panel.visible = false
	for s in _slots:
		if s["match"] != null:
			s["match"].local_input = true
			s["match"].swallow_click()


func close() -> void:
	if _closing:
		return
	_closing = true
	pause_panel.visible = false
	for s in _slots:
		if s["match"] != null:
			s["match"].process_mode = Node.PROCESS_MODE_DISABLED
	# let the last messages arrive before the connections go
	await get_tree().create_timer(0.3).timeout
	for s in _slots:
		var mp: MultiplayerAPI = s["branch"].multiplayer
		if mp.multiplayer_peer != null:
			mp.multiplayer_peer.close()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	closed.emit()
	queue_free()
