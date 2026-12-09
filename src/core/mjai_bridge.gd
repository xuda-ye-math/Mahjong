class_name MjaiBridge
extends Node
## Non-blocking multi-transport MJAI external AI client.
## Supports HTTP/HTTPS JSON endpoint (POST /react), WebSocket (ws:// / wss://),
## and persistent NDJSON TCP socket (tcp://host:port or host:port).
## Automatically falls back by returning {} on timeout, disconnect, or illegal move.

const REACTION_TYPES := ["hora", "ryukyoku", "reach", "dahai", "ankan", "kakan", "pon", "chi", "daiminkan", "none"]

var _sessions: Dictionary = {} # seat -> session dict
var _active_requests: Array[Dictionary] = []
var _game_id: String = ""

func _ready() -> void:
	_game_id = "nmp_%d_%d" % [Time.get_unix_time_from_system(), randi() % 10000]

func _exit_tree() -> void:
	close_all()

static func parse_endpoint(raw_url: String) -> Dictionary:
	var url := raw_url.strip_edges()
	if url == "":
		return {"ok": false, "error": "empty_url"}

	var scheme := "tcp"
	var rest := url
	var scheme_sep := url.find("://")
	if scheme_sep != -1:
		scheme = url.substr(0, scheme_sep).to_lower()
		rest = url.substr(scheme_sep + 3)

	if not (scheme in ["http", "https", "ws", "wss", "tcp"]):
		return {"ok": false, "error": "unsupported_scheme"}

	var path := "/"
	var slash_idx := rest.find("/")
	if slash_idx != -1:
		path = rest.substr(slash_idx)
		rest = rest.substr(0, slash_idx)

	var host := rest
	var port := 80
	match scheme:
		"http": port = 80
		"https": port = 443
		"ws": port = 80
		"wss": port = 443
		"tcp": port = 8080

	if rest.begins_with("["):
		var rb := rest.find("]")
		if rb == -1:
			return {"ok": false, "error": "invalid_host"}
		host = rest.substr(1, rb - 1)
		var after := rest.substr(rb + 1)
		if after.begins_with(":"):
			port = int(after.substr(1))
	else:
		var colon_idx := rest.rfind(":")
		if colon_idx != -1:
			host = rest.substr(0, colon_idx)
			var p_str := rest.substr(colon_idx + 1)
			if not p_str.is_valid_int():
				return {"ok": false, "error": "invalid_port"}
			port = int(p_str)

	if host == "" or port <= 0 or port > 65535:
		return {"ok": false, "error": "invalid_host_or_port"}

	return {
		"ok": true,
		"scheme": scheme,
		"host": host,
		"port": port,
		"path": path,
		"url": "%s://%s:%d%s" % [scheme, host, port, path if scheme != "tcp" else ""],
	}

func _settings() -> Node:
	if is_inside_tree():
		return get_node_or_null("/root/Settings")
	var ml := Engine.get_main_loop()
	if ml is SceneTree:
		return (ml as SceneTree).root.get_node_or_null("Settings")
	return null

func is_seat_enabled(engine: MatchEngine, seat: int, local_seat: int) -> bool:
	var cfg := _settings()
	if cfg == null or not bool(cfg.get("mjai_enabled")):
		return false
	if engine == null or engine.player_count != 4:
		return false
	if engine.rules.is_dual_2v2() or engine.rules.is_duel_1v1():
		return false
	if seat == local_seat:
		return false
	var ep := parse_endpoint(str(cfg.get("mjai_endpoint")))
	if not bool(ep.get("ok", false)):
		return false
	match str(cfg.get("mjai_seat_mode")):
		"top":
			return seat == (local_seat + 2) % 4
		"right":
			return seat == (local_seat + 1) % 4
		_:
			return true

func reset_game() -> void:
	close_all()
	_game_id = "nmp_%d_%d" % [Time.get_unix_time_from_system(), randi() % 10000]

func close_all() -> void:
	for req in _active_requests:
		if req.has("http") and req["http"] != null:
			(req["http"] as HTTPClient).close()
	_active_requests.clear()
	for s in _sessions.keys():
		_close_session_peer(_sessions[s])
	_sessions.clear()

