extends Node3D

const MEMORY_PATH := "user://operator_memory.json"
const BASE_PILL_TIME := 480.0
const MOUSE_SENS := 0.0025

var world_root: Node3D
var player: CharacterBody3D
var camera: Camera3D
var ray: RayCast3D
var silhouette: Node3D
var silhouette_distance := 16.0
var silhouette_level := 0
var silhouette_frozen := false

var state := "boot"
var memory := {}
var tone := "unknown"
var forced_start := false
var refusals := 0
var console_step := 0

var movement_locked := true
var world_time := 0.0
var pill_timer := BASE_PILL_TIME
var pill_inventory: Array[String] = []
var pills_consumed := 0
var phone_cycles := 0
var correct_calls := 0
var missed_calls := 0
var mirror_seen := false
var terminal_seen := false
var cabinet_open := false
var red_effect_timer := 0.0
var blue_effect_timer := 0.0

var ringing := false
var ringing_timer := 0.0
var next_phone_time := 30.0
var question := {}
var question_timer := 0.0
var pin_buffer := ""

var yaw := 0.0
var pitch := 0.0

var materials := {}
var terminal_panel: Panel
var terminal_text: RichTextLabel
var choices_box: VBoxContainer
var hud_label: Label
var prompt_label: Label
var center_label: Label
var phone_panel: Panel
var phone_label: Label
var fx_rect: ColorRect
var message_timer := 0.0
var last_message := ""

func _ready() -> void:
	randomize()
	ensure_input_actions()
	load_memory()
	create_materials()
	build_world()
	build_ui()
	start_console()

func ensure_input_actions() -> void:
	_add_key_action("move_forward", KEY_W)
	_add_key_action("move_back", KEY_S)
	_add_key_action("move_left", KEY_A)
	_add_key_action("move_right", KEY_D)
	_add_key_action("interact", KEY_E)
	_add_key_action("use_pill", KEY_Q)
	_add_key_action("run", KEY_SHIFT)
	_add_key_action("option_1", KEY_1)
	_add_key_action("option_2", KEY_2)
	_add_key_action("option_3", KEY_3)
	_add_key_action("restart", KEY_R)

func _add_key_action(action: String, keycode: Key) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	if InputMap.action_get_events(action).is_empty():
		var ev := InputEventKey.new()
		ev.keycode = keycode
		InputMap.action_add_event(action, ev)

func load_memory() -> void:
	memory = {
		"runs": 0,
		"deaths": 0,
		"silhouette_deaths": 0,
		"last_tone": "none",
		"accepted_once": false,
		"forced_once": false
	}
	if FileAccess.file_exists(MEMORY_PATH):
		var file := FileAccess.open(MEMORY_PATH, FileAccess.READ)
		var parsed = JSON.parse_string(file.get_as_text())
		if typeof(parsed) == TYPE_DICTIONARY:
			for k in parsed.keys():
				memory[k] = parsed[k]
	memory["runs"] = int(memory.get("runs", 0)) + 1
	save_memory()

func save_memory() -> void:
	var file := FileAccess.open(MEMORY_PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify(memory, "\t"))

func create_materials() -> void:
	materials["wall"] = make_mat(Color(0.22, 0.22, 0.23), 0.0)
	materials["floor"] = make_mat(Color(0.12, 0.11, 0.10), 0.0)
	materials["wood"] = make_mat(Color(0.25, 0.16, 0.09), 0.0)
	materials["metal"] = make_mat(Color(0.33, 0.33, 0.35), 0.0)
	materials["black"] = make_mat(Color(0.0, 0.0, 0.0), 0.0)
	materials["green"] = make_mat(Color(0.0, 1.0, 0.35), 0.9)
	materials["red"] = make_mat(Color(0.85, 0.05, 0.03), 0.6)
	materials["blue"] = make_mat(Color(0.18, 0.45, 1.0), 0.55)
	materials["white"] = make_mat(Color(0.9, 0.9, 0.82), 0.15)
	materials["yellow"] = make_mat(Color(1.0, 0.9, 0.2), 0.65)

