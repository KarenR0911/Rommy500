class_name DeckFactory
extends RefCounted
## core/deck/deck_factory.gd
## RESUMEN: Arma el mazo inicial de la partida. Crea las CardInstance de todos los
## mazos a partir del CardCatalog (52 cartas + 2 jokers por mazo) y las baraja con
## semilla. No reparte la mano: eso lo hace MatchFactory.

var catalog: CardCatalog


func _init(p_catalog: CardCatalog = null) -> void:
	catalog = p_catalog


## Devuelve un DeckState barajado. La cantidad de mazos sale de RulesConfig
## (3 mazos para 3 jugadores, 4 para 4-6, 5 para 7-9 y 6 para 10-11). Si rng_seed es 0 se genera una semilla
## aleatoria; queda guardada en DeckState.rng_seed para poder reproducir la partida.
func build(config: RulesConfig, player_count: int, rng_seed: int = 0) -> DeckState:
	var used_seed := rng_seed
	if used_seed == 0:
		var fallback_rng := RandomNumberGenerator.new()
		fallback_rng.randomize()
		used_seed = maxi(1, fallback_rng.randi())

	var cards := _instantiate(_deck_count(config, player_count))
	var deck := DeckState.new(cards, [], used_seed)
	deck.shuffle()
	return deck


## Cantidad de mazos según los jugadores (mínimo 1).
func _deck_count(config: RulesConfig, player_count: int) -> int:
	return maxi(1, config.deck_count_for(player_count))


## Crea una CardInstance por cada carta de deck_count mazos.
## instance_id = "d<mazo>_<id carta>_<contador>", único en toda la partida.
func _instantiate(deck_count: int) -> Array[CardInstance]:
	var cards: Array[CardInstance] = []
	var ids_one_deck := catalog.ids_for_decks(1)
	var counter := 0

	for d in range(deck_count):
		for def_id in ids_one_deck:
			counter += 1
			cards.append(CardInstance.new(
				StringName("d%d_%s_%d" % [d, String(def_id), counter]),
				catalog.get_definition(def_id),
				CardInstance.ZONE_DECK,
				-1,
				counter
			))

	return cards
