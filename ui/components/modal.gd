extends Control

signal confirmed
signal cancelled
signal closed

@onready var title_label: Label = $CenterContainer/ModalPanel/ContentContainer/TitleLabel
@onready var message_label: Label = $CenterContainer/ModalPanel/ContentContainer/MessageLabel

@onready var confirm_button: Button = $CenterContainer/ModalPanel/ContentContainer/ButtonContainer/ConfirmButton
@onready var cancel_button: Button = $CenterContainer/ModalPanel/ContentContainer/ButtonContainer/CancelButton

func _ready() -> void:
	hide()

func open_modal(
	title: String,
	message: String,
	confirm_text: String = "Confirmar",
	cancel_text: String = "Cancelar"
) -> void:
	title_label.text = title
	message_label.text = message
	confirm_button.text = confirm_text
	cancel_button.text = cancel_text
	show()

func close_modal() -> void:
	hide()
	closed.emit()


func _on_confirm_button_pressed() -> void:
	confirmed.emit()
	close_modal()


func _on_cancel_button_pressed() -> void:
	cancelled.emit()
	close_modal()

func set_cancel_button_visible(visible: bool) -> void:
	cancel_button.visible = visible
