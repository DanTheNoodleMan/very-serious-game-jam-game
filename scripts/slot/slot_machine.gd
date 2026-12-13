# slot_machine.gd
class_name SlotMachine extends Control

signal spin_finished(results: Array[SymbolData])
signal spin_start
signal player_learned_hold
signal global_popup_requested(text: String, style: ReelPopup.Style)

@onready var logic: SlotMachineLogic = $SlotMachineLogic
@onready var reels_box: HBoxContainer = $MarginContainer/Reels
@onready var info_labels: Array[RichTextLabel] = [
	$SymbolInfoRow/InfoLabel0,
	$SymbolInfoRow/InfoLabel1,
	$SymbolInfoRow/InfoLabel2,
]

@export var spin_sound: AudioStream
@export var reel_thump: AudioStream
@export var border_tex: Texture2D
@export var lock_tex: Texture2D

const SPIN_SFX_LENGTH := 1.4 # seconds — update if you swap the file
const SPIN_DURATIONS := [0.6, 1.0, 1.4]
const POPUP_COLORS := {
	ReelPopup.Style.BUFF:       Color(1.0, 0.8, 0.2),
	ReelPopup.Style.DEBUFF:     Color(1.0, 0.4, 0.4),
	ReelPopup.Style.INFO:       Color(0.7, 0.85, 1.0),
	ReelPopup.Style.SHIELD:     Color(0.376, 0.8, 1.0),     # 60ccff
	ReelPopup.Style.HEAL:       Color(0.376, 0.933, 0.502), # 60ee80
}

var combat: CombatContext
var _rules: Array[ReelRules] = [ReelRules.new(), ReelRules.new(), ReelRules.new()]

var _reels: Array[SlotReel] = []
var _stopped_count: int = 0
var is_spinning: bool = false
var interactible: bool = false # BattleManager controls this
var _last_results: Array[SymbolData] = []
var _labels_settled := false

func setup(c: CombatContext) -> void:
	combat = c
	logic.shared_pool = c.run.symbol_pool     # reels now cycle the run's real pool
	logic.reset_holds()
	logic.active_symbols = [null, null, null] # nothing carries over from the previous fight
	_last_results = []
	_labels_settled = false
	for label in info_labels:
		label.text = ""
	for reel in _reels:
		reel.initialise(logic.shared_pool)
	apply_reel_rules([ReelRules.new(), ReelRules.new(), ReelRules.new()])

func apply_reel_rules(rules: Array[ReelRules]) -> void:
	_rules = rules
	logic.reel_rules = rules
	for i in 3:
		_reels[i].apply_rules(rules[i])

func _can_hold(i: int) -> bool:
	return _rules[i].can_spin and _rules[i].enabled


func _ready() -> void:
	# Listen for when the math is done
	logic.spin_calculated.connect(_on_spin_calculated)
	_build_reels()

func _build_reels() -> void:
	# Clear out any placeholder panels in the editor
	for child in reels_box.get_children():
		child.queue_free()
	
	reels_box.add_theme_constant_override("separation", 16)
	
	# Create 3 reels dynamically
	for i in 3:
		info_labels[i].mouse_filter = Control.MOUSE_FILTER_STOP
		info_labels[i].mouse_entered.connect(func():
			if not _labels_settled or combat == null or i >= _last_results.size() or _last_results[i] == null:
				return
			if _last_results[i] != null:
				var ctx = combat.make_battle_context(_last_results)
				ComboDictionary.calculate(ctx)
				TooltipManager.show_tooltip(info_labels[i], "The Math", ComboDictionary.build_tooltip_for_position(ctx, i), ComboDictionary.MATH_ACCENT_COLOR)
		)
		info_labels[i].mouse_exited.connect(func(): TooltipManager.hide_tooltip(info_labels[i]))
		var reel := SlotReel.new()
		reel.border_texture = border_tex
		reel.lock_texture = lock_tex
		reels_box.add_child(reel)
		reel.initialise(logic.shared_pool)
		reel.reel_stopped.connect(_on_reel_stopped.bind(i))
		reel.reel_clicked.connect(_on_reel_clicked.bind(i))
		_reels.append(reel)
		
		# Make sure labels pivot from their center for the pop animation
		info_labels[i].pivot_offset = info_labels[i].size * 0.5