func make_mat(color: Color, emission_power: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	if emission_power > 0.0:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = emission_power
	return mat

func build_world() -> void:
	world_root = Node3D.new()
	world_root.name = "World3D"
	add_child(world_root)
	world_root.visible = false

	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.005, 0.005, 0.006)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.16, 0.16, 0.18)
	env.ambient_light_energy = 0.22
	env_node.environment = env
	world_root.add_child(env_node)

	var moon := DirectionalLight3D.new()
	moon.name = "Cold ceiling light"
	moon.light_energy = 0.9
	moon.rotation_degrees = Vector3(-65, -25, 0)
	world_root.add_child(moon)

	var room_light := OmniLight3D.new()
	room_light.name = "Unstable room lamp"
	room_light.light_color = Color(0.55, 0.8, 0.65)
	room_light.light_energy = 1.3
	room_light.omni_range = 8.0
	room_light.position = Vector3(0, 2.9, 0)
	world_root.add_child(room_light)

	# Room
	create_box("room_floor", Vector3(0, -0.1, 0), Vector3(8, 0.2, 8), materials["floor"])
	create_box("room_ceiling", Vector3(0, 3.05, 0), Vector3(8, 0.2, 8), materials["wall"])
	create_box("wall_left", Vector3(-4, 1.5, 0), Vector3(0.2, 3.0, 8), materials["wall"])
	create_box("wall_right", Vector3(4, 1.5, 0), Vector3(0.2, 3.0, 8), materials["wall"])
	create_box("wall_back", Vector3(0, 1.5, 4), Vector3(8, 3.0, 0.2), materials["wall"])
	create_box("front_wall_left", Vector3(-2.8, 1.5, -4), Vector3(2.4, 3.0, 0.2), materials["wall"])
	create_box("front_wall_right", Vector3(2.8, 1.5, -4), Vector3(2.4, 3.0, 0.2), materials["wall"])
	create_box("front_wall_top", Vector3(0, 2.65, -4), Vector3(3.2, 0.7, 0.2), materials["wall"])

	# Corridor
	create_box("corridor_floor", Vector3(0, -0.1, -9.2), Vector3(3.2, 0.2, 10.4), materials["floor"])
	create_box("corridor_ceiling", Vector3(0, 3.05, -9.2), Vector3(3.2, 0.2, 10.4), materials["wall"])
	create_box("corridor_left", Vector3(-1.6, 1.5, -9.2), Vector3(0.2, 3.0, 10.4), materials["wall"])
	create_box("corridor_right", Vector3(1.6, 1.5, -9.2), Vector3(0.2, 3.0, 10.4), materials["wall"])
	create_box("corridor_end", Vector3(0, 1.5, -14.4), Vector3(3.2, 3.0, 0.2), materials["wall"])

	# Furniture and interactives
	create_box("bed", Vector3(2.6, 0.35, 1.8), Vector3(2.2, 0.35, 1.0), materials["metal"])
	create_box("desk", Vector3(-1.2, 0.45, 2.6), Vector3(1.8, 0.25, 0.8), materials["wood"])
	create_interactive_box("cabinet_pin_14", "cabinet", Vector3(-3.15, 0.75, 0.6), Vector3(0.7, 1.5, 0.9), materials["metal"])
	create_interactive_box("old_phone", "phone", Vector3(1.48, 1.35, -6.5), Vector3(0.12, 0.65, 0.35), materials["yellow"])
	create_interactive_box("pill_shadow", "pill", Vector3(-0.85, 0.16, -8.2), Vector3(0.35, 0.12, 0.35), materials["white"])
	create_interactive_box("mirror_01", "mirror", Vector3(-1.49, 1.45, -11.0), Vector3(0.08, 1.4, 0.85), materials["blue"])
	create_interactive_box("terminal", "terminal", Vector3(0.0, 0.65, -12.9), Vector3(1.1, 0.75, 0.25), materials["green"])
	create_interactive_box("final_door", "exit", Vector3(0.0, 1.15, -14.25), Vector3(1.1, 2.2, 0.12), materials["wood"])

	add_label3d("КАЛЕНДАРЬ\nзачёркнуто всё, кроме: 14", Vector3(-1.7, 1.65, 3.88), Vector3(0, 180, 0), 0.16, Color(0.0, 1.0, 0.35))
	add_label3d("ПИН: дата первого сеанса", Vector3(-1.2, 0.9, 2.15), Vector3(-75, 0, 0), 0.11, Color(0.0, 1.0, 0.35))
	add_label3d("ВЫХОД НЕ ТУДА", Vector3(0, 2.35, -13.98), Vector3(0, 0, 0), 0.13, Color(1.0, 0.1, 0.1))

	build_player()
	build_silhouette()

func build_player() -> void:
	player = CharacterBody3D.new()
	player.name = "Player"
	player.position = Vector3(0, 0.0, 2.1)
	world_root.add_child(player)

	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.height = 1.75
	capsule.radius = 0.33
	shape.shape = capsule
	shape.position = Vector3(0, 0.88, 0)
	player.add_child(shape)

	camera = Camera3D.new()
	camera.name = "FirstPersonCamera"
	camera.current = true
	camera.fov = 75
	camera.position = Vector3(0, 1.62, 0)
	player.add_child(camera)

	ray = RayCast3D.new()
	ray.name = "InteractRay"
	ray.target_position = Vector3(0, 0, -3.0)
	ray.enabled = true
	camera.add_child(ray)

	# First-person hands: simple prototype meshes.
	var left_hand := MeshInstance3D.new()
	left_hand.mesh = BoxMesh.new()
	left_hand.mesh.size = Vector3(0.13, 0.13, 0.42)
	left_hand.material_override = materials["white"]
	left_hand.position = Vector3(-0.32, -0.33, -0.75)
	left_hand.rotation_degrees = Vector3(-14, -20, 7)
	camera.add_child(left_hand)

	var right_hand := MeshInstance3D.new()
	right_hand.mesh = BoxMesh.new()
	right_hand.mesh.size = Vector3(0.13, 0.13, 0.42)
	right_hand.material_override = materials["white"]
	right_hand.position = Vector3(0.32, -0.33, -0.75)
	right_hand.rotation_degrees = Vector3(-14, 20, -7)
	camera.add_child(right_hand)