func _close_session_peer(sess: Dictionary) -> void:
	if sess.has("tcp") and sess["tcp"] != null:
		(sess["tcp"] as StreamPeerTCP).disconnect_from_host()
		sess["tcp"] = null
	if sess.has("ws") and sess["ws"] != null:
		(sess["ws"] as WebSocketPeer).close()
		sess["ws"] = null
	sess["rx_buf"] = ""

func _get_session(seat: int, ep: Dictionary) -> Dictionary:
	var ep_url: String = str(ep.get("url", ""))
	if _sessions.has(seat):
		var cur: Dictionary = _sessions[seat]
		if str(cur.get("url", "")) == ep_url:
			return cur
		_close_session_peer(cur)
	var sess := {
		"seat": seat,
		"url": ep_url,
		"ep": ep,
		"proto": MjaiProtocol.create_session_state(),
		"tcp": null,
		"ws": null,
		"rx_buf": "",
		"joined": false,
	}
	_sessions[seat] = sess
	return sess

func sync_round_end(engine: MatchEngine) -> void:
	_flush_passive_events(engine)

func end_game(engine: MatchEngine) -> void:
	_flush_passive_events(engine)

func _flush_passive_events(engine: MatchEngine) -> void:
	var cfg := _settings()
	if cfg == null or not bool(cfg.get("mjai_enabled")) or engine == null:
		return
	var ep := parse_endpoint(str(cfg.get("mjai_endpoint")))
	if not bool(ep.get("ok", false)):
		return
	for s in _sessions.keys():
		var sess: Dictionary = _sessions[s]
		var evs := MjaiProtocol.collect_new_events(engine, int(s), sess["proto"])
		if not evs.is_empty():
			_dispatch_events(sess, evs, false, func(_resp: Dictionary): pass)

func request_self_action(engine: MatchEngine, seat: int, callback: Callable) -> void:
	var cfg := _settings()
	var ep := parse_endpoint(str(cfg.get("mjai_endpoint")) if cfg != null else "")
	if not bool(ep.get("ok", false)):
		callback.call({})
		return
	var sess := _get_session(seat, ep)
	var evs := MjaiProtocol.collect_new_events(engine, seat, sess["proto"])
	if evs.is_empty():
		callback.call({})
		return
	_dispatch_events(sess, evs, true, func(mjai_resp: Dictionary):
		var parsed := MjaiProtocol.parse_self_action(engine, seat, mjai_resp, false)
		if parsed.get("action", "") == "_mjai_reach_step":
			var reach_ev: Array[Dictionary] = [{"type": "reach", "actor": seat}]
			_dispatch_events(sess, reach_ev, true, func(dahai_resp: Dictionary):
				var final_act := MjaiProtocol.parse_self_action(engine, seat, dahai_resp, true)
				callback.call(final_act)
			)
		else:
			callback.call(parsed)
	)

func request_claim_action(engine: MatchEngine, seat: int, callback: Callable) -> void:
	var cfg := _settings()
	var ep := parse_endpoint(str(cfg.get("mjai_endpoint")) if cfg != null else "")
	if not bool(ep.get("ok", false)):
		callback.call({})
		return
	var sess := _get_session(seat, ep)
	var evs := MjaiProtocol.collect_new_events(engine, seat, sess["proto"])
	if evs.is_empty():
		callback.call({})
		return
	_dispatch_events(sess, evs, true, func(mjai_resp: Dictionary):
		callback.call(MjaiProtocol.parse_claim_action(engine, seat, mjai_resp))
	)

func test_connection(raw_url: String, callback: Callable) -> void:
	var ep := parse_endpoint(raw_url)
	if not bool(ep.get("ok", false)):
		callback.call(false, str(ep.get("error", "invalid_url")))
		return
	var scheme: String = str(ep["scheme"])
	var timeout_at: float = float(Time.get_ticks_msec()) / 1000.0 + 3.0
	if scheme == "http" or scheme == "https":
		var hc := HTTPClient.new()
		var err := hc.connect_to_host(str(ep["host"]), int(ep["port"]), TLSOptions.client() if scheme == "https" else null)
		if err != OK:
			callback.call(false, "connect_err_%d" % err)
			return
		_active_requests.append({
			"kind": "probe_http",
			"http": hc,
			"ep": ep,
			"sent": false,
			"timeout_at": timeout_at,
			"callback": callback,
		})
	elif scheme == "tcp":
		var tcp := StreamPeerTCP.new()
		var err := tcp.connect_to_host(str(ep["host"]), int(ep["port"]))
		if err != OK:
			callback.call(false, "tcp_err_%d" % err)
			return
		_active_requests.append({
			"kind": "probe_tcp",
			"tcp": tcp,
			"timeout_at": timeout_at,
			"callback": callback,
		})
	else:
		var ws := WebSocketPeer.new()
		var err := ws.connect_to_url(str(ep["url"]))
		if err != OK:
			callback.call(false, "ws_err_%d" % err)
			return
		_active_requests.append({
			"kind": "probe_ws",
			"ws": ws,
			"timeout_at": timeout_at,
			"callback": callback,
		})

