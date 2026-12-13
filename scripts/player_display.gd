class_name PlayerDisplay
extends Control

@onready var player_portrait: AnimatedSprite2D = $PlayerPortrait
@onready var hp_bar: TextureProgressBar = $PlayerHPBar
@onready var shield_badge: TextureRect = $ShieldBadge
@onready var shield_label: RichTextLabel = $ShieldBadge/ShieldAmount
@onready var player_hp_label: RichTextLabel = $PlayerHPLabel
@onready var petty_cash_label: RichTextLabel = $PettyCashLabel

var current_shield: int = 0
var _max_hp: int = 50
var _shown_cash: int = 0
var camera: Camera2D

func setup(player_hp: int, max_hp: int, cash: int = 0) -> void:
	hp_bar.max_value = max_hp
	hp_bar.value = player_hp
	_max_hp = max_hp
	shield_badge.visible = false
	player_portrait.play("idle")
	_set_hp_text(player_hp)
	_shown_cash = cash
	_set_cash_text(cash)
	
	camera = get_tree().get_first_node_in_group("camera")

func _set_cash_text(value: int) -> void:
	petty_cash_label.text = "[color=#ffd060]$%d[/color]" % value

func update_cash(new_cash: int) -> void:
	if new_cash == _shown_cash:
		return
	var from := _shown_cash
	_shown_cash = new_cash
	var gained := new_cash > from

	# Roll the number
	create_tween().tween_method(_set_cash_text, from, new_cash, 0.3).set_trans(Tween.TRANS_SINE)

	# Pop
	petty_cash_label.pivot_offset = petty_cash_label.size / 2.0
	var flash := Color(1.4, 1.4, 0.6) if gained else Color(1.5, 0.5, 0.5)
	var t := create_tween()
	t.tween_property(petty_cash_label, "modulate", flash, 0.05)
	t.parallel().tween_property(petty_cash_label, "scale", Vector2(1.3, 1.3), 0.05)
	t.chain().tween_property(petty_cash_label, "modulate", Color.WHITE, 0.2)
	t.parallel().tween_property(petty_cash_label, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BOUNCE)

func _set_hp_text(current_val: int) -> void:
	player_hp_label.text = "[center][b]" + str(current_val) + "[/b] [color=#8899a6]/ " + str(_max_hp) + "[/color][/center]"

func update_hp(new_hp: int) -> void:
	var current_hp_int := int(hp_bar.value)
	
	if new_hp == current_hp_int:
		return # HP didn't change, no need to flash!
		
	var is_heal := new_hp > current_hp_int
	var flash_color := Color(0.4, 1.5, 0.4) if is_heal else Color(1.5, 0.4, 0.4)
	
	# Center the pivot so the scale animation expands from the middle!
	player_hp_label.pivot_offset = player_hp_label.size / 2.0
	
	# 1. Smoothly fill/drain the bar
	create_tween().tween_property(hp_bar, "value", new_hp, 0.3).set_trans(Tween.TRANS_SINE)
	
	# 2. Smoothly "roll" the numbers
	var num_tween := create_tween()
	num_tween.tween_method(_set_hp_text, current_hp_int, new_hp, 0.3).set_trans(Tween.TRANS_SINE)
	
	# 3. Add the juicy Impact/Heal "Pop"
	var pop_tween := create_tween()
	pop_tween.tween_property(player_hp_label, "modulate", flash_color, 0.05)
	pop_tween.parallel().tween_property(player_hp_label, "scale", Vector2(1.4, 1.4), 0.05).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	
	# Settle back to white and normal scale
	pop_tween.chain().tween_property(player_hp_label, "modulate", Color.WHITE, 0.2)
	pop_tween.parallel().tween_property(player_hp_label, "scale", Vector2(1.0, 1.0), 0.25).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)

func set_shield(amount: int) -> void:
	current_shield = amount
	if amount > 0:
		var t := shield_badge.create_tween()
		shield_badge.set_meta("active_tween", t)
		shield_badge.pivot_offset = shield_badge.size / 2.0
		
		if not shield_badge.visible:
			shield_badge.scale = Vector2.ZERO
			shield_badge.visible = true
			
		# Make gaining shields feel a bit punchier
		t.tween_property(shield_badge, "scale", Vector2(1.3, 1.3), 0.10).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		t.chain().tween_property(shield_badge, "scale", Vector2(1.0, 1.0), 0.15).set_trans(Tween.TRANS_BOUNCE)
		t.parallel().tween_property(shield_badge, "rotation", 0.0, 0.1)
		shield_label.text = str(amount)
	else:
		shield_badge.visible = false


func clear_shield() -> void:
	set_shield(0)