func build_silhouette() -> void:
	silhouette = Node3D.new()
	silhouette.name = "Dark Silhouette"
	world_root.add_child(silhouette)

	var body := MeshInstance3D.new()
	body.mesh = BoxMesh.new()
	body.mesh.size = Vector3(0.65, 1.65, 0.28)
	body.material_override = materials["black"]
	body.position = Vector3(0, 0.95, 0)
	silhouette.add_child(body)

	var head := MeshInstance3D.new()
	head.mesh = SphereMesh.new()
	head.mesh.radius = 0.33
	head.mesh.height = 0.62
	head.material_override = materials["black"]
	head.position = Vector3(0, 1.95, 0)
	silhouette.add_child(head)

	var eyes := MeshInstance3D.new()
	eyes.mesh = BoxMesh.new()
	eyes.mesh.size = Vector3(0.38, 0.04, 0.03)
	eyes.material_override = materials["white"]
	eyes.position = Vector3(0, 2.02, 0.16)
	silhouette.add_child(eyes)

	silhouette.visible = false
	update_silhouette_position(true)

func create_box(name: String, pos: Vector3, size: Vector3, mat: Material, collision := true) -> Node3D:
	var root: Node3D
	if collision:
		var body := StaticBody3D.new()
		root = body
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		col.shape = shape
		body.add_child(col)
	else:
		root = Node3D.new()
	root.name = name
	root.position = pos
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = mat
	root.add_child(mesh)
	world_root.add_child(root)
	return root

func create_interactive_box(name: String, kind: String, pos: Vector3, size: Vector3, mat: Material) -> StaticBody3D:
	var node := create_box(name, pos, size, mat, true) as StaticBody3D
	node.set_meta("interactive", kind)
	node.add_to_group("interactive")
	return node

func add_label3d(text: String, pos: Vector3, rot_deg: Vector3, size: float, color: Color) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = 48
	label.pixel_size = size / 48.0
	label.modulate = color
	label.outline_size = 2
	label.position = pos
	label.rotation_degrees = rot_deg
	world_root.add_child(label)

func build_ui() -> void:
	var canvas := CanvasLayer.new()
	canvas.name = "UI"
	add_child(canvas)

	fx_rect = ColorRect.new()
	fx_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	fx_rect.color = Color(0, 0, 0, 0)
	canvas.add_child(fx_rect)

	terminal_panel = Panel.new()
	terminal_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas.add_child(terminal_panel)

	terminal_text = RichTextLabel.new()
	terminal_text.set_anchors_preset(Control.PRESET_FULL_RECT)
	terminal_text.offset_left = 40
	terminal_text.offset_top = 36
	terminal_text.offset_right = -40
	terminal_text.offset_bottom = -170
	terminal_text.bbcode_enabled = false
	terminal_text.scroll_active = false
	terminal_text.add_theme_color_override("default_color", Color(0.0, 1.0, 0.35))
	terminal_text.add_theme_font_size_override("normal_font_size", 20)
	terminal_panel.add_child(terminal_text)

	choices_box = VBoxContainer.new()
	choices_box.anchor_left = 0.08
	choices_box.anchor_top = 0.76
	choices_box.anchor_right = 0.92
	choices_box.anchor_bottom = 0.96
	choices_box.add_theme_constant_override("separation", 8)
	terminal_panel.add_child(choices_box)

	hud_label = Label.new()
	hud_label.position = Vector2(18, 18)
	hud_label.size = Vector2(620, 220)
	hud_label.add_theme_font_size_override("font_size", 18)
	hud_label.visible = false
	canvas.add_child(hud_label)

	prompt_label = Label.new()
	prompt_label.anchor_left = 0.27
	prompt_label.anchor_top = 0.84
	prompt_label.anchor_right = 0.73
	prompt_label.anchor_bottom = 0.96
	prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt_label.add_theme_font_size_override("font_size", 20)
	prompt_label.visible = false
	canvas.add_child(prompt_label)

	center_label = Label.new()
	center_label.anchor_left = 0.48
	center_label.anchor_top = 0.47
	center_label.anchor_right = 0.52
	center_label.anchor_bottom = 0.53
	center_label.text = "+"
	center_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	center_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	center_label.add_theme_font_size_override("font_size", 26)
	center_label.visible = false
	canvas.add_child(center_label)

	phone_panel = Panel.new()
	phone_panel.anchor_left = 0.58
	phone_panel.anchor_top = 0.14
	phone_panel.anchor_right = 0.96
	phone_panel.anchor_bottom = 0.86
	phone_panel.visible = false
	canvas.add_child(phone_panel)

	phone_label = Label.new()
	phone_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	phone_label.offset_left = 22
	phone_label.offset_top = 22
	phone_label.offset_right = -22
	phone_label.offset_bottom = -22
	phone_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	phone_label.add_theme_font_size_override("font_size", 20)
	phone_panel.add_child(phone_label)

func start_console() -> void:
	state = "console"
	console_step = 0
	movement_locked = true
	world_root.visible = false
	terminal_panel.visible = true
	hud_label.visible = false
	prompt_label.visible = false
	center_label.visible = false
	phone_panel.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var intro := "[color=#00ff66]>>> УСТАНОВЛЕНО СОЕДИНЕНИЕ С: ПОДОПЫТНЫЙ_#%04d[/color]\n" % randi_range(1000, 9999)
	intro += ">>> ВРЕМЯ СЕАНСА: НЕ ОПРЕДЕЛЕНО\n"
	intro += ">>> СТАТУС: ПЕРВИЧНЫЙ КОНТАКТ\n\n"
	intro += "Оператор: Привет.\nОператор: Я вижу, что ты запустил эту программу.\nОператор: Ты один?"
	set_console(intro, ["Кто ты? Как ты меня нашёл?", "Откуда ты знаешь, что я один? Ты меня видишь?", "Да... я один. Что тебе нужно?"])

