# table.gd
extends Control

@onready var controller: TableController = $TableController
@onready var turn_label: Label = %TurnLabel
@onready var deck_button: Button = %DeckButton
@onready var discard_button: Button = %DiscardButton