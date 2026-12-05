extends Node

signal snapshot(data: Dictionary)
signal reply_received(op: String, id: String, payload: Variant)
signal status_changed(kind: String, message: String)

const Records = preload("res://src/projection.gd")
const VERSION := 1
const POLL_SECONDS := 0.8
const RETRY_SECONDS := 2.0
const VERBS := {"pet": "pet", "greet": "attention", "play": "play"}

var descriptor := ""
var host := ""
var capabilities: Array = []
var known: Dictionary = {}
var entities: Dictionary = {}
var available := false
var state := "demo"
var protocol := ""
var http: HTTPRequest
var pending: Dictionary = {}
var active: Dictionary = {}
var verified: Dictionary = {}
var next_poll := 0.0

func _ready() -> void:
	if OS.has_feature("web"):
		return
	http = HTTPRequest.new()
	http.timeout = 3.0
	http.max_redirects = 0
	http.body_size_limit = 8 * 1024 * 1024
	http.accept_gzip = false
	http.request_completed.connect(_completed)
	add_child(http)

func open(path: String) -> void:
	if http == null or path.is_empty():
		return
	_reset_connection()
	descriptor = path
	_report("connecting", "Opening the local runtime…")

func demo() -> void:
	_reset_connection()
	_report("demo", "Sample village")

func _reset_connection() -> void:
	if http != null:
		http.cancel_request()
	active.clear()
	pending.clear()
	verified.clear()
	known.clear()
	entities.clear()
	capabilities.clear()
	descriptor = ""
	host = ""
	protocol = ""
	available = false
	next_poll = 0.0

func supports(feature: String) -> bool:
	return available and feature in capabilities

func submit(op: String, id: String, verb: String = "") -> bool:
	var building := op == "inspect"
	if not building and (op != "interact" or not VERBS.has(verb)):
		return false
	var cap := "building.inspect" if building else "resident." + verb
	var record: Dictionary = entities.get(("building:" if building else "familiar:") + id, {})
	if not supports(cap) or not pending.is_empty() or active.get("op") in ["inspect", "interact"] or record.is_empty():
		return false
	if building and not record.get("inspect", true) or not building and record.get("guest", false):
		return false
	pending = {"op": op, "id": id, "verb": verb}
	return true

func _process(delta: float) -> void:
	if descriptor.is_empty() or not active.is_empty():
		return
	next_poll -= delta
	if pending.is_empty() and next_poll > 0.0:
		return
	var endpoint := _read_endpoint()
	if endpoint.is_empty():
		_unavailable("Select a running runtime’s control.json with a numeric loopback URL and a local owner credential.")
		return
	if endpoint != verified and not pending.is_empty():
		_unavailable("The runtime connection changed. Wait for reconnection before trying this action again.")
		return
	if not pending.is_empty():
		var action := pending
		pending = {}
		_action_request(action, endpoint)
	else:
		_snapshot_request(endpoint)

func _read_endpoint() -> Dictionary:
	var file := FileAccess.open(descriptor, FileAccess.READ)
	if file == null or file.get_length() > 4096:
		return {}
	var parsed := _json_object(file.get_as_text())
	var url := Records.string(parsed.get("URL"))
	var token := Records.string(parsed.get("Token"))
	if not local_origin(url) or token.length() != 64 or not token.is_valid_hex_number(false):
		return {}
	return {"url": url, "token": token}

static func _json_object(text: String) -> Dictionary:
	var parsed := JSON.new()
	return Records.map(parsed.data) if parsed.parse(text) == OK else {}

static func local_origin(url: String) -> bool:
	var regex := RegEx.create_from_string("\\Ahttp://(127\\.0\\.0\\.1|\\[::1\\]):([0-9]{1,5})\\z")
	var matched := regex.search(url)
	if matched == null:
		return false
	var port := int(matched.get_string(2))
	return port > 0 and port <= 65535

func _snapshot_request(endpoint: Dictionary) -> void:
	if protocol == "local" and endpoint == verified and state == "live":
		_request("snapshot", "", "/local", {"Action": "status"}, endpoint)
	else:
		_request("snapshot", "", "/world/v1", {"version": VERSION, "op": "snapshot",
			"host": host if protocol == "world" else "", "known": known if protocol == "world" else {}}, endpoint)

func _action_request(action: Dictionary, endpoint: Dictionary) -> void:
	var op: String = action.op
	var id: String = action.id
	if protocol == "local":
		var payload := {"Action": "world", "Value": "house", "Other": id} if op == "inspect" else {
			"Action": "engage", "Value": VERBS[action.verb], "ID": id}
		_request(op, id, "/local", payload, endpoint)
	else:
		_request(op, id, "/world/v1", {"version": VERSION, "op": op, "host": host, "id": id, "verb": action.verb}, endpoint)

func _request(op: String, id: String, route: String, payload: Dictionary, endpoint: Dictionary) -> void:
	active = {"op": op, "id": id, "route": route, "endpoint": endpoint}
	var error := http.request(endpoint.url + route, ["Content-Type: application/json", "Authorization: Bearer " + endpoint.token],
		HTTPClient.METHOD_POST, JSON.stringify(payload))
	if error != OK:
		_unavailable("Could not reach the local runtime.")

func _report(kind: String, message: String) -> void:
	state = kind
	status_changed.emit(kind, message)