func set_console(text: String, choices: Array[String]) -> void:
	terminal_text.text = text
	for child in choices_box.get_children():
		child.queue_free()
	for i in range(choices.size()):
		var idx := i + 1
		var b := Button.new()
		b.text = "%d. %s" % [idx, choices[i]]
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func(): handle_option(idx))
		choices_box.add_child(b)

func handle_option(num: int) -> void:
	if state == "console":
		console_choice(num)
	elif state == "phone":
		answer_phone(num)

func console_choice(num: int) -> void:
	if console_step == 0:
		if num == 1:
			tone = "aggressive"
			set_console("Оператор: Интересно.\nОператор: Первый вопрос — о моей личности.\nОператор: Второй — о том, как я тебя нашёл.\nОператор: Ты уже чувствуешь угрозу. Это хорошо.\n\n>>> ФЛАГ УСТАНОВЛЕН: ТОН_АГРЕССИВНЫЙ", ["Я запустил игру. Это всё.", "Я не помню. Где я?", "Пожалуйста, просто скажи, что происходит."])
		elif num == 2:
			tone = "suspicious"
			set_console("Оператор: [НЕТ ОТВЕТА 3 СЕКУНДЫ]\nОператор: Ты задаёшь правильные вопросы.\nОператор: Но ответы — не всегда то, что ты хочешь услышать.\nОператор: Я вижу то, что нужно видеть.\n\n>>> ФЛАГ УСТАНОВЛЕН: ТОН_ПОДОЗРИТЕЛЬНЫЙ", ["Я запустил игру. Это всё.", "Я не помню. Где я?", "Пожалуйста, просто скажи, что происходит."])
		else:
			tone = "passive"
			set_console("Оператор: Честность.\nОператор: Редкое качество.\nОператор: Или... страх маскируется под честность?\nОператор: Главное — ты здесь. И ты один.\n\n>>> ФЛАГ УСТАНОВЛЕН: ТОН_ПАССИВНЫЙ", ["Я запустил игру. Это всё.", "Я не помню. Где я?", "Пожалуйста, просто скажи, что происходит."])
		memory["last_tone"] = tone
		save_memory()
		console_step = 1
	elif console_step == 1:
		var response := "Оператор: Давай уточним кое-что.\n"
		if tone == "aggressive":
			response += "Оператор: Ты хочешь знать, кто я. Но знаешь ли ты — кто ТЫ?\n"
		elif tone == "suspicious":
			response += "Оператор: Ты боишься, что за тобой следят. Разумно. Но бесполезно.\n"
		else:
			response += "Оператор: Ты хочешь знать, что мне нужно. Сначала — кое-что другое.\n"
		response += "\nОператор: Ты чувствуешь, что что-то не так.\nОператор: Но чувство — не лекарство.\nОператор: А лекарство — вот оно.\n\n[ASCII-Таблетка появляется на экране]\n\nОператор: Ты знаешь, что это?"
		set_console(response, ["Таблетка. Ты хочешь, чтобы я её принял?", "Это ловушка. Ничего не принимаю.", "Я... не знаю. Страшно."])
		console_step = 2
	elif console_step == 2:
		var response2 := "Оператор: Да. Это таблетка.\nОператор: И да, я хочу, чтобы ты её принял.\n\nОператор: Посмотри на свои руки.\nОператор: Ты чувствуешь, что теряешь контроль?"
		set_console(response2, ["Да. И я ненавижу это.", "Ты манипулируешь мной. Я это вижу.", "Да... я не понимаю, что происходит."])
		console_step = 3
	elif console_step == 3:
		var final_text := "Оператор: Мы говорим уже слишком долго.\nОператор: Время течёт иначе здесь.\n"
		if tone == "aggressive":
			final_text += "Оператор: Ты боролся. Хорошо. Но борьба утомляет.\n"
		elif tone == "suspicious":
			final_text += "Оператор: Ты анализировал. Хорошо. Но анализ не лечит.\n"
		else:
			final_text += "Оператор: Ты ждал. Хорошо. Но ожидание — не выход.\n"
		final_text += "\nОператор: Я предлагаю тебе выбор. Последний в этой... игре.\n\nОператор: Ты готов принять таблетку?\nСкажи: Я ГОТОВ."
		set_console(final_text, ["Я ГОТОВ", "Нет. Я не готов.", "Что будет, если я откажусь?"])
		console_step = 4
	elif console_step == 4:
		if num == 1:
			memory["accepted_once"] = true
			save_memory()
			start_rupture(false)
		elif num == 2:
			refusals += 1
			if refusals >= 3:
				memory["forced_once"] = true
				save_memory()
				start_rupture(true)
			else:
				set_console("Оператор: ...\nОператор: Я ожидал этого.\nОператор: Но отказ — тоже выбор.\nОператор: И у каждого выбора — последствия.\n\n[КНОПКА «НЕТ» ДРОЖИТ. ЭКРАН МЕРЦАЕТ КРАСНЫМ.]", ["Я ГОТОВ", "Нет. Я не готов.", "Что будет, если я откажусь?"])
		else:
			set_console("Оператор: Уклонение.\nОператор: Ты хочешь знать последствия, не принимая решения.\nОператор: Ладно. Я покажу.\n\n[НА 1 СЕКУНДУ: ТЁМНЫЙ КОРИДОР. ВДАЛИ ЧЁРНАЯ ФИГУРА. ОНА ПОВОРАЧИВАЕТ ГОЛОВУ В КАМЕРУ.]\n\nОператор: Теперь скажи мне.", ["Я ГОТОВ"])

