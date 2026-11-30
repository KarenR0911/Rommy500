class_name DeckState
extends RefCounted
## core/deck/deck_state.gd
## RESUMEN: Administra el mazo de robo y el pozo de descarte durante una ronda
## (robar, descartar, consultar la carta superior y reciclar). Barajado reproducible
## con semilla. Dato puro: solo guarda CardInstance, no conoce UI ni red.

## Cartas para robar. La carta superior es la ÚLTIMA del arreglo.
var draw_pile: Array[CardInstance] = []
## Pozo de descarte. La carta superior es la ÚLTIMA del arreglo.
var discard_pile: Array[CardInstance] = []
## Semilla actual para barajar y reciclar de forma reproducible.
var rng_seed: int = 0


func _init(
	p_draw_pile: Array[CardInstance] = [],
	p_discard_pile: Array[CardInstance] = [],
	p_seed: int = 0
) -> void:
	draw_pile.assign(p_draw_pile)
	discard_pile.assign(p_discard_pile)
	rng_seed = p_seed


## Cantidad de cartas restantes en el mazo de robo.
func draw_count() -> int:
	return draw_pile.size()


## Cantidad de cartas en el pozo de descarte.
func discard_count() -> int:
	return discard_pile.size()


## True si el mazo de robo está vacío.
func is_empty() -> bool:
	return draw_pile.is_empty()


## Carta superior del descarte sin quitarla, o null si está vacío.
func peek_discard() -> CardInstance:
	if discard_pile.is_empty():
		return null
	return discard_pile[discard_pile.size() - 1]


## Baraja draw_pile con la semilla (Fisher-Yates). Si p_seed >= 0 la reemplaza.
func shuffle(p_seed: int = -1) -> void:
	if p_seed >= 0:
		rng_seed = p_seed

	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed

	for i in range(draw_pile.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var temp := draw_pile[i]
		draw_pile[i] = draw_pile[j]
		draw_pile[j] = temp


## Roba la carta superior. Si el mazo está vacío intenta reciclar el descarte.
## Devuelve null si no quedan cartas. Quien la recibe debe hacer move_to(ZONE_HAND, id).
func draw() -> CardInstance:
	if draw_pile.is_empty() and not recycle_discard():
		return null
	return draw_pile.pop_back()


## Coloca una carta arriba del pozo de descarte y la marca en esa zona.
func place_discard(card: CardInstance) -> void:
	if card == null:
		return
	card.move_to(CardInstance.ZONE_DISCARD)
	discard_pile.append(card)


## Abre el descarte inicial: roba una carta del mazo y la deja arriba del descarte.
## Devuelve esa carta, o null si no quedaban cartas (lo usa MatchFactory al repartir).
func open_discard() -> CardInstance:
	var card := draw()
	place_discard(card)
	return card


## Retira y devuelve la carta superior del descarte, o null si está vacío.
## Quien la recibe debe hacer move_to con su nueva zona.
func take_discard() -> CardInstance:
	if discard_pile.is_empty():
		return null
	return discard_pile.pop_back()


## Abre el descarte al empezar la ronda: roba una carta y la deja arriba del pozo.
## Devuelve esa carta, o null si el mazo está vacío.
func open_discard() -> CardInstance:
	var card := draw()
	if card == null:
		return null
	place_discard(card)
	return card


## Pasa el descarte al mazo de robo dejando la carta superior, y baraja con semilla + 1.
## Devuelve false si no había cartas suficientes para reciclar.
func recycle_discard() -> bool:
	if discard_pile.size() <= 1:
		return false

	var top_card: CardInstance = discard_pile.pop_back()
	for card in discard_pile:
		card.move_to(CardInstance.ZONE_DECK)
	draw_pile.append_array(discard_pile)
	discard_pile.clear()
	discard_pile.append(top_card)

	rng_seed += 1
	shuffle()
	return true


## Serializa para red y guardado (cada carta con su to_dict).
func to_dict() -> Dictionary:
	var draw_data: Array = []
	for card in draw_pile:
		draw_data.append(card.to_dict())
	var discard_data: Array = []
	for card in discard_pile:
		discard_data.append(card.to_dict())
	return {
		"draw_pile": draw_data,
		"discard_pile": discard_data,
		"seed": rng_seed,
	}


## Reconstruye el estado; el catálogo resuelve la definición de cada carta.
static func from_dict(data: Dictionary, catalog: CardCatalog) -> DeckState:
	var deck := DeckState.new([], [], int(data.get("seed", 0)))
	for entry in data.get("draw_pile", []):
		deck.draw_pile.append(CardInstance.from_dict(entry, catalog))
	for entry in data.get("discard_pile", []):
		deck.discard_pile.append(CardInstance.from_dict(entry, catalog))
	return deck