# Called by BattleManager to start the process
func trigger_spin(player_hp: int = 100) -> void:
	if is_spinning: return
	spin_start.emit()
	is_spinning = true
	_labels_settled = false
	interactible = false # locked during spin
	_stopped_count = 0
	for label in info_labels:
		label.text = ""
	SFXManager.play(spin_sound, 0.0, 0.0, -10.0, 0.0, 0.0) 

	logic.trigger_spin(player_hp) # Tells logic to pick 3 symbols // player_hp for pity system
	

func get_reel_global_centers() -> Array[Vector2]:
	var positions: Array[Vector2] = []
	for reel in _reels:
		positions.append(reel.global_position + Vector2(reel.custom_minimum_size.x, reel.custom_minimum_size.y) * 0.5)
	return positions


# Triggered when logic finishes picking symbols
func _on_spin_calculated(results: Array[SymbolData]) -> void:
	_last_results = results
	# Tell the visual reels to start spinning to the chosen symbols
	for i in 3:
		var stay := logic.kept_slots[i] or not _rules[i].enabled
		_reels[i].spin_to(results[i], SPIN_DURATIONS[i], stay)

func _on_reel_stopped(index: int) -> void:
	_stopped_count += 1
	
	var label = info_labels[index]
	var symbol = _last_results[index]
	
	if symbol != null:
		var ctx = combat.make_battle_context(_last_results)
		var was_held: bool = logic.held_slots[index] or not _rules[index].can_spin
		
		for e in symbol.get_effects():
			e.on_landed(index, was_held, ctx)
		combat.player_statuses.on_symbol_landed(index, was_held, ctx)    # relics/statuses react too
		var popups := ctx.drain_popups()
		
		# Update the text to RAW base stats
		label.text = ComboDictionary.describe_symbol(symbol, true, combat)
		label.pivot_offset = label.size * 0.5
		
		var base_pitch := 0.9 + 0.1 * (_stopped_count - 1) + randf_range(-0.03, 0.03)		
		if not popups.is_empty():
			SFXManager.play(reel_thump, 0.0, 0.05, 5.0, base_pitch + 0.8)
			_pulse_info_label(index)
			for p in popups:
				_spawn_reel_floaty(p.text, p.reel_index, p.style)
		else:
			# --- THE NORMAL THUMP ---
			SFXManager.play(reel_thump, 0.0, 0.05, -2.0, base_pitch)
			label.scale = Vector2(0.5, 0.5)
			label.modulate = Color(1, 1, 1, 0)
			
			var t := create_tween()
			t.tween_property(label, "scale", Vector2(1.2, 1.2), 0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			t.parallel().tween_property(label, "modulate:a", 1.0, 0.08)
			t.chain().tween_property(label, "scale", Vector2(1.0, 1.0), 0.06).set_trans(Tween.TRANS_SINE)
		
		
	# If this was the last reel, finish the spin and update labels
	if _stopped_count == 3:
		is_spinning = false
		await _update_contextual_labels() # wait for animations to finish
		_labels_settled = true
		spin_finished.emit(_last_results)
		
# A tiny helper function to handle the floating text!
func _spawn_reel_floaty(text: String, reel_index: int, style: ReelPopup.Style = ReelPopup.Style.BUFF) -> void:
	var floaty := Label.new()
	floaty.text = text
	floaty.add_theme_font_override("font", load("uid://csmid407kor44")) # Your custom font
	floaty.add_theme_font_size_override("font_size", 24)
	floaty.add_theme_color_override("font_color", POPUP_COLORS[style]) # Bright Gold
	floaty.add_theme_color_override("font_outline_color", Color.BLACK)
	floaty.add_theme_constant_override("outline_size", 6)
	
	add_child(floaty)
	
	# Start it perfectly centered on the reel
	var reel = _reels[reel_index]
	floaty.global_position = reel.global_position + (reel.size / 2.0) - Vector2(10, 10)
	
	var ft := create_tween()
	# Float up and fade out!
	ft.tween_property(floaty, "scale", Vector2(1.0, 1.0), 0.4).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	ft.parallel().tween_property(floaty, "modulate:a", 0.0, 0.6).set_delay(0.2)
	ft.parallel().tween_property(floaty, "position:y", floaty.position.y - 18, 0.8)
	ft.tween_callback(floaty.queue_free)

func _pulse_info_label(index: int) -> void:
	var label := info_labels[index]
	label.pivot_offset = label.size * 0.5
	label.scale = Vector2(1.8, 1.8)
	label.modulate = Color(1.5, 1.3, 0.4, 1.0)
	var t := create_tween()
	t.tween_property(label, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(label, "modulate", Color.WHITE, 0.4).set_delay(0.1)

# Used for popups that happen outside a landing (lock-in, etc.)
func play_popups(popups: Array[ReelPopup]) -> void:
	if popups.is_empty(): return
	for p in popups:
		if p.reel_index == -1:
			# It's a UI popup! Tell the BattleManager to handle it.
			global_popup_requested.emit(p.text, p.style)
			SFXManager.play(reel_thump, 0.0, 0.05, 2.0, 1.6)
		else:
			# It's a normal Reel popup!
			_pulse_info_label(p.reel_index)
			_spawn_reel_floaty(p.text, p.reel_index, p.style)
			SFXManager.play(reel_thump, 0.0, 0.05, 2.0, 1.6)
	await get_tree().create_timer(0.3).timeout
	
func _update_contextual_labels() -> void:
	# Build a basic context just for UI display purposes
	var display_ctx = combat.make_battle_context(_last_results)
	
	# Fill display_ctx.buckets with all the final numbers
	ComboDictionary.calculate(display_ctx)

	for i in 3:
		if _last_results[i] == null: continue
		
		var new_text := ComboDictionary.get_label_for_position(display_ctx, i)
		var label := info_labels[i]
				
		if new_text == label.text:
			continue  # No change, skip animation
		
		await get_tree().create_timer(0.2).timeout
		label.text = new_text
		label.pivot_offset = label.size * 0.5
		# Small pop to draw attention to any value that changed
		var t := label.create_tween()
		t.tween_property(label, "scale", Vector2(1.18, 1.18), 0.07).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		t.chain().tween_property(label, "scale", Vector2(1.0, 1.0), 0.07).set_trans(Tween.TRANS_SINE)



func _on_reel_clicked(index: int) -> void:
	if not interactible or is_spinning: return
	if not _can_hold(index): return
	player_learned_hold.emit()
	var is_now_held = logic.toggle_hold(index)
	_reels[index].set_held(is_now_held, true)
	

# --- HOLD LOGIC ---
func _input(event: InputEvent) -> void:
	if is_spinning: return # Can't hold while spinning
	
	var pressed := -1
	if event.is_action_pressed("hold_1"): pressed = 0
	elif event.is_action_pressed("hold_2"): pressed = 1
	elif event.is_action_pressed("hold_3"): pressed = 2
	
	if pressed != -1 and _can_hold(pressed):
		# Toggle in logic, get the result, and apply to visual reel
		player_learned_hold.emit()
		var is_now_held = logic.toggle_hold(pressed)
		_reels[pressed].set_held(is_now_held, true)

# Called by BattleManager at the start of a new turn
func reset_all_holds() -> void:
	logic.reset_holds()
	for reel in _reels:
		reel.set_held(false, false)