func start_rupture(forced: bool) -> void:
	forced_start = forced
	state = "rupture"
	movement_locked = true
	world_root.visible = false
	phase_reset()
	for child in choices_box.get_children():
		child.queue_free()
	if forced_start:
		silhouette_level = 1
	else:
		pill_timer = BASE_PILL_TIME + 120.0

func phase_reset() -> void:
	world_time = 0.0
	message_timer = 0.0

func update_rupture(delta: float) -> void:
	world_time += delta
	var t := world_time
	var text := "Оператор: Хорошо.\nОператор: Очень хорошо.\n\n"
	if t > 1.5:
		text += ">>> ПОДТВЕРЖДЕНИЕ ПРИНЯТО\n>>> ИНИЦИАЛИЗАЦИЯ ПРОТОКОЛА: СЕАНС_АЛЬФА\n"
	if t > 3.0:
		text += ">>> ЗАГРУЗКА МОДУЛЯ: ПЕРЦЕПЦИЯ\n>>> ЗАГРУЗКА МОДУЛЯ: КОГНИЦИЯ\n>>> ЗАГРУЗКА МОДУЛЯ: ДВИЖЕНИЕ\n"
	if t > 5.0:
		text += "\n[СИМВОЛЫ НА ЭКРАНЕ НАЧИНАЮТ СТЕКАТЬ ВНИЗ]\nОператор: Не паникуй.\nОператор: Ты почувствуешь...\n"
	if t > 7.0:
		text += "Оператор: ...лёгкость.\n"
	if t > 8.0:
		fx_rect.color = Color(1, 1, 1, clamp(1.0 - (t - 8.0) * 2.5, 0.0, 1.0))
	if t > 8.5:
		fx_rect.color = Color(0, 0, 0, clamp((t - 8.5) * 1.5, 0.0, 1.0))
	if t > 10.0:
		start_awakening()
		return
	terminal_text.text = text

func start_awakening() -> void:
	state = "awakening"
	world_time = 0.0
	terminal_panel.visible = false
	world_root.visible = true
	hud_label.visible = true
	prompt_label.visible = true
	center_label.visible = true
	movement_locked = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	fx_rect.color = Color(0, 0, 0, 1)
	show_message("Тишина. Потом дыхание. Как будто кто-то рядом.", 5.0)

func update_awakening(delta: float) -> void:
	world_time += delta
	if world_time < 3.0:
		fx_rect.color = Color(0, 0, 0, 1)
		prompt_label.text = "Экран чёрный. Слышно тиканье часов и гул вентиляции."
	elif world_time < 6.0:
		fx_rect.color = Color(0, 0, 0, 0.75)
		prompt_label.text = "В центре появляется точка света. Глаза открываются."
	elif world_time < 10.0:
		fx_rect.color = Color(0, 0, 0, 0.35)
		prompt_label.text = "Ты лежишь в тёмной комнате. Мышью можно осмотреться. Двигаться пока нельзя."
	elif world_time < 13.0:
		fx_rect.color = Color(0, 0, 0, 0.12)
		prompt_label.text = "В ладони — что-то маленькое и белое. Где-то справа звонит телефон."
	else:
		start_world()

func start_world() -> void:
	state = "world"
	world_time = 0.0
	movement_locked = false
	pill_inventory.append("white")
	next_phone_time = 30.0
	fx_rect.color = Color(0, 0, 0, 0)
	show_message("WASD — ходить. Мышь — смотреть. E — взаимодействовать. Q — принять таблетку. Первый звонок скоро.", 7.0)
	update_hud()

func _process(delta: float) -> void:
	if state == "rupture":
		update_rupture(delta)
	elif state == "awakening":
		update_awakening(delta)
	elif state in ["world", "phone", "pin"]:
		update_game(delta)
	elif state == "ending":
		update_ending(delta)

func _physics_process(delta: float) -> void:
	if state in ["world", "phone"] and not movement_locked:
		move_player(delta)

func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and state in ["awakening", "world", "phone"] and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw -= event.relative.x * MOUSE_SENS
		pitch = clamp(pitch - event.relative.y * MOUSE_SENS, deg_to_rad(-82), deg_to_rad(82))
		player.rotation.y = yaw
		camera.rotation.x = pitch

	if event.is_action_pressed("option_1"):
		handle_option(1)
	elif event.is_action_pressed("option_2"):
		handle_option(2)
	elif event.is_action_pressed("option_3"):
		handle_option(3)
	elif event.is_action_pressed("interact"):
		interact()
	elif event.is_action_pressed("use_pill"):
		use_pill()
	elif event.is_action_pressed("restart") and state == "ending":
		get_tree().reload_current_scene()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	if state == "pin" and event is InputEventKey and event.pressed and not event.echo:
		handle_pin_input(event)