# Returns actual HP damage taken after shield absorbs what it can
func absorb_damage(incoming: int) -> int:
	var absorbed := mini(current_shield, incoming)
	set_shield(current_shield - absorbed)
	var hp_damage := incoming - absorbed
	return hp_damage

func play_hit() -> void:
	camera.screen_shake(6, 0.1)
	var origin := player_portrait.position
	var t := create_tween()
	t.tween_property(player_portrait, "modulate", Color(1.5, 0.3, 0.3), 0.04)
	t.parallel().tween_property(player_portrait, "position:x", origin.x - 10, 0.05)
	t.chain().tween_property(player_portrait, "position:x", origin.x + 10, 0.05)
	t.chain().tween_property(player_portrait, "position:x", origin.x, 0.07)
	t.chain().tween_property(player_portrait, "modulate", Color.WHITE, 0.15)
	await t.finished

# When a hit is fully blocked
func play_blocked() -> void:
	# Make sure it scales from the center!
	shield_badge.pivot_offset = shield_badge.size / 2.0
	player_hp_label.pivot_offset = player_hp_label.size / 2.0
	
	var t := create_tween()
	
	# 1. Shield Badge pulses HUGE and glows super bright white/blue
	t.tween_property(shield_badge, "scale", Vector2(1.5, 1.5), 0.06).set_trans(Tween.TRANS_SINE)
	t.parallel().tween_property(shield_badge, "modulate", Color(1.5, 2.0, 2.5), 0.06)
	
	# 2. Flash the HP Label Cyan so the eye catches the block
	t.parallel().tween_property(player_hp_label, "modulate", Color(0.5, 1.5, 2.5), 0.05)
	t.parallel().tween_property(player_hp_label, "scale", Vector2(1.15, 1.15), 0.05)
	
	# 3. Bar flashes blue (using higher HDR values to make it pop)
	t.parallel().tween_property(hp_bar, "modulate", Color(1.2, 1.8, 2.5), 0.05)
	
	# Settle everything back to normal
	t.chain().tween_property(shield_badge, "scale", Vector2(1.0, 1.0), 0.15).set_trans(Tween.TRANS_BOUNCE)
	t.parallel().tween_property(shield_badge, "modulate", Color.WHITE, 0.15)
	t.parallel().tween_property(player_hp_label, "modulate", Color.WHITE, 0.2)
	t.parallel().tween_property(player_hp_label, "scale", Vector2(1.0, 1.0), 0.2)
	t.parallel().tween_property(hp_bar, "modulate", Color.WHITE, 0.2)
	
	await t.finished



func play_shield_break(absorbed_amount: int, exact: bool) -> void:
	shield_badge.visible = true
	shield_label.text = str(absorbed_amount)
	shield_badge.modulate = Color.WHITE
	shield_badge.scale = Vector2.ONE
	# Scale from center, not top-left corner — this is why it was drifting
	shield_badge.pivot_offset = shield_badge.size / 2.0
	
	var t := shield_badge.create_tween()
	
	if exact:
		# Clean precise drain — white flash, then implodes neatly
		t.tween_property(shield_badge, "modulate", Color(1.8, 2.0, 2.5), 0.06)
		t.parallel().tween_property(shield_badge, "scale", Vector2(1.15, 1.15), 0.06)
		t.chain().tween_property(shield_badge, "scale", Vector2(0.0, 0.0), 0.14) \
			.set_trans(Tween.TRANS_CIRC).set_ease(Tween.EASE_IN)
		t.parallel().tween_property(shield_badge, "modulate:a", 0.0, 0.12)
	else:
		# Overkill — micro-shake first, then red implosion
		var ox := shield_badge.position.x
		t.tween_property(shield_badge, "position:x", ox + 5, 0.03)
		t.chain().tween_property(shield_badge, "position:x", ox - 5, 0.03)
		t.chain().tween_property(shield_badge, "position:x", ox + 3, 0.025)
		t.chain().tween_property(shield_badge, "position:x", ox, 0.025)
		t.chain().tween_property(shield_badge, "modulate", Color(2.0, 0.4, 0.4), 0.05)
		t.parallel().tween_property(shield_badge, "scale", Vector2(1.1, 1.1), 0.05)
		t.chain().tween_property(shield_badge, "scale", Vector2(0.0, 0.0), 0.12) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		t.parallel().tween_property(shield_badge, "modulate:a", 0.0, 0.10)
		
	t.tween_callback(func():
		shield_badge.visible = false
		shield_badge.modulate = Color.WHITE
		shield_badge.scale = Vector2.ONE
		shield_badge.pivot_offset = Vector2.ZERO
	)
	await t.finished


func get_global_center() -> Vector2:
	return global_position + size * 0.5
