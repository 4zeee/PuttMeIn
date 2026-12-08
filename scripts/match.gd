class_name Match
extends Control
## One match. Every round a different player is the ball and everyone else
## takes turns hitting it. Whoever sinks it scores, and so does the ball, so
## the ball gets to choose whose shot goes in.
##
## The host runs the rules, the ball physics, turns and scores. Each player
## moves their own golfer. The power meter and the ball's spin are read on
## the player's own machine and sent as results so lag can't mess them up.

signal finished                # host only: match over, back to the lobby
signal pause_requested

enum Phase { WAITING, AIM, CHARGE, DOWNSWING, IMPACT, FLIGHT, HOLED, ROUND_OVER, MATCH_OVER, SHOP }

const HOLES := [
	preload("res://scenes/holes/backyard.tscn"),
	preload("res://scenes/holes/garage.tscn"),
	preload("res://scenes/holes/roof.tscn"),
]
const GolferScene := preload("res://scenes/golfer.tscn")
const PingScene := preload("res://scenes/ping_marker.tscn")
const ShopItemScene := preload("res://scenes/ui/shop_item.tscn")
const DAY := preload("res://environments/day.tres")
const NIGHT := preload("res://environments/night.tres")

const COLORS := [
	Color(0.92, 0.35, 0.48), Color(0.3, 0.55, 0.95), Color(0.35, 0.8, 0.4), Color(0.95, 0.6, 0.2),
	Color(0.7, 0.4, 0.9), Color(0.2, 0.8, 0.8), Color(0.9, 0.85, 0.3), Color(0.6, 0.6, 0.6),
]
const SHOP_TABLES := {"stick": Tuning.STICKS, "ability": Tuning.ABILITIES, "cue": Tuning.CUE_ABILITIES}
const SHOP_KEYS := {"stick": "sticks", "ability": "abilities", "cue": "cues"}
const CUE_SHOUTS := [
	"POOL CUE! The ball can't steer this shot",
	"BASEBALL BAT! No jumping this shot",
	"FRYING PAN! This one doesn't count",
]
const ScoreRowScene := preload("res://scenes/ui/score_row.tscn")
const AbilityCardScene := preload("res://scenes/ui/ability_card.tscn")
const READY_TIMEOUT := 8.0
const HOLE_CARD_TIME := 2.8
const GREY := Color(0.54, 0.58, 0.65)
const DANGER := Color(1.0, 0.31, 0.31)
const MATCH_OVER_PAUSE := 15.0

const HINTS := {
	"keyboard": {
		"striker": "MOUSE aim   SCROLL power   CLICK swing   (or hold CLICK, pull back, let go)",
		"golfer": "WASD walk   SHIFT sprint   F / RIGHT CLICK shove the striker",
		"ball": "WASD steer   SPACE jump   R ping",
	},
	"shared": {
		"striker": "mouse to aim, scroll for power, click to swing (or hold, pull back and let go)",
		"golfer": "wait for your turn",
		"ball": "WASD to steer, arrows to look round, R to ping",
	},
	"arrows": {
		"striker": "LEFT/RIGHT aim   UP/DOWN loft   hold ENTER + DOWN to pull back, let go to swing",
		"golfer": "ARROWS walk   / sprint   right SHIFT shove the striker",
		"ball": "ARROWS steer   ENTER jump   ' ping",
	},
	"pad": {
		"striker": "Left stick aim   D-pad power   hold A and pull the stick back, let go to swing",
		"golfer": "Left stick walk   right stick look   L3 sprint   X shove the striker",
		"ball": "Stick steer   A jump   Y ping",
	},
	"playstation": {
		"striker": "Left stick aim   D-pad power   hold CROSS and pull the stick back, let go to swing",
		"golfer": "Left stick walk   right stick look   L3 sprint   SQUARE shove the striker",
		"ball": "Stick steer   CROSS jump   TRIANGLE ping",
	},
}
const TIPS := {
	"ball": "YOU ARE THE BALL.\nOnly you can see the flag. Look around and press R to ping a spot for the golfers (the right one, or not).\nHold a direction as the club hits you to curve the shot, or put top or backspin on it. SPACE jumps (once a shot, more from the shop), WASD steers in the air and turns you for as long as you roll, Q/E picks a pose.\nYou score when you go in, so YOU decide whose shot that is.",
	"striker": "YOUR SHOT.\nAim with the mouse, scroll to lift the shot or keep it on the ground; Q/E picks a stick. Hold click and pull the mouse back to set the power, let go to swing (let go with no power to cancel). The gold dots show where it'll land.\nYou can't see the flag. Watch for the ball's ping (it might be lying).",
	"golfer": "WAITING YOUR TURN.\nWalk up behind whoever's swinging and press F to shove them mid-swing.\nPoints are money: spend them in the shop between holes.",
}

# set by setup() before the match is added
var is_host := false
var players := {}              # peer -> {"name", "color", "character", "hat"}
var local_input := true
# split screen: each local player has their own input actions ("p2_primary")
var controls := ""
var use_mouse := true
var plays_music := true        # only one screen plays the music and the flat sounds
var _last_bounce_ms := 0
var hint_scheme := "keyboard"   # which key hints to show (see HINTS)
var hole_start := 0
var me := 0

# the host writes these, everyone else gets them
var phase: int = Phase.WAITING
var round_idx := 0
var rounds_total := 0
var ball_peer := 0
var golfers := []
var striker := 0
var strokes := 0
var dignity := Tuning.DIGNITY_START
var aim_yaw := 0.0
var power := 0.0
var loft := 1.0
var turn_left := 0.0
var scores := {}
var ball_zone := "tee"
var ball_air := 1.0
var _spare_used := false      # the ball has used its spare jump this hole
var inventory := {}            # peer -> {"sticks": [ids], "abilities": [ids]}
var ability_uses := {}         # ability id -> uses left this round
var cue_uses := {}             # peer -> {cue ability id -> uses left this round}
var shop_ball := 0             # who's the ball next round, so the shop sells them ball things
var jumps_left := 0            # the ball's jumps left this shot
var stick := 0
var modifier := 0
var wind := Vector3.ZERO
var stats := {}                # host: peer -> {stat: number} for the blame screen
var course: Hole
var avatars := {}              # peer -> Golfer

# host only
var skips := 0
var _ready_peers := {}
var _ball_order := []
var host_swings_first := false  # two on one screen: player 1 (left) swings the first hole
var _turn_idx := 0
var _charging := false
var _impact_at := 0.0
var _shot_by := 0
var _last_rest := Vector3.ZERO
var _crawl_left := 0.0
var _crawl_charged := false
var _crawl_dir := Vector3.ZERO
var _crawl_dir_t := -1.0
var _steer_dir := Vector3.ZERO
var _steer_t := -1.0
var _leaned := false               # this shot's lean has been called out
var _skip_until := 0.0
var _phase_t := 0.0
var _shove_last := {}
var _stagger_until := 0.0
var _snap_timer := 0.0
var _rng := RandomNumberGenerator.new()
var _shop_ready := {}
var _glue_armed := false
var _turbo_until := -1.0
var _lockdown := false         # this shot's ball can't steer
var _grounded := false         # this shot's ball can't jump
var _cue_shot := -1            # the cue ability on the swing that's coming
var _local_cue := -1           # the cue ability you've picked for your next swing, -1 none
var _shot_from := Vector3.ZERO
var _accuracy := 0.0           # -1 slice .. 1 hook
var _spin := Vector2.ZERO      # held by the ball as it's hit, x = right, y = forward
var _curve := Vector3.ZERO     # sideways push until the ball first lands
var _hook := Vector3.ZERO      # the part of it from a rushed or shoved swing
var _spin_mult := 0.0
var _launch_t := -1.0
var _airborne := false
var _landed := false
var _ping_ready_at := 0.0
var _was_touching := false
var _last_vy := 0.0

# local
var _t := 0.0
var _seed := 0
var _local_power := 0.0
var _meter_stage := 0          # 0 aiming, 1 drawing the club back
var _aim_hold := 0.0
var _ping_point := Vector3.ZERO
var _ping: Node3D
var _local_aim := 0.0
var _local_stick := 0
var _local_loft := 1.0
var _cam_probe: PhysicsShapeQueryParameters3D
var _stance_probe: PhysicsShapeQueryParameters3D
var _striker_lefty := false
var _below_for := 0.0
var _loft_shown_until := -1.0   # the path shows for a moment after changing the angle
var _last_power := -1.0
var _stagger_local_until := 0.0
var _impact_local := -1.0
var _spin_send_t := -1.0       # the ball tells the host what it's holding this often
var _grab_held := false
var _swallow_primary := false  # the click that captured the mouse shouldn't swing
var _mouse_delta := Vector2.ZERO
var _cam_yaw := 0.0
var _cam_pitch := -0.3
var _shove_ready_at := 0.0
var _send_timer := 0.0
var _chase_dir := Vector3.FORWARD
var _msg_timer := 0.0
var _banner_timer := 0.0
var banner_text := ""          # what the hole card says, a line per row (the checks read it)
var hint_text := ""            # the control hints on show
var _last_ball_was_me := -1    # 0 or 1 from the hole before, so the card can say SWAP
var _role_shots := {}          # shots had in each role, the hints go after the first
var _role_tag_text := ""
var _stake_sink := -1          # the stake as last shown, so a change can pulse
var _stake_ball := -1
var _tip_timer := 0.0
var _swing_anim := 0.0
var _top_deg := 0.0            # how far back the club went, for the downswing
var _time_offset := 0.0        # clients: host clock minus ours
var _hitstop_until := -1.0     # the striker and camera hold still on a hit
var _punch := 0.0              # metres the camera's been knocked back
var _shake := 0.0
var _fov_kick := 0.0
var _fov_speed := 0.0
var _base_fov := 70.0
var _cam_base := Vector3.ZERO  # where the camera is before the knocks
var _my_swings := 0
var _speed_lines: SpeedLines
var _has_time := false
var _scores_hold_until := -1.0 # the corner scores wait for the points flying at them
var _overlay_token := 0        # so a late round card can't pop up over the next hole
var _cup_cam_until := -1.0     # the camera looks down on the cup after a sink
var _glance_until := -1.0      # the ball looks round at whoever's about to hit it
var round_pts := {}            # player -> points from each round, for the scorecard
var _scorecard: Scorecard

@onready var world: Node3D = $ViewportContainer/SubViewport/World
@onready var camera: Camera3D = $ViewportContainer/SubViewport/Camera3D
@onready var ball: Ball = $ViewportContainer/SubViewport/World/Ball
@onready var sun: DirectionalLight3D = $ViewportContainer/SubViewport/World/Sun
@onready var aim_arrow: MeshInstance3D = $ViewportContainer/SubViewport/World/AimArrow
@onready var preview: ShotPreview = $ViewportContainer/SubViewport/World/ShotPreview
@onready var listener: AudioListener3D = $ViewportContainer/SubViewport/World/Listener
@onready var music: AudioStreamPlayer = $Music
@onready var meter: PowerMeter = $HUD/PowerMeter
@onready var status: Control = $HUD/Status
@onready var hole_label: Label = $HUD/Status/Lines/Hole
@onready var stroke_pips: HBoxContainer = $HUD/Status/Lines/Pips
@onready var sink_label: Label = $HUD/Status/Lines/Sink
@onready var ball_points_label: Label = $HUD/Status/Lines/BallPoints
@onready var timer_label: Label = $HUD/Clock
@onready var wind_label: Label = $HUD/Status/Lines/Wind
@onready var score_rows: VBoxContainer = $HUD/Scores
@onready var message: Label = $HUD/Message
@onready var hole_card: Control = $HUD/HoleCard
@onready var crosshair: Label = $HUD/Crosshair
@onready var board: Label = $HUD/Board
@onready var tip: Control = $HUD/Tip
@onready var role_label: Label = $HUD/Info/VBox/Role
@onready var line1: Label = $HUD/Info/VBox/Line1
@onready var bar1: ProgressBar = $HUD/Info/VBox/Bar1
@onready var line2: Label = $HUD/Info/VBox/Line2
@onready var bar2: ProgressBar = $HUD/Info/VBox/Bar2
@onready var line3: Label = $HUD/Info/VBox/Line3
@onready var ability_row: HBoxContainer = $HUD/Info/VBox/Abilities
@onready var hint_row: HBoxContainer = $HUD/Info/VBox/Hints
@onready var overlay: Control = $HUD/Overlay
@onready var overlay_text: Label = $HUD/Overlay/Text
@onready var shop: Control = $HUD/Shop
@onready var shop_points: Label = $HUD/Shop/VBox/Intro/Till/Row/Points
@onready var shop_items: VBoxContainer = $HUD/Shop/VBox/Items
@onready var shop_timer: Label = $HUD/Shop/VBox/Green/Footer/Timer
@onready var ready_button: Button = $HUD/Shop/VBox/Green/Footer/ReadyButton


func setup(player_list: Dictionary, seed_value: int, host: bool, first_hole: int) -> void:
	players = player_list.duplicate(true)
	_seed = seed_value
	is_host = host
	hole_start = first_hole