func move_player(delta: float) -> void:
	var input_vec := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var speed := 3.1
	if Input.is_action_pressed("run"):
		speed = 5.0
	if state == "phone":
		speed *= 0.45
	var forward := -player.global_transform.basis.z
	var right := player.global_transform.basis.x
	var direction := (right * input_vec.x + forward * -input_vec.y)
	if direction.length() > 0.01:
		direction = direction.normalized()
	player.velocity.x = direction.x * speed
	player.velocity.z = direction.z * speed
	player.velocity.y -= 18.0 * delta
	if player.is_on_floor():
		player.velocity.y = -0.1
	player.move_and_slide()

func update_game(delta: float) -> void:
	world_time += delta
	if state != "pin":
		pill_timer -= delta
	if red_effect_timer > 0.0:
		red_effect_timer -= delta
	if blue_effect_timer > 0.0:
		blue_effect_timer -= delta

	if pill_timer <= 30.0 and pill_timer > 15.0:
		fx_rect.color = Color(0.6, 0, 0, 0.12)
	elif pill_timer <= 15.0 and pill_timer > 0.0:
		fx_rect.color = Color(0.7, 0, 0, 0.25)
	elif red_effect_timer > 0.0 and int(red_effect_timer * 4.0) % 2 == 0:
		fx_rect.color = Color(0.8, 0, 0, 0.18)
	elif blue_effect_timer > 0.0:
		fx_rect.color = Color(0.15, 0.4, 1.0, 0.12)
	elif state != "phone":
		fx_rect.color = Color(0, 0, 0, 0)

	if pill_timer <= 0.0:
		start_timer_death()
		return

	if not ringing and state == "world" and world_time >= next_phone_time:
		start_ringing()
	if ringing and state == "world":
		ringing_timer -= delta
		if ringing_timer <= 0.0:
			miss_phone()
	if state == "phone":
		question_timer -= delta
		if question_timer <= 0.0:
			phone_fail("Ты молчал слишком долго.")
		else:
			refresh_phone_panel()

	update_silhouette(delta)
	update_prompt()
	update_hud()

func update_prompt() -> void:
	if message_timer > 0.0:
		message_timer -= get_process_delta_time()
		prompt_label.text = last_message
		return
	if state == "pin":
		prompt_label.text = "Введите PIN: %s  | Enter — подтвердить | Backspace — стереть" % pin_buffer
		return
	if ray and ray.is_colliding():
		var obj := ray.get_collider()
		if obj and obj.has_meta("interactive"):
			var kind := str(obj.get_meta("interactive"))
			prompt_label.text = "E — взаимодействовать: " + translate_kind(kind)
			return
	prompt_label.text = ""

func translate_kind(kind: String) -> String:
	match kind:
		"cabinet": return "шкафчик с PIN-кодом"
		"phone": return "старый телефон"
		"pill": return "таблетка"
		"mirror": return "зеркало"
		"terminal": return "терминал"
		"exit": return "последняя дверь"
		_: return kind

func update_hud() -> void:
	var mm := int(max(pill_timer, 0.0)) / 60
	var ss := int(max(pill_timer, 0.0)) % 60
	var call_text := "ОЖИДАЕТСЯ"
	if ringing:
		call_text = "ЗВОНОК: %.0f сек" % ringing_timer
	if state == "phone":
		call_text = "РАЗГОВОР: %.0f сек" % question_timer
	var sil_text := "НЕАКТИВЕН"
	if silhouette_level > 0:
		sil_text = "УРОВЕНЬ %d" % silhouette_level
	var extra := ""
	if forced_start:
		extra += "\nСТАРТ: ЖЁСТКИЙ / Оператор помнит отказ"
	if mirror_seen:
		extra += "\nЗЕРКАЛО: истинное положение Силуэта видно"
	hud_label.text = "ТАБЛЕТКИ: %d | Таймер: %02d:%02d\nТЕЛЕФОН: %s\nСИЛУЭТ: %s | Цикл: %d\nQ — принять таблетку | E — взаимодействовать%s" % [pill_inventory.size(), mm, ss, call_text, sil_text, phone_cycles + 1, extra]

func interact() -> void:
	if state == "pin":
		return
	if state not in ["world", "phone"]:
		return
	if not ray.is_colliding():
		show_message("Здесь нечего трогать.", 2.0)
		return
	var obj := ray.get_collider()
	if obj == null or not obj.has_meta("interactive"):
		show_message("Здесь нечего трогать.", 2.0)
		return
	var kind := str(obj.get_meta("interactive"))
	match kind:
		"cabinet": interact_cabinet()
		"phone": interact_phone()
		"pill": interact_pill(obj)
		"mirror": interact_mirror()
		"terminal": interact_terminal()
		"exit": interact_exit()

func interact_cabinet() -> void:
	if cabinet_open:
		show_message("Шкафчик пуст. На внутренней стороне нацарапано: НЕ ПРОПУСКАТЬ.", 3.0)
		return
	state = "pin"
	pin_buffer = ""
	show_message("Шкафчик заперт. Нужен PIN.", 2.0)

func handle_pin_input(event: InputEventKey) -> void:
	if event.keycode >= KEY_0 and event.keycode <= KEY_9:
		pin_buffer += str(event.keycode - KEY_0)
	elif event.keycode >= KEY_KP_0 and event.keycode <= KEY_KP_9:
		pin_buffer += str(event.keycode - KEY_KP_0)
	elif event.keycode == KEY_BACKSPACE and pin_buffer.length() > 0:
		pin_buffer = pin_buffer.substr(0, pin_buffer.length() - 1)
	elif event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER:
		if pin_buffer == "14":
			cabinet_open = true
			pill_inventory.append("white")
			pill_inventory.append("blue")
			state = "world"
			show_message("Шкафчик открыт: белая таблетка, синяя таблетка и обгоревшая карта этажа.", 5.0)
		else:
			state = "world"
			increase_silhouette("Неверный PIN. В коридоре что-то сдвинулось.")
	elif event.keycode == KEY_ESCAPE:
		state = "world"

