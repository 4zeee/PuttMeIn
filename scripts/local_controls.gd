class_name LocalControls
extends RefCounted
## Input actions for split screen. Every player gets their own copy of each
## action with a prefix ("p2_primary"). Player 1 has the left side of the
## keyboard and the mouse, player 2 the arrow keys or the first gamepad,
## players 3 and 4 the other gamepads.

const ACTIONS := ["move_left", "move_right", "move_up", "move_down", "look_left", "look_right", "look_up", "look_down",
	"primary", "shove", "sprint", "crawl", "prev", "next", "ability_1", "ability_2", "ability_3", "ping", "release_mouse",
	"loft_up", "loft_down"]

const P1_KEYS := {
	"move_left": [KEY_A], "move_right": [KEY_D], "move_up": [KEY_W], "move_down": [KEY_S],
	"primary": [KEY_SPACE], "shove": [KEY_F], "sprint": [KEY_SHIFT], "crawl": [KEY_CTRL],
	"prev": [KEY_Q], "next": [KEY_E], "ability_1": [KEY_1], "ability_2": [KEY_2], "ability_3": [KEY_3],
	"ping": [KEY_R], "release_mouse": [KEY_ESCAPE],
}
const P2_KEYS := {
	"move_left": [KEY_LEFT], "move_right": [KEY_RIGHT], "move_up": [KEY_UP], "move_down": [KEY_DOWN],
	"primary": [KEY_ENTER, KEY_KP_ENTER], "shove": [KEY_SHIFT], "sprint": [KEY_SLASH], "crawl": [KEY_CTRL],
	"prev": [KEY_COMMA], "next": [KEY_PERIOD], "ability_1": [KEY_8], "ability_2": [KEY_9], "ability_3": [KEY_0],
	"ping": [KEY_APOSTROPHE], "release_mouse": [KEY_BACKSPACE], "loft_up": [KEY_PAGEUP], "loft_down": [KEY_PAGEDOWN],
}
const BALL_LOOK_KEYS := {
	"look_left": [KEY_LEFT], "look_right": [KEY_RIGHT], "look_up": [KEY_UP], "look_down": [KEY_DOWN],
}
const PAD_BUTTONS := {
	"primary": JOY_BUTTON_A, "shove": JOY_BUTTON_X, "crawl": JOY_BUTTON_B, "sprint": JOY_BUTTON_LEFT_STICK,
	"prev": JOY_BUTTON_LEFT_SHOULDER, "next": JOY_BUTTON_RIGHT_SHOULDER, "release_mouse": JOY_BUTTON_START, "ping": JOY_BUTTON_Y,
	"ability_1": JOY_BUTTON_DPAD_LEFT, "ability_2": JOY_BUTTON_DPAD_UP, "ability_3": JOY_BUTTON_DPAD_RIGHT,
	"loft_up": JOY_BUTTON_DPAD_UP, "loft_down": JOY_BUTTON_DPAD_DOWN,
}
const PAD_AXES := {
	"move_left": [JOY_AXIS_LEFT_X, -1.0], "move_right": [JOY_AXIS_LEFT_X, 1.0],
	"move_up": [JOY_AXIS_LEFT_Y, -1.0], "move_down": [JOY_AXIS_LEFT_Y, 1.0],
	"look_left": [JOY_AXIS_RIGHT_X, -1.0], "look_right": [JOY_AXIS_RIGHT_X, 1.0],
	"look_up": [JOY_AXIS_RIGHT_Y, -1.0], "look_down": [JOY_AXIS_RIGHT_Y, 1.0],
}

static func prefix(player: int) -> String:
	return "p%d_" % (player + 1)


static func install(players: int) -> void:
	for player in players:
		for a in ACTIONS:
			var action: String = prefix(player) + a
			if InputMap.has_action(action):
				InputMap.erase_action(action)
			InputMap.add_action(action, 0.25)
			if player == 0:
				for k in P1_KEYS.get(a, []):
					_key(action, k, KEY_LOCATION_LEFT)
			elif player == 1:
				for k in P2_KEYS.get(a, []):
					_key(action, k, KEY_LOCATION_RIGHT)
			if player >= 1:
				_pad(action, a, player - 1)
	# player 1 also gets the mouse buttons
	_mouse(prefix(0) + "primary", MOUSE_BUTTON_LEFT)
	_mouse(prefix(0) + "shove", MOUSE_BUTTON_RIGHT)
	_mouse(prefix(0) + "ping", MOUSE_BUTTON_MIDDLE)
	_mouse(prefix(0) + "loft_up", MOUSE_BUTTON_WHEEL_UP)
	_mouse(prefix(0) + "loft_down", MOUSE_BUTTON_WHEEL_DOWN)


## Two players on one keyboard and mouse (the browser, with no gamepad):
## the controls follow the role instead of the player. Whoever's the ball has
## the keyboard (WASD, arrows to look round), whoever's swinging has the mouse.
static func follow_roles(players: int, ball_player: int) -> void:
	install(players)
	for player in players:
		for a in ACTIONS:
			var action: String = prefix(player) + a
			for ev in InputMap.action_get_events(action):
				if ev is InputEventKey or ev is InputEventMouseButton:
					InputMap.action_erase_event(action, ev)
			if player == ball_player:
				var look: Array = [] if Tuning.BALL_AUTO_CAMERA else BALL_LOOK_KEYS.get(a, [])
				for k in P1_KEYS.get(a, []) + look:
					_key(action, k, KEY_LOCATION_UNSPECIFIED)
		if player != ball_player:
			_mouse(prefix(player) + "primary", MOUSE_BUTTON_LEFT)
			_mouse(prefix(player) + "next", MOUSE_BUTTON_RIGHT)
			_mouse(prefix(player) + "prev", MOUSE_BUTTON_XBUTTON1)
			_mouse(prefix(player) + "loft_up", MOUSE_BUTTON_WHEEL_UP)
			_mouse(prefix(player) + "loft_down", MOUSE_BUTTON_WHEEL_DOWN)
			_key(prefix(player) + "release_mouse", KEY_ESCAPE, KEY_LOCATION_UNSPECIFIED)


static func _key(action: String, keycode: Key, side: KeyLocation) -> void:
	var ev := InputEventKey.new()
	ev.device = -1
	ev.physical_keycode = keycode
	# only shift and ctrl care which side of the keyboard they're on
	if keycode == KEY_SHIFT or keycode == KEY_CTRL:
		ev.location = side
	InputMap.action_add_event(action, ev)


static func _pad(action: String, a: String, device: int) -> void:
	if PAD_BUTTONS.has(a):
		var jb := InputEventJoypadButton.new()
		jb.device = device
		jb.button_index = PAD_BUTTONS[a]
		InputMap.action_add_event(action, jb)
	if PAD_AXES.has(a):
		var jm := InputEventJoypadMotion.new()
		jm.device = device
		jm.axis = PAD_AXES[a][0]
		jm.axis_value = PAD_AXES[a][1]
		InputMap.action_add_event(action, jm)


static func _mouse(action: String, button: MouseButton) -> void:
	var mb := InputEventMouseButton.new()
	mb.device = -1
	mb.button_index = button
	InputMap.action_add_event(action, mb)