func _ready() -> void:
	me = multiplayer.get_unique_id()
	_rng.seed = _seed
	for p in players:
		scores[p] = Tuning.START_POINTS
		inventory[p] = {"sticks": [Tuning.STICK_WOOD], "abilities": [], "cues": [], "jumps": 0}
		stats[p] = {}
		# every hole is played once per player, so that many rounds
		var row: Array[int] = []
		row.resize(HOLES.size() * players.size())
		row.fill(-1)
		round_pts[p] = row
	_scorecard = Scorecard.new()
	_scorecard.z_index = 5
	$HUD.add_child(_scorecard)
	_load_hole(hole_start)
	_spawn_golfers()
	camera.global_position = course.tee + Vector3(0, 6, 12)
	_cam_base = camera.global_position
	_base_fov = camera.fov
	camera.environment = Art.environment(camera.environment)
	# each match has its own arrow, so split screen players don't share a colour
	aim_arrow.material_override = aim_arrow.material_override.duplicate()
	_speed_lines = SpeedLines.new()
	_speed_lines.set_anchors_preset(Control.PRESET_FULL_RECT)
	$HUD.add_child(_speed_lines)
	$HUD.move_child(_speed_lines, 0)
	ball.simulate = is_host
	multiplayer.peer_disconnected.connect(_on_peer_left)
	if is_host:
		_ball_order = Rules.ball_order(players.keys(), _seed)
		if host_swings_first:
			_ball_order.erase(me)
			_ball_order.append(me)
		# every hole is played once with each player as the ball, back to back
		rounds_total = HOLES.size() * _ball_order.size()
	_match_ready.rpc_id(1)
	if not plays_music:
		music.stop()
		$ViewportContainer/SubViewport.audio_listener_enable_3d = false
	# grab the mouse now so the first click isn't used up capturing it
	if use_mouse:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _spawn_golfers() -> void:
	var ids := players.keys()
	ids.sort()
	for k in ids.size():
		var p: int = ids[k]
		var g: Golfer = GolferScene.instantiate()
		g.player_name = _name(p)
		g.shirt = COLORS[int(players[p].get("color", k)) % COLORS.size()]
		g.character_idx = int(players[p].get("character", k))
		g.hat = int(players[p].get("hat", 0))
		g.is_local = p == me
		world.add_child(g)
		# behind the ball, inside the tee pad
		g.teleport(Rules.ring_spot(course.tee + Vector3(0, 0.1, 3.4), k, ids.size(), 1.9))
		avatars[p] = g


#region Host

@rpc("any_peer", "call_local", "reliable")
func _match_ready() -> void:
	if is_host:
		_ready_peers[_sender()] = true


func _sender() -> int:
	var s := multiplayer.get_remote_sender_id()
	return me if s == 0 else s


func _host_tick(delta: float) -> void:
	ball.zone = course.zone_at(ball.global_position)
	ball.face_yaw = aim_yaw
	if _t < _glance_until and avatars.has(striker):
		ball.face_yaw = Hole.yaw_towards(ball.global_position, avatars[striker].global_position)
	match phase:
		Phase.WAITING:
			var all_ready := true
			for p in players:
				if not _ready_peers.has(p):
					all_ready = false
			if all_ready or _t > READY_TIMEOUT:
				# no point opening the shop if nobody has anything to spend yet
				if Tuning.SHOP_OPEN and Tuning.SHOP_FIRST and players.size() >= 2 and _anyone_has_points():
					round_idx = -1     # so the shop is "before round 0"
					_start_shop()
				else:
					_start_round(0)
		Phase.AIM, Phase.CHARGE:
			turn_left = maxf(0.0, turn_left - delta)
			var kick := course.kick_at_rest(ball.global_position, _t)
			if kick != Vector3.ZERO:
				_say_all(course.kick_word)
				_sound("whack", ball.global_position, true, 0.5)
				_shot_by = striker
				ball.launch(kick, _random_axis() * 20.0)
				_refill_jumps()
				phase = Phase.FLIGHT
				return
			if _crawl_dir_t >= 0.0 and _t - _crawl_dir_t < 0.2:
				_crawl(_crawl_dir, delta)
			if turn_left <= 0.0:
				if _charging:
					_say_all("%s ran out of time mid-swing!" % _name(striker))
					_accuracy = 1.0 if _rng.randf() < 0.5 else -1.0
					_begin_downswing()
				else:
					_say_all("%s took too long. Next!" % _name(striker))
					_turn_idx += 1
					_start_turn()
		Phase.DOWNSWING, Phase.IMPACT:
			if _t >= _impact_at:
				_launch(false)
		Phase.FLIGHT:
			if _steer_t >= 0.0 and _t - _steer_t < 0.25:
				ball.steer(_steer_dir, delta)
				# not on tap-ins: only once it's gone far enough for the lean to matter
				var gone := Vector2(ball.global_position.x - _shot_from.x, ball.global_position.z - _shot_from.z).length()
				if not _leaned and ball.lean_time >= Tuning.LEAN_SHOUT_TIME and gone >= Tuning.LEAN_SHOUT_DIST:
					_leaned = true
					_stat(ball_peer, "leans")
			var in_air := not ball.grabbing and not ball.freeze and ball.get_contact_count() == 0
			if wind != Vector3.ZERO and in_air:
				ball.apply_central_force(wind * ball.mass)
			if not _landed and in_air:
				ball.apply_central_force(_curve * ball.mass)
				# properly off the ground, not just a frame without contact at the tee
				if ball.global_position.y - course.ground_y(ball.global_position) > Tuning.BALL_RADIUS + 0.5:
					_airborne = true
			_armed_abilities()
			if _airborne and not _landed and ball.get_contact_count() > 0:
				_landed = true
				_apply_spin()
			var touching := ball.get_contact_count() > 0
			if touching and not _was_touching and _last_vy < -4.0:
				_bounce_sound(absf(_last_vy))
			_was_touching = touching
			_last_vy = ball.linear_velocity.y
			_check_rules()
		Phase.ROUND_OVER:
			if _t - _phase_t >= Tuning.ROUND_END_PAUSE:
				if Tuning.SHOP_OPEN and round_idx + 1 < rounds_total and players.size() >= 2:
					_start_shop()
				else:
					_start_round(round_idx + 1)
		Phase.SHOP:
			# no clock in the shop: the next hole starts once everyone hits ready
			var everyone := true
			for p in players:
				if not _shop_ready.has(p):
					everyone = false
			if everyone:
				_start_round(round_idx + 1)
		Phase.MATCH_OVER:
			if _t - _phase_t >= MATCH_OVER_PAUSE:
				phase = Phase.WAITING
				finished.emit()
				return     # the network might be gone after this
	_snap_timer -= delta
	if _snap_timer <= 0.0 and multiplayer.multiplayer_peer != null:
		_snap_timer = 1.0 / Tuning.SNAPSHOT_HZ
		_snap.rpc(_snapshot())


func _anyone_has_points() -> bool:
	for p in players:
		if int(scores.get(p, 0)) > 0:
			return true
	return false


## Who's the ball in round i. Each hole is played once per player, back to
## back, with everyone taking their turn as the ball in the same order.
func _ball_for(i: int) -> int:
	return _ball_order[posmod(i, _ball_order.size())]


## How many times each hole is played: once per player. rounds_total is
## synced to everyone, so this works off it rather than the host's order.
func _plays_per_hole() -> int:
	return maxi(floori(float(rounds_total) / HOLES.size()), 1)


## Which hole (0-based, from the first) round i is on.
func _hole_of(i: int) -> int:
	return floori(float(i) / _plays_per_hole())


## "hole 1 of 3", and "again" on its second go.
func _hole_text(i: int) -> String:
	var plays := _plays_per_hole()
	var text := "hole %d of %d" % [_hole_of(i) + 1, HOLES.size()]
	var go := posmod(i, plays)
	if go == 0:
		return text
	return text + (" again" if plays == 2 else ", go %d" % (go + 1))


func _start_round(i: int) -> void:
	# skip rounds where the ball player has left
	while i < rounds_total and not players.has(_ball_for(i)):
		i += 1
	if i >= rounds_total or players.size() < 2:
		_end_match()
		return
	var bp: int = _ball_for(i)
	var order := Rules.golfer_order(players.keys(), bp, i)
	var mod := Tuning.MOD_NONE
	if i > 0 and _rng.randf() < Tuning.MODIFIER_CHANCE:
		mod = _rng.randi_range(1, Tuning.MODIFIERS.size() - 1)
	var gust_yaw := _rng.randf() * TAU
	var gust := Vector3(sin(gust_yaw), 0, cos(gust_yaw)) * Tuning.GALE_ACCEL if mod == Tuning.MOD_GALE else Vector3.ZERO
	_round_started.rpc(i, bp, order, rounds_total, hole_start + _hole_of(i), mod, gust)
	ability_uses = {}
	for a in inventory.get(bp, {}).get("abilities", []):
		ability_uses[a] = Tuning.ABILITY_USES
	cue_uses = {}
	for p in players:
		if p != bp:
			cue_uses[p] = {}
			for c in inventory.get(p, {}).get("cues", []):
				cue_uses[p][c] = 1
	_glue_armed = false
	_turbo_until = -1.0
	_lockdown = false
	_grounded = false
	_spare_used = false
	_economy.rpc(scores, inventory, ability_uses, cue_uses)
	strokes = 0
	dignity = Tuning.DIGNITY_START
	skips = 0
	ball.reset_visual()
	ball.set_pose(Tuning.POSE_TUCK)
	_last_rest = course.tee + Vector3.UP * Tuning.BALL_RADIUS
	ball.teleport_rest(_last_rest)
	aim_yaw = Hole.yaw_towards(course.tee, course.cup)
	_turn_idx = 0
	_start_turn()


func _start_turn() -> void:
	if golfers.is_empty():
		_end_round(false)
		return
	striker = golfers[_turn_idx % golfers.size()]
	phase = Phase.AIM
	# the ball has a look at who's about to hit it, then turns back to face the shot
	_glance_until = _t + Tuning.BALL_GLANCE
	turn_left = Tuning.TURN_TIME
	_charging = false
	power = 0.0
	_accuracy = 0.0
	_spin = Vector2.ZERO
	_stagger_until = 0.0
	_crawl_left = Tuning.CRAWL_MAX
	_crawl_charged = false
	ball.squash = 0.0
	# Aim carries over from the last shot on purpose. The golfers usually
	# can't see the flag, so the ball has to talk them round.
	var bp := ball.global_position
	var regroups := {}
	var others := golfers.filter(func(g): return g != striker)
	for k in others.size():
		var g: int = others[k]
		if avatars.has(g) and avatars[g].global_position.distance_to(bp) > Tuning.REGROUP_DISTANCE:
			regroups[g] = _spot_near(bp, k, others.size(), Tuning.REGROUP_RADIUS)
	_turn_started.rpc(striker, bp, aim_yaw, regroups)


## Putting holes are played along the ground: a hop over a wall, no more.
func _max_loft() -> float:
	return Tuning.PUTTING_LOFT_MAX if course != null and course.putting else 1.0


@rpc("any_peer", "call_local", "unreliable_ordered")
func _striker_update(yaw: float, pwr: float, charging: bool, stk: int, lft: float) -> void:
	if not is_host or _sender() != striker or phase not in [Phase.AIM, Phase.CHARGE]:
		return
	stick = Rules.usable_stick(inventory.get(striker, {}).get("sticks", []), stk)
	aim_yaw = yaw
	power = clampf(pwr, 0.0, 1.0)
	loft = clampf(lft, 0.0, _max_loft())
	_charging = charging
	phase = Phase.CHARGE if charging else Phase.AIM


@rpc("any_peer", "call_local", "reliable")
func _swing(yaw: float, pwr: float, stk: int, accuracy: float, lft: float = 1.0, cue: int = -1) -> void:
	if not is_host or _sender() != striker or phase not in [Phase.AIM, Phase.CHARGE]:
		return
	if _t < _stagger_until:
		return
	_cue_shot = cue if int(cue_uses.get(striker, {}).get(cue, 0)) > 0 else -1
	stick = Rules.usable_stick(inventory.get(striker, {}).get("sticks", []), stk)
	aim_yaw = yaw
	power = clampf(pwr, 0.0, 1.0)
	loft = clampf(lft, 0.0, _max_loft())
	_accuracy = clampf(accuracy, -1.0, 1.0)
	_begin_downswing()


func _begin_downswing() -> void:
	phase = Phase.DOWNSWING
	_charging = false
	_impact_at = _t + Tuning.DOWNSWING_TIME
	_downswing_started.rpc(Tuning.DOWNSWING_TIME)


## mishit: the striker was shoved mid-swing, so it comes off weak, sprays
## and spins.
func _launch(mishit: bool) -> void:
	var cue := _cue_shot
	_cue_shot = -1
	_turbo_until = -1.0
	_lockdown = cue == Tuning.CUE_LOCKDOWN
	_grounded = cue == Tuning.CUE_GROUNDED
	if cue >= 0:
		cue_uses[striker][cue] -= 1
		inventory[striker]["cues"].erase(cue)
		_stat(striker, "cues")
		_economy.rpc(scores, inventory, ability_uses, cue_uses)
		_say_all(CUE_SHOUTS[cue])
	if cue != Tuning.CUE_FREE:
		strokes += 1
	_shot_by = striker
	ball.squash = 0.0
	_airborne = false
	_landed = false
	_leaned = false
	_curve = Vector3.ZERO
	var on_green := course.zone_at(ball.global_position) == "green"
	_shot_from = ball.global_position
	if power < Tuning.WHIFF_POWER:
		_stat(striker, "whiffs")
		_sound("bonk", ball.global_position, true)
		_lose_dignity(Tuning.DIGNITY_WHIFF)
		_say_all("WHIFF! %s hit the ball in the face." % _name(striker))
		var dribble := Rules.launch_velocity(0, 0.1, false, aim_yaw + _rng.randf_range(-1.0, 1.0), 0.0, false)
		ball.launch(dribble + Vector3.UP * 2.5, _random_axis() * 12.0)
		_refill_jumps()
		_launched.rpc(0.0, stick)
	else:
		var jitter: float = Rules.stick_jitter(stick, mishit)
		jitter *= _rng.randf_range(0.5, 1.0) * (1.0 if _rng.randf() < 0.5 else -1.0)
		var boost := 1.0 if on_green else course.shot_boost
		ball.launch(Rules.launch_velocity(stick, power, mishit, aim_yaw, jitter, on_green, loft) * boost,
			_random_axis() * (Tuning.MISHIT_SPIN if mishit else 0.0))
		_launched.rpc(power, stick)
		_refill_jumps()
		_spin_mult = Tuning.SPIN_POWER_MISHIT if mishit else Tuning.SPIN_POWER
		_spin *= _spin_mult
		_launch_t = _t
		var right := Vector3(cos(aim_yaw), 0, -sin(aim_yaw))
		var wobble := float(Tuning.STICKS[stick]["wobble"])
		# early is a hook (left), late is a slice (right)
		_hook = right * (-_accuracy * Tuning.CURVE_ACCEL * wobble)
		_curve = _hook + right * _spin.x * Tuning.SPIN_CURVE
		var shout := "WOBBLE!" if mishit else ""
		if _accuracy >= 0.5:
			shout = (shout + "  ") if shout != "" else ""
			shout += "HOOKED IT!"
		elif _accuracy <= -0.5:
			shout = (shout + "  ") if shout != "" else ""
			shout += "SLICED IT!"
		if shout != "":
			_say_all(shout)
	phase = Phase.FLIGHT


