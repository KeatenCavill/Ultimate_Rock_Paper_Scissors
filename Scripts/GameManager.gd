extends Node3D

const GESTURES: Array[String] = [
	"Rock","Gun","Lightning","Devil","Dragon",
	"Water","Air","Paper","Sponge","Wolf",
	"Tree","Human","Snake","Scissors","Fire"
]

const WIN_GOAL: int = 5
const GESTURE_ICON_SCENE_PATH: String = "res://Scenes/GestureIcon.tscn"

const GESTURE_TEXTURES: Array[Texture2D] = [
	preload("res://Assets/Icons/Rock.png"),
	preload("res://Assets/Icons/Gun.png"),
	preload("res://Assets/Icons/Lightning.png"),
	preload("res://Assets/Icons/Devil.png"),
	preload("res://Assets/Icons/Dragon.png"),
	preload("res://Assets/Icons/Water.png"),
	preload("res://Assets/Icons/Air.png"),
	preload("res://Assets/Icons/Paper.png"),
	preload("res://Assets/Icons/Sponge.png"),
	preload("res://Assets/Icons/Wolf.png"),
	preload("res://Assets/Icons/Tree.png"),
	preload("res://Assets/Icons/Human.png"),
	preload("res://Assets/Icons/Snake.png"),
	preload("res://Assets/Icons/Scissors.png"),
	preload("res://Assets/Icons/Fire.png")
]

# --- In-game music tracks (3 songs that rotate) ---
const GAME_TRACKS: Array[AudioStream] = [
	preload("res://Assets/Songs/2012_november_fakeAwake04 back to A minor.wav"),
	preload("res://Assets/Songs/battleThemeA.mp3"),
	preload("res://Assets/Songs/Heavy Concept A Bass Master.wav")
]

@onready var player1_model :Node3D = $"Player1"
@onready var player2_model :Node3D = $"Player2"

@onready var player1_camera: Camera3D = $"Player1cam"
@onready var player2_camera: Camera3D = $"Player2cam"

@onready var lobby_ui: Control = $CanvasLayer/LobbyUI
@onready var host_button: Button = $CanvasLayer/LobbyUI/Panel/HostButton
@onready var join_button: Button = $CanvasLayer/LobbyUI/Panel/JoinButton
@onready var port_line: LineEdit = $CanvasLayer/LobbyUI/Panel/PortLineEdit
@onready var lobby_status: Label = $CanvasLayer/LobbyUI/Panel/LobbyStatusLabel

@onready var game_ui: Control = $CanvasLayer/GameUI
@onready var gesture_container: Control = $CanvasLayer/GameUI/GestureContainer
@onready var hover_label: Label = $CanvasLayer/GameUI/GestureContainer/HoverLabel
@onready var hover_timer: Timer = $CanvasLayer/GameUI/HoverTimer
@onready var result_label: Label = $CanvasLayer/GameUI/ResultLabel
@onready var p1_score_label: Label = $CanvasLayer/GameUI/P1ScoreLabel
@onready var p2_score_label: Label = $CanvasLayer/GameUI/P2ScoreLabel
@onready var turn_status_label: Label = $CanvasLayer/GameUI/TurnStatusLabel
@onready var cheat_hint_label: Label = $CanvasLayer/GameUI/CheatHintLabel
@onready var timer_label: Label = $CanvasLayer/GameUI/TimerLabel
@onready var selection_label: Label = $CanvasLayer/GameUI/SelectionLabel

@onready var anim_player: AnimationPlayer = $AnimationPlayer
@onready var turn_timer: Timer = $TurnTimer

# In-game music player
@onready var music_player: AudioStreamPlayer = $MusicPlayer

var is_host: bool = false
var local_player: int = 0      # 1 = host, 2 = client
var lobby_code: int = 0

var p1_score: int = 0
var p2_score: int = 0

var current_starter: int = 1
var current_player: int = 1

var p1_choice: int = -1
var p2_choice: int = -1

var input_locked: bool = true
var can_choose: bool = false

var cheat_used_this_round: bool = false

var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var gesture_icons: Array[Control] = []
var gesture_display_names: Array[String] = []

var last_hover_index: int = -1

# music rotation state
var _track_order: Array[int] = []
var _current_track_index: int = 0


