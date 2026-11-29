class_name MeldValidator
## RESUMEN: Valida si un grupo de cartas forma un trío o una seguidilla válida 
## (incluyendo reglas del As y uso intercalado del mono/Joker), y si se pueden pegar cartas 
## a una jugada existente.
extends RefCounted

## NOTA DE DEPENDENCIAS FUTURAS (AÚN NO EXISTEN EN EL PROYECTO):
## - Desde [core/cards/card_instance.gd] y [core/cards/card_definition.gd]: se leen
##   propiedades/métodos de la carta (`rank`, `suit`, `is_joker()`). Si el equipo de `cards/`
##   usa otros nombres (ej. `valor`, `palo`, `es_joker`), adaptar `_get_rank` y `_get_suit`.
## - Desde [core/match/meld.gd] y [commands/meld_cards.gd] / [commands/extend_meld.gd]:
##   se llamará `validate_trio(cards)`, `validate_sequence(cards)` y `can_extend_meld(meld_cards, extra_cards)`.

const VALID_SEQUENCE_PATH: Array[String] = [
	"A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K", "A"
]

static func _is_joker(card: Variant) -> bool:
	if card == null:
		return false
	if card is Dictionary:
		if bool(card.get("is_joker", false)):
			return true
		var r := str(card.get("rank", "")).to_upper()
		return r in ["JOKER", "MONO", "COMODIN", "COMODÍN"]
	if card.has_method("is_joker"):
		return bool(card.call("is_joker"))
	if "is_joker" in card:
		return bool(card.is_joker)
	var rank_val := _get_rank(card)
	return rank_val in ["JOKER", "MONO", "COMODIN", "COMODÍN"]

static func _get_rank(card: Variant) -> String:
	if card == null:
		return ""
	var raw := ""
	if card is Dictionary:
		raw = str(card.get("rank", ""))
	elif card.has_method("get_rank"):
		raw = str(card.call("get_rank"))
	elif "rank" in card:
		raw = str(card.rank)
	raw = raw.strip_edges().to_upper()
	if raw in ["1", "AS"]:
		return "A"
	if raw in ["MONO", "COMODIN", "COMODÍN"]:
		return "JOKER"
	return raw

static func _get_suit(card: Variant) -> String:
	if card == null:
		return ""
	if card is Dictionary:
		return str(card.get("suit", "")).strip_edges().to_upper()
	if card.has_method("get_suit"):
		return str(card.call("get_suit")).strip_edges().to_upper()
	if "suit" in card:
		return str(card.suit).strip_edges().to_upper()
	return ""

## Trío: mínimo 3 cartas del mismo valor (sin importar el palo).
## Máximo 1 Joker, siempre intercalado y con al menos 2 cartas naturales del mismo valor.
## Nunca un trío de puros Jokers ni Joker en un extremo si se exige intercalado estricto.
static func validate_trio(cards: Array) -> Dictionary:
	if cards.size() < 3:
		return {"valid": false, "reason": "Un trío requiere al menos 3 cartas."}

	var joker_count := 0
	var natural_ranks: Dictionary = {}

	for c in cards:
		if _is_joker(c):
			joker_count += 1
		else:
			var r := _get_rank(c)
			if r == "" or r == "JOKER":
				return {"valid": false, "reason": "Carta natural sin rango válido."}
			natural_ranks[r] = true

	if joker_count > 1:
		return {"valid": false, "reason": "Solo se permite como máximo un mono (Joker) por trío."}

	var natural_count := cards.size() - joker_count
	if natural_count < 2:
		return {"valid": false, "reason": "Debe haber al menos 2 cartas naturales del mismo valor."}

	if natural_ranks.size() != 1:
		return {"valid": false, "reason": "Todas las cartas naturales del trío deben tener el mismo valor."}

	# Restricción de intercalado: el Joker no puede ir al inicio ni al final absoluto
	if joker_count == 1:
		if _is_joker(cards[0]) or _is_joker(cards[cards.size() - 1]):
			return {"valid": false, "reason": "El mono debe ir intercalado, no en los extremos del trío."}

	return {"valid": true, "type": "TRIO", "rank": natural_ranks.keys()[0]}