## Everyone feels the hit. Clients show the ball a moment behind the host, so
## they wait that long and it lands as the ball visibly leaves.
@rpc("authority", "call_local", "reliable")
func _launched(pwr: float, stk: int) -> void:
	if not is_host:
		await get_tree().create_timer(Tuning.SNAPSHOT_DELAY).timeout
	ball.pop()
	if pwr > 0.0:
		# harder is louder and a touch deeper, never smaller
		var pitch := 1.06 - 0.12 * pwr - (0.15 if stk == Tuning.STICK_CANNON else 0.0) + randf_range(-0.03, 0.03)
		Sfx.play_at("hit", ball.global_position, world, pitch, lerpf(-16.0, -6.0, pwr))
	var hold := Tuning.HITSTOP_BASE + Tuning.HITSTOP_POWER * pwr
	if stk == Tuning.STICK_CANNON:
		hold += Tuning.HITSTOP_CANNON
	_hitstop_until = _t + hold
	_punch = Tuning.PUNCH_BASE + Tuning.PUNCH_POWER * pwr
	_shake = Tuning.SHAKE_POWER * pwr
	_fov_kick = Tuning.FOV_KICK_BASE + Tuning.FOV_KICK_POWER * pwr


## Topspin and backspin kick in on the first bounce.
func _apply_spin() -> void:
	if absf(_spin.y) < 0.3 or _glue_armed or _t < _skip_until:
		return
	var v := ball.linear_velocity
	var keep := Tuning.TOPSPIN_KEEP if _spin.y > 0.0 else Tuning.BACKSPIN_KEEP
	keep = lerpf(1.0, keep, absf(_spin.y))
	# only the speed along the ground; carrying the fall into the bounce just kills it
	ball.request_velocity(Vector3(v.x * keep, maxf(v.y, 0.0), v.z * keep))
	_say_all("TOPSPIN!" if _spin.y > 0.0 else "BACKSPIN!")


## Glue waits on the ball for its next wall. It comes off near the cup so it
## can't park the ball in the way of the hole.
func _armed_abilities() -> void:
	var trick := -1
	if _glue_armed and _flat_to_cup() > Tuning.GLUE_CUP_CLEAR:
		trick = Tuning.ABILITY_GLUE
	ball.wall_trick = trick
	ball.lean_mult = Tuning.TURBO_LEAN_MULT if _t < _turbo_until else 1.0
	ball.steer_locked = _lockdown


func _flat_to_cup() -> float:
	var p := ball.global_position
	return Vector2(p.x - course.cup.x, p.z - course.cup.z).length()


func _on_ball_wall_trick(_kind: int) -> void:
	_glue_armed = false
	_sound("bounce", ball.global_position, true, 0.5, -6.0)
	_say_all("GLUED to the wall!")


func _check_rules() -> void:
	var p := ball.global_position
	if course.is_holed(p, ball.linear_velocity, Tuning.HOLE_RADIUS, Tuning.HOLE_MAX_SPEED):
		_holed()
		return
	if not ball.grabbing and _t >= _skip_until:
		var v0 := ball.linear_velocity
		var bounced := course.bounce(p, v0)
		if bounced != v0:
			_skip_until = _t + 0.25
			ball.request_velocity(bounced)
			_sound("boing", p, true)
			_say_all("BOING!")
			return
	if course.in_water(p) and not ball.grabbing:
		if _t < _skip_until:
			return
		var v := ball.linear_velocity
		var flat := Vector3(v.x, 0, v.z)
		if ball.pose == Tuning.POSE_PLANK and flat.length() >= Tuning.SKIP_MIN_SPEED:
			skips += 1
			_skip_until = _t + 0.25
			ball.request_velocity(flat * Tuning.SKIP_KEEP + Vector3.UP * maxf(Tuning.SKIP_MIN_UP, absf(v.y) * 0.5))
			_sound("skip", p, true, 1.0 + 0.1 * skips)
			_say_all("SKIP!")
		else:
			_penalty("%s  +1 stroke" % course.water_word, Tuning.DIGNITY_WATER)
		return
	if course.is_lost(p):
		_penalty("OUT OF BOUNDS!", 0)


func _on_ball_came_to_rest() -> void:
	if not is_host or phase != Phase.FLIGHT:
		return
	var p := ball.global_position
	if course.in_water(p):
		_penalty("%s  +1 stroke" % course.water_word, Tuning.DIGNITY_WATER)
		return
	if course.zone_at(p) == "ob" or course.is_lost(p):
		_penalty("OUT OF BOUNDS!", 0)
		return
	if course.zone_at(p) == "sand":
		_lose_dignity(Tuning.DIGNITY_SAND)
		_say_all("Sand. In places sand should not be.")
	var carry := Vector2(p.x - _shot_from.x, p.z - _shot_from.z).length()
	if carry > float(stats.get(_shot_by, {}).get("longest", 0.0)):
		_stat(_shot_by, "longest", carry, true)
	_last_rest = p
	_shot_resolved()


func _on_ball_bounced(speed: float) -> void:
	if is_host and phase == Phase.FLIGHT:
		_bounce_sound(speed)


## A soft knock, louder the harder the ball comes in. Rolling along a wall
## would rattle, so they're spaced out a little.
func _bounce_sound(speed: float) -> void:
	var now := Time.get_ticks_msec()
	if speed < 1.5 or now - _last_bounce_ms < 90:
		return
	_last_bounce_ms = now
	var pitch := clampf(1.25 - speed / 40.0, 0.85, 1.2) + randf_range(-0.04, 0.04)
	_sound("bounce", ball.global_position, true, pitch, lerpf(-20.0, -8.0, clampf(speed / 20.0, 0.0, 1.0)))


func _on_ball_hard_hit(_dv: float) -> void:
	if is_host and phase == Phase.FLIGHT:
		_sound("oof", ball.global_position, true)
		_lose_dignity(Tuning.DIGNITY_OOF)
		_say_all("OOF!")


func _stat(p: int, key: String, amount: float = 1.0, replace: bool = false) -> void:
	if not stats.has(p):
		stats[p] = {}
	stats[p][key] = amount if replace else float(stats[p].get(key, 0.0)) + amount


func _penalty(msg: String, dignity_cost: int) -> void:
	_stat(_shot_by, "splashes")
	if msg.begins_with("OUT OF BOUNDS"):
		_sound("bonk", ball.global_position, true, 0.6)
	else:
		_sound("splash", ball.global_position, true)
	# out of bounds just costs the shot, water costs one more
	if not msg.begins_with("OUT OF BOUNDS"):
		strokes += 1
	_lose_dignity(dignity_cost)
	_say_all(msg)
	ball.teleport_rest(_last_rest)
	_shot_resolved()


func _shot_resolved() -> void:
	if strokes >= Tuning.STROKE_CAP:
		_say_all("Out of strokes! Nobody scores.")
		_end_round(false)
		return
	_turn_idx += 1
	_start_turn()


func _holed() -> void:
	_sound("cup", ball.global_position, true)
	_sound("fanfare")
	phase = Phase.HOLED
	ball.sink()
	_end_round(true)


func _end_round(holed: bool) -> void:
	# a spare jump lasts the hole it's first used on
	if _spare_used and inventory.has(ball_peer):
		inventory[ball_peer]["jumps"] = maxi(int(inventory[ball_peer]["jumps"]) - 1, 0)
	_spare_used = false
	var pts := Rules.hole_points(_shot_by, ball_peer, holed, strokes, course.par)
	for p in round_pts:
		var row: Array = round_pts[p]
		if round_idx >= 0 and round_idx < row.size():
			row[round_idx] = int(pts.get(p, 0))
	if holed:
		_sink_beat.rpc(_shot_by, ball_peer, pts, strokes <= 1)
		_stat(_shot_by, "sunk")
	elif players.has(ball_peer):
		_stat(ball_peer, "denied")
		_sound("sad")
	for p in pts:
		if scores.has(p):
			scores[p] += pts[p]
	var text: String
	if holed:
		text = "%s SANK IT in %d %s\n%s +%d     %s (the ball) +%d" % [
			_name(_shot_by), maxi(strokes, 1), "shot" if strokes <= 1 else "shots",
			_name(_shot_by), pts.get(_shot_by, 0), _name(ball_peer), pts.get(ball_peer, 0)]
	elif pts.get(ball_peer, 0) > 0:
		text = "Nobody sank %s.\n%s (the ball) +%d" % [_name(ball_peer), _name(ball_peer), pts[ball_peer]]
	else:
		text = "Nobody sank %s. No points." % _name(ball_peer)
	_round_over.rpc(round_idx, text, scores, holed, round_pts)
	if holed:
		_celebrate.rpc(_shot_by)
	phase = Phase.ROUND_OVER
	# the card waits for the ball to drop and the points to land
	_phase_t = _t + (Tuning.SINK_BEAT if holed else 0.0)


func _end_match() -> void:
	phase = Phase.MATCH_OVER
	_phase_t = _t
	var lines := PackedStringArray()
	for a: Array in Rules.awards(stats):
		lines.append("%s:  %s  (%s)" % [a[0], _name(a[1]), a[2]])
	_match_over.rpc(scores, lines)


func _crawl(dir: Vector3, delta: float) -> void:
	if dir.length() < 0.2 or _crawl_left <= 0.0:
		return
	if not _crawl_charged:
		_crawl_charged = true
		strokes += 1
		_lose_dignity(Tuning.DIGNITY_CRAWL)
		_say_all("The ball is crawling.  +1 stroke")
	var step := Vector3(dir.x, 0, dir.z).limit_length(1.0) * Tuning.CRAWL_SPEED * delta
	step = step.limit_length(_crawl_left)
	var np := ball.global_position + step
	np.y = course.ground_y(np) + Tuning.BALL_RADIUS
	if course.zone_at(np) == "ob" or course.in_water(np):
		return
	_crawl_left -= step.length()
	ball.crawl_to(np)
	_last_rest = np


## Plays a sound for everyone, at a spot in the world if spatial.
func _sound(sound: String, where: Vector3 = Vector3.ZERO, spatial: bool = false, pitch: float = 1.0, volume_db: float = 0.0) -> void:
	if not Sfx.SOUNDS.has(sound):
		return
	_sfx_rpc.rpc(sound, where, spatial, pitch, volume_db)


@rpc("authority", "call_local", "reliable")
func _sfx_rpc(sound: String, where: Vector3, spatial: bool, pitch: float, volume_db: float) -> void:
	if spatial:
		Sfx.play_at(sound, where, world, pitch, volume_db)
	elif plays_music:
		Sfx.play(sound, pitch)


func _lose_dignity(n: int) -> void:
	dignity = maxi(0, dignity - n)


func _random_axis() -> Vector3:
	return Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)).normalized()


@rpc("any_peer", "call_local", "reliable")
func _ball_pose(i: int) -> void:
	if is_host and _sender() == ball_peer:
		ball.set_pose(clampi(i, 0, Tuning.POSES.size() - 1))


## The direction the ball is holding as it's hit is the spin. The ball sends
## it all through the downswing; over a slow connection the last word can
## land just after the hit, and still counts.
@rpc("any_peer", "call_local", "unreliable_ordered", 1)    # its own channel, so it never holds up anything else
func _ball_spin(spin: Vector2) -> void:
	if not is_host or _sender() != ball_peer:
		return
	if phase in [Phase.DOWNSWING, Phase.IMPACT]:
		_spin = spin.limit_length(1.0)
	elif phase == Phase.FLIGHT and _launch_t >= 0.0 and _t - _launch_t <= Tuning.SPIN_LATE and not _landed:
		_spin = spin.limit_length(1.0) * _spin_mult
		_curve = _hook + Vector3(cos(aim_yaw), 0, -sin(aim_yaw)) * _spin.x * Tuning.SPIN_CURVE


@rpc("any_peer", "call_local", "reliable")
func _ball_ping(pos: Vector3) -> void:
	if not is_host or _sender() != ball_peer or _t < _ping_ready_at:
		return
	if phase in [Phase.WAITING, Phase.SHOP, Phase.ROUND_OVER, Phase.MATCH_OVER]:
		return
	_ping_ready_at = _t + Tuning.PING_COOLDOWN
	_pinged.rpc(pos)


@rpc("any_peer", "call_local", "reliable")
func _ball_grab(held: bool) -> void:
	if not is_host or _sender() != ball_peer or phase != Phase.FLIGHT:
		return
	if held and not ball.grabbing:
		if ball.try_grab(course.grab_points(), course.cup):
			_say_all(ball.grab_word)
	elif not held and ball.grabbing:
		ball.release_grab()


@rpc("any_peer", "call_local", "unreliable_ordered")
func _ball_move(dir: Vector3, crawling: bool) -> void:
	if not is_host or _sender() != ball_peer:
		return
	if crawling:
		_crawl_dir = dir
		_crawl_dir_t = _t
	else:
		_steer_dir = dir
		_steer_t = _t


func _start_shop() -> void:
	phase = Phase.SHOP
	_phase_t = _t
	turn_left = 0.0
	_shop_ready = {}
	for p in players:
		inventory[p]["bought"] = 0
	_economy.rpc(scores, inventory, ability_uses, cue_uses)
	_shop_opened.rpc(_ball_for(round_idx + 1), round_idx, rounds_total)


