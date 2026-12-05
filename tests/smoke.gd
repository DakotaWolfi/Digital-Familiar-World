extends SceneTree

const Art = preload("res://src/art.gd")
const Village = preload("res://scenes/village.tscn")
const RuntimeLink = preload("res://src/runtime_link.gd")

var village: Node3D
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(assertion: bool, message: String) -> void:
	if not assertion:
		printerr("FAIL: " + message)
		failures += 1

func reached(predicate: Callable, seconds: float = 7.0) -> bool:
	var until := Time.get_ticks_msec() + int(seconds * 1000)
	while Time.get_ticks_msec() < until:
		if predicate.call():
			return true
		await create_timer(0.06).timeout
	return false

func mark(file: String) -> void:
	var handle := FileAccess.open(file, FileAccess.WRITE)
	if handle:
		handle.store_string("ok\n")

func run() -> void:
	village = Village.instantiate()
	village.auto_launch = false
	root.add_child(village)
	await process_frame
	check(RuntimeLink.local_origin("http://127.0.0.1:8080"), "numeric loopback is supported")
	check(RuntimeLink.local_origin("http://[::1]:8080"), "IPv6 loopback is supported")
	for invalid in ["https://127.0.0.1:8080", "http://127.0.0.1:80@public.invalid", "http://10.1.1.1:80", "http://127.0.0.1:65536", "http://127.0.0.1:80/path"]:
		check(not RuntimeLink.local_origin(invalid), "credentials cannot leave loopback: " + invalid)
	check(village.sample and village.entities.size() == 9, "standalone sample loads nine synthetic entities")
	check(village.actors.size() == village.entities.size(), "one render node per identity")
	var site := Node3D.new()
	var initial := Art.cabin(site, {"kind": "den"})
	var advanced := Art.cabin(site, {"kind": "den", "progress": 80})
	var completed := Art.cabin(site, {"kind": "den", "progress": 100})
	check(initial.get_child_count() < advanced.get_child_count() and advanced.get_child_count() < completed.get_child_count(),
		"omitted initial progress and later stages show different construction meshes")
	check(Art.is_communal("playground"), "shared playground is recognized as communal")
	site.free()
	village.select("familiar:fern")
	village.action("pet")
	check(village.result_line.contains("Leans"), "sample interaction acknowledgement")
	var before_yaw: float = village.yaw
	var drag := InputEventMouseButton.new()
	drag.button_index = MOUSE_BUTTON_RIGHT
	drag.pressed = true
	village._unhandled_input(drag)
	var move := InputEventMouseMotion.new()
	move.relative = Vector2(18, 8)
	village._unhandled_input(move)
	check(village.yaw != before_yaw, "camera orbits on right drag")
	village.focus_selection()
	check(village.zoom <= 13.0, "selection focuses camera")
	village.select("building:fern-home")
	village.action("room")
	check(village.interior.visible and village.room_furniture.get_child_count() == 5, "cottage displays its installed furniture")
	village.exit_room()
	village.hud.apply_preset(2)
	village.hud.apply_avatar()
	check(village.walking and village.avatar.data.name == "Copper" and village.avatar.data.kind == "fox", "avatar preset and visibility")
	check(village.entities.size() == 9 and village.actors.size() == 9, "avatar does not enter simulation roster")
	check(not village.walkable(village.actors["building:fern-home"].position), "avatar cannot walk through the cottage")
	village.toggle_avatar()
	check(not village.avatar.visible, "spectator mode hides avatar")
	village.set_quality(2)
	check(not village.sun.shadow_enabled, "low power setting disables dynamic shadows")
	var pixel_surface := Node3D.new()
	Art.pixel_tile(pixel_surface, {"PixelSize": 8, "Pixels": "004080".repeat(63) + "ff00ff"})
	var rgb := "004080".repeat(63) + "ff00ff"
	var image := Art.rgb_image({"PixelSize": 8, "Pixels": rgb})
	check(image != null and image.get_size() == Vector2i(8, 8) and image.get_data().hex_encode() == rgb,
		"8×8 fragments preserve every source byte")
	check(pixel_surface.get_child(0).mesh is QuadMesh, "8×8 fragments use a texture quad")
	pixel_surface.free()
	var endpoint := ""
	var markers := ""
	var profile := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--endpoint="):
			endpoint = arg.trim_prefix("--endpoint=")
		if arg.begins_with("--markers="):
			markers = arg.trim_prefix("--markers=")
		if arg.begins_with("--profile="):
			profile = arg.trim_prefix("--profile=")
	if not endpoint.is_empty():
		await live_round_trip(endpoint, markers, profile)
	if failures == 0:
		print("Godot world smoke passed.")
	quit(1 if failures else 0)

