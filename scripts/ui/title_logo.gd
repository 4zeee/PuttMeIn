extends Control
## PUTT over ME IN, a chunky letter at a time: each one sits at its own
## little tilt, bobs, and drops in when the title opens. A golf ball sits on
## the I and hops now and then.

const FONT := preload("res://assets/fonts/lilita-one/LilitaOne-Regular.ttf")
const SIZE := 120
const INK := Color(0.078, 0.102, 0.141)
const YELLOW := Color(1.0, 0.78, 0.1)
const PINK := Color(1.0, 0.31, 0.64)
const LINE_GAP := 118.0
const HOP_EVERY := 5.0

var _letters: Array[Label] = []
var _rest: Array[Vector2] = []
var _ball: Panel
var _ball_rest := Vector2.ZERO
var _t := 0.0


func _ready() -> void:
	_add_word("PUTT", YELLOW, 0.0)
	_add_word("ME IN", PINK, LINE_GAP)
	_ball = $Ball
	move_child(_ball, -1)
	# the dot on the I
	var i_letter: Label = _letters[_letters.size() - 2]
	_ball_rest = _rest[_letters.size() - 2] + Vector2(i_letter.size.x * 0.5 - _ball.size.x * 0.5, 22.0 - _ball.size.y)
	_ball.position = _ball_rest
	drop_in()


func _add_word(word: String, color: Color, y: float) -> void:
	var x := 0.0
	var first := _letters.size()
	for ch in word:
		if ch == " ":
			x += SIZE * 0.3
			continue
		var l := Label.new()
		l.text = ch
		l.add_theme_font_override("font", FONT)
		l.add_theme_font_size_override("font_size", SIZE)
		l.add_theme_color_override("font_color", color)
		l.add_theme_color_override("font_outline_color", INK)
		l.add_theme_constant_override("outline_size", 18)
		l.add_theme_color_override("font_shadow_color", INK)
		l.add_theme_constant_override("shadow_offset_x", 0)
		l.add_theme_constant_override("shadow_offset_y", 8)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(l)
		l.size = l.get_minimum_size()
		l.pivot_offset = l.size * 0.5
		var k := _letters.size()
		l.rotation = deg_to_rad(4.0 if k % 2 == 0 else -4.0)
		var pos := Vector2(x, y + (6.0 if k % 3 == 1 else -6.0 if k % 3 == 2 else 0.0))
		l.position = pos
		_letters.append(l)
		_rest.append(pos)
		x += l.size.x - 4.0
	# each line sits in the middle of the logo's box
	var shift := (size.x - x) * 0.5
	for k in range(first, _letters.size()):
		_rest[k].x += shift
		_letters[k].position.x += shift


## The letters fall in one after another.
func drop_in() -> void:
	_t = 0.0
	for k in _letters.size():
		var l := _letters[k]
		l.modulate.a = 0.0
		var t := create_tween()
		t.tween_interval(0.08 * k)
		t.tween_callback(func(): l.modulate.a = 1.0)
	_ball.modulate.a = 0.0
	var b := create_tween()
	b.tween_interval(0.08 * _letters.size() + 0.2)
	b.tween_property(_ball, "modulate:a", 1.0, 0.15)


func _process(delta: float) -> void:
	_t += delta
	for k in _letters.size():
		var drop := clampf((_t - 0.08 * k) / 0.35, 0.0, 1.0)
		var fall := (1.0 - _ease_back(drop)) * -200.0
		_letters[k].position = _rest[k] + Vector2(0, fall + sin(_t * TAU / 2.4 + k * 0.35) * 4.0)
	# the ball hops off the I, squashing as it lands
	var since := fmod(_t, HOP_EVERY)
	var hop := 0.0
	var squash := Vector2.ONE
	if _t > 1.5 and since < 0.5:
		hop = sin(since / 0.5 * PI) * 24.0
	elif _t > 1.5 and since < 0.62:
		squash = Vector2(1.2, 0.8)
	var i_k := _letters.size() - 2
	var lift := _letters[i_k].position.y - _rest[i_k].y
	_ball.pivot_offset = Vector2(_ball.size.x * 0.5, _ball.size.y)
	_ball.scale = squash
	_ball.position = _ball_rest + Vector2(0, lift - hop)


func _ease_back(x: float) -> float:
	var c := 1.70158
	return 1.0 + (c + 1.0) * pow(x - 1.0, 3) + c * pow(x - 1.0, 2)
