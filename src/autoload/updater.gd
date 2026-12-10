extends Node
## Boot-time hot-patch loader & runtime update manager.
## Registered FIRST in [autoload] and kept dependency-free so _init() can mount
## a verified resource pack before any other autoload loads scripts or data.

signal status_changed

const REPO := "xuda-ye-math/Mahjong"
const MANIFEST_URL := "https://github.com/xuda-ye-math/Mahjong/releases/latest/download/update.json"
const RELEASES_URL := "https://github.com/xuda-ye-math/Mahjong/releases/latest"
const DEFAULT_DIR := "user://updates"
const MAX_BOOT_ATTEMPTS := 3
const VERSION_RES_PATH := "res://data/version.json"

var base_version: String = "0.0.0"
var current_version: String = "0.0.0"
var patch_version: String = ""
var patch_active: bool = false
var status: String = "idle" ## idle | checking | up_to_date | available | downloading | ready | error | opened
var status_detail: String = ""
var last_error_kind: String = "" ## "" | "check" | "download"
var latest_manifest: Dictionary = {}

var _http: HTTPRequest
var _req_mode: String = "" ## "" | "manifest" | "download"
var _dir: String = DEFAULT_DIR
var _manifest_url: String = MANIFEST_URL
var _download_tmp: String = ""
var _download_final: String = ""

static func _strip_v(ver: String) -> String:
	var s := ver.strip_edges()
	if s.begins_with("v") or s.begins_with("V"):
		s = s.substr(1)
	var plus_idx := s.find("+")
	if plus_idx != -1:
		s = s.substr(0, plus_idx)
	var dash_idx := s.find("-")
	if dash_idx != -1:
		s = s.substr(0, dash_idx)
	return s

static func compare_versions(a: String, b: String) -> int:
	var pa := _strip_v(a).split(".")
	var pb := _strip_v(b).split(".")
	var n := maxi(pa.size(), pb.size())
	for i in range(n):
		var va: int = int(pa[i]) if i < pa.size() and pa[i].is_valid_int() else 0
		var vb: int = int(pb[i]) if i < pb.size() and pb[i].is_valid_int() else 0
		if va < vb:
			return -1
		if va > vb:
			return 1
	return 0

static func engine_version_string() -> String:
	var vi := Engine.get_version_info()
	return "%d.%d.%d" % [int(vi.get("major", 0)), int(vi.get("minor", 0)), int(vi.get("patch", 0))]

static func is_patch_compatible(manifest: Dictionary, base: String, engine: String) -> bool:
	var target_ver := str(manifest.get("version", "")).strip_edges()
	if target_ver == "" or compare_versions(target_ver, base) <= 0:
		return false
	var patch_val = manifest.get("patch", null)
	if typeof(patch_val) != TYPE_DICTIONARY:
		return false
	var patch: Dictionary = patch_val
	var url := str(patch.get("url", "")).strip_edges()
	var sha := str(patch.get("sha256", "")).strip_edges()
	if url == "" or sha == "":
		return false
	var req_engine := str(patch.get("engine", "")).strip_edges()
	if req_engine != "" and req_engine != engine:
		return false
	var bases = patch.get("base_versions", [])
	if typeof(bases) != TYPE_ARRAY:
		return false
	for b in bases:
		if str(b).strip_edges() == base:
			return true
	return false

static func read_version_file() -> String:
	if not FileAccess.file_exists(VERSION_RES_PATH):
		return "0.0.0"
	var txt := FileAccess.get_file_as_string(VERSION_RES_PATH)
	var parsed = JSON.parse_string(txt)
	if typeof(parsed) == TYPE_DICTIONARY:
		var ver := str((parsed as Dictionary).get("version", "")).strip_edges()
		if ver != "":
			return ver
	return "0.0.0"

func _init() -> void:
	var env_dir := OS.get_environment("NMP_UPDATE_DIR").strip_edges()
	_dir = env_dir if env_dir != "" else DEFAULT_DIR
	var env_url := OS.get_environment("NMP_UPDATE_MANIFEST_URL").strip_edges()
	_manifest_url = env_url if env_url != "" else MANIFEST_URL
	_ensure_dir(_dir)

	base_version = read_version_file()
	current_version = base_version

	var active_file := ""
	var state := _read_state()
	if not state.is_empty():
		var st_ver := str(state.get("version", "")).strip_edges()
		var st_file := str(state.get("file", "")).strip_edges()
		var st_base := str(state.get("base", "")).strip_edges()
		var st_eng := str(state.get("engine", "")).strip_edges()
		var attempts: int = int(state.get("boot_attempts", 0))
		var pck_path := _dir.path_join(st_file) if st_file != "" else ""
		var can_boot := (
			st_file != ""
			and FileAccess.file_exists(pck_path)
			and st_base == base_version
			and st_eng == engine_version_string()
			and compare_versions(st_ver, base_version) > 0
			and attempts < MAX_BOOT_ATTEMPTS
		)
		if can_boot:
			state["boot_attempts"] = attempts + 1
			_write_state(state)
			var mounted := ProjectSettings.load_resource_pack(ProjectSettings.globalize_path(pck_path), true)
			if mounted:
				patch_active = true
				patch_version = st_ver
				active_file = st_file
				var patched_ver := read_version_file()
				current_version = patched_ver if patched_ver != "0.0.0" else st_ver
			else:
				_remove_file(_state_path())
		else:
			_remove_file(_state_path())

	_cleanup_dir(active_file)

