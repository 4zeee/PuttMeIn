class_name SteamNet
extends Node
## Steam lobbies through GodotSteam. If Steam isn't running the game just
## uses ENet (host/join by IP).

const APP_ID := 480     # Spacewar, Valve's test app. TODO: our own app id
const LOBBY_FRIENDS_ONLY := 1
const ENABLED := false  # off for the itch build

signal hosted(peer: MultiplayerPeer, lobby_id: int)
signal joined(peer: MultiplayerPeer, lobby_id: int)
signal failed(reason: String)

var steam: Object = null
var ready_ok := false
var lobby_id := 0
var _want_host := false


func _ready() -> void:
	if not ENABLED or OS.get_cmdline_user_args().has("--no-steam"):
		return
	if not Engine.has_singleton("Steam") or not ClassDB.class_exists("SteamMultiplayerPeer"):
		return
	steam = Engine.get_singleton("Steam")
	var init: Dictionary = steam.steamInitEx(APP_ID, true)
	if int(init.get("status", 1)) != 0:
		steam = null
		return
	ready_ok = true
	steam.lobby_created.connect(_on_lobby_created)
	steam.lobby_joined.connect(_on_lobby_joined)
	steam.join_requested.connect(_on_join_requested)
	# started by accepting an invite while the game was closed
	var args := OS.get_cmdline_args()
	var at := args.find("+connect_lobby")
	if at >= 0 and at + 1 < args.size():
		join_lobby(int(args[at + 1]))


func player_name() -> String:
	return str(steam.getPersonaName()) if ready_ok else ""


func host_lobby(max_players: int) -> void:
	if not ready_ok:
		failed.emit("Steam isn't running.")
		return
	_want_host = true
	steam.createLobby(LOBBY_FRIENDS_ONLY, max_players)


func join_lobby(id: int) -> void:
	if not ready_ok:
		failed.emit("Steam isn't running.")
		return
	_want_host = false
	steam.joinLobby(id)


func invite_friends() -> void:
	if ready_ok and lobby_id != 0:
		steam.activateGameOverlayInviteDialog(lobby_id)


func leave_lobby() -> void:
	if ready_ok and lobby_id != 0:
		steam.leaveLobby(lobby_id)
	lobby_id = 0


func _on_lobby_created(result: int, id: int) -> void:
	if result != 1:
		failed.emit("Steam couldn't create a lobby (code %d)." % result)
		return
	lobby_id = id
	steam.setLobbyData(id, "game", "PUTT_ME_IN")
	steam.setLobbyJoinable(id, true)
	var peer: MultiplayerPeer = ClassDB.instantiate("SteamMultiplayerPeer")
	var err: int = peer.host_with_lobby(id)
	if err != OK:
		failed.emit("Couldn't host on the Steam lobby (%s)." % error_string(err))
		return
	hosted.emit(peer, id)


func _on_join_requested(id: int, _friend_id: int) -> void:
	join_lobby(id)


func _on_lobby_joined(id: int, _permissions: int, _locked: bool, response: int) -> void:
	if _want_host:
		return     # our own lobby, we're already hosting it
	if response != 1:
		failed.emit("Couldn't join that Steam lobby (code %d)." % response)
		return
	lobby_id = id
	var peer: MultiplayerPeer = ClassDB.instantiate("SteamMultiplayerPeer")
	var err: int = peer.connect_to_lobby(id)
	if err != OK:
		failed.emit("Couldn't connect through the Steam lobby (%s)." % error_string(err))
		return
	joined.emit(peer, id)
