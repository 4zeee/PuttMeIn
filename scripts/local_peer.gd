class_name LocalPeer
extends MultiplayerPeerExtension
## A network that never leaves the game: split screen players pass packets
## straight to each other in memory. Works anywhere, including the browser,
## where there's no ENet. Player 1 is the server, like online.
##
##   var host := LocalPeer.new()
##   var other := LocalPeer.new(host)

const MAX_PACKET := 1 << 24

var _id := 1
var _host: LocalPeer = null
var _clients := {}            # on the host: id -> LocalPeer
var _status := CONNECTION_CONNECTING
var _inbox: Array = []        # [{"data", "from", "channel", "mode"}]
var _events: Array = []       # [[connected?, id]] to signal on the next poll
var _target := 0
var _mode := TRANSFER_MODE_RELIABLE
var _channel := 0
var _refusing := false


func _init(host: LocalPeer = null) -> void:
	if host == null:
		_status = CONNECTION_CONNECTED
		return
	_id = randi_range(2, 2147483647)
	while host._clients.has(_id):
		_id = randi_range(2, 2147483647)
	_host = host
	host._clients[_id] = self
	host._events.append([true, _id])
	_events.append([true, 1])


func _poll() -> void:
	if _status == CONNECTION_CONNECTING:
		_status = CONNECTION_CONNECTED
	var events := _events
	_events = []
	for e in events:
		if e[0]:
			peer_connected.emit(e[1])
		else:
			peer_disconnected.emit(e[1])


func _put_packet_script(buffer: PackedByteArray) -> Error:
	if _status != CONNECTION_CONNECTED:
		return ERR_UNCONFIGURED
	var packet := {"data": buffer, "from": _id, "channel": _channel, "mode": _mode}
	if _host != null:
		# a client only ever talks to the host, which relays the rest
		_host._inbox.append(packet)
		return OK
	for id in _clients:
		if _target == 0 or _target == id or (_target < 0 and -_target != id):
			_clients[id]._inbox.append(packet)
	return OK


func _get_packet_script() -> PackedByteArray:
	return _inbox.pop_front()["data"]


func _get_available_packet_count() -> int:
	return _inbox.size()


func _get_packet_peer() -> int:
	return _inbox[0]["from"]


func _get_packet_channel() -> int:
	return _inbox[0]["channel"]


func _get_packet_mode() -> TransferMode:
	return _inbox[0]["mode"]


func _get_max_packet_size() -> int:
	return MAX_PACKET


func _set_target_peer(peer: int) -> void:
	_target = peer


func _set_transfer_mode(mode: TransferMode) -> void:
	_mode = mode


func _get_transfer_mode() -> TransferMode:
	return _mode


func _set_transfer_channel(channel: int) -> void:
	_channel = channel


func _get_transfer_channel() -> int:
	return _channel


func _get_unique_id() -> int:
	return _id


func _is_server() -> bool:
	return _host == null


func _is_server_relay_supported() -> bool:
	return true


func _get_connection_status() -> ConnectionStatus:
	return _status


func _set_refuse_new_connections(enable: bool) -> void:
	_refusing = enable


func _is_refusing_new_connections() -> bool:
	return _refusing


func _disconnect_peer(peer: int, _force: bool) -> void:
	if _host == null and _clients.has(peer):
		_clients[peer]._close()


func _close() -> void:
	if _status == CONNECTION_DISCONNECTED:
		return
	_status = CONNECTION_DISCONNECTED
	_inbox.clear()
	if _host != null:
		_host._clients.erase(_id)
		_host._events.append([false, _id])
		_host = null
	else:
		for id in _clients.keys():
			var c: LocalPeer = _clients[id]
			c._events.append([false, 1])
			c._host = null
			c._status = CONNECTION_DISCONNECTED
		_clients.clear()