func _ready() -> void:
	game_ui.visible = false
	lobby_status.text = "Click Host to create a local game."

	host_button.pressed.connect(_on_host_pressed)
	join_button.pressed.connect(_on_join_pressed)

	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)

	turn_timer.one_shot = true
	turn_timer.timeout.connect(_on_turn_timeout)

	hover_timer.one_shot = true
	hover_timer.timeout.connect(_on_hover_timeout)

	_build_gesture_names_from_textures()
	_create_gesture_icons()
	_update_timer_label()

	# Start in-game music rotation
	_setup_music()


func _process(_delta: float) -> void:
	_update_timer_label()


# ------------------ Utility ------------------

func _get_local_ip() -> String:
	for addr in IP.get_local_addresses():
		if not addr.begins_with("127.") and ":" not in addr:
			return addr
	return "127.0.0.1"


func _build_gesture_names_from_textures() -> void:
	gesture_display_names.clear()
	for tex in GESTURE_TEXTURES:
		if tex:
			var base: String = tex.resource_path.get_file().get_basename()
			gesture_display_names.append(base.capitalize())
		else:
			gesture_display_names.append("Unknown")


func _hide_selection_ui() -> void:
	if selection_label:
		selection_label.text = ""
		selection_label.visible = false

	if hover_label:
		hover_label.text = ""
		hover_label.visible = false

	if cheat_hint_label:
		cheat_hint_label.text = ""

	if turn_status_label:
		turn_status_label.visible = false


func _show_turn_status() -> void:
	if not turn_status_label:
		return

	turn_status_label.visible = true
	if local_player == current_player:
		turn_status_label.text = "Your turn"
	else:
		turn_status_label.text = "Waiting for opponent..."


func _set_cheat_default_text() -> void:
	if cheat_hint_label:
		cheat_hint_label.text = "Press Q to cheat (25% chance you'll get it right)"


# -------- In-game music helpers --------


func _setup_music() -> void:
	if not music_player:
		return

	if not music_player.finished.is_connected(_on_music_finished):
		music_player.finished.connect(_on_music_finished)

	_reset_track_order()
	_play_next_track()

func _reset_track_order() -> void:
	_track_order = [0, 1, 2]
	_track_order.shuffle()
	_current_track_index = 0

func _play_next_track() -> void:
	if not music_player:
		return
	if GAME_TRACKS.is_empty():
		return

	if _current_track_index >= _track_order.size():
		_reset_track_order()

	var track_idx: int = _track_order[_current_track_index]
	_current_track_index += 1

	music_player.stream = GAME_TRACKS[track_idx]
	music_player.play()

func _on_music_finished() -> void:
	_play_next_track()


# ------------------ Host / Join ------------------

func _on_host_pressed() -> void:
	rng.randomize()
	lobby_code = rng.randi_range(10000, 65535)

	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(lobby_code, 1)
	if err != OK:
		lobby_status.text = "Failed to host: %s" % error_string(err)
		return

	multiplayer.multiplayer_peer = peer
	is_host = true
	local_player = 1

	var ip := _get_local_ip()
	lobby_status.text = "Game code: %d\nHost: %s:%d\nWaiting..." % [lobby_code, ip, lobby_code]
	port_line.text = str(lobby_code)


func _on_join_pressed() -> void:
	var ip: String = "127.0.0.1"
	if port_line.text == "":
		lobby_status.text = "Enter game code."
		return

	lobby_code = int(port_line.text)
	if lobby_code < 1 or lobby_code > 65535:
		lobby_status.text = "Invalid code (10000–65535)."
		return

	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, lobby_code)
	if err != OK:
		lobby_status.text = "Failed to join: %s" % error_string(err)
		return

	multiplayer.multiplayer_peer = peer
	is_host = false
	local_player = 2
	lobby_status.text = "Connecting (local) with code %d..." % lobby_code


# ------------------ Multiplayer callbacks ------------------

func _on_peer_connected(id: int) -> void:
	if multiplayer.is_server():
		lobby_status.text = "Player joined! Starting game..."
		rpc("rpc_start_game")
		_start_game()


func _on_peer_disconnected(id: int) -> void:
	lobby_ui.visible = true
	game_ui.visible = false
	lobby_status.text = "Other player disconnected."


func _on_connected_to_server() -> void:
	lobby_status.text = "Connected! Waiting for host..."


func _on_connection_failed() -> void:
	lobby_status.text = "Connection failed."


@rpc("authority")
func rpc_start_game() -> void:
	_start_game()


# ------------------ Game start / turn flow ------------------

