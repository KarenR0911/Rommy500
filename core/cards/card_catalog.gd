class_name CardCatalog
extends RefCounted
## core/cards/card_catalog.gd
## Construye una sola vez las 53 definiciones (52 naturales + JOKER) y permite
## buscarlas por id. Evita que cada clase arme su propio diccionario de palos,
## rangos y puntos. Lo consume DeckFactory (ids_for_decks) y CardInstance.from_dict.
## Dato puro. Depende de CardDefinition, RulesConfig y ValidationResult.

## Comodines por mazo (52 cartas + 2 comodines).
const JOKERS_PER_DECK := 2

## { StringName: CardDefinition }
var _definitions: Dictionary = {}
## Ids únicos en orden: 52 naturales y al final JOKER.
var _ids: Array[StringName] = []


## Crea el catálogo. Los puntos salen de config.points (rules_v1.json);
## si config es null se usan los valores reglamentarios por defecto.
static func build(config: RulesConfig = null) -> CardCatalog:
	var catalog := CardCatalog.new()
	catalog._populate(config)
	return catalog


func _populate(config: RulesConfig) -> void:
	_definitions.clear()
	_ids.clear()

	for suit in CardDefinition.NATURAL_SUITS:
		for rank in CardDefinition.NATURAL_RANKS:
			var def_id := _make_id(suit, rank)
			var pts := _resolve_points(rank, config)
			_register(CardDefinition.new(def_id, rank, suit, pts, false))

	var joker_id := CardDefinition.RANK_JOKER
	var joker_pts := _resolve_points(joker_id, config)
	_register(CardDefinition.new(joker_id, CardDefinition.RANK_JOKER, CardDefinition.SUIT_JOKER, joker_pts, true))


func _register(card_def: CardDefinition) -> void:
	_definitions[card_def.id] = card_def
	_ids.append(card_def.id)


## Arma el id de una carta natural: palo C + rango 7 → &"C_7".
func _make_id(suit: StringName, rank: StringName) -> StringName:
	return StringName("%s_%s" % [String(suit), String(rank)])


## Puntos de un rango: primero rules_v1.json; si no está, 2-9=5, 10/J/Q/K=10, A=15, JOKER=25.
func _resolve_points(rank: StringName, config: RulesConfig) -> int:
	var rank_key := String(rank)
	if config != null and config.points.has(rank_key):
		return int(config.points[rank_key])
	match rank:
		&"A":
			return 15
		&"10", &"J", &"Q", &"K":
			return 10
		&"JOKER":
			return 25
		_:
			return 5


## Busca una definición por id (ej. &"C_7", &"JOKER"); null si no existe.
## No se llama get() porque choca con Object.get() de Godot.
func get_definition(id: StringName) -> CardDefinition:
	var normalized := StringName(String(id).strip_edges().to_upper())
	return _definitions.get(normalized, null)


func has(id: StringName) -> bool:
	var normalized := StringName(String(id).strip_edges().to_upper())
	return _definitions.has(normalized)


## Las 53 definiciones únicas, en orden.
func all() -> Array[CardDefinition]:
	var result: Array[CardDefinition] = []
	for def_id in _ids:
		result.append(_definitions[def_id])
	return result


## Ids de n mazos completos (54 cartas cada uno). Los ids se repiten entre mazos;
## DeckFactory les asigna un instance_id distinto a cada copia.
func ids_for_decks(deck_count: int) -> Array[StringName]:
	var result: Array[StringName] = []
	for _d in range(maxi(deck_count, 0)):
		for def_id in _ids:
			var copies := JOKERS_PER_DECK if def_id == CardDefinition.RANK_JOKER else 1
			for _c in range(copies):
				result.append(def_id)
	return result


## Comprueba que el catálogo esté completo y con puntajes válidos.
func validate() -> ValidationResult:
	if _definitions.is_empty():
		return ValidationResult.fail(&"EMPTY_CATALOG", "El catálogo de cartas está vacío")

	for suit in CardDefinition.NATURAL_SUITS:
		for rank in CardDefinition.NATURAL_RANKS:
			var expected_id := _make_id(suit, rank)
			if not _definitions.has(expected_id):
				return ValidationResult.fail(&"MISSING_DEFINITION", "Falta la carta: %s" % String(expected_id))

	var joker: CardDefinition = get_definition(CardDefinition.RANK_JOKER)
	if joker == null or not joker.is_joker:
		return ValidationResult.fail(&"MISSING_JOKER", "Falta la definición de JOKER")

	for def_id in _ids:
		var card_def: CardDefinition = _definitions[def_id]
		if card_def.points <= 0:
			return ValidationResult.fail(&"INVALID_POINTS", "Puntaje inválido en: %s" % String(def_id))

	return ValidationResult.success(&"NONE", [])
