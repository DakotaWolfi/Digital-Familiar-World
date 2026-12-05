extends RefCounted
## Translates read-only runtime responses into the viewer's presentation records.

const TYPES := ["familiar", "building", "object"]
const SPECIES := ["wolf", "fox", "cat", "dragon", "sabertooth", "snow-leopard", "panther", "cheetah", "dog"]

static func map(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}

static func list(value: Variant) -> Array:
	return value if value is Array else []

static func string(value: Variant, fallback: String = "") -> String:
	return value if value is String else fallback

static func number(value: Variant, fallback: int = 0) -> int:
	return int(value) if value is int or (value is float and is_finite(value)) else fallback

static func point(x: Variant, y: Variant) -> Array:
	if (x is int or x is float) and (y is int or y is float) and is_finite(x) and is_finite(y):
		return [clampi(int(x), 0, 1000), clampi(int(y), 0, 1000)]
	return []

static func item(source: Dictionary) -> Dictionary:
	var record := {}
	for key in ["ID", "Name", "Kind", "State", "Owner", "OwnerLabel", "Interior", "PixelSize", "Pixels"]:
		if source.has(key) and source[key] != null:
			record[key] = source[key]
	return record

static func legacy_snapshot(data: Dictionary) -> Dictionary:
	var source := map(data.get("Host"))
	var host := string(source.get("ID"))
	var residents = data.get("Residents")
	if host.is_empty() or not data.has("Residents") or (residents != null and not residents is Array):
		return {}
	var records := {}
	var features := []
	for field in ["Residents", "Guests"]:
		for value in list(data.get(field)):
			var f := map(value)
			var id := string(f.get("ID"))
			if id.is_empty():
				continue
			var guest: bool = field == "Guests" or f.get("Guest") is Dictionary
			var scene := map(f.get("Scene"))
			if not guest and f.get("Scene") is Dictionary:
				# Released living runtimes expose Scene together with owner engage verbs.
				features = ["resident.pet", "resident.greet", "resident.play"]
			var appearance := string(f.get("Appearance"))
			var kind := string(f.get("Species"), appearance.to_lower())
			var entry := {"id": id, "type": "familiar", "name": string(f.get("Name"), "Familiar"),
				"kind": kind if kind in SPECIES else "wolf", "appearance": appearance,
				"personality": string(f.get("Personality")), "emotion": string(f.get("Emotion")),
				"activity": string(f.get("Activity")), "guest": guest, "inside": string(scene.get("Inside"))}
			var position := list(f.get("Position"))
			if position.size() == 2:
				entry["point"] = point(position[0], position[1])
			if scene.get("HasTarget", false) == true:
				entry["target"] = point(scene.get("X"), scene.get("Y"))
			if f.get("SpeechMode") != "disabled":
				entry["speech"] = string(scene.get("Speech"))
				entry["spoken_at"] = number(scene.get("SpokenAt"))
			if f.get("Palette") is Array:
				entry["palette"] = f.Palette
			if f.get("Collar") is Dictionary:
				entry["collar"] = f.Collar
			if scene.get("Carry") is Dictionary:
				entry["carrying"] = item(scene.Carry)
			records["familiar:" + id] = entry
	for value in list(data.get("Objects")):
		var obj := map(value)
		var id := string(obj.get("ID"))
		if id.is_empty() or obj.get("Hidden", false) == true or obj.get("State") in ["stored", "buried", "carried", "installed"] or not string(obj.get("House")).is_empty():
			continue
		var appearance := map(obj.get("Building"))
		var building: bool = obj.get("Structure", false) == true or not appearance.is_empty()
		var kind := string(obj.get("Kind"), "object")
		var type := "building" if building else "object"
		var entry := {"id": id, "type": type, "kind": kind, "name": string(appearance.get("Title"), string(obj.get("Name"), kind)),
			"point": point(obj.get("X"), obj.get("Y"))}
		if building:
			entry["progress"] = clampi(number(obj.get("Progress")), 0, 100)
			entry["variant"] = number(appearance.get("Variant"), 1)
			entry["tier"] = number(appearance.get("Tier"), 1)
			entry["inspect"] = obj.get("IsHouse", false) == true
			if entry.inspect and not "building.inspect" in features:
				features.append("building.inspect")
		elif obj.has("Pixels"):
			entry["carrying"] = item(obj)
		records[type + ":" + id] = entry
	return {"host": host, "name": string(source.get("Name"), "Local household"),
		"runtime": string(data.get("Version")), "paused": data.get("WorldPaused") == true,
		"capabilities": features, "records": records}

static func legacy_room(data: Dictionary, id: String) -> Dictionary:
	if string(map(data.get("Structure")).get("ID")) != id or not data.has("Items"):
		return {}
	var items: Array = []
	var stored := 0
	for value in list(data.Items):
		var raw := map(value)
		if string(raw.get("ID")).is_empty() or raw.get("Hidden") == true:
			continue
		items.append(item(raw))
		if raw.get("State") == "stored":
			stored += 1
	var space := map(data.get("Space"))
	return {"items": items, "artwork": list(data.get("Artwork")),
		"used": number(space.get("Stored"), stored),
		"capacity": number(space.get("Storage"), number(map(data.get("Interior")).get("Storage"))),
		"condition": number(data.get("Overall")), "occupants": list(data.get("OccupantPositions"))}

static func modern_entity(raw: Dictionary) -> Dictionary:
	var kind := string(raw.get("kind"), "wolf" if raw.type == "familiar" else "object")
	var record := {"id": raw.id, "type": raw.type, "kind": kind, "name": string(raw.get("name"), kind)}
	for key in ["point", "target"]:
		var coordinates := list(raw.get(key))
		if coordinates.size() == 2:
			record[key] = point(coordinates[0], coordinates[1])
	for key in ["inside", "activity", "speech", "personality", "appearance", "emotion"]:
		if raw.get(key) is String:
			record[key] = raw[key]
	for key in ["variant", "tier", "progress", "spoken_at"]:
		if raw.get(key) is float or raw.get(key) is int:
			record[key] = number(raw[key])
	for key in ["guest", "inspect"]:
		if raw.get(key) is bool:
			record[key] = raw[key]
	if raw.get("palette") is Array:
		record["palette"] = raw.palette
	if raw.get("collar") is Dictionary:
		record["collar"] = raw.collar
	if raw.get("carrying") is Dictionary:
		record["carrying"] = item(raw.carrying)
	return record
