class_name CardDefinition
extends Resource
## core/cards/card_definition.gd
## Ficha inmutable de un TIPO de carta (ej. "7 de corazones"): rango, palo y puntos.
## Flyweight: existe una sola por tipo y todas las CardInstance la comparten.
## Dato puro: no conoce UI, red ni texturas (eso es de CardArtSet).

## Códigos de palo (coinciden con los PNG C_, D_, P_, T_).
const SUIT_HEARTS := &"C"
const SUIT_DIAMONDS := &"D"
const SUIT_SPADES := &"P"
const SUIT_CLUBS := &"T"
const SUIT_JOKER := &"JOKER"

const NATURAL_SUITS: Array[StringName] = [
	SUIT_HEARTS,
	SUIT_DIAMONDS,
	SUIT_SPADES,
	SUIT_CLUBS,
]

const NATURAL_RANKS: Array[StringName] = [
	&"2", &"3", &"4", &"5", &"6", &"7", &"8", &"9", &"10",
	&"J", &"Q", &"K", &"A",
]

const RANK_JOKER := &"JOKER"

## Id único del tipo de carta: &"C_7", &"P_A", &"JOKER".
@export var id: StringName = &""
## "2".."10", "J", "Q", "K", "A" o "JOKER".
@export var rank: StringName = &""
## "C", "D", "P", "T" o "JOKER".
@export var suit: StringName = &""
## Puntos de penalización si queda en la mano (5, 10, 15 o 25).
@export var points: int = 0
@export var is_joker: bool = false


## Normaliza id, rango y palo (sin espacios y en mayúsculas) para evitar errores de tipeo.
func _init(
	p_id: StringName = &"",
	p_rank: StringName = &"",
	p_suit: StringName = &"",
	p_points: int = 0,
	p_is_joker: bool = false
) -> void:
	id = StringName(String(p_id).strip_edges().to_upper())
	rank = StringName(String(p_rank).strip_edges().to_upper())
	suit = StringName(String(p_suit).strip_edges().to_upper())
	points = p_points
	is_joker = p_is_joker


## Valor numérico con el As bajo (1). El comodín devuelve 0.
func rank_low() -> int:
	if is_joker or rank == RANK_JOKER:
		return 0
	match rank:
		&"A":
			return 1
		&"J":
			return 11
		&"Q":
			return 12
		&"K":
			return 13
		_:
			var rank_str := String(rank)
			return rank_str.to_int() if rank_str.is_valid_int() else 0


## Valor numérico con el As alto (14). El comodín devuelve 0.
func rank_high() -> int:
	if is_joker or rank == RANK_JOKER:
		return 0
	if rank == &"A":
		return 14
	return rank_low()


## True si el rango y el palo existen (detecta cartas mal escritas, ej. rango "Z").
func is_valid() -> bool:
	if is_joker:
		return rank == RANK_JOKER and suit == SUIT_JOKER
	return rank in NATURAL_RANKS and suit in NATURAL_SUITS


## True si el palo es rojo (corazones o diamantes).
func is_red() -> bool:
	return suit in [SUIT_HEARTS, SUIT_DIAMONDS]


## Símbolo del palo para mostrar en la UI (♥ ♦ ♠ ♣).
func suit_symbol() -> String:
	match suit:
		SUIT_HEARTS:
			return "♥"
		SUIT_DIAMONDS:
			return "♦"
		SUIT_SPADES:
			return "♠"
		SUIT_CLUBS:
			return "♣"
		_:
			return "★"


## Etiqueta corta para UI y logs: "10♥", "A♠", "JOKER".
func short_label() -> String:
	if is_joker:
		return "JOKER"
	return "%s%s" % [String(rank), suit_symbol()]


## Serializa para red y guardado.
func to_dict() -> Dictionary:
	return {
		"id": String(id),
		"rank": String(rank),
		"suit": String(suit),
		"points": points,
		"is_joker": is_joker,
	}


static func from_dict(data: Dictionary) -> CardDefinition:
	return CardDefinition.new(
		StringName(str(data.get("id", ""))),
		StringName(str(data.get("rank", ""))),
		StringName(str(data.get("suit", ""))),
		int(data.get("points", 0)),
		bool(data.get("is_joker", false))
	)
