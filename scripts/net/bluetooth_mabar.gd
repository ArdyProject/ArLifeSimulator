extends Node
class_name BluetoothMabar

signal session_updated(state: Dictionary)
signal start_match_received(npc_count: int, initial_monsters: int)
signal remote_pose_received(pose: Dictionary)
signal remote_monster_hit_received(monster_id: int, hp_after: float)
signal rematch_signal_received(sig: Dictionary)

const DISCOVERY_PORT := 42420
const GAME_PORT := 42421

var local_id: String = ""
var local_name: String = "Player"
var local_skin: String = "cobalt"

var in_room: bool = false
var room_code: String = ""
var is_host: bool = false
var local_ready: bool = false
var npc_count: int = 10
var initial_monsters: int = 10

var peer_info: Dictionary = {}
var bluetooth_devices: Array[Dictionary] = []
var discovered_rooms: Array[Dictionary] = []
var status_message: String = "Siap memindai Bluetooth / jaringan lokal (PAN / Hotspot)."
var validation_error: String = ""

var _bt_plugin: Object = null
var _discovery_udp := PacketPeerUDP.new()
var _game_udp := PacketPeerUDP.new()
var _sockets_bound: bool = false
var _beacon_timer: float = 0.0
var _peer_ip: String = ""
var _known_nearby: Dictionary = {}


func _ready() -> void:
	randomize()
	local_id = "AR-%04d" % (randi() % 9000 + 1000)
	if Engine.has_singleton("ArLifeBluetooth"):
		_bt_plugin = Engine.get_singleton("ArLifeBluetooth")
		if _bt_plugin.has_signal("device_found"):
			_bt_plugin.connect("device_found", _on_native_bt_device)
	_bind_sockets()


func _bind_sockets() -> void:
	if _sockets_bound:
		return
	var err1 := _discovery_udp.bind(DISCOVERY_PORT, "*")
	_discovery_udp.set_broadcast_enabled(true)
	var err2 := _game_udp.bind(GAME_PORT, "*")
	_sockets_bound = (err1 == OK and err2 == OK)


func set_local_profile(p_name: String, skin_id: String, p_npc: int, p_monsters: int) -> void:
	local_name = p_name.strip_edges() if not p_name.strip_edges().is_empty() else "Player"
	local_skin = skin_id
	if not in_room or is_host:
		npc_count = p_npc
		initial_monsters = p_monsters
	if in_room and not _peer_ip.is_empty():
		_send_game_packet({
			"t": "ready",
			"id": local_id,
			"name": local_name,
			"skin": local_skin,
			"ready": local_ready,
		})
	emit_state()


func scan_nearby() -> void:
	_bind_sockets()
	if _bt_plugin != null and _bt_plugin.has_method("scanDevices"):
		_bt_plugin.call("scanDevices")
	_send_discovery_packet({
		"t": "probe",
		"id": local_id,
		"name": local_name,
		"skin": local_skin,
	})
	status_message = "Memindai perangkat Bluetooth / PAN sekitar... Pastikan Bluetooth Tethering / Hotspot aktif di salah satu HP."
	emit_state()


func create_host_room(p_npc: int, p_monsters: int) -> void:
	_bind_sockets()
	in_room = true
	is_host = true
	local_ready = false
	npc_count = p_npc
	initial_monsters = p_monsters
	room_code = "ARD-%04d" % (randi() % 9000 + 1000)
	peer_info = {}
	_peer_ip = ""
	validation_error = ""
	status_message = "Room %s dibuat! Menunggu teman bergabung & tekan Siap." % room_code
	_broadcast_host_beacon()
	emit_state()


func join_room_by_ip(ip: String, target_code: String = "") -> void:
	_bind_sockets()
	var clean_ip := ip.strip_edges()
	if clean_ip.is_empty():
		clean_ip = "192.168.44.1"
	in_room = true
	is_host = false
	local_ready = false
	room_code = target_code if not target_code.is_empty() else "ARD-JOIN"
	_peer_ip = clean_ip
	validation_error = ""
	status_message = "Menghubungi Host %s... Tekan Tandai Siap!" % clean_ip
	_send_game_packet({
		"t": "join",
		"id": local_id,
		"name": local_name,
		"skin": local_skin,
		"code": room_code,
	})
	emit_state()


func toggle_ready() -> void:
	local_ready = not local_ready
	validation_error = ""
	if not _peer_ip.is_empty():
		_send_game_packet({
			"t": "ready",
			"id": local_id,
			"name": local_name,
			"skin": local_skin,
			"ready": local_ready,
		})
	emit_state()