func _dispatch_events(sess: Dictionary, events: Array[Dictionary], want_reply: bool, on_done: Callable) -> void:
	var ep: Dictionary = sess["ep"]
	var scheme: String = str(ep["scheme"])
	var cfg := _settings()
	var timeout_sec: float = float(cfg.get("mjai_timeout_sec")) if cfg != null else 5.0
	var timeout_at: float = float(Time.get_ticks_msec()) / 1000.0 + maxf(0.5, timeout_sec)

	if scheme == "http" or scheme == "https":
		var hc := HTTPClient.new()
		var err := hc.connect_to_host(str(ep["host"]), int(ep["port"]), TLSOptions.client() if scheme == "https" else null)
		if err != OK:
			on_done.call({})
			return
		var payload := JSON.stringify({
			"seat": int(sess["seat"]),
			"game_id": _game_id,
			"events": events,
			"can_act": want_reply,
		})
		_active_requests.append({
			"kind": "http",
			"http": hc,
			"ep": ep,
			"seat": int(sess["seat"]),
			"body": payload,
			"sent": false,
			"resp_bytes": PackedByteArray(),
			"want_reply": want_reply,
			"timeout_at": timeout_at,
			"callback": on_done,
		})
	elif scheme == "tcp":
		if sess["tcp"] == null:
			var tcp := StreamPeerTCP.new()
			var err := tcp.connect_to_host(str(ep["host"]), int(ep["port"]))
			if err != OK:
				on_done.call({})
				return
			sess["tcp"] = tcp
			sess["rx_buf"] = ""
			sess["joined"] = false
		_active_requests.append({
			"kind": "tcp",
			"sess": sess,
			"events": events,
			"sent": false,
			"expected_replies": events.size(),
			"replies": [],
			"want_reply": want_reply,
			"timeout_at": timeout_at,
			"callback": on_done,
		})
	else:
		if sess["ws"] == null:
			var ws := WebSocketPeer.new()
			var err := ws.connect_to_url(str(ep["url"]))
			if err != OK:
				on_done.call({})
				return
			sess["ws"] = ws
		_active_requests.append({
			"kind": "ws",
			"sess": sess,
			"events": events,
			"sent": false,
			"expected_replies": events.size(),
			"replies": [],
			"want_reply": want_reply,
			"timeout_at": timeout_at,
			"callback": on_done,
		})

func _process(_delta: float) -> void:
	if _active_requests.is_empty():
		return
	var now: float = float(Time.get_ticks_msec()) / 1000.0
	var remaining: Array[Dictionary] = []
	for req in _active_requests:
		var done := false
		if now > float(req.get("timeout_at", 0.0)):
			_abort_req(req, "timeout")
			done = true
		else:
			match str(req.get("kind", "")):
				"http":
					done = _step_http_req(req)
				"tcp":
					done = _step_tcp_req(req)
				"ws":
					done = _step_ws_req(req)
				"probe_http":
					done = _step_probe_http(req)
				"probe_tcp":
					done = _step_probe_tcp(req)
				"probe_ws":
					done = _step_probe_ws(req)
				_:
					done = true
		if not done:
			remaining.append(req)
	_active_requests = remaining

func _abort_req(req: Dictionary, reason: String) -> void:
	var kind := str(req.get("kind", ""))
	if kind.begins_with("probe_"):
		if kind == "probe_http" and req.has("http"):
			(req["http"] as HTTPClient).close()
		elif kind == "probe_tcp" and req.has("tcp"):
			(req["tcp"] as StreamPeerTCP).disconnect_from_host()
		elif kind == "probe_ws" and req.has("ws"):
			(req["ws"] as WebSocketPeer).close()
		(req["callback"] as Callable).call(false, reason)
		return
	if kind == "http" and req.has("http"):
		(req["http"] as HTTPClient).close()
	elif req.has("sess"):
		_close_session_peer(req["sess"])
	(req["callback"] as Callable).call({})

