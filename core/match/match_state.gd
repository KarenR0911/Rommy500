class_name MatchState
extends RefCounted

signal changes_emitted(events: Array)

const STATE_WAITING: String = "WAITING"
const STATE_PLAYING: String = "PLAYING"
const STATE_FINISHED: String = "FINISHED"

var match_id: String = ""
var master_seed: int = 0
var state: String = STATE_WAITING
var rules: int = 1
var players: Array[player_state] = []
var current_round: round_state = null
var match_winner: int = -1


func _init(p_match_id: String = "", p_seed: int = 0, p_version: int = 1) -> void:
	match_id = p_match_id if not p_match_id.is_empty() else "match_%d" % Time.get_ticks_msec()
	master_seed = p_seed if p_seed != 0 else int(Time.get_unix_time_from_system())
	rules = p_version


func get_player(player_id: int) -> player_state:
	for p in players:
		if p.player_id == player_id:
			return p
	return null


func get_active_players() -> Array[player_state]:
	var active: Array[player_state] = []
	for p in players:
		if not p.is_spectator and p.connected:
			active.append(p)
	return active


func is_finished() -> bool:
	return state == STATE_FINISHED


func emit_changes(events: Array) -> void:
	changes_emitted.emit(events)


func add_player(new_player: player_state) -> bool:
	if get_player(new_player.player_id) == null:
		players.append(new_player)
		return true
	return false


func project_view(observer_id: int, hide_other_hands: bool = true) -> Dictionary:
	var players_view: Array[Dictionary] = []
	var my_hand: Array[Dictionary] = []

	for p in players:
		var hide := hide_other_hands and (p.player_id != observer_id)
		var data := p.to_view_dictionary(hide)
		players_view.append(data)
		if p.player_id == observer_id:
			my_hand = data["hand"]

	var view := {
		"match_id": match_id,
		"state": state,
		"match_winner_id": match_winner,
		"observer_id": observer_id,
		"my_hand": my_hand,
		"players": players_view,
		"round_number": 1,
		"turn_player_id": -1,
		"table_combinations": [],
		"deck_count": 0,
		"discard_count": 0,
		"top_discard": null
	}

	if current_round != null:
		view["round_number"] = current_round.round_number
		view["turn_player_id"] = current_round.get_current_player_id()
		for comb in current_round.table_combinations:
			view["table_combinations"].append(comb.to_view_dictionary())
		if current_round.deck != null:
			view["deck_count"] = current_round.deck.draw_pile.size()
			view["discard_count"] = current_round.deck.discard_pile.size()
			var top := current_round.deck.peek_top_discard()
			if top != null:
				view["top_discard"] = top.to_view_dictionary()

	return view