func _ready() -> void:
	_http = HTTPRequest.new()
	_http.use_threads = true
	add_child(_http)
	_http.request_completed.connect(_on_request_completed)

func mark_boot_ok() -> void:
	if not patch_active:
		return
	var state := _read_state()
	if state.is_empty():
		return
	if int(state.get("boot_attempts", 0)) != 0:
		state["boot_attempts"] = 0
		_write_state(state)

func check_for_updates() -> void:
	if status == "checking" or status == "downloading":
		return
	if _http == null:
		return
	status = "checking"
	status_detail = ""
	last_error_kind = ""
	status_changed.emit()

	_req_mode = "manifest"
	_http.timeout = 15.0
	_http.download_file = ""
	var err := _http.request(_manifest_url, PackedStringArray(["User-Agent: NeonMahjongParlor/" + current_version]))
	if err != OK:
		_req_mode = ""
		status = "error"
		last_error_kind = "check"
		status_detail = "req %d" % err
		status_changed.emit()

func can_hot_patch() -> bool:
	return is_patch_compatible(latest_manifest, base_version, engine_version_string())

func start_update() -> void:
	if status != "available":
		return
	if can_hot_patch():
		if _http == null:
			return
		var ver := _strip_v(str(latest_manifest.get("version", "")))
		var patch: Dictionary = latest_manifest["patch"]
		var patch_url := str(patch.get("url", "")).strip_edges()
		_ensure_dir(_dir)
		_download_final = _dir.path_join("patch_%s.pck" % ver)
		_download_tmp = _download_final + ".part"
		_remove_file(_download_tmp)

		status = "downloading"
		status_detail = ""
		last_error_kind = ""
		status_changed.emit()

		_req_mode = "download"
		_http.timeout = 0.0
		_http.download_file = _download_tmp
		var err := _http.request(patch_url, PackedStringArray(["User-Agent: NeonMahjongParlor/" + current_version]))
		if err != OK:
			_req_mode = ""
			_http.download_file = ""
			_remove_file(_download_tmp)
			status = "error"
			last_error_kind = "download"
			status_detail = "req %d" % err
			status_changed.emit()
	else:
		var target_url := RELEASES_URL
		var full_val = latest_manifest.get("full", null)
		if typeof(full_val) == TYPE_DICTIONARY:
			var u := str((full_val as Dictionary).get("url", "")).strip_edges()
			if u != "":
				target_url = u
		OS.shell_open(target_url)
		status = "opened"
		status_detail = target_url
		last_error_kind = ""
		status_changed.emit()

func get_progress() -> float:
	if _http == null or status != "downloading":
		return 0.0
	var total := _http.get_body_size()
	if total <= 0:
		return 0.0
	return clampf(float(_http.get_downloaded_bytes()) / float(total), 0.0, 1.0)

func restart_to_apply() -> void:
	OS.set_restart_on_exit(true, OS.get_cmdline_args())
	get_tree().quit()

func get_release_notes(locale: String) -> String:
	var notes_val = latest_manifest.get("notes", null)
	if typeof(notes_val) == TYPE_STRING:
		return str(notes_val).strip_edges()
	if typeof(notes_val) != TYPE_DICTIONARY:
		return ""
	var notes: Dictionary = notes_val
	for k: String in [locale, "zh_CN", "en"]:
		if notes.has(k) and str(notes[k]).strip_edges() != "":
			return str(notes[k]).strip_edges()
	for k in notes.keys():
		var v := str(notes[k]).strip_edges()
		if v != "":
			return v
	return ""

func set_overrides_for_test(dir: String, manifest_url: String) -> void:
	_cancel_inflight()
	_dir = dir if dir != "" else DEFAULT_DIR
	_manifest_url = manifest_url if manifest_url != "" else MANIFEST_URL
	_ensure_dir(_dir)
	status = "idle"
	status_detail = ""
	last_error_kind = ""
	latest_manifest = {}
	status_changed.emit()

func clear_test_overrides() -> void:
	_cancel_inflight()
	var env_dir := OS.get_environment("NMP_UPDATE_DIR").strip_edges()
	_dir = env_dir if env_dir != "" else DEFAULT_DIR
	var env_url := OS.get_environment("NMP_UPDATE_MANIFEST_URL").strip_edges()
	_manifest_url = env_url if env_url != "" else MANIFEST_URL
	status = "idle"
	status_detail = ""
	last_error_kind = ""
	latest_manifest = {}
	status_changed.emit()