## kind is "stick", "ability" (the ball's), "cue" or "jump". You can only buy
## for the role you're about to play.
@rpc("any_peer", "call_local", "reliable")
func _buy(kind: String, idx: int) -> void:
	if not is_host or phase != Phase.SHOP or not Tuning.SHOP_OPEN:
		return
	var who := _sender()
	if not inventory.has(who) or int(inventory[who].get("bought", 0)) >= Tuning.SHOP_BUYS:
		return
	if (kind in ["ability", "jump"]) != (who == _ball_for(round_idx + 1)):
		return
	if kind == "stick" and not Tuning.STICKS_FOR_SALE:
		return
	var item: Dictionary
	if kind == "jump":
		item = Tuning.EXTRA_JUMP
		if not Rules.can_buy(int(scores.get(who, 0)), item["price"], int(inventory[who]["jumps"]) >= Tuning.EXTRA_JUMPS_MAX):
			return
		inventory[who]["jumps"] += 1
	else:
		if not SHOP_TABLES.has(kind):
			return
		var table: Array = SHOP_TABLES[kind]
		if idx < 0 or idx >= table.size():
			return
		item = table[idx]
		var owned: Array = inventory[who][SHOP_KEYS[kind]]
		if not Rules.can_buy(int(scores.get(who, 0)), item["price"], owned.has(idx)):
			return
		owned.append(idx)
	scores[who] -= int(item["price"])
	inventory[who]["bought"] = int(inventory[who].get("bought", 0)) + 1
	_stat(who, "spent", item["price"])
	_sound("coin")
	_economy.rpc(scores, inventory, ability_uses, cue_uses)
	_say_all("%s bought %s!" % [_name(who), item["name"]])


## A fresh shot: the ball gets all its jumps back.
func _refill_jumps() -> void:
	if _grounded:
		_jumps.rpc(0)
		return
	_jumps.rpc(Tuning.JUMPS_BASE + int(inventory.get(ball_peer, {}).get("jumps", 0)))


@rpc("authority", "call_local", "reliable")
func _jumps(n: int) -> void:
	jumps_left = n


@rpc("any_peer", "call_local", "reliable")
func _ball_jump() -> void:
	if not is_host or _sender() != ball_peer or phase != Phase.FLIGHT:
		return
	if jumps_left <= 0 or ball.grabbing or ball.at_rest:
		return
	_jumps.rpc(jumps_left - 1)
	if jumps_left < int(inventory.get(ball_peer, {}).get("jumps", 0)):
		_spare_used = true
	var v := ball.linear_velocity
	ball.request_velocity(Vector3(v.x, maxf(v.y, 0.0) + Tuning.JUMP_SPEED, v.z))
	_stat(ball_peer, "jumps")
	_sound("bounce", ball.global_position, true, 1.4)
	_say_all("JUMP!")


@rpc("any_peer", "call_local", "reliable")
func _ready_up() -> void:
	if is_host and phase == Phase.SHOP:
		_shop_ready[_sender()] = true


@rpc("any_peer", "call_local", "reliable")
func _ball_ability(idx: int) -> void:
	if not is_host or _sender() != ball_peer or phase != Phase.FLIGHT:
		return
	if int(ability_uses.get(idx, 0)) <= 0 or ball.grabbing:
		return
	if idx == Tuning.ABILITY_GLUE and _flat_to_cup() <= Tuning.GLUE_CUP_CLEAR:
		_say_all("Too close to the cup for glue")
		return
	if idx == Tuning.ABILITY_TURBO and _lockdown:
		_say_all("Locked down: no steering this shot")
		return
	ability_uses[idx] -= 1
	# used up: it's gone. Anything not used stays for a later hole.
	inventory[ball_peer]["abilities"].erase(idx)
	_stat(ball_peer, "abilities")
	match idx:
		Tuning.ABILITY_GLUE:
			_glue_armed = true
			_say_all("The ball is sticky...")
		Tuning.ABILITY_TURBO:
			_turbo_until = _t + Tuning.TURBO_TIME
			_say_all("TURBO LEAN!")
	_economy.rpc(scores, inventory, ability_uses, cue_uses)


@rpc("any_peer", "call_local", "reliable")
func _request_shove() -> void:
	if not is_host:
		return
	var attacker := _sender()
	if not golfers.has(attacker) or not avatars.has(attacker):
		return
	var since: float = _t - float(_shove_last.get(attacker, -1000.0))
	var apos: Vector3 = avatars[attacker].global_position
	# go for the striker if they're close, otherwise whoever's nearest
	var victim := 0
	var best := INF
	for g in golfers:
		if g == attacker or not avatars.has(g):
			continue
		var d: float = apos.distance_to(avatars[g].global_position)
		if g == striker:
			d -= 0.5
		if d < best:
			best = d
			victim = g
	if victim == 0 or not Rules.can_shove(apos, avatars[victim].global_position, since):
		return
	_shove_last[attacker] = _t
	var push: Vector3 = avatars[victim].global_position - apos
	push.y = 0.0
	push = (push.normalized() if push.length() > 0.01 else Vector3.FORWARD) * Tuning.SHOVE_KNOCKBACK
	var new_aim := NAN
	var stagger := 0.0
	if victim == striker:
		_sound("whack", avatars[victim].global_position, true)
		_sound("oof", avatars[victim].global_position, true, 1.3)
		_stat(attacker, "shoves")
		_stat(victim, "shoved")
		if phase == Phase.CHARGE or phase == Phase.DOWNSWING:
			power = (power if power > 0.15 else 0.5) * _rng.randf_range(0.5, 1.0)
			aim_yaw += deg_to_rad(_rng.randf_range(-1.0, 1.0) * Tuning.SHOVE_MISHIT_JITTER)
			_accuracy = _rng.randf_range(-1.0, 1.0)
			_say_all("%s SHOVED %s mid-swing!" % [_name(attacker), _name(victim)])
			_launch(true)
		elif phase == Phase.AIM:
			aim_yaw += deg_to_rad((1.0 if _rng.randf() < 0.5 else -1.0) * Tuning.SHOVE_AIM_JITTER)
			new_aim = aim_yaw
			stagger = Tuning.SHOVE_STAGGER
			_stagger_until = _t + stagger
			_say_all("%s shoved %s off their line!" % [_name(attacker), _name(victim)])
	_shoved.rpc(attacker, victim, push, new_aim, stagger)

#endregion

#region Everyone

@rpc("authority", "call_local", "reliable")
func _round_started(i: int, bp: int, order: Array, total: int, hole: int, mod: int, gust: Vector3) -> void:
	modifier = mod
	wind = gust
	ball.gravity_scale = Tuning.LOW_GRAVITY_SCALE if mod == Tuning.MOD_LOW_GRAVITY else 1.0
	ball.damp_scale = Tuning.ICE_DAMP_SCALE if mod == Tuning.MOD_ICE else 1.0
	_set_night(mod == Tuning.MOD_NIGHT)
	music.pitch_scale = 0.85 if mod == Tuning.MOD_NIGHT else (0.9 if mod == Tuning.MOD_LOW_GRAVITY else 1.0)
	var bp_info: Dictionary = players.get(bp, {})
	ball.set_look(int(bp_info.get("character", 0)), int(bp_info.get("hat", 0)), COLORS[int(bp_info.get("color", 0)) % COLORS.size()])
	round_idx = i
	rounds_total = total
	phase = Phase.AIM
	ball_peer = bp
	golfers = order
	_load_hole(hole)
	var yaw := Hole.yaw_towards(course.tee, course.cup)
	aim_yaw = yaw
	strokes = 0
	overlay.visible = false
	shop.visible = false
	if local_input and use_mouse:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if not is_host:
		ball.reset_visual()
	for p in avatars:
		var g: Golfer = avatars[p]
		g.visible = p != bp
		g.locked = false
		g.process_mode = Node.PROCESS_MODE_INHERIT if p != bp else Node.PROCESS_MODE_DISABLED
		var k := order.find(p)
		if k >= 0 and p == me:
			g.teleport(_spot_near(course.tee + Vector3(0, 0, 7), k, order.size(), 4.0))
	# only the ball gets to see the flag marker
	camera.set_cull_mask_value(Hole.MARKER_LAYER, me == bp)
	_cam_yaw = yaw
	_cam_pitch = -0.3
	_show_hole_card(i, total, mod, bp)
	if me == bp:
		_maybe_tip("ball")


@rpc("authority", "call_local", "reliable")
func _economy(new_scores: Dictionary, inv: Dictionary, uses: Dictionary, cues: Dictionary) -> void:
	scores = new_scores
	inventory = inv
	ability_uses = uses
	cue_uses = cues
	_refresh_shop()


@rpc("authority", "call_local", "reliable")
func _shop_opened(next_ball: int, last_round: int, total: int) -> void:
	phase = Phase.SHOP
	round_idx = last_round
	rounds_total = total
	shop_ball = next_ball
	_banner_timer = 0.0
	hole_card.visible = false
	camera.set_cull_mask_value(Hole.MARKER_LAYER, false)
	turn_left = 0.0
	overlay.visible = false
	shop.visible = true
	ready_button.disabled = false
	ready_button.text = "READY"
	_refresh_shop()
	if local_input and use_mouse:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


@rpc("authority", "call_local", "reliable")
func _turn_started(who: int, ball_pos: Vector3, yaw: float, regroups: Dictionary) -> void:
	striker = who
	phase = Phase.AIM
	for p in avatars:
		avatars[p].held = -1
	# the ball's had a go once a shot's been played this hole
	if me == ball_peer and strokes > 0:
		_role_shots["ball"] = int(_role_shots.get("ball", 0)) + 1
	# each shot starts looking down the aim, not wherever the ball last looked
	if me == ball_peer and not Settings.free_ball_cam:
		_cam_yaw = yaw
	_meter_stage = 0
	_local_power = 0.0
	_local_loft = 0.0 if course.putting else _max_loft()
	loft = _local_loft
	_impact_local = -1.0
	_swing_anim = 0.0
	if avatars.has(me):
		var mine: Golfer = avatars[me]
		if regroups.has(me):
			mine.teleport(regroups[me])
		mine.locked = false
		if who == me:
			_local_stick = Rules.usable_stick(inventory.get(me, {}).get("sticks", []), _local_stick)
			_local_aim = yaw
			_striker_lefty = _needs_lefty(ball_pos, yaw)
			mine.take_stance(ball_pos, yaw, course.ground_y(ball_pos), _striker_lefty)
			_cam_yaw = yaw
	# the hole card already says whose go the first one is
	if who != me and not hole_card.visible:
		_say("%s's shot" % _name(who))
	if me != ball_peer:
		_maybe_tip("striker" if who == me else "golfer")


@rpc("authority", "call_local", "reliable")
func _pinged(pos: Vector3) -> void:
	if _ping == null:
		_ping = PingScene.instantiate()
		world.add_child(_ping)
	var from := ball.global_position
	_ping.show_at(pos, Vector2(pos.x - from.x, pos.z - from.z).length(), Tuning.PING_TIME)
	Sfx.play_at("ding", pos, world, 1.6)
	if me != ball_peer:
		_say("The ball pinged a spot!")


@rpc("authority", "call_local", "reliable")
func _downswing_started(impact_in: float) -> void:
	phase = Phase.DOWNSWING
	if me == striker and _swing_anim > 0.0:
		return    # already swinging on this screen
	if avatars.has(striker):
		_whoosh(avatars[striker].global_position)
	_impact_local = _t + impact_in


## The whoosh peaks a moment before the club meets the ball.
func _whoosh(at: Vector3) -> void:
	Sfx.play_at("swing", at + Vector3.UP, world, 1.0, 0.0, maxf(0.0, Tuning.SWING_SOUND_PEAK - Tuning.DOWNSWING_TIME + 0.02))


@rpc("authority", "call_local", "reliable")
func _shoved(attacker: int, victim: int, push: Vector3, new_aim: float, stagger: float) -> void:
	if avatars.has(attacker):
		avatars[attacker].play_shove()
	if victim == me and avatars.has(me):
		avatars[me].knock(push)
		if not is_nan(new_aim):
			_local_aim = new_aim
			_meter_stage = 0
			_local_power = 0.0
			_stagger_local_until = _t + stagger


@rpc("authority", "call_local", "reliable")
func _round_over(i: int, text: String, new_scores: Dictionary, holed: bool, new_round_pts: Dictionary) -> void:
	phase = Phase.ROUND_OVER
	scores = new_scores
	round_pts = new_round_pts
	overlay_text.text = "%s: %s\n\n%s\n\n%s" % [_hole_text(i).to_upper(), course.hole_name.to_upper(), text, _score_lines()]
	_overlay_token += 1
	if not holed:
		overlay.visible = true
		return
	# let the ball drop and the points land first
	var token := _overlay_token
	await get_tree().create_timer(Tuning.SINK_BEAT).timeout
	if token == _overlay_token and phase == Phase.ROUND_OVER:
		overlay.visible = true


## The ball's in. Confetti out of the cup, the flag jumps, and everyone's
## points fly from the cup to their name in the corner. A hole in one gets
## a lot more of everything.
@rpc("authority", "call_local", "reliable")
func _sink_beat(sinker: int, ball_p: int, pts: Dictionary, ace: bool) -> void:
	_hitstop_until = maxf(_hitstop_until, _t + (Tuning.SINK_HOLD_ACE if ace else Tuning.SINK_HOLD))
	_punch = 0.25 if ace else 0.12
	var c: Color = COLORS[int(players.get(sinker, {}).get("color", 0)) % COLORS.size()]
	_confetti(course.cup, c, ace)
	_flag_hop(ace)
	if ace:
		_say("HOLE IN ONE!")
	_scores_hold_until = _t + Tuning.POINTS_FLY_TIME + 0.15
	_cup_cam_until = _t + Tuning.SINK_BEAT + 1.0
	# the corner will be sorted by the new totals by the time they land
	var ids := _card_order()
	var k := 0
	for p in [sinker, ball_p]:
		if int(pts.get(p, 0)) > 0:
			_fly_points(p, int(pts[p]), k * 0.18, ids.find(p))
			k += 1


