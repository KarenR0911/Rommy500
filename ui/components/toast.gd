extends Control

@onready var message_label: Label = $ToastPanel/ContentContainer/MessageLabel
@onready var toast_timer: Timer = $ToastTimer

var message: String = ""
var toast_type: String = "info"
var duration: float = 3.0

func _ready() -> void:
	hide()

func show_toast(new_message: String, new_type: String = "info", new_duration: float = 3.0) -> void:
	message = new_message
	toast_type = new_type
	message_label.text = message
	show()
	duration = maxf(new_duration, 0.1)
	toast_timer.wait_time = duration
	toast_timer.start()

func hide_toast() -> void:
	toast_timer.stop()
	hide()

func _on_toast_timer_timeout() -> void:
	hide()