func live_round_trip(endpoint: String, markers: String, profile: String) -> void:
	village.connect_live(endpoint)
	if not await reached(func(): return village.live and not village.entities.is_empty()):
		check(false, "viewer connected to " + profile + " runtime")
		return
	var pet := ""
	var home := ""
	var gallery := ""
	for key in village.entities:
		var record: Dictionary = village.entities[key]
		if record.name == "Maple":
			pet = key
		if record.type == "building":
			if record.kind == "community gallery":
				gallery = key
			elif record.kind == "den":
				home = key
	check(village.link.protocol == ("world" if profile == "modern" else "local"), "preferred supported API")
	check(not pet.is_empty() and not village.entities.has("familiar:fern"), "authoritative IDs replace sample")
	if pet.is_empty():
		return
	var pet_node: Node3D = village.actors[pet]
	var supports_furnishings := profile in ["interior", "artwork", "modern"]
	village.select(pet)
	if profile == "roster":
		check(village.entities.size() == 1 and not village.hud.pet_button.visible, "early runtime shows residents without unsupported verbs")
		check(not village.link.submit("interact", village.entities[pet].id, "pet"), "worker rejects unsupported verbs")
	else:
		check(village.hud.pet_button.visible, "living runtime exposes owner petting")
		village.action("pet")
		check(await reached(func(): return village.entities[pet].activity == "being petted"), "authoritative pet activity")
		check(village.actors[pet] == pet_node, "activity update reuses the same node")
	if profile == "construction":
		check(not home.is_empty() and village.entities[home].progress < 100 and not village.link.supports("building.inspect"),
			"older constructions are visible without interiors")
	if supports_furnishings:
		check(not home.is_empty(), "completed house is present")
		if not home.is_empty():
			village.select(home)
			village.action("room")
			check(await reached(func(): return village.room_key == home), "viewer fetched live stored and installed records")
			if village.room_key == home:
				check(village.room.items.size() == 2 and village.room_furniture.get_child_count() == 1,
					"only installed live possessions become furnishings")
				village.exit_room()
	if profile == "artwork":
		check(not gallery.is_empty(), "communal gallery is present")
		if not gallery.is_empty():
			village.select(gallery)
			village.action("room")
			check(await reached(func(): return village.room_key == gallery), "viewer inspected the gallery")
			if village.room_key == gallery:
				check(village.room.artwork.size() == 2 and village.room_furniture.get_child_count() == 2,
					"separate painting and mosaic have physical displays")
				for item in village.room.items:
					var pixels := Art.rgb_image(item)
					check(pixels != null and pixels.get_data().hex_encode() == item.Pixels, "live RGB byte round-trip")
				village.exit_room()
	if not markers.is_empty():
		mark(markers.path_join("running"))
		check(await reached(func(): return village.link.state == "offline", 14.0), "viewer detects server loss")
		check(village.entities.has(pet) and not village.link.submit("interact", village.entities[pet].id, "pet"),
			"retained live snapshot refuses offline mutations")
		mark(markers.path_join("offline"))
		check(await reached(func(): return village.live, 18.0), "viewer reconnects after restart")
		check(village.actors.get(pet) == pet_node, "reconnect retains identity without creating a duplicate")
		mark(markers.path_join("reconnected"))
