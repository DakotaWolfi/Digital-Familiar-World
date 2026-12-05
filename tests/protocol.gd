extends SceneTree

const Link = preload("res://src/runtime_link.gd")

func _initialize() -> void:
	call_deferred("run")

func reached(predicate: Callable) -> bool:
	for attempt in 100:
		if predicate.call():
			return true
		await create_timer(0.06).timeout
	return false

func require(condition: bool, message: String) -> bool:
	if not condition:
		printerr("Protocol regression: " + message)
		quit(1)
	return condition

func run() -> void:
	var link := Link.new()
	root.add_child(link)
	var args := OS.get_cmdline_user_args()
	link.open(args[0])
	if not require(await reached(func(): return link.state == "auth"), "authorization failure was surfaced"):
		return
	link.open(args[1])
	if not require(await reached(func(): return link.state == "offline"), "redirect was blocked"):
		return
	link.open(args[2])
	if not require(await reached(func(): return link.available), "unknown World API version fell back to local status"):
		return
	if not require(link.protocol == "local" and link.entities.has("familiar:early")
			and not link.submit("interact", "early", "pet"), "missing features stay disabled"):
		return
	if not require(await reached(func(): return not link.available), "invalid snapshot entered read-only mode"):
		return
	if not require(link.entities.has("familiar:early"), "invalid snapshot did not delete coherent records"):
		return
	if not require(await reached(func(): return link.available and link.host == "second"), "reconnected after malformed response"):
		return
	if not require(link.entities.keys() == ["familiar:later"], "changed host replaced the previous household"):
		return
	link.open(args[3])
	if not require(await reached(func(): return link.available), "supported World API still takes precedence"):
		return
	if not require(link.protocol == "world" and link.entities.keys() == ["familiar:known"]
			and not link.supports("resident.pet"), "unknown modern fields and entity types were ignored"):
		return
	print("Protocol smoke passed.")
	quit()