func _confetti(at: Vector3, sinker_color: Color, ace: bool) -> void:
	var bits := CPUParticles3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(0.14, 0.09)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	quad.material = mat
	bits.mesh = quad
	bits.amount = 120 if ace else 40
	bits.one_shot = true
	bits.explosiveness = 0.92
	bits.lifetime = 2.4
	bits.direction = Vector3.UP
	bits.spread = 35.0
	bits.initial_velocity_min = 6.0 if ace else 4.5
	bits.initial_velocity_max = 10.0 if ace else 7.5
	bits.gravity = Vector3(0, -6.0, 0)
	bits.damping_min = 1.5
	bits.damping_max = 3.0
	bits.angle_min = -180.0
	bits.angle_max = 180.0
	bits.angular_velocity_min = -400.0
	bits.angular_velocity_max = 400.0
	var ramp := Gradient.new()
	ramp.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	ramp.offsets = PackedFloat32Array([0.0, 0.25, 0.5, 0.75])
	ramp.colors = PackedColorArray([Color("#FF3FA4"), Color("#FFD60A"), Color("#3FA9F5"), sinker_color])
	bits.color_initial_ramp = ramp
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.8, 1.0])
	fade.colors = PackedColorArray([Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)])
	bits.color_ramp = fade
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	world.add_child(bits)
	bits.global_position = at + Vector3.UP * 0.1
	bits.emitting = true
	bits.finished.connect(bits.queue_free)


