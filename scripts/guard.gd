# Settings, safe back-button handling and a report when the last session ended without closing properly.
extends RefCounted

const SESSION = "user://session.json"
const SETTINGS = "user://settings.cfg"

static var _last_back := -10000

static func high_quality() -> bool:
	var c = ConfigFile.new()
	return c.load(SETTINGS) == OK and c.get_value("graphics", "high", false)

static func set_high_quality(value: bool) -> void:
	var c = ConfigFile.new()
	c.load(SETTINGS)
	c.set_value("graphics", "high", value)
	c.save(SETTINGS)

# True on the second back press within two seconds, so an edge swipe never closes the game.
static func confirm_exit() -> bool:
	var now = Time.get_ticks_msec()
	var yes = now - _last_back < 2000
	_last_back = now
	return yes

static func note(action: String) -> void:
	var f = FileAccess.open(SESSION, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"action": action, "time": Time.get_datetime_string_from_system(),
			"memory_mb": int(OS.get_static_memory_usage() / 1048576), "fps": Engine.get_frames_per_second()}))

static func clean_exit() -> void:
	if FileAccess.file_exists(SESSION):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SESSION))

# Empty when the last session closed normally.
static func crash_report() -> String:
	if not FileAccess.file_exists(SESSION):
		return ""
	var text = "World Lite crash report\nDevice: %s\nAndroid: %s\nGPU: %s\nRenderer: %s\nLast: %s\n" % [OS.get_model_name(), OS.get_version(),
		RenderingServer.get_video_adapter_name(), RenderingServer.get_current_rendering_method(), FileAccess.get_file_as_string(SESSION)]
	var logs = DirAccess.get_files_at("user://logs") if DirAccess.dir_exists_absolute("user://logs") else PackedStringArray()
	var old := []
	for name in logs:
		if name != "godot.log":
			old.append(name)
	old.sort()
	if not old.is_empty():
		var lines = FileAccess.get_file_as_string("user://logs/" + old.back()).split("\n")
		text += "Log:\n" + "\n".join(lines.slice(max(0, lines.size() - 25)))
	return text
