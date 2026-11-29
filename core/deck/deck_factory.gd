class_name DeckFactory
extends RefCounted
## RESUMEN: Construye las cartas y el mazo inicial de una partida 

# Rangos estándar de la baraja en mayúsculas, alineados con MeldValidator / RulesConfig.
const RANKS: Array[String] = [
	"A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K"
]

# Palos estándar en mayúsculas: C = corazones, D = diamantes, P = picas, T = tréboles.
# (Esto lo puedo cambiar segun lo que digan..)
const SUITS: Array[String] = ["C", "D", "P", "T"]
const JOKERS_PER_DECK: int = 2

## Obtiene cuántos mazos usar según la cantidad de jugadores usando RulesConfig.
static func get_deck_count(player_count: int) -> int:
	return RulesConfig.get_deck_count_for_players(max(1, player_count))

## Crea todas las cartas de `deck_count` mazos (52 cartas + 2 jokers por mazo).
static func create_cards(deck_count: int) -> Array:
	var safe_decks: int = max(1, deck_count)
	var cards: Array = []
	var counter: int = 0

	for d in range(safe_decks):
		# Genera las 52 cartas normales del mazo `d`.
		for suit in SUITS:
			for rank in RANKS:
				counter += 1
				cards.append({
					"instance_id": "d%d_%s_%s_%d" % [d, suit, rank, counter],
					"id": "%s_%s" % [suit, rank],
					"deck_index": d,
					"rank": rank,
					"suit": suit,
					"is_joker": false
				})

		# Genera los jokers correspondientes al mazo `d`.
		for j in range(JOKERS_PER_DECK):
			counter += 1
			cards.append({
				"instance_id": "d%d_JOKER_%d_%d" % [d, j, counter],
				"id": "JOKER",
				"deck_index": d,
				"rank": "JOKER",
				"suit": "",
				"is_joker": true
			})

	return cards

## Baraja una lista de cartas de forma determinista con una semilla (`seed`).
static func shuffle_cards(cards: Array, rng_seed: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed

	var shuffled: Array = cards.duplicate()
	for i in range(shuffled.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var temp: Variant = shuffled[i]
		shuffled[i] = shuffled[j]
		shuffled[j] = temp

	return shuffled


## Construye y devuelve un `DeckState` listo para repartir según jugadores y semilla.
static func build_deck_state(player_count: int, rng_seed: int = 0) -> DeckState:
	var used_seed: int = rng_seed
	if used_seed == 0:
		var fallback_rng := RandomNumberGenerator.new()
		fallback_rng.randomize()
		used_seed = fallback_rng.seed

	var deck_count: int = get_deck_count(player_count)
	var raw_cards: Array = create_cards(deck_count)
	var ordered_cards: Array = shuffle_cards(raw_cards, used_seed)

	return DeckState.new(ordered_cards, [], used_seed)
