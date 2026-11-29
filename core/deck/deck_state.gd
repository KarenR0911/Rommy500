class_name DeckState
extends RefCounted
## RESUMEN: Administra el estado del mazo de robo y del pozo de descarte
## durante una ronda (robar, descartar, consultar carta superior y reciclar).

# Cartas disponibles para robar
var draw_pile: Array = []

# Cartas en el pozo de descarte
var discard_pile: Array = []

# Semilla utilizada para barajar y reciclar de forma reproducible.
var seed: int = 0

func _init(p_draw_pile: Array = [], p_discard_pile: Array = [], p_seed: int = 0) -> void:
	draw_pile = p_draw_pile.duplicate()
	discard_pile = p_discard_pile.duplicate()
	seed = p_seed


## Devuelve la cantidad de cartas restantes en el mazo de robo.
func draw_count() -> int:
	return draw_pile.size()


## Devuelve la cantidad de cartas en el pozo de descarte.
func discard_count() -> int:
	return discard_pile.size()


## Indica si el mazo de robo está vacío.
func is_draw_empty() -> bool:
	return draw_pile.is_empty()


## Devuelve la carta superior del descarte sin quitarla, o `null` si está vacío.
func top_discard() -> Variant:
	if discard_pile.is_empty():
		return null
	return discard_pile[discard_pile.size() - 1]


## Baraja `draw_pile` usando `seed` (o una semilla nueva si se especifica).
func shuffle_draw(custom_seed: int = -1) -> void:
	if custom_seed >= 0:
		seed = custom_seed

	var rng := RandomNumberGenerator.new()
	rng.seed = seed

	for i in range(draw_pile.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var temp: Variant = draw_pile[i]
		draw_pile[i] = draw_pile[j]
		draw_pile[j] = temp


## Roba una carta del mazo. Si está vacío, intenta reciclar el descarte antes.
## Devuelve `null` si no quedan cartas disponibles.
func draw() -> Variant:
	if draw_pile.is_empty():
		if not recycle_discard_into_draw():
			return null
	return draw_pile.pop_back()


## Coloca una carta arriba del pozo de descarte.
func place_discard(card: Variant) -> void:
	if card == null:
		return
	discard_pile.append(card)


## Retira y devuelve la carta superior del descarte, o `null` si está vacío.
func take_discard() -> Variant:
	if discard_pile.is_empty():
		return null
	return discard_pile.pop_back()


## Recicla las cartas del descarte hacia el mazo de robo dejando la carta superior.
## Devuelve `true` si se reciclaron cartas, o `false` si no había suficientes.
func recycle_discard_into_draw() -> bool:
	if discard_pile.size() <= 1:
		return false

	# Mantiene la carta superior actual del descarte en su lugar.
	var top_card: Variant = discard_pile.pop_back()

	# Pasa el resto de cartas descartadas al mazo de robo.
	draw_pile = discard_pile.duplicate()
	discard_pile = [top_card]

	# Actualiza la semilla para que el nuevo mazo tenga un orden distinto.
	seed += 1
	shuffle_draw(seed)
	return true