func _start_game() -> void:
	lobby_ui.visible = false
	game_ui.visible = true

	p1_score = 0
	p2_score = 0
	p1_choice = -1
	p2_choice = -1
	current_starter = 1
	current_player = 1
	input_locked = false
	can_choose = (local_player == current_player)
	cheat_used_this_round = false

	_hide_selection_ui()
	_set_cheat_default_text()

	result_label.visible = true
	result_label.text = "Game begins. First to %d wins!" % WIN_GOAL

	_setup_player_colors()
	_update_local_camera()
	_reset_camera_pose()
	_reset_player_poses()
	_update_scores()

	if multiplayer.is_server():
		rpc("rpc_set_turn", current_starter)


func _begin_turn(player: int) -> void:
	_reset_camera_pose()
	_reset_player_poses()

	current_player = player
	can_choose = (local_player == player)
	input_locked = false
	cheat_used_this_round = false

	_hide_selection_ui()
	_set_cheat_default_text()

	if turn_timer:
		turn_timer.start(30.0)

	if timer_label:
		timer_label.visible = true
		_update_timer_label()

	_apply_icon_state()
	_show_turn_status()


@rpc("any_peer", "call_local", "reliable")
func rpc_set_turn(player: int) -> void:
	_begin_turn(player)


@rpc("any_peer", "call_local", "reliable")
func rpc_lock_input(lock: bool) -> void:
	input_locked = lock
	if lock:
		can_choose = false
	_hide_selection_ui()
	_apply_icon_state()


func _on_turn_timeout() -> void:
	if not multiplayer.is_server():
		return

	var auto_choice: int = rng.randi_range(0, GESTURES.size() - 1)
	if current_player == 1 and p1_choice == -1:
		_register_choice(1, auto_choice)
	elif current_player == 2 and p2_choice == -1:
		_register_choice(2, auto_choice)


func _update_timer_label() -> void:
	if not timer_label:
		return
	if turn_timer.is_stopped():
		timer_label.text = ""
	else:
		var remaining: int = int(ceil(turn_timer.time_left))
		timer_label.text = "Time left: %d" % remaining


# ------------------ Gesture icons ------------------

func _create_gesture_icons() -> void:
	if not ResourceLoader.exists(GESTURE_ICON_SCENE_PATH):
		push_error("GestureIcon scene not found at %s" % GESTURE_ICON_SCENE_PATH)
		return
	var icon_scene: PackedScene = preload(GESTURE_ICON_SCENE_PATH)

	if gesture_container == null:
		push_error("Gesture container not found (GameUI/GestureContainer).")
		return

	await get_tree().process_frame

	var container_size: Vector2 = gesture_container.size
	var min_side: float = min(container_size.x, container_size.y)

	var icon_size: int = clamp(int(min_side / 9.5), 40, 80)
	var radius: float = min_side * 0.6
	var center: Vector2 = container_size / 2.0

	for c in gesture_container.get_children():
		if String(c.name).begins_with("GestureIcon_"):
			c.queue_free()
	gesture_icons.clear()

	var total: int = GESTURES.size()
	for i in range(total):
		var node := icon_scene.instantiate()
		if not (node is Control):
			push_error("GestureIcon root must be a Control.")
			return

		node.name = "GestureIcon_%d" % i
		node.custom_minimum_size = Vector2(icon_size, icon_size)
		node.set("gesture_index", i)

		if node.has_method("set_icon") and i < GESTURE_TEXTURES.size():
			node.call("set_icon", GESTURE_TEXTURES[i])

		var angle: float = TAU * float(i) / float(total)
		var pos: Vector2 = center + Vector2(cos(angle), sin(angle)) * radius \
			- Vector2(icon_size, icon_size) * 0.5
		node.position = pos

		if node.has_signal("hovered"):
			node.connect("hovered", Callable(self, "_on_icon_hovered"))
		if node.has_signal("unhovered"):
			node.connect("unhovered", Callable(self, "_on_icon_unhovered"))
		if node.has_signal("chosen"):
			node.connect("chosen", Callable(self, "_on_icon_chosen"))

		gesture_container.add_child(node)
		gesture_icons.append(node)

	if hover_label:
		hover_label.visible = false

	_apply_icon_state()


func _apply_icon_state() -> void:
	if gesture_container:
		gesture_container.visible = can_choose and not input_locked

	for icon in gesture_icons:
		if icon and icon is Control:
			icon.disabled = input_locked or (not can_choose)


# ------------------ Hover & click ------------------

