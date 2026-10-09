extends Node
## Player settings, saved to user://settings.cfg. Autoloaded as Settings.

const PATH := "user://settings.cfg"
const BUSES := ["Master", "Music", "SFX"]

var player_name := ""
var character := 0
var hat := 0
var volume := {"Master": 1.0, "Music": 0.6, "SFX": 1.0}
var sensitivity := 1.0
var fullscreen := false
var show_tips := true
var brace := false     # the ball can brace for power (the host's setting is used)
var tips_seen := {}     # role -> true, only for this session


func _ready() -> void:
	load_settings()
	apply()


func apply() -> void:
	for bus_name in BUSES:
		var i := AudioServer.get_bus_index(bus_name)
		if i >= 0:
			var v: float = volume.get(bus_name, 1.0)
			AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.0001)))
			AudioServer.set_bus_mute(i, v <= 0.001)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	player_name = str(cfg.get_value("player", "name", player_name))
	character = int(cfg.get_value("player", "character", character))
	hat = int(cfg.get_value("player", "hat", hat))
	for bus_name in BUSES:
		volume[bus_name] = float(cfg.get_value("settings", "vol_" + bus_name, volume[bus_name]))
	sensitivity = float(cfg.get_value("settings", "sensitivity", sensitivity))
	fullscreen = bool(cfg.get_value("settings", "fullscreen", fullscreen))
	show_tips = bool(cfg.get_value("settings", "show_tips", show_tips))
	brace = bool(cfg.get_value("settings", "brace", brace))


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("player", "name", player_name)
	cfg.set_value("player", "character", character)
	cfg.set_value("player", "hat", hat)
	for bus_name in BUSES:
		cfg.set_value("settings", "vol_" + bus_name, volume[bus_name])
	cfg.set_value("settings", "sensitivity", sensitivity)
	cfg.set_value("settings", "fullscreen", fullscreen)
	cfg.set_value("settings", "show_tips", show_tips)
	cfg.set_value("settings", "brace", brace)
	cfg.save(PATH)