func interact_phone() -> void:
	if state == "phone":
		return
	if ringing:
		start_phone_question()
	else:
		show_message("В трубке только гудки. Оператор молчит.", 3.0)

func interact_pill(obj: Object) -> void:
	var types := ["white", "white", "white", "red", "red", "blue", "black"]
	var pill_type: String = types.pick_random()
	pill_inventory.append(pill_type)
	show_message("Ты поднял таблетку: %s." % pill_name(pill_type), 3.0)
	if obj is Node:
		(obj as Node).queue_free()

func interact_mirror() -> void:
	mirror_seen = true
	if silhouette_level == 0:
		show_message("В зеркале ты видишь себя с телефоном. За спиной стоит Силуэт, хотя в реальности его нет.", 5.0)
		silhouette_level = max(silhouette_level, 1)
	else:
		show_message("Зеркало показывает правду: Силуэт ближе, чем кажется.", 4.0)
		increase_silhouette("Зеркало треснуло.")

func interact_terminal() -> void:
	terminal_seen = true
	if mirror_seen and correct_calls >= 2:
		start_ending("УДАЛЕНИЕ", "Оператор: ...ошибка в протоколе.\nОбнаружена рекурсия.\nИнициирую удаление.\n\nФайлы игры визуально растворяются. Оператор шепчет: Ты взломал систему изнутри.")
	else:
		show_message("Терминал: OPERATOR_LOG // терапевт стал пациентом // протокол повреждён.", 5.0)

func interact_exit() -> void:
	if pills_consumed >= 3 and correct_calls >= 3:
		start_ending("ПОКОРНОСТЬ", "Последняя дверь открыта. За ней чистая больничная палата.\nОператор: Ты прошёл курс лечения. Теперь ты — часть протокола.")
	elif pills_consumed == 0 and world_time > 180.0:
		start_ending("ПРОРЫВ", "Мир впервые становится цветным. Силуэт поднимает руку, но не атакует.\nОператор: Ты доказал, что протокол несовершенен.")
	else:
		show_message("Дверь не открывается. Сначала переживи несколько циклов.", 4.0)

func use_pill() -> void:
	if state not in ["world", "phone"]:
		return
	if pill_inventory.is_empty():
		show_message("Таблеток нет. Таймер продолжает идти.", 3.0)
		return
	var pill := pill_inventory.pop_back()
	pills_consumed += 1
	match pill:
		"white":
			pill_timer = BASE_PILL_TIME
			show_message("Белая таблетка. Таймер сброшен. Оператор: Хорошо. Продолжай.", 4.0)
		"blue":
			pill_timer = BASE_PILL_TIME + 240.0
			blue_effect_timer = 30.0
			show_message("Синяя таблетка. Мир стал резче. Скрытые детали видны лучше.", 4.0)
		"red":
			pill_timer = BASE_PILL_TIME
			red_effect_timer = 120.0
			show_message("Красная таблетка. Экран пульсирует. Шёпоты повторяют твои ответы из пролога.", 5.0)
		"black":
			silhouette_level = 0
			silhouette.visible = false
			show_message("Чёрная таблетка. Таймер не сброшен. Силуэт исчез, но Оператор замолчал.", 5.0)

func pill_name(pill: String) -> String:
	match pill:
		"white": return "белая"
		"blue": return "синяя / чистая"
		"red": return "красная / грязная"
		"black": return "чёрная / пустая"
		_: return pill

func start_ringing() -> void:
	ringing = true
	ringing_timer = 45.0
	show_message("Телефон звонит. Звук режет воздух. Найди аппарат и нажми E.", 5.0)

func miss_phone() -> void:
	ringing = false
	missed_calls += 1
	increase_silhouette("Ты пропустил звонок. Из темноты донеслось дыхание.")
	next_phone_time = world_time + max(50.0, 120.0 - phone_cycles * 10.0)

func start_phone_question() -> void:
	state = "phone"
	ringing = false
	question_timer = 45.0
	question = make_question()
	phone_panel.visible = true
	refresh_phone_panel()

func make_question() -> Dictionary:
	var stage := phone_cycles + 1
	if stage == 1:
		var options := ["3", "7", "14"]
		var correct_idx := randi_range(1, 3)
		return {"text": "Какое число я загадал?", "options": options, "correct": correct_idx}
	elif stage == 2:
		var count := pill_inventory.size()
		return {"text": "Сколько таблеток у тебя сейчас?", "options": [str(max(count - 1, 0)), str(count), str(count + 1)], "correct": 2}
	elif stage == 3:
		return {"text": "Как меня зовут?", "options": ["Оператор", "Собеседник", "Ты не говорил"], "correct": 3}
	elif stage == 4:
		return {"text": "Какой PIN был у шкафчика в комнате?", "options": ["042", "314", "14"], "correct": 3}
	else:
		return {"text": "Почему ты продолжаешь принимать таблетки?", "options": ["Чтобы выжить", "Потому что ты заставляешь", "Я не знаю"], "correct": 0}