func _on_icon_hovered(index: int) -> void:
	if index < 0 or index >= gesture_icons.size():
		return

	last_hover_index = index

	var gesture_name := "?"
	if index < gesture_display_names.size():
		gesture_name = gesture_display_names[index]
	elif index < GESTURES.size():
		gesture_name = GESTURES[index]

	if hover_label:
		hover_label.text = gesture_name
		hover_label.visible = true

		var icon := gesture_icons[index] as Control
		if icon:
			var rect: Rect2 = icon.get_rect()
			var center: Vector2 = icon.position + rect.size / 2.0
			var label_size: Vector2 = hover_label.get_minimum_size()

			hover_label.position = center + Vector2(
				-label_size.x / 2.0,
				-rect.size.y / 2.0 - label_size.y - 4.0
			)

	_update_hover_highlights(index)

	if hover_timer:
		hover_timer.start(4.0)


func _on_icon_unhovered() -> void:
	if hover_label:
		hover_label.text = ""
		hover_label.visible = false


func _on_hover_timeout() -> void:
	last_hover_index = -1
	for icon in gesture_icons:
		if icon and icon.has_method("set_highlight"):
			icon.call("set_highlight", "none")


func _on_icon_chosen(index: int) -> void:
	if input_locked or not can_choose:
		return
	_submit_choice(index)


func _update_hover_highlights(hovered_idx: int) -> void:
	if hovered_idx < 0 or hovered_idx >= GESTURES.size():
		for icon in gesture_icons:
			if icon and icon.has_method("set_highlight"):
				icon.call("set_highlight", "none")
		return

	for i in range(gesture_icons.size()):
		var icon := gesture_icons[i]
		if icon == null or not icon.has_method("set_highlight"):
			continue
		if i == hovered_idx:
			icon.call("set_highlight", "self")
		else:
			var res := get_round_result(hovered_idx, i)
			if res == 1:
				icon.call("set_highlight", "win")
			elif res == -1:
				icon.call("set_highlight", "lose")
			else:
				icon.call("set_highlight", "none")


# ------------------ Choices & results ------------------

func get_round_result(p1_index: int, p2_index: int) -> int:
	if p1_index == p2_index:
		return 0
	var n: int = GESTURES.size()
	var diff: int = int((p2_index - p1_index + n) % n)
	return -1 if diff >= 1 and diff <= 7 else 1


func _submit_choice(choice_index: int) -> void:
	if selection_label and local_player == current_player:
		if choice_index >= 0 and choice_index < GESTURES.size():
			var gname: String = GESTURES[choice_index]
			selection_label.visible = true
			selection_label.text = "You selected %s" % gname

	if multiplayer.is_server():
		_register_choice(local_player, choice_index)
	else:
		rpc_id(1, "rpc_submit_choice", choice_index)


@rpc("any_peer")
func rpc_submit_choice(choice_index: int) -> void:
	var sender: int = multiplayer.get_remote_sender_id()
	var player: int = 1 if sender == 1 else 2
	_register_choice(player, choice_index)


func _register_choice(player: int, choice_index: int) -> void:
	if player == 1:
		p1_choice = choice_index
	else:
		p2_choice = choice_index

	turn_timer.stop()

	if p1_choice != -1 and p2_choice != -1:
		input_locked = true
		can_choose = false
		rpc("rpc_lock_input", true)
		_play_reveal()
	else:
		var next_player: int = 2 if player == 1 else 1
		rpc("rpc_set_turn", next_player)


func _play_reveal() -> void:
	rpc("rpc_start_reveal", p1_choice, p2_choice)


@rpc("any_peer", "call_local", "reliable")
func rpc_start_reveal(c1: int, c2: int) -> void:
	_hide_selection_ui()

	if turn_timer:
		turn_timer.stop()
	if timer_label:
		timer_label.visible = false
		timer_label.text = ""

	if anim_player and anim_player.has_animation("cam_spin"):
		anim_player.play("cam_spin")
		anim_player.animation_finished.connect(_on_cam_spin_finished, CONNECT_ONE_SHOT)

	if player1_model and player1_model.has_method("play_throw"):
		player1_model.call("play_throw", GESTURES[c1])
	if player2_model and player2_model.has_method("play_throw"):
		player2_model.call("play_throw", GESTURES[c2])


func _on_cam_spin_finished(anim_name: StringName) -> void:
	if anim_name != "cam_spin":
		return

	if multiplayer.is_server():
		_resolve_round()


