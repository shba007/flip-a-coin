class_name CoinCatalog
extends RefCounted

## Add new coin designs here.
## Each design lives under res://coins/<id>/ or configures the shared bullion shader.
##
## Supported entry types:
##   - "procedural": uses CoinFactory + `shader_path` (optional `shader_params`).
##   - "scene":      instances a PackedScene (.glb / .tscn) at `scene_path` under CoinPivot.
const SHARED_BULLION_SHADER := "res://coins/swyftx/coin.gdshader"

const DESIGNS: Array[Dictionary] = [
	{
		"id": "swyftx",
		"name": "SWYFTX",
		"type": "procedural",
		"shader_path": SHARED_BULLION_SHADER,
		"shader_params": {
			"emblem_id": 0,
			"cobalt_strength": 1.15,
			"warm_strength": 0.55,
		},
	},
	{
		"id": "bitcoin",
		"name": "BITCOIN",
		"type": "procedural",
		"shader_path": SHARED_BULLION_SHADER,
		"shader_params": {
			"emblem_id": 1,
			"metal_tint": Color(1.06, 0.98, 0.86),
			"studio_warm": Color(1.0, 0.78, 0.38),
			"cobalt_strength": 0.70,
			"warm_strength": 1.05,
		},
	},
	{
		"id": "ethereum",
		"name": "ETHEREUM",
		"type": "procedural",
		"shader_path": SHARED_BULLION_SHADER,
		"shader_params": {
			"emblem_id": 2,
			"cobalt_strength": 1.25,
			"warm_strength": 0.45,
		},
	},
	{
		"id": "solana",
		"name": "SOLANA",
		"type": "procedural",
		"shader_path": SHARED_BULLION_SHADER,
		"shader_params": {
			"emblem_id": 3,
			"cobalt_strength": 0.95,
			"warm_strength": 0.90,
		},
	},
	{
		"id": "xrp",
		"name": "XRP",
		"type": "procedural",
		"shader_path": SHARED_BULLION_SHADER,
		"shader_params": {
			"emblem_id": 4,
			"metal_tint": Color(1.04, 0.98, 0.90),
			"cobalt_strength": 0.55,
			"warm_strength": 1.15,
		},
	},
	{
		"id": "tether",
		"name": "TETHER",
		"type": "procedural",
		"shader_path": SHARED_BULLION_SHADER,
		"shader_params": {
			"emblem_id": 5,
			"cobalt_strength": 0.90,
			"warm_strength": 0.75,
		},
	},
	{
		"id": "cardano",
		"name": "CARDANO",
		"type": "procedural",
		"shader_path": SHARED_BULLION_SHADER,
		"shader_params": {
			"emblem_id": 6,
			"cobalt_strength": 1.30,
			"warm_strength": 0.45,
		},
	},
	{
		"id": "tron",
		"name": "TRON",
		"type": "procedural",
		"shader_path": SHARED_BULLION_SHADER,
		"shader_params": {
			"emblem_id": 7,
			"cobalt_strength": 1.20,
			"warm_strength": 0.60,
		},
	},
]


static func count() -> int:
	return DESIGNS.size()


static func wrap_index(index: int) -> int:
	var n := DESIGNS.size()
	if n == 0:
		return 0
	return posmod(index, n)


static func get_design(index: int) -> Dictionary:
	if DESIGNS.is_empty():
		return {}
	return DESIGNS[wrap_index(index)]