## The flag jumps out of the cup a bit and lands with a squash.
func _flag_hop(ace: bool) -> void:
	var flag := course.get_node_or_null("Flag") as Node3D
	if flag == null:
		return
	var y := flag.position.y
	var up := 0.6 if ace else 0.4
	var t := create_tween()
	t.tween_property(flag, "position:y", y + up, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(flag, "position:y", y, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_property(flag, "scale", Vector3(1.12, 0.85, 1.12), 0.06)
	t.tween_property(flag, "scale", Vector3.ONE, 0.3).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


## A "+N" from the cup to that player's line in the corner.
func _fly_points(p: int, amount: int, delay: float, row: int) -> void:
	var c: Color = COLORS[int(players.get(p, {}).get("color", 0)) % COLORS.size()]
	var tag := Label.new()
	tag.text = "+%d" % amount
	tag.theme_type_variation = &"DisplayLabel"
	tag.add_theme_font_size_override("font_size", 40)
	tag.add_theme_color_override("font_color", c.lightened(0.25))
	tag.add_theme_color_override("font_outline_color", Color(0.1, 0.08, 0.06))
	tag.add_theme_constant_override("outline_size", 10)
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag.modulate.a = 0.0
	$HUD.add_child(tag)
	var start := _screen_point(course.cup + Vector3.UP * 1.2) - tag.get_minimum_size() * 0.5
	tag.position = start
	var end := _scorecard.total_spot(row) - tag.get_minimum_size() * 0.3
	var t := create_tween()
	t.tween_interval(delay)
	t.tween_property(tag, "modulate:a", 1.0, 0.08)
	t.parallel().tween_property(tag, "position:y", start.y - 50.0, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(tag, "position", end, Tuning.POINTS_FLY_TIME - 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.parallel().tween_property(tag, "scale", Vector2.ONE * 0.6, Tuning.POINTS_FLY_TIME - 0.25)
	t.tween_callback(_scorecard.pop_total.bind(row))
	t.tween_property(tag, "modulate:a", 0.0, 0.1)
	t.tween_callback(tag.queue_free)


## Where a point in the world shows up on this player's screen.
func _screen_point(at: Vector3) -> Vector2:
	var container: Control = $ViewportContainer
	var vp: SubViewport = $ViewportContainer/SubViewport
	var k := container.size / Vector2(vp.size)
	return container.global_position + camera.unproject_position(at) * k


@rpc("authority", "call_local", "reliable")
func _celebrate(peer: int) -> void:
	if avatars.has(peer):
		avatars[peer].react("cheer", 3.0)


@rpc("authority", "call_local", "reliable")
func _match_over(final_scores: Dictionary, _awards: PackedStringArray) -> void:
	phase = Phase.MATCH_OVER
	scores = final_scores
	_overlay_token += 1
	overlay.visible = false
	var ids := scores.keys()
	ids.sort_custom(func(a, b): return scores[a] > scores[b] or (scores[a] == scores[b] and a < b))
	var winners := ids.filter(func(p): return scores[p] == scores[ids[0]])
	var names := PackedStringArray()
	for p in winners:
		names.append(_name(p))
	var rows := []
	for k in ids.size():
		var p: int = ids[k]
		var info: Dictionary = players.get(p, {})
		rows.append({"name": _name(p), "score": int(scores[p]),
			"color": COLORS[int(info.get("color", k)) % COLORS.size()],
			"character": int(info.get("character", 0)), "hat": int(info.get("hat", 0))})
	var screen := MatchOver.new()
	screen.name = "MatchOver"
	$HUD.add_child(screen)
	screen.show_result("%s WIN%s" % [" & ".join(names), "" if winners.size() > 1 else "S"], rows)
	if not ids.is_empty() and avatars.has(ids[0]):
		avatars[ids[0]].react("cheer", MATCH_OVER_PAUSE)


@rpc("authority", "call_local", "reliable")
func _say_rpc(text: String) -> void:
	_say(text)


func _say_all(text: String) -> void:
	_say_rpc.rpc(text)


func _snapshot() -> Array:
	var q := ball.global_transform.basis.get_rotation_quaternion()
	return [ball.global_position, ball.linear_velocity if not ball.freeze else Vector3.ZERO, q,
		ball.pose, ball.at_rest, ball.grabbing, ball.squash, ball.sinking, aim_yaw,
		phase, striker, strokes, power, turn_left, dignity, ball.air_stamina, ball.zone, _t, stick, ball.lean]


@rpc("authority", "call_remote", "unreliable_ordered")
func _snap(d: Array) -> void:
	var off: float = d[17] - _t
	if not _has_time or absf(off - _time_offset) > 1.0:
		_time_offset = off
		_has_time = true
	else:
		_time_offset = lerpf(_time_offset, off, 0.05)
	ball.apply_snapshot(d[0], d[1], d[2], d[3], d[4], d[5], d[6], d[7], d[8])
	aim_yaw = d[8]
	# The shop is only ever entered through _shop_opened. A late snapshot
	# mustn't flip a round that's already started back into the shop.
	var incoming: int = d[9]
	var entering_shop := incoming == Phase.SHOP and phase != Phase.SHOP
	if not entering_shop and (phase not in [Phase.ROUND_OVER, Phase.MATCH_OVER] or incoming in [Phase.ROUND_OVER, Phase.MATCH_OVER]):
		phase = incoming
	striker = d[10]
	strokes = d[11]
	power = d[12]
	turn_left = d[13]
	dignity = d[14]
	ball_air = float(d[15]) / Tuning.AIR_STAMINA
	ball_zone = d[16]
	stick = d[18]
	ball.lean = d[19]


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _avatar_state(pos: Vector3, yaw: float, swing: float, shoving: bool) -> void:
	var s := multiplayer.get_remote_sender_id()
	if s != me and avatars.has(s):
		avatars[s].apply_state(pos, yaw, swing, shoving)


func _on_peer_left(id: int) -> void:
	if avatars.has(id):
		avatars[id].queue_free()
		avatars.erase(id)
	var had_name := _name(id)
	players.erase(id)
	scores.erase(id)
	golfers.erase(id)
	_say("%s left" % had_name)
	if not is_host:
		return
	if phase in [Phase.WAITING, Phase.ROUND_OVER, Phase.MATCH_OVER]:
		return
	if id == ball_peer or golfers.is_empty():
		_say_all("The round ends: someone important left.")
		_end_round(false)
	elif id == striker and phase in [Phase.AIM, Phase.CHARGE]:
		_start_turn()

#endregion

#region Local player

func _physics_process(delta: float) -> void:
	_t += delta
	course.update_props(host_time())
	if is_host:
		_host_tick(delta)
	# the match can end and the network close in the middle of a tick
	if multiplayer.multiplayer_peer == null:
		return
	_local_tick(delta)


func local_swing(yaw: float, pwr: float, accuracy: float = 0.0) -> void:
	_last_power = pwr
	_my_swings += 1
	_role_shots["striker"] = int(_role_shots.get("striker", 0)) + 1
	_top_deg = lerpf(Golfer.ADDRESS_DEG, Golfer.TOP_DEG, maxf(pwr, 0.25))
	if _local_stick == Tuning.STICK_CANNON and avatars.has(me):
		avatars[me].knock(Vector3(sin(yaw), 0, cos(yaw)) * Tuning.CANNON_RECOIL)
	_meter_stage = 0
	_swing_anim = 0.001
	# the club comes down right away here; the host's word only confirms it
	_impact_local = _t + Tuning.DOWNSWING_TIME
	if avatars.has(me):
		_whoosh(avatars[me].global_position)
	_swing.rpc_id(1, yaw, pwr, _local_stick, accuracy, _local_loft, _local_cue)
	_local_cue = -1



func _cycle_stick(step: int) -> void:
	if not Tuning.STICKS_FOR_SALE:
		_cycle_cue(step)
		return
	var owned: Array = inventory.get(me, {}).get("sticks", [Tuning.STICK_WOOD]).duplicate()
	owned.sort()
	var at := owned.find(_local_stick)
	_local_stick = owned[wrapi(at + step, 0, owned.size())]


## Steps through the cue abilities you've got left this hole, and none.
func _cycle_cue(step: int) -> void:
	var left := [-1]
	var mine: Dictionary = cue_uses.get(me, {})
	for c in Tuning.CUE_ABILITIES.size():
		if int(mine.get(c, 0)) > 0:
			left.append(c)
	var at := maxi(0, left.find(_local_cue))
	_local_cue = left[wrapi(at + step, 0, left.size())]
	_hold_item.rpc(_local_cue)


## Whatever the shooter picked goes in their hands for everyone to see, so
## the ball gets a warning.
@rpc("any_peer", "call_local", "reliable")
func _hold_item(cue: int) -> void:
	var who := _sender()
	if who != striker or not avatars.has(who):
		return
	avatars[who].held = clampi(cue, -1, Tuning.CUE_ABILITIES.size() - 1)


func local_buy(kind: String, idx: int) -> void:
	_buy.rpc_id(1, kind, idx)


func local_ready() -> void:
	ready_button.disabled = true
	ready_button.text = "waiting for the others"
	_ready_up.rpc_id(1)


func local_ability(idx: int) -> void:
	if me == ball_peer:
		_ball_ability.rpc_id(1, idx)


func local_ping() -> void:
	if me == ball_peer:
		_ball_ping.rpc_id(1, _ping_point)


func local_pose(i: int) -> void:
	if me == ball_peer:
		_ball_pose.rpc_id(1, wrapi(i, 0, Tuning.POSES.size()))


func local_grab(held: bool) -> void:
	if me == ball_peer and held != _grab_held:
		_grab_held = held
		_ball_grab.rpc_id(1, held)


func local_shove() -> void:
	if me == ball_peer or _t < _shove_ready_at:
		return
	_shove_ready_at = _t + Tuning.SHOVE_COOLDOWN
	if avatars.has(me):
		avatars[me].play_shove()
	_request_shove.rpc_id(1)


## After the pause menu closes, ignore the click until it's let go.
func swallow_click() -> void:
	_swallow_primary = true
	if use_mouse:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _local_tick(delta: float) -> void:
	var mine: Golfer = avatars.get(me)
	var move := Vector2.ZERO
	var look := Vector2.ZERO
	if local_input:
		if _swallow_primary and not Input.is_action_pressed(controls + "primary"):
			_swallow_primary = false
		# lets gamepad players ready up in the shop
		if not use_mouse and phase == Phase.SHOP and _primary_just() and not ready_button.disabled:
			local_ready()
		move = Input.get_vector(controls + "move_left", controls + "move_right", controls + "move_up", controls + "move_down")
		look = _mouse_delta
		_mouse_delta = Vector2.ZERO
		look += Input.get_vector(controls + "look_left", controls + "look_right", controls + "look_up", controls + "look_down") * 600.0 * delta
		look *= Settings.sensitivity
	# fell off the world, put them back near the ball
	if mine != null and me != ball_peer and mine.global_position.y < course.fall_y - 8.0:
		mine.teleport(_spot_near(ball.global_position, 0, 1, 4.0))
	# or off the roof, nowhere near the ball and no way back up
	elif mine != null and me != ball_peer and me != striker and mine.global_position.y < ball.global_position.y - 5.0:
		_below_for += delta
		if _below_for > 2.0:
			_below_for = 0.0
			mine.teleport(_spot_near(ball.global_position, 0, 1, 4.0))
	else:
		_below_for = 0.0
	if me == ball_peer:
		_tick_as_ball(move, look)
	elif mine != null:
		if me == striker and phase in [Phase.AIM, Phase.CHARGE]:
			_tick_as_striker(delta, move, look, mine)
		else:
			_tick_as_golfer(delta, move, look, mine)
		_send_timer -= delta
		if _send_timer <= 0.0:
			_send_timer = 1.0 / 20.0
			_avatar_state.rpc(mine.global_position, mine.rotation.y, mine.visual_swing(), mine.is_shoving())


func _tick_as_ball(move: Vector2, look: Vector2) -> void:
	# looking round is for picking a ping spot. In the air the camera stays
	# behind the shot unless free look is on in the pause menu.
	if Settings.free_ball_cam or phase != Phase.FLIGHT or ball.at_rest:
		_cam_yaw -= look.x * 0.004
		_cam_pitch = clampf(_cam_pitch - look.y * 0.003, -1.3, 0.3)
	if not local_input:
		return
	if Tuning.BALL_POSES and Input.is_action_just_pressed(controls + "prev"):
		local_pose(ball.pose - 1)
	if Tuning.BALL_POSES and Input.is_action_just_pressed(controls + "next"):
		local_pose(ball.pose + 1)
	# whatever direction is held as the club hits is the spin
	if Tuning.BALL_SPIN and _impact_local >= 0.0 and _t <= _impact_local + Tuning.SPIN_LATE and _t - _spin_send_t >= 1.0 / Tuning.SNAPSHOT_HZ:
		_spin_send_t = _t
		_ball_spin.rpc_id(1, Vector2(move.x, -move.y))
	if Input.is_action_just_pressed(controls + "ping"):
		local_ping()
	if _primary_just() and phase == Phase.FLIGHT and jumps_left > 0:
		_ball_jump.rpc_id(1)
	var basis := camera.global_transform.basis
	var fwd := Vector3(-basis.z.x, 0, -basis.z.z).normalized()
	var right := Vector3(basis.x.x, 0, basis.x.z).normalized()
	var dir := right * move.x + fwd * -move.y
	var crawling := Input.is_action_pressed(controls + "crawl") and phase == Phase.AIM
	if dir.length_squared() > 0.01 and (phase == Phase.FLIGHT or crawling):
		_ball_move.rpc_id(1, dir, crawling)
	for k in Tuning.ABILITIES.size():
		if Input.is_action_just_pressed(controls + "ability_%d" % (k + 1)):
			local_ability(k)


func _tick_as_striker(delta: float, move: Vector2, look: Vector2, mine: Golfer) -> void:
	if _meter_stage == 0:
		if local_input and Input.is_action_just_pressed(controls + "prev"):
			_cycle_stick(-1)
		if local_input and Input.is_action_just_pressed(controls + "next"):
			_cycle_stick(1)
		# the scroll wheel (or W/S) lifts the shot off the ground or keeps it rolling
		var lift := -move.y * Tuning.LOFT_RATE * delta
		if not Tuning.WHEEL_POWER:
			if local_input and Input.is_action_just_pressed(controls + "loft_up"):
				lift += Tuning.LOFT_STEP
			if local_input and Input.is_action_just_pressed(controls + "loft_down"):
				lift -= Tuning.LOFT_STEP
		if not is_zero_approx(lift):
			_local_loft = clampf(_local_loft + lift, 0.0, _max_loft())
			_loft_shown_until = _t + 1.2
	# hold, pull back to set the power (mouse, stick or S/down), let go to
	# swing. Let go with no power and nothing happens.
	if local_input and _t >= _stagger_local_until:
		if _meter_stage == 0 and _primary_just():
			_meter_stage = 1
			# the wheel may have set the power already, then a click is enough
			if not Tuning.WHEEL_POWER:
				_local_power = 0.0
		elif _meter_stage == 1 and not _primary_held():
			if _local_power >= Tuning.WHIFF_POWER:
				local_swing(_local_aim, _local_power)
			else:
				_meter_stage = 0
				_local_power = 0.0
	# while pulling back, up and down is the power and sideways fine tunes the aim
	var fine := Tuning.CHARGE_AIM_SCALE if _meter_stage == 1 else 1.0
	_local_aim -= look.x * deg_to_rad(Tuning.MOUSE_AIM_DEG_PER_PX) * fine
	# keys start slow for small corrections and speed up if you hold them
	_aim_hold = _aim_hold + delta if absf(move.x) > 0.1 else 0.0
	var speed := lerpf(Tuning.AIM_SPEED_SLOW, Tuning.AIM_SPEED_DEG, clampf(_aim_hold / Tuning.AIM_RAMP_TIME, 0.0, 1.0))
	_local_aim -= move.x * deg_to_rad(speed) * delta * fine
	if _meter_stage == 1:
		var pull := look.y * Tuning.PULL_PER_PX + move.y * Tuning.POWER_RATE * delta
		_local_power = clampf(_local_power + pull, 0.0, 1.0)
	# scroll up for more, down for less, then click to swing
	if Tuning.WHEEL_POWER and local_input and _t >= _stagger_local_until:
		var notch := 0.0
		if Input.is_action_just_pressed(controls + "loft_up"):
			notch += Tuning.WHEEL_POWER_STEP
		if Input.is_action_just_pressed(controls + "loft_down"):
			notch -= Tuning.WHEEL_POWER_STEP
		_local_power = clampf(_local_power + notch, 0.0, 1.0)
	var winding := _meter_stage > 0 or _local_power > 0.0
	_striker_lefty = _needs_lefty(ball.global_position, _local_aim)
	var spot := Golfer.stance_spot(ball.global_position, _local_aim, _striker_lefty)
	mine.take_stance(ball.global_position, _local_aim, course.ground_y(spot), _striker_lefty)
	mine.set_swing(lerpf(Golfer.ADDRESS_DEG, Golfer.TOP_DEG, _local_power) if winding else Golfer.ADDRESS_DEG)
	_striker_update.rpc_id(1, _local_aim, _local_power, winding, _local_stick, _local_loft)


func _tick_as_golfer(delta: float, move: Vector2, look: Vector2, mine: Golfer) -> void:
	_cam_yaw -= look.x * 0.004
	_cam_pitch = clampf(_cam_pitch - look.y * 0.003, -1.2, 0.5)
	mine.cam_yaw = _cam_yaw
	# The striker's downswing is timed to meet the ball at the moment of
	# impact, speeding up on the way down, then follows through.
	# (it starts here on release, before the host has heard about it)
	if me == striker and (phase in [Phase.DOWNSWING, Phase.IMPACT, Phase.FLIGHT, Phase.HOLED]
			or (_swing_anim > 0.0 and phase in [Phase.AIM, Phase.CHARGE])):
		_swing_anim += delta
		if _t < _hitstop_until:
			pass    # frozen at the moment of contact
		elif phase == Phase.FLIGHT or phase == Phase.HOLED:
			mine.set_swing(move_toward(mine.swing_deg(), Golfer.FINISH_DEG, 1100.0 * delta))
		elif _impact_local >= 0.0:
			var k := clampf(1.0 - (_impact_local - _t) / Tuning.DOWNSWING_TIME, 0.0, 1.0)
			mine.set_swing(lerpf(_top_deg, Golfer.ADDRESS_DEG, k * k))
		mine.move_input = Vector2.ZERO
		if phase == Phase.FLIGHT and _swing_anim > 0.9:
			mine.locked = false
	else:
		mine.set_swing(Golfer.ADDRESS_DEG)
		mine.locked = false
		mine.move_input = move
		mine.sprinting = local_input and Input.is_action_pressed(controls + "sprint")
		if local_input and Input.is_action_just_pressed(controls + "shove"):
			local_shove()


func _primary_just() -> bool:
	return not _swallow_primary and Input.is_action_just_pressed(controls + "primary")


func _primary_held() -> bool:
	return not _swallow_primary and Input.is_action_pressed(controls + "primary")


# Mouse movement is read before the UI sees it. Holding a button down gives the
# screen's viewport container the mouse, and it would keep every pull-back.
func _input(event: InputEvent) -> void:
	if not local_input or phase == Phase.SHOP or not use_mouse:
		return
	# a browser can refuse to lock the mouse, so there it works loose too
	if event is InputEventMouseMotion and (OS.has_feature("web") or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED):
		# real pixels, so the feel doesn't change with the window size
		_mouse_delta += event.screen_relative


func _unhandled_input(event: InputEvent) -> void:
	if not local_input or phase == Phase.SHOP:
		return
	if event is InputEventMouse and not use_mouse:
		return
	var web := OS.has_feature("web")
	if event is InputEventMouseButton and event.pressed:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			_swallow_primary = not web
		elif me == ball_peer and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			local_pose(ball.pose - 1)
		elif me == ball_peer and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			local_pose(ball.pose + 1)
	elif event.is_action_pressed(controls + "release_mouse"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		pause_requested.emit()

#endregion

#region View

func _load_hole(idx: int) -> void:
	if course != null:
		world.remove_child(course)
		course.free()
	course = HOLES[posmod(idx, HOLES.size())].instantiate()
	# Pose the moving props before the hole goes in the tree. If they jump into
	# place on their first frame they carry anyone standing nearby with them.
	course.update_props(host_time())
	world.add_child(course)
	world.move_child(course, 0)


func _spot_near(center: Vector3, k: int, n: int, radius: float) -> Vector3:
	var spot := Rules.ring_spot(center, k, n, radius)
	var b := course.bounds.grow(-2.0)
	spot.x = clampf(spot.x, b.position.x, b.end.x)
	spot.z = clampf(spot.z, b.position.y, b.end.y)
	if course.zone_at(spot) == "ob" or absf(course.ground_y(spot) - course.ground_y(center)) > 3.0:
		spot = center + Vector3(1.5, 0, 1.5).rotated(Vector3.UP, k * 1.3)
	spot.y = course.ground_y(spot) + 0.1
	return spot


func _set_night(on: bool) -> void:
	camera.environment = Art.environment(NIGHT if on else DAY)
	sun.light_energy = 0.12 if on else 1.25
	sun.light_color = Color(0.6, 0.7, 1.0) if on else Color(1, 0.95, 0.86)
	ball.set_glow(on)
	for p in avatars:
		avatars[p].set_glow(on)


func host_time() -> float:
	return _t if is_host else _t + _time_offset


func _process(delta: float) -> void:
	_update_camera(delta)
	_update_preview()
	_update_hud(delta)
	# hear things from where you are (your golfer or the ball), not the camera
	var ear := ball.global_position
	if me != ball_peer and avatars.has(me):
		ear = avatars[me].global_position + Vector3.UP * 3.0
	listener.global_transform = Transform3D(camera.global_transform.basis, ear)


func _update_scream() -> void:
	var scream: AudioStreamPlayer3D = ball.get_node("Scream")
	var v: Vector3 = ball.linear_velocity if is_host else ball.snapshot_velocity()
	var flying := phase == Phase.FLIGHT and not ball.at_rest and not ball.grabbing and v.length() > 7.0
	if flying:
		scream.pitch_scale = clampf(0.75 + v.length() / 45.0, 0.75, 2.0)
		scream.volume_db = linear_to_db(clampf(v.length() / 30.0, 0.2, 1.0))
		if not scream.playing:
			scream.play()
	elif scream.playing:
		scream.stop()


## The dotted shot path (striker and ball only) and the power meter.
func _update_preview() -> void:
	var swinging := phase in [Phase.AIM, Phase.CHARGE, Phase.DOWNSWING, Phase.IMPACT]
	meter.visible = me == striker and swinging and avatars.has(me)
	if meter.visible:
		if phase in [Phase.AIM, Phase.CHARGE]:
			meter.power = _local_power
		meter.stage = _meter_stage
		meter.wheel = Tuning.WHEEL_POWER
		meter.last_power = _last_power
		meter.show_help = _my_swings < Tuning.METER_HELP_SWINGS
		var flat := course.zone_at(ball.global_position) == "green"
		meter.shape = 0.0 if flat else minf((_local_loft if me == striker else loft) * 4.0, 1.0)
	if not (phase in [Phase.AIM, Phase.CHARGE] and (me == striker or me == ball_peer) and ball.at_rest):
		preview.hide_path()
		return
	var yaw := aim_yaw
	var stk := stick
	var charging := phase == Phase.CHARGE
	var pwr := power
	var lft := loft
	if me == striker:
		yaw = _local_aim
		stk = _local_stick
		charging = _meter_stage > 0 or _local_power > 0.0
		lft = _local_loft
		pwr = _local_power
	# only while the club is going back (or just after the angle changed), so
	# it isn't in the way while aiming
	var peek := me == striker and _t < _loft_shown_until
	if peek and not charging:
		pwr = 0.6
	if not (charging or peek) or pwr < Tuning.WHIFF_POWER:
		preview.hide_path()
		return
	var bp := ball.global_position
	var zone := course.zone_at(bp)
	var v := Rules.launch_velocity(stk, pwr, false, yaw, 0.0, zone == "green", lft) * (1.0 if zone == "green" else course.shot_boost)
	var pose: Dictionary = Tuning.POSES[ball.pose]
	var damp: float = float(Tuning.ZONE_DAMP.get(zone, 2.0)) * float(pose["roll_mult"]) * ball.damp_scale
	preview.show_path(_simulate_shot(bp, v, damp, float(pose["air_damp"]), v.y >= 0.5), 1.0 if charging else 0.0)


func _simulate_shot(start: Vector3, v0: Vector3, ground_damp: float, air_damp: float, lofted: bool) -> PackedVector3Array:
	var skip: Array[RID] = [ball.get_rid()]
	return Rules.simulate_shot(ball.get_world_3d().direct_space_state, start, v0, ground_damp, air_damp, lofted,
		wind, ball.gravity_scale, ball.collision_mask, skip, course.fall_y)


func _update_camera(delta: float) -> void:
	var bp := ball.visual_position()
	var yaw := _local_aim if me == striker and phase in [Phase.AIM, Phase.CHARGE] else aim_yaw
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	aim_arrow.visible = phase in [Phase.AIM, Phase.CHARGE]
	# it tips up to show the loft
	var lift := 0.0
	if course.zone_at(bp) != "green":
		var stk := _local_stick if me == striker else stick
		lift = deg_to_rad(float(Tuning.STICKS[stk]["angle"])) * (_local_loft if me == striker else loft)
	# and stretches out and warms up as the club goes back
	var pull := _local_power if me == striker else (power if phase == Phase.CHARGE else 0.0)
	var stretch := lerpf(0.55, 1.0, pull)
	aim_arrow.global_position = Vector3(bp.x, bp.y - Tuning.BALL_RADIUS + 0.06, bp.z) + (fwd * cos(lift) + Vector3.UP * sin(lift)) * (0.6 + 3.0 * stretch)
	aim_arrow.rotation = Vector3(lift, yaw, 0)
	aim_arrow.scale = Vector3(1.0, 1.0, stretch)
	(aim_arrow.material_override as StandardMaterial3D).albedo_color = Color.WHITE.lerp(Color(1.0, 0.6, 0.15), clampf((pull - 0.5) * 2.0, 0.0, 1.0))
	var target: Vector3
	var look: Vector3
	var pivot := bp + Vector3.UP * 1.5     # what the camera mustn't lose sight of
	var k := 1.0 - exp(-6.0 * delta)
	# closer in as a slow ball gets near the cup, so the last roll reads
	var near := _cup_closeness(bp)
	if phase in [Phase.ROUND_OVER, Phase.MATCH_OVER, Phase.HOLED]:
		target = bp + Vector3(5, 4, 5)
		look = bp
		if _t < _cup_cam_until:
			# up and over the cup from wherever the camera already was, so
			# the drop and the confetti are in the middle of the screen
			var from := camera.global_position - course.cup
			from.y = 0.0
			from = from.normalized() if from.length() > 0.5 else Vector3.BACK
			target = course.cup + from * 4.0 + Vector3.UP * 7.0
			look = course.cup + Vector3.UP * 0.8
	elif me == ball_peer:
		if phase == Phase.FLIGHT and not ball.at_rest:
			var v := ball.snapshot_velocity() if not is_host else ball.linear_velocity
			var flat := Vector3(v.x, 0, v.z)
			if flat.length() > 1.0:
				_chase_dir = flat.normalized()
			var back := lerpf(7.0, 4.5, near)
			if Settings.free_ball_cam:
				var orbit := _chase_dir.rotated(Vector3.UP, _cam_yaw - aim_yaw)
				target = bp - orbit * back + Vector3.UP * 3.0
			else:
				# fixed behind the shot, the way it was hit, so W is always
				# "on down the hole" however the ball bounces
				target = bp - fwd * back + Vector3.UP * lerpf(3.4, 2.6, near)
			look = bp
		else:
			# high up behind the ball so it can see the flag over things. Tilting
			# the camera up looks further down the hole, and that's where a ping goes.
			var dir := fwd.rotated(Vector3.UP, _cam_yaw - aim_yaw)
			var reach := lerpf(Tuning.PING_NEAR, Tuning.PING_FAR, inverse_lerp(-1.3, 0.3, _cam_pitch))
			target = bp - dir * 9.0 + Vector3.UP * (11.0 + _cam_pitch * 4.0)
			look = bp + dir * reach
			look.y = course.ground_y(look)
			_ping_point = look
	elif me == striker and phase in [Phase.AIM, Phase.CHARGE, Phase.DOWNSWING, Phase.IMPACT]:
		# behind the ball and low, with the golfer side-on on the left. Low
		# enough that the striker can't see much down the hole.
		var right := Vector3(cos(yaw), 0, -sin(yaw)) * (-1.0 if _striker_lefty else 1.0)
		target = bp - fwd * 8.0 - right * 1.0 + Vector3.UP * 3.2
		look = bp + fwd * 30.0 + Vector3.UP * 1.0
		k = 1.0 if phase in [Phase.AIM, Phase.CHARGE] else 1.0 - exp(-4.0 * delta)
	elif phase == Phase.FLIGHT and not ball.at_rest:
		# everyone watches the shot fly
		var v := ball.snapshot_velocity() if not is_host else ball.linear_velocity
		var flat := Vector3(v.x, 0, v.z)
		if flat.length() > 1.0:
			_chase_dir = flat.normalized()
		target = bp - _chase_dir * lerpf(10.0, 5.5, near) + Vector3.UP * lerpf(4.5, 3.0, near)
		look = bp.lerp(course.cup, near * 0.35)
		k = 1.0 - exp(-5.0 * delta)
	elif avatars.has(me):
		var ap: Vector3 = avatars[me].global_position + Vector3.UP * 3.0
		pivot = ap
		var dir := Vector3(0, 0, 1).rotated(Vector3.RIGHT, _cam_pitch).rotated(Vector3.UP, _cam_yaw)
		target = ap + dir * 9.0
		look = ap + Vector3.UP * 0.3
		k = 1.0 - exp(-14.0 * delta)
	else:
		target = bp + Vector3(6, 5, 6)
		look = bp
	target.y = maxf(target.y, course.ground_y(target) + 1.0)
	target = _camera_clear(pivot, target)
	# a hit holds the camera for a beat, then lets it catch up
	if _t >= _hitstop_until:
		_cam_base = _cam_base.lerp(target, k)
		camera.global_position = _cam_base
		var d := look - camera.global_position
		if d.length() > 0.05:
			camera.look_at(look, Vector3.UP if absf(d.normalized().y) < 0.99 else Vector3.FORWARD)
	_camera_knocks(delta)

## 0 normally, up to 1 as a slowing ball rolls up to the cup.
func _cup_closeness(bp: Vector3) -> float:
	if phase != Phase.FLIGHT or ball.at_rest or course == null:
		return 0.0
	var v := ball.linear_velocity if is_host else ball.snapshot_velocity()
	var d := Vector2(bp.x - course.cup.x, bp.z - course.cup.z).length()
	var slow := 1.0 - clampf((v.length() - 6.0) / 6.0, 0.0, 1.0)
	return clampf(1.0 - (d - 1.5) / 5.0, 0.0, 1.0) * slow


## The jolt of a hit and the rush of speed, laid on top of wherever the
## camera wants to be. Every screen has its own camera, so split screen is fine.
func _camera_knocks(delta: float) -> void:
	_punch *= exp(-14.0 * delta)
	_shake *= exp(-14.0 * delta)
	_fov_kick *= exp(-6.0 * delta)
	var b := camera.global_transform.basis
	var jolt := b.z * _punch
	if _shake > 0.005:
		jolt += (b.x * randf_range(-1.0, 1.0) + b.y * randf_range(-1.0, 1.0)) * _shake
	camera.global_position = _cam_base + jolt
	var v := ball.linear_velocity if is_host else ball.snapshot_velocity()
	var fast := 0.0
	if phase == Phase.FLIGHT and not ball.at_rest and not ball.grabbing:
		fast = clampf((v.length() - Tuning.FOV_SPEED_FROM) / Tuning.FOV_SPEED_RANGE, 0.0, 1.0)
	var widen := (Tuning.FOV_SPEED_BALL if me == ball_peer else Tuning.FOV_SPEED) * fast
	_fov_speed = lerpf(_fov_speed, widen, 1.0 - exp(-4.0 * delta))
	camera.fov = _base_fov + _fov_speed + _fov_kick
	var lines := 0.0
	if phase == Phase.FLIGHT and not ball.at_rest and not ball.grabbing:
		lines = clampf((v.length() - Tuning.SPEED_LINES_FROM) / (Tuning.SPEED_LINES_FULL - Tuning.SPEED_LINES_FROM), 0.0, 1.0)
	_speed_lines.strength = lerpf(_speed_lines.strength, lines, 1.0 - exp(-8.0 * delta))


## True when the usual (right-handed) spot beside the ball is inside a wall
## and the other side is clear.
func _needs_lefty(ball_pos: Vector3, yaw: float) -> bool:
	return _stance_blocked(Golfer.stance_spot(ball_pos, yaw, false), ball_pos.y) \
		and not _stance_blocked(Golfer.stance_spot(ball_pos, yaw, true), ball_pos.y)


func _stance_blocked(spot: Vector3, ball_y: float) -> bool:
	if _stance_probe == null:
		_stance_probe = PhysicsShapeQueryParameters3D.new()
		var c := CapsuleShape3D.new()
		c.radius = 0.7
		c.height = 2.6
		_stance_probe.shape = c
		_stance_probe.collision_mask = 1
	var ground := course.ground_y(Vector3(spot.x, ball_y, spot.z))
	_stance_probe.transform = Transform3D(Basis.IDENTITY, Vector3(spot.x, maxf(ground, ball_y - Tuning.BALL_RADIUS) + 1.65, spot.z))
	_stance_probe.exclude = [ball.get_rid()]
	return not ball.get_world_3d().direct_space_state.intersect_shape(_stance_probe, 1).is_empty()


## Pulls the camera in front of any wall or bank between it and what it's
## watching, so it never ends up inside the scenery.
func _camera_clear(from: Vector3, to: Vector3) -> Vector3:
	var space := ball.get_world_3d().direct_space_state
	if _cam_probe == null:
		_cam_probe = PhysicsShapeQueryParameters3D.new()
		var s := SphereShape3D.new()
		s.radius = 0.35
		_cam_probe.shape = s
		_cam_probe.collision_mask = 1
	_cam_probe.transform = Transform3D(Basis.IDENTITY, from)
	_cam_probe.motion = to - from
	_cam_probe.exclude = [ball.get_rid()]
	var frac := space.cast_motion(_cam_probe)
	return from + (to - from) * frac[0]

#endregion

#region HUD

func _refresh_shop() -> void:
	for c in shop_items.get_children():
		c.queue_free()
	var pts := int(scores.get(me, 0))
	var mine: Dictionary = inventory.get(me, {"sticks": [Tuning.STICK_WOOD], "abilities": [], "cues": [], "jumps": 0})
	var as_ball := me == shop_ball
	var bought := int(mine.get("bought", 0))
	shop_points.text = "%d pts" % pts
	var sub: Label = shop.get_node("VBox/Intro/Subtitle")
	if not Tuning.SHOP_OPEN:
		sub.text = "Shop's shut. Hit the button to play on."
		return
	var limit := "Two things max." if Tuning.SHOP_BUYS == 2 else "%d things max." % Tuning.SHOP_BUYS
	if as_ball:
		sub.text = "You're the ball next. Anything you buy comes off your score. " + limit
	else:
		sub.text = "You're swinging next. Anything you buy comes off your score. " + limit
	var kind := "ability" if as_ball else "cue"
	var table: Array = SHOP_TABLES[kind]
	var owned: Array = mine.get(SHOP_KEYS[kind], [])
	for i in table.size():
		var item: ShopItem = ShopItemScene.instantiate()
		shop_items.add_child(item)
		item.set_side(as_ball)
		item.show_item(table[i], owned.has(i), pts, "%d" % (i + 1) if as_ball else "")
		item.buy_pressed.connect(local_buy.bind(kind, i))
	if as_ball:
		var jumps := int(mine.get("jumps", 0))
		var jump_item: ShopItem = ShopItemScene.instantiate()
		shop_items.add_child(jump_item)
		jump_item.set_side(true)
		var info: Dictionary = Tuning.EXTRA_JUMP.duplicate()
		jump_item.show_item(info, jumps >= Tuning.EXTRA_JUMPS_MAX, pts, "")
		jump_item.buy_pressed.connect(local_buy.bind("jump", 0))
	if bought >= Tuning.SHOP_BUYS:
		for c in shop_items.get_children():
			if c is ShopItem:
				c.sold_out()


## The shooter's cue abilities for this hole, with the picked one in arrows.
func _cue_line() -> String:
	var mine: Dictionary = cue_uses.get(me, {})
	if mine.is_empty():
		return ""
	var bits := PackedStringArray()
	for c in Tuning.CUE_ABILITIES.size():
		if not mine.has(c):
			continue
		var nm: String = Tuning.CUE_ABILITIES[c]["name"]
		if c == _local_cue:
			bits.append(">> %s <<" % nm.to_upper())
		elif int(mine[c]) > 0:
			bits.append(nm.to_upper())
		else:
			bits.append("%s used" % nm.to_lower())
	return ("RIGHT CLICK" if hint_scheme == "shared" else "Q/E") + " picks:   " + "   ".join(bits)


func _on_ready_button_pressed() -> void:
	local_ready()


func _maybe_tip(role: String) -> void:
	# the tips talk about the mouse and keyboard, so other split screen players skip them
	if not Tuning.ROLE_TIPS or not local_input or not hint_scheme in ["keyboard", "shared"] or not Settings.show_tips or Settings.tips_seen.has(role):
		return
	Settings.tips_seen[role] = true
	var text: String = TIPS[role]
	if hint_scheme == "shared":
		text = text.replace("Q/E picks a stick", "right click picks a stick").replace("Look around", "Look around with the arrows")
	tip.get_node("Text").text = text
	tip.visible = true
	_tip_timer = 9.0


func _say(text: String) -> void:
	message.text = text
	_msg_timer = 2.4


func _name(p: int) -> String:
	if players.has(p):
		return str(players[p].get("name", "Player"))
	return "Player %d" % p


func _score_lines() -> String:
	var ids := scores.keys()
	ids.sort_custom(func(a, b): return scores[a] > scores[b])
	var lines := PackedStringArray()
	for p in ids:
		lines.append("%s   %d" % [_name(p), scores[p]])
	return "\n".join(lines)


func _update_hud(delta: float) -> void:
	_msg_timer = maxf(0.0, _msg_timer - delta)
	message.modulate.a = clampf(_msg_timer / 0.5, 0.0, 1.0)
	_banner_timer = maxf(0.0, _banner_timer - delta)
	# the card goes the moment anyone swings, it mustn't sit over the ball
	if hole_card.visible and _banner_timer <= 0.0 and phase == Phase.AIM and hole_card.modulate.a >= 1.0:
		var fade := create_tween()
		fade.tween_property(hole_card, "modulate:a", 0.0, 0.25)
		fade.tween_callback(func(): hole_card.visible = false)
	if hole_card.visible and phase not in [Phase.AIM, Phase.WAITING]:
		hole_card.visible = false
	# the ball's cup marker waits for the card, and nameplates stay off the bottom of the screen
	camera.set_cull_mask_value(Hole.MARKER_LAYER, me == ball_peer and not hole_card.visible and phase != Phase.SHOP)
	var tall := camera.get_viewport().get_visible_rect().size.y
	for p in avatars:
		var g: Golfer = avatars[p]
		var tag: Node3D = g.get_node("NameLabel")
		var shown: bool = p != me and g.visible
		if shown and not camera.is_position_behind(tag.global_position):
			shown = camera.unproject_position(tag.global_position).y < tall * 0.8
		tag.visible = shown
	if _tip_timer > 0.0:
		_tip_timer -= delta
		tip.modulate.a = clampf(_tip_timer / 0.8, 0.0, 1.0)
		if _tip_timer <= 0.0:
			tip.visible = false
	var shopping := phase == Phase.SHOP
	var ended := phase == Phase.MATCH_OVER
	status.visible = not shopping and not ended and phase != Phase.WAITING and not hole_card.visible
	timer_label.visible = status.visible
	score_rows.visible = false
	_scorecard.visible = not shopping and phase != Phase.WAITING
	# the turn clock sits under the scorecard
	timer_label.offset_top = _scorecard.position.y + _scorecard.size.y + 2.0
	timer_label.offset_bottom = timer_label.offset_top + 54.0
	# shouts sit above the shop card, not under its top edge
	message.offset_top = shop.position.y - 64.0 if shopping else 250.0
	message.offset_bottom = message.offset_top + 55.0
	if shopping:
		shop_timer.text = "next up: " + _hole_text(round_idx + 1)
	else:
		_update_status()
	_update_scores()

	crosshair.visible = me == ball_peer and phase in [Phase.AIM, Phase.CHARGE, Phase.DOWNSWING, Phase.IMPACT]
	$HUD/Info.visible = not shopping and not ended
	var swinging := phase in [Phase.AIM, Phase.CHARGE, Phase.DOWNSWING, Phase.IMPACT]
	line1.text = ""
	bar1.visible = false
	line2.text = ""
	bar2.visible = false
	line3.text = ""
	if me == ball_peer:
		_set_role_tag("you're the ball", ShopItem.BALL_COLOR)
		_set_hints("ball")
		_ball_cards()
	elif me == striker and swinging:
		_set_role_tag("your shot", ShopItem.CUE_COLOR, _t < _stagger_local_until)
		_set_hints("striker")
		_cue_cards()
	else:
		# with two players nobody's around to shove the striker
		var shoving := players.size() > 2
		if shoving:
			_set_role_tag("golfer", GREY)
			line1.text = "Waiting for %s to swing" % _name(striker) if phase in [Phase.AIM, Phase.CHARGE] else ""
			bar1.visible = true
			bar1.value = clampf(1.0 - (_shove_ready_at - _t) / Tuning.SHOVE_COOLDOWN, 0.0, 1.0)
			line2.text = "Shove ready" if _t >= _shove_ready_at else "Shove recharging..."
			line3.text = "Get close to the striker and shove them to ruin their swing."
			_set_hints("golfer")
		else:
			_set_role_tag("%s is steering" % _name(ball_peer) if phase == Phase.FLIGHT else "", GREY)
			_set_hints("")
		_clear_cards(0)
	if hole_card.visible:
		role_label.visible = false
	for l in [line1, line2, line3]:
		l.visible = l.text != ""


func _show_hole_card(i: int, total: int, mod: int, bp: int) -> void:
	var card := hole_card.get_node("VBox")
	card.get_node("Number").text = "%s, par %d" % [_hole_text(i), course.par]
	card.get_node("Name").text = course.hole_name
	var twist := course.blurb
	if mod != Tuning.MOD_NONE:
		twist = "+ %s: %s" % [Tuning.MODIFIERS[mod]["name"], Tuning.MODIFIERS[mod]["blurb"]]
	card.get_node("Twist").text = twist
	card.get_node("Twist").visible = twist != ""
	var who: Label = card.get_node("Who")
	var mine := me == bp
	who.text = "you're the ball" if mine else "you're hitting"
	who.add_theme_color_override("font_color", (ShopItem.BALL_COLOR if mine else ShopItem.CUE_COLOR).darkened(0.3))
	# on a shared keyboard the mouse and the keys go with the role, so say who grabs what
	var swap: Control = card.get_node("Swap")
	swap.visible = hint_scheme == "shared"
	var swapped := _last_ball_was_me >= 0 and _last_ball_was_me != int(mine)
	var device := "keyboard" if mine else "mouse"
	swap.get_node("Take").text = ("your turn on the %s" if swapped else "you've got the %s") % device
	_last_ball_was_me = int(mine)
	# the first hole says what each side is playing for
	var goal: Label = card.get_node("Goal")
	goal.visible = i == 0
	if mine:
		goal.text = "Every shot over par %d gets you %d, in or not, and %d more if you go in by shot %d." % [course.par, Tuning.POINTS_OVER_PAR, Tuning.POINTS_BALL_IN, Tuning.STROKE_CAP]
	else:
		goal.text = "Par's %d. Get it in quick. You can't see the flag, so watch for the ball's ping (it might be lying)." % course.par
	_stake_sink = -1
	_stake_ball = -1
	banner_text = "HOLE %d: %s\n%s\n%s" % [i + 1, course.hole_name.to_upper(), twist, "YOU are the ball!" if mine else "%s is the ball!" % _name(bp)]
	_banner_timer = HOLE_CARD_TIME
	hole_card.visible = true
	hole_card.modulate.a = 1.0
	hole_card.pivot_offset = hole_card.size * 0.5
	hole_card.position.y = -hole_card.size.y - 20.0
	var drop := create_tween()
	drop.tween_property(hole_card, "position:y", 76.0, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _update_status() -> void:
	# in flight the shot's already been counted
	var shot := strokes if phase in [Phase.FLIGHT, Phase.HOLED, Phase.ROUND_OVER, Phase.MATCH_OVER] else strokes + 1
	shot = clampi(shot, 1, Tuning.STROKE_CAP)
	hole_label.text = "%s, shot %d" % [_hole_text(round_idx), shot]
	var sink: int = Rules.hole_points(-1, ball_peer, true, shot, course.par).get(-1, 0)
	# what the ball gets if this shot goes in
	var ball_pts: int = Rules.hole_points(0, ball_peer, true, shot, course.par).get(ball_peer, 0)
	# each side only sees what they're playing for
	sink_label.visible = me != ball_peer
	ball_points_label.visible = me == ball_peer
	sink_label.text = "worth %d if it goes in" % sink
	ball_points_label.text = "worth %d if it goes in" % ball_pts
	# each number jumps the moment it changes
	if _stake_sink >= 0 and sink < _stake_sink and sink_label.visible:
		_pulse(sink_label, DANGER, "-%d" % (_stake_sink - sink))
	if _stake_ball >= 0 and ball_pts > _stake_ball and ball_points_label.visible:
		_pulse(ball_points_label, ShopItem.BALL_COLOR, "+%d" % (ball_pts - _stake_ball))
	_stake_sink = sink
	_stake_ball = ball_pts
	timer_label.text = "%d" % ceili(turn_left)
	var hurry := turn_left <= 5.0 and phase in [Phase.AIM, Phase.CHARGE]
	timer_label.add_theme_color_override("font_color", DANGER if hurry else Color.WHITE)
	timer_label.pivot_offset = timer_label.size * 0.5
	timer_label.scale = Vector2.ONE * (1.0 + 0.15 * absf(sin(_t * TAU))) if hurry else Vector2.ONE
	wind_label.visible = wind != Vector3.ZERO and phase != Phase.MATCH_OVER
	if wind_label.visible:
		var cb := camera.global_transform.basis
		var side := wind.dot(Vector3(cb.x.x, 0, cb.x.z).normalized())
		var ahead := wind.dot(Vector3(-cb.z.x, 0, -cb.z.z).normalized())
		wind_label.text = ("wind blowing right" if side > 0.0 else "wind blowing left") if absf(side) > absf(ahead) else ("wind at your back" if ahead > 0.0 else "wind in your face")


## A stake number jumps and flashes when a stroke's counted, and the change
## floats off under it.
func _pulse(label: Label, color: Color, change: String) -> void:
	label.pivot_offset = label.size * 0.5
	var t := create_tween()
	t.tween_property(label, "scale", Vector2.ONE * 1.25, 0.12)
	t.parallel().tween_property(label, "modulate", color.lightened(0.3), 0.12)
	t.tween_property(label, "scale", Vector2.ONE, 0.23).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(label, "modulate", Color.WHITE, 0.23)
	if change == "":
		return
	var tag := Label.new()
	tag.text = change
	tag.theme_type_variation = &"DisplayLabel"
	tag.add_theme_font_size_override("font_size", 24)
	tag.add_theme_color_override("font_color", color)
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	$HUD.add_child(tag)
	tag.global_position = label.global_position + Vector2(label.get_minimum_size().x + 10.0, 0.0)
	var f := create_tween()
	f.tween_property(tag, "position:x", tag.position.x + 24.0, 0.8)
	f.parallel().tween_property(tag, "modulate:a", 0.0, 0.8).set_ease(Tween.EASE_IN)
	f.tween_callback(tag.queue_free)


## Everyone in the order they joined, so scorecard rows don't swap about.
func _card_order() -> Array:
	var ids := scores.keys()
	ids.sort()
	return ids


func _update_scorecard() -> void:
	var ids := _card_order()
	var best := -1
	for p in ids:
		best = maxi(best, int(scores[p]))
	var leaders := ids.filter(func(p): return int(scores[p]) == best)
	var rows := []
	for k in ids.size():
		var p: int = ids[k]
		rows.append({"name": "you" if p == me else _name(p),
			"color": COLORS[int(players.get(p, {}).get("color", k)) % COLORS.size()],
			"rounds": round_pts.get(p, []), "total": int(scores[p]), "leader": leaders.size() == 1 and leaders[0] == p})
	# a column per round: hole 1 first go, hole 1 second go, and so on
	var plays := maxi(players.size(), 1)
	var labels := PackedStringArray()
	for r in HOLES.size() * plays:
		labels.append("%d-%d" % [r / plays + 1, r % plays + 1])
	var now := -1 if phase in [Phase.MATCH_OVER, Phase.SHOP] else round_idx
	_scorecard.show_rows(rows, labels, now)
	_scorecard.position = Vector2(($HUD.size.x - _scorecard.size.x) * 0.5, 8.0)


func _update_scores() -> void:
	if _t < _scores_hold_until:
		return
	_update_scorecard()
	var ids := scores.keys()
	ids.sort_custom(func(a, b): return scores[a] > scores[b] or (scores[a] == scores[b] and a < b))
	while score_rows.get_child_count() < ids.size():
		score_rows.add_child(ScoreRowScene.instantiate())
	var best := int(scores[ids[0]]) if not ids.is_empty() else 0
	var tied := ids.size() > 1 and int(scores[ids[1]]) == best
	for k in score_rows.get_child_count():
		var row: ScoreRow = score_rows.get_child(k)
		row.visible = k < ids.size()
		if not row.visible:
			continue
		var p: int = ids[k]
		var c: Color = COLORS[int(players.get(p, {}).get("color", k)) % COLORS.size()]
		row.show_player("you" if p == me else _name(p), c, int(scores[p]), k == 0 and not tied)


func _set_role_tag(text: String, color: Color, staggered := false) -> void:
	if staggered:
		text += ", staggered!"
		color = DANGER
	role_label.visible = text != ""
	var key := "%s|%s" % [text, color.to_html()]
	if key == _role_tag_text:
		return
	_role_tag_text = key
	role_label.text = text
	role_label.add_theme_color_override("font_color", color)
	# punch in on a new role
	role_label.pivot_offset = Vector2(0, role_label.size.y)
	role_label.scale = Vector2.ONE * 1.4
	create_tween().tween_property(role_label, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## The controls, in a line of plain words. They go once you've had a go in
## that role.
func _set_hints(role: String) -> void:
	var text := ""
	if role != "" and int(_role_shots.get(role, 0)) < 1:
		text = HINTS[hint_scheme][role]
	if text == hint_text:
		return
	hint_text = text
	for c in hint_row.get_children():
		c.queue_free()
	if text == "":
		return
	var line := Label.new()
	line.text = text
	line.add_theme_constant_override("outline_size", 7)
	hint_row.add_child(line)



func _card(k: int) -> AbilityCard:
	while ability_row.get_child_count() <= k:
		ability_row.add_child(AbilityCardScene.instantiate())
	var c: AbilityCard = ability_row.get_child(k)
	c.visible = true
	return c


func _clear_cards(from: int) -> void:
	for k in range(from, ability_row.get_child_count()):
		ability_row.get_child(k).visible = false


## The ball: its jumps, then whatever it bought, on 1, 2 and 3.
func _ball_cards() -> void:
	var col := ShopItem.BALL_COLOR
	var most := Tuning.JUMPS_BASE + int(inventory.get(me, {}).get("jumps", 0))
	# before the hit, show what the next shot will have
	var jumps := jumps_left if phase == Phase.FLIGHT else most
	_card(0).show_card("space", "jump", col, false, jumps <= 0, jumps, most)
	var n := 1
	for k in Tuning.ABILITIES.size():
		if ability_uses.has(k):
			_card(n).show_card(str(k + 1), str(Tuning.ABILITIES[k]["name"]).to_lower(), col, false, int(ability_uses[k]) <= 0)
			n += 1
	_clear_cards(n)


## The shooter: the cue abilities for this hole, the picked one filled in.
func _cue_cards() -> void:
	var mine: Dictionary = cue_uses.get(me, {})
	if mine.is_empty():
		_clear_cards(0)
		return
	_card(0).show_note("right click to pick:" if hint_scheme == "shared" else "Q/E to pick:")
	var n := 1
	for c in Tuning.CUE_ABILITIES.size():
		if not mine.has(c):
			continue
		_card(n).show_card("", str(Tuning.CUE_ABILITIES[c]["name"]).to_lower(), ShopItem.CUE_COLOR, c == _local_cue, int(mine[c]) <= 0)
		n += 1
	_clear_cards(n)

#endregion