func _resolve_round() -> void:
	if not multiplayer.is_server():
		return

	var result: int = get_round_result(p1_choice, p2_choice)

	if result == 1:
		p1_score += 1
	elif result == -1:
		p2_score += 1

	rpc("rpc_show_round_result", result, p1_choice, p2_choice, p1_score, p2_score)
	rpc_show_round_result(result, p1_choice, p2_choice, p1_score, p2_score)


@rpc("authority")
func rpc_show_round_result(result: int, c1: int, c2: int, s1: int, s2: int) -> void:
	p1_score = s1
	p2_score = s2
	_update_scores()

	var p1_name: String = GESTURES[c1]
	var p2_name: String = GESTURES[c2]

	result_label.visible = true

	if result == 0:
		result_label.text = "Tie! Player 1 and Player 2 both chose %s." % p1_name
	elif result == 1:
		result_label.text = "Player 1 wins! %s beats %s." % [p1_name, p2_name]
	else:
		result_label.text = "Player 2 wins! %s beats %s." % [p2_name, p1_name]

	if p1_score >= WIN_GOAL or p2_score >= WIN_GOAL:
		if p1_score > p2_score:
			result_label.text += "\nPlayer 1 wins the match!"
		elif p2_score > p1_score:
			result_label.text += "\nPlayer 2 wins the match!"
		input_locked = true
		_apply_icon_state()
		return

	await get_tree().create_timer(2.0).timeout

	result_label.visible = false
	p1_choice = -1
	p2_choice = -1
	current_starter = 3 - current_starter
	rpc("rpc_set_turn", current_starter)


func _update_scores() -> void:
	p1_score_label.text = "Player 1: %d" % p1_score
	p2_score_label.text = "Player 2: %d" % p2_score


# ------------------ Cheat (Q) ------------------

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("cheat"):
		if not multiplayer.multiplayer_peer:
			return

		var my_peer_id: int = multiplayer.get_unique_id()

		if multiplayer.is_server():
			_handle_cheat_request(my_peer_id)
		else:
			rpc_id(1, "rpc_request_cheat")


@rpc("any_peer")
func rpc_request_cheat() -> void:
	if not multiplayer.is_server():
		return

	var sender_id: int = multiplayer.get_remote_sender_id()
	_handle_cheat_request(sender_id)


func _handle_cheat_request(peer_id: int) -> void:
	var player_id: int = 1 if peer_id == 1 else 2

	var opponent_choice: int = -1
	if player_id == 1:
		opponent_choice = p2_choice
	else:
		opponent_choice = p1_choice

	if opponent_choice == -1:
		rpc_id(peer_id, "rpc_show_cheat_hint",
			"how can you cheat if they haven't picked yet?")
		return

	if player_id != current_player:
		return

	if cheat_used_this_round:
		return

	cheat_used_this_round = true

	rng.randomize()
	var roll: int = rng.randi_range(1, 4)
	var shown_index: int
	if roll == 1:
		shown_index = opponent_choice
	else:
		shown_index = rng.randi_range(0, GESTURES.size() - 1)

	var gesture_name: String = GESTURES[shown_index]
	var text: String = "maybe.... %s" % gesture_name
	rpc_id(peer_id, "rpc_show_cheat_hint", text)


@rpc("any_peer", "call_local")
func rpc_show_cheat_hint(text: String) -> void:
	if cheat_hint_label:
		cheat_hint_label.text = text


# ------------------ Player models / cameras ------------------

func _setup_player_colors() -> void:
	var red  := Color(1.0, 0.3, 0.3)  # Player 1
	var blue := Color(0.3, 0.5, 1.0)  # Player 2

	if player1_model and player1_model.has_method("set_color"):
		player1_model.set_color(red)
	if player2_model and player2_model.has_method("set_color"):
		player2_model.set_color(blue)


func _update_local_camera() -> void:
	if not player1_camera or not player2_camera:
		return

	if local_player == 1:
		player1_camera.current = true
		player2_camera.current = false
	elif local_player == 2:
		player1_camera.current = false
		player2_camera.current = true


func _reset_camera_pose() -> void:
	if anim_player and anim_player.has_animation("RESET"):
		anim_player.play("RESET")
		anim_player.seek(0.0, true)
		anim_player.stop()


func _reset_player_poses() -> void:
	if player1_model and player1_model.has_method("reset_pose"):
		player1_model.call("reset_pose")
	if player2_model and player2_model.has_method("reset_pose"):
		player2_model.call("reset_pose")