func _cancel_inflight() -> void:
	_req_mode = ""
	if _http != null:
		_http.cancel_request()
		_http.download_file = ""
	_remove_file(_download_tmp)

func _on_request_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	var mode := _req_mode
	_req_mode = ""
	if _http != null:
		_http.download_file = ""

	if mode == "manifest":
		_handle_manifest_response(result, response_code, body)
	elif mode == "download":
		_handle_download_response(result, response_code)

func _handle_manifest_response(result: int, response_code: int, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS:
		status = "error"
		last_error_kind = "check"
		status_detail = "network %d" % result
		status_changed.emit()
		return
	if response_code != 200:
		status = "error"
		last_error_kind = "check"
		status_detail = "HTTP %d" % response_code
		status_changed.emit()
		return
	var parsed = JSON.parse_string(body.get_string_from_utf8())
	if typeof(parsed) != TYPE_DICTIONARY:
		status = "error"
		last_error_kind = "check"
		status_detail = "bad manifest"
		status_changed.emit()
		return
	var mf: Dictionary = parsed
	var remote_ver := str(mf.get("version", "")).strip_edges()
	if remote_ver == "":
		status = "error"
		last_error_kind = "check"
		status_detail = "bad manifest"
		status_changed.emit()
		return
	latest_manifest = mf
	last_error_kind = ""
	if compare_versions(remote_ver, current_version) > 0:
		status = "available"
		status_detail = _strip_v(remote_ver)
	else:
		status = "up_to_date"
		status_detail = _strip_v(current_version)
	status_changed.emit()

func _handle_download_response(result: int, response_code: int) -> void:
	if result != HTTPRequest.RESULT_SUCCESS:
		_remove_file(_download_tmp)
		status = "error"
		last_error_kind = "download"
		status_detail = "network %d" % result
		status_changed.emit()
		return
	if response_code != 200:
		_remove_file(_download_tmp)
		status = "error"
		last_error_kind = "download"
		status_detail = "HTTP %d" % response_code
		status_changed.emit()
		return
	if not FileAccess.file_exists(_download_tmp):
		status = "error"
		last_error_kind = "download"
		status_detail = "missing file"
		status_changed.emit()
		return

	var patch: Dictionary = latest_manifest.get("patch", {})
	var expected_size: int = int(patch.get("size", 0))
	if expected_size > 0:
		var rf := FileAccess.open(_download_tmp, FileAccess.READ)
		var actual_size: int = rf.get_length() if rf != null else -1
		if rf != null:
			rf.close()
		if actual_size != expected_size:
			_remove_file(_download_tmp)
			status = "error"
			last_error_kind = "download"
			status_detail = "size mismatch"
			status_changed.emit()
			return

	var expected_sha := str(patch.get("sha256", "")).strip_edges().to_lower()
	var actual_sha := FileAccess.get_sha256(_download_tmp).to_lower()
	if expected_sha == "" or actual_sha != expected_sha:
		_remove_file(_download_tmp)
		status = "error"
		last_error_kind = "download"
		status_detail = "sha256 mismatch"
		status_changed.emit()
		return

	_remove_file(_download_final)
	var rerr := DirAccess.rename_absolute(ProjectSettings.globalize_path(_download_tmp), ProjectSettings.globalize_path(_download_final))
	if rerr != OK:
		_remove_file(_download_tmp)
		status = "error"
		last_error_kind = "download"
		status_detail = "rename %d" % rerr
		status_changed.emit()
		return

	var ver := _strip_v(str(latest_manifest.get("version", "")))
	var state := {
		"version": ver,
		"file": _download_final.get_file(),
		"sha256": actual_sha,
		"base": base_version,
		"engine": engine_version_string(),
		"boot_attempts": 0,
	}
	if not _write_state(state):
		status = "error"
		last_error_kind = "download"
		status_detail = "state write failed"
		status_changed.emit()
		return

	status = "ready"
	status_detail = ver
	last_error_kind = ""
	status_changed.emit()

func _state_path() -> String:
	return _dir.path_join("state.json")

func _ensure_dir(path: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path))

func _read_state() -> Dictionary:
	var sp := _state_path()
	if not FileAccess.file_exists(sp):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(sp))
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}

func _write_state(state: Dictionary) -> bool:
	_ensure_dir(_dir)
	var f := FileAccess.open(_state_path(), FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(state, "\t") + "\n")
	f.close()
	return true

func _remove_file(path: String) -> void:
	if path != "" and FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func _cleanup_dir(keep_file: String) -> void:
	var d := DirAccess.open(_dir)
	if d == null:
		return
	d.list_dir_begin()
	var fn := d.get_next()
	while fn != "":
		if not d.current_is_dir():
			if (fn.ends_with(".pck") or fn.ends_with(".part")) and fn != keep_file:
				_remove_file(_dir.path_join(fn))
		fn = d.get_next()
	d.list_dir_end()
