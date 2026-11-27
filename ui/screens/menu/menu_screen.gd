extends Control

@onready var bg: TextureRect = %Bg
@onready var logo: TextureRect = %Logo
@onready var btn_jugar: GameButton = %BtnJugar
@onready var btn_reglas: GameButton = %BtnReglas
@onready var btn_salir: GameButton = %BtnSalir
@onready var btn_cerrar: Button = %BtnCerrar
@onready var fondo_modal: ColorRect = %FondoModal

func _ready() -> void:
	theme = SkinManager.skin.theme
	bg.texture = SkinManager.skin.bg_menu
	logo.texture = SkinManager.skin.logo
	btn_jugar.setup(SkinManager.skin.btn_play, SkinManager.skin.btn_play_label, SkinManager.skin.accent, SkinManager.skin.sfx_click)
	btn_reglas.setup(SkinManager.skin.btn_rules, SkinManager.skin.btn_rules_label, SkinManager.skin.accent, SkinManager.skin.sfx_click)
	btn_salir.setup(SkinManager.skin.btn_exit, SkinManager.skin.btn_exit_label, SkinManager.skin.accent, SkinManager.skin.sfx_click)
	AudioManager.play(SkinManager.skin.music_menu)

	btn_jugar.pressed.connect(_ir_a_salas)
	btn_reglas.pressed.connect(_mostrar_reglas)
	btn_cerrar.pressed.connect(_cerrar_reglas)
	btn_salir.pressed.connect(func(): get_tree().quit())

	btn_cerrar.mouse_entered.connect(func(): btn_cerrar.modulate = Color(1.15, 1.15, 1.15))
	btn_cerrar.mouse_exited.connect(func(): btn_cerrar.modulate = Color.WHITE)
	btn_cerrar.button_down.connect(func(): AudioManager.play_sfx(SkinManager.skin.sfx_click))

func _ir_a_salas() -> void:
	get_tree().change_scene_to_file("res://ui/screens/lobby/lobby.tscn")

func _mostrar_reglas() -> void:
	fondo_modal.visible = true
	%ModalReglas.visible = true

func _cerrar_reglas() -> void:
	%ModalReglas.visible = false
	fondo_modal.visible = false  
