extends RefCounted

# Use the device selected by the rendering backend. Vendor names alone
# cannot distinguish integrated and dedicated adapters.
static func classify(kind: int) -> String:
	match kind:
		RenderingDevice.DEVICE_TYPE_DISCRETE_GPU:
			return "DEDICATED GPU"
		RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU:
			return "INTEGRATED GPU"
		RenderingDevice.DEVICE_TYPE_CPU:
			return "CPU SOFTWARE RENDERER"
		RenderingDevice.DEVICE_TYPE_VIRTUAL_GPU:
			return "VIRTUAL GPU"
	return "GPU TYPE UNAVAILABLE"


static func supports_sync() -> bool:
	return OS.get_name() in ["Windows", "Linux", "macOS", "FreeBSD"] and DisplayServer.get_name() != "headless"


static func sync_mode(enabled: bool) -> int:
	return DisplayServer.VSYNC_ENABLED if enabled else DisplayServer.VSYNC_DISABLED


static func sync_text() -> String:
	if not supports_sync():
		return "System controlled"
	return "Off" if DisplayServer.window_get_vsync_mode() == DisplayServer.VSYNC_DISABLED else "On"


static func report() -> Dictionary:
	var model := RenderingServer.get_video_adapter_name().strip_edges()
	var kind := RenderingServer.get_video_adapter_type()
	var hint := "The game is using the adapter shown here."
	var warn := kind in [RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU, RenderingDevice.DEVICE_TYPE_CPU]
	if warn and OS.get_name() == "Windows":
		hint = "To switch, open Windows Settings → System → Display → Graphics. Add GremlinSlayer.exe, choose High performance and restart the game."
	elif warn:
		hint = "To switch, select the high-performance adapter in your system graphics settings and restart."
	elif kind == RenderingDevice.DEVICE_TYPE_OTHER or model.is_empty():
		hint = "This renderer cannot confirm the GPU type. Check the active adapter in your system graphics tools."
	return {"name": model if not model.is_empty() else "Adapter unavailable",
		"class": classify(kind), "warn": warn, "hint": hint,
		"driver": RenderingServer.get_current_rendering_driver_name().to_upper()}