func _unavailable(message: String, kind: String = "offline") -> void:
	available = false
	next_poll = RETRY_SECONDS
	var intent := String(active.get("op", pending.get("op", "")))
	var id := String(active.get("id", pending.get("id", "")))
	active.clear()
	pending.clear()
	_report(kind, message)
	if intent in ["inspect", "interact"]:
		reply_received.emit(intent, id, {"error": message})

func _completed(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if active.is_empty():
		return
	var op: String = active.op
	var id: String = active.id
	var route: String = active.route
	var endpoint: Dictionary = active.endpoint
	if code == 401 or code == 403:
		_unavailable("Owner authentication failed. Reopen this runtime’s control.json.", "auth")
		return
	if result != HTTPRequest.RESULT_SUCCESS:
		_unavailable("Runtime unavailable. Reconnecting automatically.")
		return
	if op == "snapshot" and route == "/world/v1" and code == 404:
		_request("snapshot", "", "/local", {"Action": "status"}, endpoint)
		return
	var envelope := _json_object(body.get_string_from_utf8())
	var detail := Records.string(envelope.get("Error")).replace(endpoint.token, "[credential removed]").left(300)
	var data = envelope.get("Data")
	if op == "snapshot" and route == "/world/v1" and (detail.begins_with("unsupported world presentation version") or
			code == 200 and data is Dictionary and data.has("version") and data.version != VERSION):
		# A missing or incompatible endpoint is capability discovery, not an auth failure.
		_request("snapshot", "", "/local", {"Action": "status"}, endpoint)
		return
	if envelope.is_empty() or code >= 500 or (code == 200 and not envelope.has("Data")):
		_unavailable("The runtime returned an incomplete response. Reconnecting automatically.")
		return
	if code != 200 or not detail.is_empty():
		if op == "snapshot":
			_unavailable("The runtime refused the household snapshot.", "incompatible")
		else:
			active = {}
			reply_received.emit(op, id, {"error": detail if not detail.is_empty() else "The runtime refused this request."})
		return
	if op != "snapshot":
		active = {}
		if op == "inspect":
			data = Records.legacy_room(Records.map(data), id) if route == "/local" else Records.map(data)
			if data.is_empty():
				data = {"error": "The runtime did not return this interior."}
		elif not data is String or data.is_empty():
			data = {"error": "The runtime did not acknowledge the interaction."}
		reply_received.emit(op, id, data)
		next_poll = 0.0
		return
	var view := Records.map(data)
	if route == "/local":
		view = _legacy_delta(Records.legacy_snapshot(view))
	else:
		view = _modern_delta(view)
	if view.is_empty():
		_unavailable("Unrecognised household snapshot. Keeping the last received view.", "incompatible")
		return
	_apply_snapshot(view, endpoint, "local" if route == "/local" else "world")

func _legacy_delta(data: Dictionary) -> Dictionary:
	if data.is_empty():
		return {}
	var reset: bool = host != data.host or protocol != "local"
	var records: Dictionary = data.records
	var changes: Array = []
	var removed: Array = []
	for key in records:
		var stamp := JSON.stringify(records[key]).sha256_text()
		if reset or known.get(key) != stamp:
			changes.append({"key": key, "stamp": stamp, "value": records[key]})
	if not reset:
		for key in known:
			if not records.has(key):
				removed.append(key)
	data.erase("records")
	data.merge({"reset": reset, "changes": changes, "removed": removed})
	return data

func _modern_delta(data: Dictionary) -> Dictionary:
	if data.get("version") != VERSION or Records.string(data.get("host")).is_empty() or not data.get("capabilities") is Array:
		return {}
	if not data.get("changes") is Array or not data.get("removed") is Array:
		return {}
	if (host != data.host or protocol == "local") and data.get("reset") != true:
		return {}
	var changes: Array = []
	for value in data.changes:
		var change := Records.map(value)
		var record := Records.map(change.get("value"))
		var type := Records.string(record.get("type"))
		if not type in Records.TYPES:
			if not type.is_empty():
				continue # New record types do not prevent known records from rendering.
			return {}
		var id := Records.string(record.get("id"))
		if id.is_empty() or change.get("key") != type + ":" + id or Records.string(change.get("stamp")).is_empty():
			return {}
		changes.append({"key": change.key, "stamp": change.stamp, "value": Records.modern_entity(record)})
	return {"host": data.host, "name": Records.string(data.get("name"), "Local household"),
		"runtime": Records.string(data.get("runtime")), "paused": data.get("paused") == true,
		"capabilities": data.capabilities, "reset": data.get("reset") == true,
		"changes": changes, "removed": data.removed.filter(func(key): return key is String)}

func _apply_snapshot(data: Dictionary, endpoint: Dictionary, mode: String) -> void:
	if data.reset:
		known.clear()
		entities.clear()
	for key in data.removed:
		known.erase(key)
		entities.erase(key)
	for change in data.changes:
		known[change.key] = change.stamp
		entities[change.key] = change.value
	host = data.host
	capabilities = data.capabilities
	protocol = mode
	verified = endpoint
	available = true
	active = {}
	next_poll = POLL_SECONDS
	_report("live", data.name + (" · v" + data.runtime if not data.runtime.is_empty() else "") +
		(" · Local API" if mode == "local" else " · World API"))
	snapshot.emit(data)
