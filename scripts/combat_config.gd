extends RefCounted
## 战斗帧数据单一事实源：data/combat_frames.json（规格 D10 要求数值不硬写在代码里）。
## 代码常量只保留冻结帧数据的镜像用于既有探针/兼容，新增机制一律读这里。

const PATH := "res://data/combat_frames.json"
static var _cache: Dictionary = {}
static var _loaded := false

static func data() -> Dictionary:
	if _loaded:
		return _cache
	_loaded = true
	var f := FileAccess.open(PATH, FileAccess.READ)
	if f == null:
		push_warning("combat_config: missing %s" % PATH)
		return _cache
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if typeof(parsed) == TYPE_DICTIONARY:
		_cache = parsed
	else:
		push_warning("combat_config: invalid JSON %s" % PATH)
	return _cache

static func section(name: String) -> Dictionary:
	var value: Variant = data().get(name, {})
	return value if typeof(value) == TYPE_DICTIONARY else {}

static func num(section_name: String, key: String, fallback: float) -> float:
	return float(section(section_name).get(key, fallback))

static func integer(section_name: String, key: String, fallback: int) -> int:
	return int(section(section_name).get(key, fallback))
