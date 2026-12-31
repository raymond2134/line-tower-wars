extends RefCounted
## ENet transport 薄包裝（poll 模式，唔用 SceneMultiplayer）。
## 只負責收發 framing 後嘅 message；連線狀態／業務邏輯交俾 GameServer / NetClient。

const NetProtocol = preload("res://scripts/net/protocol.gd")

const SERVER_PEER_ID := 1

var peer: ENetMultiplayerPeer = null
var is_server: bool = false
var _signal_events: Array = []


func host(port: int, max_clients: int, bind_ip: String = "127.0.0.1") -> int:
	close()
	peer = ENetMultiplayerPeer.new()
	peer.peer_connected.connect(_on_peer_connected)
	peer.peer_disconnected.connect(_on_peer_disconnected)
	if bind_ip != "":
		peer.set_bind_ip(bind_ip)
	var err: int = peer.create_server(port, max_clients)
	if err != OK:
		peer = null
		return err
	is_server = true
	return OK


func connect_to(host_name: String, port: int) -> int:
	close()
	peer = ENetMultiplayerPeer.new()
	var err: int = peer.create_client(host_name, port)
	if err != OK:
		peer = null
		return err
	is_server = false
	return OK


func status() -> int:
	if peer == null:
		return MultiplayerPeer.CONNECTION_DISCONNECTED
	return peer.get_connection_status()


func poll() -> Array:
	var events: Array = []
	if peer == null:
		return events
	peer.poll()
	if _signal_events.size() > 0:
		events = _signal_events
		_signal_events = []
	return events


func receive() -> Array:
	var packets: Array = []
	if peer == null:
		return packets
	var n: int = peer.get_available_packet_count()
	for i in range(n):
		if peer.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED and not is_server:
			break
		var from_id: int = peer.get_packet_peer() if is_server else SERVER_PEER_ID
		var data: PackedByteArray = peer.get_packet()
		var parsed: Dictionary = NetProtocol.unframe_packet(data)
		if parsed.get("ok", false):
			packets.append({
				"from": from_id,
				"type": int(parsed["type"]),
				"payload": parsed["payload"],
			})
		else:
			packets.append({"from": from_id, "type": -1, "error": str(parsed.get("error", "bad"))})
	return packets


func send(peer_id: int, msg_type: int, payload: PackedByteArray, reliable: bool = true) -> int:
	if peer == null:
		return ERR_UNCONFIGURED
	var mode: int = MultiplayerPeer.TRANSFER_MODE_RELIABLE if reliable else MultiplayerPeer.TRANSFER_MODE_UNRELIABLE
	peer.set_transfer_channel(0)
	peer.set_transfer_mode(mode)
	peer.set_target_peer(peer_id)
	return peer.put_packet(NetProtocol.frame(msg_type, payload))


func disconnect_peer(peer_id: int) -> void:
	if peer == null:
		return
	peer.disconnect_peer(peer_id)


func close() -> void:
	_signal_events = []
	if peer != null:
		peer.close()
	peer = null
	is_server = false


func _on_peer_connected(id: int) -> void:
	_signal_events.append({"kind": "connected", "id": id})


func _on_peer_disconnected(id: int) -> void:
	_signal_events.append({"kind": "disconnected", "id": id})
