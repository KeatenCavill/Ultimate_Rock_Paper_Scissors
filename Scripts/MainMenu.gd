extends Control

@onready var start_button: Button   = $VBoxContainer/Start
@onready var credits_button: Button = $VBoxContainer/Credit
@onready var quit_button: Button    = $VBoxContainer/Quit
@onready var music_player: AudioStreamPlayer = $MusicPlayer

const GAME_SCENE_PATH: String    = "res://Scenes/Main3D.tscn"
const CREDITS_SCENE_PATH: String = "res://Scenes/GodotCredits.tscn"

func _ready() -> void:
	start_button.pressed.connect(_on_start_pressed)
	credits_button.pressed.connect(_on_credits_pressed)
	quit_button.pressed.connect(_on_quit_pressed)

	if music_player and not music_player.playing:
		music_player.play()

func _on_start_pressed() -> void:
	get_tree().change_scene_to_file(GAME_SCENE_PATH)

func _on_credits_pressed() -> void:
	get_tree().change_scene_to_file(CREDITS_SCENE_PATH)

func _on_quit_pressed() -> void:
	get_tree().quit()