func _extract_action_dict(parsed: Variant) -> Dictionary:
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	var d: Dictionary = parsed
	if d.has("action") and typeof(d["action"]) == TYPE_DICTIONARY:
		return d["action"]
	if d.has("type"):
		return d
	return {}

func _step_http_req(req: Dictionary) -> bool:
	var hc: HTTPClient = req["http"]
	hc.poll()
	var st := hc.get_status()
	if st == HTTPClient.STATUS_CANT_CONNECT or st == HTTPClient.STATUS_CANT_RESOLVE or st == HTTPClient.STATUS_CONNECTION_ERROR or st == HTTPClient.STATUS_TLS_HANDSHAKE_ERROR:
		hc.close()
		(req["callback"] as Callable).call({})
		return true
	if not bool(req["sent"]):
		if st == HTTPClient.STATUS_CONNECTED:
			var ep: Dictionary = req["ep"]
			var headers := PackedStringArray([
				"Content-Type: application/json",
				"X-MJAI-Seat: %d" % int(req["seat"]),
				"X-MJAI-Game-Id: %s" % _game_id,
			])
			var err := hc.request(HTTPClient.METHOD_POST, str(ep["path"]), headers, str(req["body"]))
			if err != OK:
				hc.close()
				(req["callback"] as Callable).call({})
				return true
			req["sent"] = true
		return false
	if st == HTTPClient.STATUS_BODY:
		var chunk := hc.read_response_body_chunk()
		if chunk.size() > 0:
			var buf: PackedByteArray = req["resp_bytes"]
			buf.append_array(chunk)
			req["resp_bytes"] = buf
		return false
	if st == HTTPClient.STATUS_CONNECTED or st == HTTPClient.STATUS_DISCONNECTED:
		var body_str := (req["resp_bytes"] as PackedByteArray).get_string_from_utf8()
		hc.close()
		if not bool(req["want_reply"]):
			(req["callback"] as Callable).call({})
			return true
		var parsed: Variant = JSON.parse_string(body_str)
		(req["callback"] as Callable).call(_extract_action_dict(parsed))
		return true
	return false

func _step_tcp_req(req: Dictionary) -> bool:
	var sess: Dictionary = req["sess"]
	var tcp: StreamPeerTCP = sess["tcp"]
	if tcp == null:
		(req["callback"] as Callable).call({})
		return true
	tcp.poll()
	var st := tcp.get_status()
	if st == StreamPeerTCP.STATUS_ERROR or st == StreamPeerTCP.STATUS_NONE:
		_close_session_peer(sess)
		(req["callback"] as Callable).call({})
		return true
	if st == StreamPeerTCP.STATUS_CONNECTING:
		return false

	# Read incoming lines first (handle possible initial "hello" handshake)
	var avail := tcp.get_available_bytes()
	if avail > 0:
		var got := tcp.get_utf8_string(avail)
		sess["rx_buf"] = str(sess["rx_buf"]) + got

	var rx: String = str(sess["rx_buf"])
	while rx.find("\n") != -1:
		var nl := rx.find("\n")
		var line := rx.substr(0, nl).strip_edges()
		rx = rx.substr(nl + 1)
		if line == "":
			continue
		var obj: Variant = JSON.parse_string(line)
		if typeof(obj) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = obj
		if str(d.get("type", "")) == "hello":
			var join_line := JSON.stringify({"type": "join", "name": "NMP_Seat_%d" % int(sess["seat"]), "room": _game_id}) + "\n"
			tcp.put_data(join_line.to_utf8_buffer())
			sess["joined"] = true
			continue
		if bool(req["sent"]):
			(req["replies"] as Array).append(_extract_action_dict(d))
	sess["rx_buf"] = rx

	if not bool(req["sent"]):
		var evs: Array = req["events"]
		var block := ""
		for ev in evs:
			block += JSON.stringify(ev) + "\n"
		var err := tcp.put_data(block.to_utf8_buffer())
		if err != OK:
			_close_session_peer(sess)
			(req["callback"] as Callable).call({})
			return true
		req["sent"] = true
		if not bool(req["want_reply"]):
			(req["callback"] as Callable).call({})
			return true
		return false

	var replies: Array = req["replies"]
	if replies.size() >= int(req["expected_replies"]):
		var last_act: Dictionary = replies[-1] if not replies.is_empty() else {}
		(req["callback"] as Callable).call(last_act)
		return true
	return false

