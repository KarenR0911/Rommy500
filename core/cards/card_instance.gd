class_name CardInstance
extends RefCounted
## core/cards/card_instance.gd
## Una carta FÍSICA dentro de la partida: guarda en qué zona está y de quién es.
## Con varios mazos hay varios "C_A" iguales en definición pero con distinto
## instance_id; el motor siempre mueve y valida por instance_id.
## Apunta a una CardDefinition compartida (Flyweight). Dato puro.

const ZONE_DECK := &"DECK"
const ZONE_DISCARD := &"DISCARD"
const ZONE_HAND := &"HAND"
const ZONE_MELD := &"MELD"
const ZONE_REVEALED := &"REVEALED"

## Id único en toda la partida (lo asigna DeckFactory).
var instance_id: StringName = &""
## Tipo de carta compartido: rango, palo y puntos.
var definition: CardDefinition = null
var zone: StringName = ZONE_DECK
## Jugador dueño actual, o -1 si está en mazo o descarte.
var owner_id: int = -1
## Posición estable para la UI y la serialización.
var order: int = 0


func _init(
	p_instance_id: StringName = &"",
	p_definition: CardDefinition = null,
	p_zone: StringName = ZONE_DECK,
	p_owner_id: int = -1,
	p_order: int = 0
) -> void:
	instance_id = p_instance_id
	definition = p_definition
	zone = p_zone
	owner_id = p_owner_id
	order = p_order


## Id del tipo de carta (ej. &"C_2", &"JOKER").
func definition_id() -> StringName:
	return definition.id if definition != null else &""


## Cambia la carta de zona y dueño en un solo paso (-1 = sin dueño).
func move_to(p_zone: StringName, p_owner_id: int = -1) -> void:
	zone = p_zone
	owner_id = p_owner_id


func is_joker() -> bool:
	return definition != null and definition.is_joker


## Puntos según su definición (0 si no tiene).
func points() -> int:
	return definition.points if definition != null else 0


## Serializa para red y guardado: guarda el id de la definición, no el objeto.
func to_dict() -> Dictionary:
	return {
		"instance_id": String(instance_id),
		"definition_id": String(definition_id()),
		"zone": String(zone),
		"owner_id": owner_id,
		"order": order,
	}


## Datos simples listos para UI y snapshots (sin objetos internos).
func to_view() -> Dictionary:
	return {
		"instance_id": String(instance_id),
		"definition_id": String(definition_id()),
		"rank": String(definition.rank) if definition != null else "",
		"suit": String(definition.suit) if definition != null else "",
		"points": points(),
		"is_joker": is_joker(),
		"is_red": definition.is_red() if definition != null else false,
		"short_label": definition.short_label() if definition != null else String(definition_id()),
		"zone": String(zone),
		"owner_id": owner_id,
		"order": order,
	}


## Reconstruye la carta buscando su definición en el catálogo.
static func from_dict(data: Dictionary, catalog: CardCatalog) -> CardInstance:
	var def_id := StringName(str(data.get("definition_id", "")))
	var card_def: CardDefinition = catalog.get_definition(def_id) if catalog != null else null
	return CardInstance.new(
		StringName(str(data.get("instance_id", ""))),
		card_def,
		StringName(str(data.get("zone", String(ZONE_DECK)))),
		int(data.get("owner_id", -1)),
		int(data.get("order", 0))
	)


func _to_string() -> String:
	if definition != null:
		return "%s[%s]" % [definition.short_label(), String(instance_id)]
	return String(instance_id)