func request_start_match() -> bool:
	if not in_room:
		return false

	var unready_list: Array[String] = []
	if not local_ready:
		unready_list.append("%s (Kamu)" % local_name)
	if not peer_info.is_empty() and not bool(peer_info.get("ready", false)):
		unready_list.append(str(peer_info.get("name", "Teman")))

	if not unready_list.is_empty():
		validation_error = "Belum ready semua! (%s belum tekan Siap)" % " & ".join(unready_list)
		status_message = validation_error
		emit_state()
		return false

	validation_error = ""
	emit_state()

	if not _peer_ip.is_empty():
		_send_game_packet({
			"t": "start",
			"npc": npc_count,
			"mon": initial_monsters,
		})
	start_match_received.emit(npc_count, initial_monsters)
	return true


func leave_room() -> void:
	if in_room and not _peer_ip.is_empty():
		_send_game_packet({"t": "leave", "id": local_id})
	in_room = false
	is_host = false
	local_ready = false
	room_code = ""
	peer_info = {}
	_peer_ip = ""
	validation_error = ""
	status_message = "Keluar dari Room."
	emit_state()


func broadcast_pose(pos: Vector3, yaw: float, speed: float, is_flung: bool) -> void:
	if not in_room or _peer_ip.is_empty():
		return
	_send_game_packet({
		"t": "pose",
		"id": local_id,
		"name": local_name,
		"skin": local_skin,
		"x": pos.x,
		"y": pos.y,
		"z": pos.z,
		"yaw": yaw,
		"spd": speed,
		"fl": is_flung,
	})


func broadcast_monster_hit(monster_id: int, hp_after: float) -> void:
	if not in_room or _peer_ip.is_empty():
		return
	_send_game_packet({
		"t": "hit",
		"id": local_id,
		"mid": monster_id,
		"hp": hp_after,
	})


func send_rematch_request() -> void:
	if not in_room or _peer_ip.is_empty():
		return
	_send_game_packet({
		"t": "rematch_req",
		"id": local_id,
		"name": local_name,
	})


func send_rematch_response(accepted: bool) -> void:
	if not in_room or _peer_ip.is_empty():
		return
	_send_game_packet({
		"t": "rematch_resp",
		"id": local_id,
		"acc": accepted,
	})


func send_return_lobby_together() -> void:
	if not in_room or _peer_ip.is_empty():
		return
	_send_game_packet({
		"t": "ret_lobby",
		"id": local_id,
	})


func _process(delta: float) -> void:
	if not _sockets_bound:
		return

	_beacon_timer += delta
	if _beacon_timer >= 1.2:
		_beacon_timer = 0.0
		if in_room and is_host:
			_broadcast_host_beacon()
		else:
			_send_discovery_packet({
				"t": "probe",
				"id": local_id,
				"name": local_name,
				"skin": local_skin,
			})
		_prune_stale_nearby()

	while _discovery_udp.get_available_packet_count() > 0:
		var pkt_bytes := _discovery_udp.get_packet()
		var sender_ip := _discovery_udp.get_packet_ip()
		var parsed: Variant = JSON.parse_string(pkt_bytes.get_string_from_utf8())
		if parsed is Dictionary:
			_handle_discovery_packet(parsed as Dictionary, sender_ip)

	while _game_udp.get_available_packet_count() > 0:
		var pkt_bytes := _game_udp.get_packet()
		var sender_ip := _game_udp.get_packet_ip()
		var parsed: Variant = JSON.parse_string(pkt_bytes.get_string_from_utf8())
		if parsed is Dictionary:
			_handle_game_packet(parsed as Dictionary, sender_ip)


func _broadcast_host_beacon() -> void:
	_send_discovery_packet({
		"t": "host",
		"id": local_id,
		"name": local_name,
		"skin": local_skin,
		"code": room_code,
		"npc": npc_count,
		"mon": initial_monsters,
	})


func _send_discovery_packet(payload: Dictionary) -> void:
	var data := JSON.stringify(payload).to_utf8_buffer()
	for target_ip in ["255.255.255.255", "192.168.44.255", "192.168.43.255"]:
		_discovery_udp.set_dest_address(target_ip, DISCOVERY_PORT)
		_discovery_udp.put_packet(data)


func _send_game_packet(payload: Dictionary) -> void:
	if _peer_ip.is_empty():
		return
	var data := JSON.stringify(payload).to_utf8_buffer()
	_game_udp.set_dest_address(_peer_ip, GAME_PORT)
	_game_udp.put_packet(data)


func _handle_discovery_packet(pkt: Dictionary, sender_ip: String) -> void:
	var pid := str(pkt.get("id", ""))
	if pid.is_empty() or pid == local_id:
		return
	var ptype := str(pkt.get("t", ""))
	_known_nearby[pid] = {
		"id": pid,
		"name": str(pkt.get("name", "Player")),
		"skin": str(pkt.get("skin", "cobalt")),
		"ip": sender_ip,
		"code": str(pkt.get("code", "")) if ptype == "host" else "",
		"npc": int(pkt.get("npc", 10)),
		"mon": int(pkt.get("mon", 1)),
		"ts": Time.get_ticks_msec(),
	}
	if ptype == "probe" and in_room and is_host:
		_broadcast_host_beacon()
	_rebuild_discovered_lists()