## Seguidilla (escalera): mínimo 4 cartas consecutivas del mismo palo en:
## A, 2, 3, 4, 5, 6, 7, 8, 9, 10, J, Q, K, A.
## - El As solo puede ir al inicio (índice 0) o al final (índice 13), nunca en medio (ej. Q, K, A, 2 inválido).
## - Los Jokers solo pueden ir intercalados entre cartas naturales (nunca en los extremos ni antes/después del As).
static func validate_sequence(cards: Array) -> Dictionary:
	if cards.size() < 4:
		return {"valid": false, "reason": "Una seguidilla requiere al menos 4 cartas."}

	if _is_joker(cards[0]) or _is_joker(cards[cards.size() - 1]):
		return {"valid": false, "reason": "No se permiten monos en los extremos de la seguidilla."}

	var suit := ""
	var natural_indices: Array[int] = []

	for i in range(cards.size()):
		var c = cards[i]
		if _is_joker(c):
			# Verifica que tenga cartas naturales alrededor y no esté adyacente a otro Joker
			if i == 0 or i == cards.size() - 1:
				return {"valid": false, "reason": "Mono fuera de rango en seguidilla."}
			if _is_joker(cards[i - 1]) or _is_joker(cards[i + 1]):
				return {"valid": false, "reason": "Los monos deben ir intercalados con cartas naturales."}
		else:
			var c_suit := _get_suit(c)
			if c_suit == "" or c_suit == "NONE":
				return {"valid": false, "reason": "Carta natural sin palo válido."}
			if suit == "":
				suit = c_suit
			elif c_suit != suit:
				return {"valid": false, "reason": "Todas las cartas de la seguidilla deben ser del mismo palo."}

			var r := _get_rank(c)
			var idx := VALID_SEQUENCE_PATH.find(r)
			if idx == -1:
				return {"valid": false, "reason": "Rango inválido en seguidilla."}

			# Si hay un 'A' no extremo, en VALID_SEQUENCE_PATH 'A' está en 0 y 13.
			# Si el jugador puso un 'A' que no es el primero ni el último de su escalera,
			# podría estar intentando usarlo como puente (ej. K, A, 2).
			if r == "A" and i > 0 and i < cards.size() - 1:
				return {"valid": false, "reason": "El As solo puede ir al inicio o al final de la seguidilla."}

			natural_indices.append(idx)

	if natural_indices.size() < 2:
		return {"valid": false, "reason": "Se requieren al menos 2 cartas naturales en la seguidilla."}

	# Si hay un 'A' al final de la escalera, su posición en VALID_SEQUENCE_PATH es 13.
	# Ajustamos el último índice natural si corresponde al As final.
	var last_card = cards[cards.size() - 1]
	if not _is_joker(last_card) and _get_rank(last_card) == "A":
		natural_indices[natural_indices.size() - 1] = 13

	# Verificar que los índices naturales sean estrictamente crecientes y quepan en la longitud de la jugada
	for j in range(1, natural_indices.size()):
		if natural_indices[j] <= natural_indices[j - 1]:
			return {"valid": false, "reason": "Orden inválido o ciclo prohibido (ej. Q, K, A, 2) en la seguidilla."}

	# La distancia entre la primera y última carta natural debe coincidir con la cantidad de pasos de la lista
	var first_pos := natural_indices[0]
	var last_pos := natural_indices[natural_indices.size() - 1]
	var expected_span := cards.size() - 1
	if (last_pos - first_pos) != expected_span:
		return {"valid": false, "reason": "La secuencia no es consecutiva o excede los límites de la escalera."}

	# Evitar que un 'A' inicial quede en posición 13 o un 'A' final quede en posición 0
	var first_card = cards[0]
	if not _is_joker(first_card) and _get_rank(first_card) == "A" and first_pos != 0:
		return {"valid": false, "reason": "El As inicial debe empezar en el inicio de la secuencia."}

	return {"valid": true, "type": "SEQUENCE", "suit": suit}

static func validate_meld(cards: Array) -> Dictionary:
	var trio_res := validate_trio(cards)
	if trio_res.get("valid", false):
		return trio_res
	var seq_res := validate_sequence(cards)
	if seq_res.get("valid", false):
		return seq_res
	return {"valid": false, "reason": "El grupo de cartas no forma ni un trío ni una seguidilla válida."}

## Verifica si agregar `extra_cards` a `existing_cards` forma una jugada válida.
## Nota: si se agrega al inicio o al final, se concatena en ese orden.
static func can_extend_meld(existing_cards: Array, extra_cards: Array, append_to_end: bool = true) -> Dictionary:
	var combined: Array = []
	if append_to_end:
		combined.append_array(existing_cards)
		combined.append_array(extra_cards)
	else:
		combined.append_array(extra_cards)
		combined.append_array(existing_cards)
	return validate_meld(combined)
