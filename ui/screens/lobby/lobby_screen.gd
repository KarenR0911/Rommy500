extends Control

@onready var bg: TextureRect = %Bg
@onready var logo: TextureRect = %Logo
@onready var btn_crear: GameButton = %BtnCrear
@onready var btn_unirse: GameButton = %BtnUnirse
@onready var btn_volver: GameButton = %BtnVolver

func _ready() -> void:
	theme = SkinManager.skin.theme
	bg.texture = SkinManager.skin.bg_menu
	logo.texture = SkinManager.skin.logo
	btn_crear.setup(SkinManager.skin.btn_create_room, SkinManager.skin.btn_create_room_label, SkinManager.skin.accent, SkinManager.skin.sfx_click)
	btn_unirse.setup(SkinManager.skin.btn_join_room, SkinManager.skin.btn_join_room_label, SkinManager.skin.accent, SkinManager.skin.sfx_click)
	btn_volver.setup(SkinManager.skin.btn_back, SkinManager.skin.btn_back_label, SkinManager.skin.accent, SkinManager.skin.sfx_click)
	AudioManager.play(SkinManager.skin.music_lobby)

	btn_crear.pressed.connect(_crear_sala)
	btn_unirse.pressed.connect(_unirse_sala)
	btn_volver.pressed.connect(_volver_menu)

func _crear_sala() -> void:
	print("Crear sala")

func _unirse_sala() -> void:
	print("Unirse a sala")

func _volver_menu() -> void:
	get_tree().change_scene_to_file("res://ui/screens/menu/menu.tscn")