func _handle_game_packet(pkt: Dictionary, sender_ip: String) -> void:
	var pid := str(pkt.get("id", ""))
	if pid == local_id:
		return
	var ptype := str(pkt.get("t", ""))

	match ptype:
		"join":
			if in_room and is_host:
				_peer_ip = sender_ip
				peer_info = {
					"id": pid,
					"name": str(pkt.get("name", "Teman")),
					"skin": str(pkt.get("skin", "crimson")),
					"ready": false,
					"is_host": false,
				}
				validation_error = ""
				status_message = "%s masuk ke Room %s! Pastikan keduanya menekan Siap." % [peer_info["name"], room_code]
				_send_game_packet({
					"t": "sync",
					"id": local_id,
					"name": local_name,
					"skin": local_skin,
					"ready": local_ready,
					"code": room_code,
					"npc": npc_count,
					"mon": initial_monsters,
				})
				emit_state()
		"sync":
			if in_room and not is_host:
				_peer_ip = sender_ip
				room_code = str(pkt.get("code", room_code))
				npc_count = int(pkt.get("npc", npc_count))
				initial_monsters = int(pkt.get("mon", initial_monsters))
				peer_info = {
					"id": pid,
					"name": str(pkt.get("name", "Host")),
					"skin": str(pkt.get("skin", "cobalt")),
					"ready": bool(pkt.get("ready", false)),
					"is_host": true,
				}
				validation_error = ""
				status_message = "Terhubung ke Room %s bersama %s!" % [room_code, peer_info["name"]]
				emit_state()
		"ready":
			if in_room:
				_peer_ip = sender_ip
				peer_info = {
					"id": pid,
					"name": str(pkt.get("name", "Teman")),
					"skin": str(pkt.get("skin", "cobalt")),
					"ready": bool(pkt.get("ready", false)),
					"is_host": not is_host,
				}
				validation_error = ""
				emit_state()
		"start":
			if in_room:
				validation_error = ""
				start_match_received.emit(int(pkt.get("npc", npc_count)), int(pkt.get("mon", initial_monsters)))
		"leave":
			if in_room:
				peer_info = {}
				_peer_ip = ""
				status_message = "Teman keluar dari Room."
				emit_state()
		"pose":
			if in_room:
				remote_pose_received.emit(pkt)
		"hit":
			if in_room:
				remote_monster_hit_received.emit(int(pkt.get("mid", -1)), float(pkt.get("hp", 0.0)))
		"rematch_req":
			if in_room:
				rematch_signal_received.emit({"type": "request", "from_name": str(pkt.get("name", "Teman"))})
		"rematch_resp":
			if in_room:
				rematch_signal_received.emit({"type": "response", "accepted": bool(pkt.get("acc", false))})
		"ret_lobby":
			if in_room:
				rematch_signal_received.emit({"type": "return_lobby"})


func _on_native_bt_device(dev_name: String, dev_addr: String) -> void:
	_known_nearby["bt-" + dev_addr] = {
		"id": "bt-" + dev_addr,
		"name": "%s (Bluetooth)" % dev_name,
		"skin": "cobalt",
		"ip": "192.168.44.1",
		"code": "",
		"ts": Time.get_ticks_msec(),
	}
	_rebuild_discovered_lists()


func _prune_stale_nearby() -> void:
	var now := Time.get_ticks_msec()
	var stale: Array[String] = []
	for k in _known_nearby.keys():
		if now - int(_known_nearby[k].get("ts", 0)) > 6000:
			stale.append(str(k))
	if not stale.is_empty():
		for k in stale:
			_known_nearby.erase(k)
		_rebuild_discovered_lists()


func _rebuild_discovered_lists() -> void:
	bluetooth_devices.clear()
	discovered_rooms.clear()
	for k in _known_nearby.keys():
		var item: Dictionary = _known_nearby[k]
		bluetooth_devices.append({
			"id": item["id"],
			"name": "%s (%s)" % [item["name"], item["ip"]],
			"ip": item["ip"],
		})
		if not str(item.get("code", "")).is_empty():
			discovered_rooms.append({
				"code": item["code"],
				"host_name": item["name"],
				"ip": item["ip"],
				"npc": item["npc"],
				"mon": item["mon"],
			})
	emit_state()


func get_state_dict() -> Dictionary:
	return {
		"in_room": in_room,
		"room_code": room_code,
		"is_host": is_host,
		"local_ready": local_ready,
		"npc_count": npc_count,
		"initial_monsters": initial_monsters,
		"peer": peer_info.duplicate(),
		"devices": bluetooth_devices.duplicate(),
		"rooms": discovered_rooms.duplicate(),
		"status": status_message,
		"validation_error": validation_error,
	}


func emit_state() -> void:
	session_updated.emit(get_state_dict())