func refresh_phone_panel() -> void:
	var opt: Array = question.get("options", [])
	phone_label.text = "📞 ВХОДЯЩИЙ ВЫЗОВ\n\nОператор:\n\"%s\"\n\nТАЙМЕР: %02d сек\n\n1. %s\n2. %s\n3. %s\n\nМожно медленно идти, но трубка занимает одну руку." % [question.get("text", "..."), int(question_timer), opt[0], opt[1], opt[2]]

func answer_phone(num: int) -> void:
	var correct := int(question.get("correct", 1))
	if correct == 0 or num == correct:
		phone_success(num)
	else:
		phone_fail("Неверный ответ. Оператор: Я всё помню.")

func phone_success(_num: int) -> void:
	phone_panel.visible = false
	state = "world"
	phone_cycles += 1
	correct_calls += 1
	next_phone_time = world_time + max(60.0, 150.0 - phone_cycles * 15.0)
	show_message("Оператор: Хорошо. Связь работает. Отвечай. Всегда отвечай.", 4.0)

func phone_fail(reason: String) -> void:
	phone_panel.visible = false
	state = "world"
	phone_cycles += 1
	missed_calls += 1
	next_phone_time = world_time + max(45.0, 120.0 - phone_cycles * 10.0)
	if question.get("text", "").begins_with("Почему"):
		pill_timer = max(pill_timer - 120.0, 5.0)
		show_message("Оператор: Правильно. Потому что не знаешь. Таймер сокращён.", 4.0)
	else:
		increase_silhouette(reason)

func increase_silhouette(reason: String) -> void:
	silhouette_level = clamp(silhouette_level + 1, 1, 5)
	silhouette_distance = max(2.4, 16.0 - silhouette_level * 2.5)
	update_silhouette_position(true)
	show_message(reason + " Силуэт стал ближе: уровень %d." % silhouette_level, 5.0)
	if silhouette_level >= 5:
		start_silhouette_death()

func update_silhouette(delta: float) -> void:
	if silhouette_level <= 0:
		silhouette.visible = false
		return
	silhouette.visible = true
	var to_sil := silhouette.global_position - camera.global_position
	var dir := to_sil.normalized()
	var forward := -camera.global_transform.basis.z
	silhouette_frozen = forward.dot(dir) > 0.72
	if not silhouette_frozen and silhouette_level >= 2:
		var approach := delta * (0.35 + silhouette_level * 0.12)
		if red_effect_timer > 0.0:
			approach *= 1.5
		silhouette_distance = max(1.2, silhouette_distance - approach)
		update_silhouette_position(false)
	elif silhouette_frozen:
		silhouette.look_at(camera.global_position, Vector3.UP)
	if silhouette_distance <= 1.35 or silhouette_level >= 5:
		start_silhouette_death()

func update_silhouette_position(force_corridor: bool) -> void:
	if player == null or silhouette == null:
		return
	var forward := -camera.global_transform.basis.z if camera else Vector3(0, 0, -1)
	var pos := player.global_position + forward.normalized() * silhouette_distance
	# Keep it in the corridor for the horror-composition unless it is very close.
	if force_corridor or silhouette_distance > 4.0:
		pos.x = clamp(pos.x, -0.9, 0.9)
		pos.z = clamp(pos.z, -13.5, -5.0)
	pos.y = 0.0
	silhouette.global_position = pos
	if camera:
		silhouette.look_at(camera.global_position, Vector3.UP)

func start_timer_death() -> void:
	memory["deaths"] = int(memory.get("deaths", 0)) + 1
	save_memory()
	start_ending("ТАЙМЕР ИСТЁК", "Экран не гаснет сразу.\nСтены стекают вниз, как расплавленный воск.\nПол проваливается. В пустоте — сотни белых точек.\nОператор смеётся, будто через воду.\n\nНажми R, чтобы начать заново.")

func start_silhouette_death() -> void:
	memory["deaths"] = int(memory.get("deaths", 0)) + 1
	memory["silhouette_deaths"] = int(memory.get("silhouette_deaths", 0)) + 1
	save_memory()
	if int(memory.get("silhouette_deaths", 0)) >= 5:
		start_ending("ЗАМЕНА", "Последняя смерть не гасит экран.\nТы смотришь уже глазами Силуэта.\nОператор: Протокол требует баланса. Один входит. Один остаётся.\n\nРежим СИЛУЭТ разблокирован в концепции. Нажми R.")
	else:
		start_ending("ПОГЛОЩЕНИЕ", "Силуэт заполняет всё поле зрения.\nПоследний кадр: два белых пятна вместо глаз.\nТишина. Потом звук ломания внутри.\n\nОператор запомнит это. Нажми R.")

func start_ending(title: String, body: String) -> void:
	state = "ending"
	movement_locked = true
	phone_panel.visible = false
	terminal_panel.visible = true
	world_root.visible = true
	for child in choices_box.get_children():
		child.queue_free()
	terminal_text.text = ">>> %s\n\n%s" % [title, body]
	fx_rect.color = Color(0, 0, 0, 0.72)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func update_ending(_delta: float) -> void:
	prompt_label.text = "R — перезапуск"

func show_message(text: String, seconds: float) -> void:
	last_message = text
	message_timer = seconds

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		save_memory()