func _step_ws_req(req: Dictionary) -> bool:
	var sess: Dictionary = req["sess"]
	var ws: WebSocketPeer = sess["ws"]
	if ws == null:
		(req["callback"] as Callable).call({})
		return true
	ws.poll()
	var st := ws.get_ready_state()
	if st == WebSocketPeer.STATE_CLOSED or st == WebSocketPeer.STATE_CLOSING:
		_close_session_peer(sess)
		(req["callback"] as Callable).call({})
		return true
	if st == WebSocketPeer.STATE_CONNECTING:
		return false

	if not bool(req["sent"]):
		for ev in req["events"]:
			ws.send_text(JSON.stringify(ev))
		req["sent"] = true
		if not bool(req["want_reply"]):
			(req["callback"] as Callable).call({})
			return true

	while ws.get_available_packet_count() > 0:
		var pkt := ws.get_packet().get_string_from_utf8()
		var obj: Variant = JSON.parse_string(pkt)
		if typeof(obj) == TYPE_DICTIONARY:
			var d: Dictionary = obj
			if str(d.get("type", "")) == "hello":
				ws.send_text(JSON.stringify({"type": "join", "name": "NMP_Seat_%d" % int(sess["seat"]), "room": _game_id}))
				continue
			(req["replies"] as Array).append(_extract_action_dict(d))

	var replies: Array = req["replies"]
	if replies.size() >= int(req["expected_replies"]):
		var last_act: Dictionary = replies[-1] if not replies.is_empty() else {}
		(req["callback"] as Callable).call(last_act)
		return true
	return false

func _step_probe_http(req: Dictionary) -> bool:
	var hc: HTTPClient = req["http"]
	hc.poll()
	var st := hc.get_status()
	if st == HTTPClient.STATUS_CANT_CONNECT or st == HTTPClient.STATUS_CANT_RESOLVE or st == HTTPClient.STATUS_CONNECTION_ERROR or st == HTTPClient.STATUS_TLS_HANDSHAKE_ERROR:
		hc.close()
		(req["callback"] as Callable).call(false, "http_connect_failed")
		return true
	if not bool(req["sent"]) and st == HTTPClient.STATUS_CONNECTED:
		var ep: Dictionary = req["ep"]
		var body := JSON.stringify({"type": "ping", "events": []})
		var err := hc.request(HTTPClient.METHOD_POST, str(ep["path"]), PackedStringArray(["Content-Type: application/json"]), body)
		if err != OK:
			hc.close()
			(req["callback"] as Callable).call(false, "http_request_err_%d" % err)
			return true
		req["sent"] = true
		return false
	if bool(req["sent"]) and (st == HTTPClient.STATUS_BODY or st == HTTPClient.STATUS_CONNECTED or st == HTTPClient.STATUS_DISCONNECTED):
		var code := hc.get_response_code()
		hc.close()
		if code > 0 and code < 500:
			(req["callback"] as Callable).call(true, "HTTP %d" % code)
		else:
			(req["callback"] as Callable).call(false, "HTTP %d" % code)
		return true
	return false

func _step_probe_tcp(req: Dictionary) -> bool:
	var tcp: StreamPeerTCP = req["tcp"]
	tcp.poll()
	var st := tcp.get_status()
	if st == StreamPeerTCP.STATUS_CONNECTED:
		tcp.disconnect_from_host()
		(req["callback"] as Callable).call(true, "TCP OK")
		return true
	if st == StreamPeerTCP.STATUS_ERROR or st == StreamPeerTCP.STATUS_NONE:
		tcp.disconnect_from_host()
		(req["callback"] as Callable).call(false, "tcp_connect_failed")
		return true
	return false

func _step_probe_ws(req: Dictionary) -> bool:
	var ws: WebSocketPeer = req["ws"]
	ws.poll()
	var st := ws.get_ready_state()
	if st == WebSocketPeer.STATE_OPEN:
		ws.close()
		(req["callback"] as Callable).call(true, "WS OK")
		return true
	if st == WebSocketPeer.STATE_CLOSED or st == WebSocketPeer.STATE_CLOSING:
		(req["callback"] as Callable).call(false, "ws_connect_failed")
		return true
	return false
