extends Node2D

@onready var ground_layer: TileMapLayer = $GroundLayer
@onready var grass_layer: TileMapLayer = $GrassLayer
@onready var obstacle_layer: TileMapLayer = $ObstacleLayer

@onready var grid_data: GridData = $Managers/GridData

@onready var cursor: Cursor = $UI/Cursor
@onready var selection: Sprite2D = $Overlay/Selection
@onready var grid: Sprite2D = $Overlay/Grid
@onready var movement_overlay: Node2D = $Overlay/MovementOverlay
@onready var undo_overlay: Node2D = $Overlay/UndoOverlay
@onready var attack_overlay: Node2D = $Overlay/AttackOverlay
var current_map_position: Vector2i = Vector2i(-999999, -999999)

@onready var deployment_manager: DeploymentManager = $Managers/DeploymentManager
@onready var pathfinding: Pathfinding = $Managers/Pathfinding
@onready var attack_system: AttackSystem = $Managers/AttackSystem
@onready var save_manager: WCSaveManager = $Managers/WCSaveManager

@onready var unit_info_panel: UnitInfoPanel = $UI/UnitInfoPanel
@onready var end_turn_button: Button = $UI/EndTurnButton

@onready var action_panel: Control = $UI/ActionPanel
@onready var attack_button: Button = $UI/ActionPanel/VBoxContainer/AttackButton
@onready var wait_button: Button = $UI/ActionPanel/VBoxContainer/WaitButton
@onready var cancel_button: Button = $UI/ActionPanel/VBoxContainer/CancelButton

# Battle result UI.
@onready var battle_result_panel: Control = $UI/BattleResultPanel
@onready var result_label: Label = $UI/BattleResultPanel/ResultLabel

# Hero scene used to create new units.
@export var hero_scene: PackedScene
# Goblin scene.
@export var goblin_scene: PackedScene
# Spear Warrior scene
@export var spear_warrior_scene: PackedScene
# Hellfire Rhino scene
@export var hellfire_rhino_scene: PackedScene

# ------------------------------------------------------------------
# Battle Phase
# ------------------------------------------------------------------

enum BattlePhase {
	DEPLOYMENT,
	HERO_TURN,
	ENEMY_TURN
}

# The current phase of the battle.
var current_phase: BattlePhase = BattlePhase.DEPLOYMENT

# Current battle round.
var round_count: int = 1

# Currently selected unit during the hero action phase.
var selected_unit: Unit = null

# All heroes currently in the battle.
var heroes: Array[Hero] = []

# All enemies currently in the battle.
var enemies: Array[Enemy] = []

# Cells currently reachable by the selected unit.
var movement_cells: Array[Vector2i] = []

# Whether the player is currently selecting a movement destination.
var is_movement_selection_active: bool = false

# Cells currently available for the selected Hero's attack.
var attack_cells: Array[Vector2i] = []

# Whether the player is currently selecting an attack target.
var is_attack_selection_active: bool = false

# Whether an attack animation is currently being executed.
var is_unit_attacking: bool = false

# Whether the battle has ended.
var battle_finished: bool = false

# Whether a unit is currently moving.
var is_unit_moving: bool = false

# Whether the action menu is opening.
var is_action_menu_open: bool = false

# Connect the signals used by a unit during battle.
func connect_unit_signals(unit: Unit) -> void:
	unit.clicked.connect(_on_unit_clicked)
	unit.hp_changed.connect(_on_unit_hp_changed.bind(unit))

# Show the unit that has just taken damage.
func _on_unit_hp_changed(
	_current_hp: int,
	_max_hp: int,
	unit: Unit
) -> void:
	# The current panel will update itself through its existing signal connection.
	if unit_info_panel.current_unit == unit:
		return

	# Switch the information panel to the damaged unit.
	unit_info_panel.show_unit(unit)

# ------------------------------------------------------------------
# Hero Creation
# ------------------------------------------------------------------

# Create and initialize a hero.
func create_knight(start_position: Vector2i) -> Hero:

	var knight := hero_scene.instantiate() as Hero

	# Add to the scene.
	$Units.add_child(knight)

	# Initialize hero.
	knight.set_grid_data(grid_data)
	knight.set_map_position(start_position)

	# Register hero.
	var added := deployment_manager.add_hero(knight)

	# Cancel hero creation if the target cell is already occupied.
	if not added:
		knight.queue_free()
		return null
		
	# Register the hero in the battle.
	heroes.append(knight)
		
	# Listen for click events.
	connect_unit_signals(knight)
	return knight


func create_spear_warrior(start_position: Vector2i) -> Hero:

	var spear_warrior := spear_warrior_scene.instantiate() as Hero

	# Add to the scene.
	$Units.add_child(spear_warrior)

	# Initialize hero.
	spear_warrior.set_grid_data(grid_data)
	spear_warrior.set_map_position(start_position)

	# Register hero.
	var added := deployment_manager.add_hero(spear_warrior)

	# Cancel hero creation if the target cell is already occupied.
	if not added:
		spear_warrior.queue_free()
		return null
		
	# Register the hero in the battle.
	heroes.append(spear_warrior)
		
	# Listen for click events.
	connect_unit_signals(spear_warrior)
	return spear_warrior


func create_hellfire_rhino(start_position: Vector2i) -> Hero:

	var hellfire_rhino := hellfire_rhino_scene.instantiate() as Hero

	# Add to the scene.
	$Units.add_child(hellfire_rhino)

	# Initialize hero.
	hellfire_rhino.set_grid_data(grid_data)
	hellfire_rhino.set_map_position(start_position)

	# Register hero.
	var added := deployment_manager.add_hero(hellfire_rhino)

	# Cancel hero creation if the target cell is already occupied.
	if not added:
		hellfire_rhino.queue_free()
		return null
		
	# Register the hero in the battle.
	heroes.append(hellfire_rhino)
		
	# Listen for click events.
	connect_unit_signals(hellfire_rhino)
	return hellfire_rhino


func create_goblin(start_position: Vector2i) -> Goblin:

	var goblin := goblin_scene.instantiate() as Goblin

	# Add to the scene.
	$Units.add_child(goblin)

	# Initialize goblin.
	goblin.set_grid_data(grid_data)
	goblin.set_map_position(start_position)

	# Try to occupy the starting cell.
	var added := grid_data.occupy_cell(
		goblin.occupied_map_position,
		goblin
	)

	# Cancel enemy creation if the target cell is already occupied or blocked.
	if not added:
		goblin.queue_free()
		return null

	# Register the enemy in the battle.
	enemies.append(goblin)
	
	# Listen for Goblin clicks.
	connect_unit_signals(goblin)

	# Face left toward the heroes.
	goblin.visual_root.scale.x = -abs(goblin.visual_root.scale.x)

	return goblin


# Remove a defeated unit from the battle.
func remove_dead_unit(unit: Unit) -> void:

	# Release the grid cell occupied by the defeated unit.
	grid_data.release_cell(unit.occupied_map_position)

	# Remove the unit from the corresponding battle list.
	if unit is Hero:
		heroes.erase(unit)
	elif unit is Enemy:
		enemies.erase(unit)

	# Clear the current selection if the defeated unit was selected.
	if selected_unit == unit:
		clear_unit_selection()

	# Remove the unit from the scene.
	unit.queue_free()


# Collect all current battle data for saving.
func build_save_data() -> Dictionary:

	var hero_data: Array[Dictionary] = []
	var enemy_data: Array[Dictionary] = []

	# Collect all Hero data.
	for hero in heroes:
		hero_data.append(hero.get_save_data())

	# Collect all Enemy data.
	for enemy in enemies:
		enemy_data.append(enemy.get_save_data())

	# Get the current scene path.
	var current_scene := get_tree().current_scene
	var level_scene: String = ""

	if current_scene != null:
		level_scene = current_scene.scene_file_path

	# Build the complete save dictionary.
	var save_data: Dictionary = {
		"version": 1,
		"roundCount": round_count,
		"state": current_phase,
		"levelScene": level_scene,
		"heroes": hero_data,
		"enemies": enemy_data
	}

	return save_data


# Save the current battle state.
func save_game() -> void:

	var save_data := build_save_data()

	var success := save_manager.save_data(save_data)

	if success:
		print("Battle save completed.")


# Check whether the battle has ended.
func check_battle_result() -> void:

	# Do not check the result more than once.
	if battle_finished:
		return

	# The player loses when all Heroes are defeated.
	if heroes.is_empty():
		battle_finished = true
		show_battle_result("DEFEAT")
		return

	# The player wins when all Enemies are defeated.
	if enemies.is_empty():
		battle_finished = true
		show_battle_result("VICTORY")


# Display the final battle result.
# Display the final battle result.
func show_battle_result(result_text: String) -> void:

	# Set the result text.
	result_label.text = result_text

	# Hide battle controls after the battle ends.
	end_turn_button.hide()
	action_panel.hide()
	selection.hide()

	# Clear remaining battle indicators.
	clear_undo_position()
	
	for child in movement_overlay.get_children():
		child.queue_free()
	
	for child in attack_overlay.get_children():
		child.queue_free()

	# Show the result panel.
	battle_result_panel.show()


func _ready() -> void:

	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	# Hide the battle result panel until the battle ends.
	battle_result_panel.hide()
	
	# Set the end turn button
	end_turn_button.pressed.connect(_on_end_turn_button_pressed)
	end_turn_button.visible = false
	
	# Connect the action menu buttons.
	attack_button.pressed.connect(_on_attack_button_pressed)
	wait_button.pressed.connect(_on_wait_button_pressed)
	cancel_button.pressed.connect(_on_cancel_button_pressed)
	
	grid_data.initialize(
		ground_layer,
		grass_layer,
		obstacle_layer
	)
	selection.visible = true
	
	# Initialize the attack system with the current grid and Battle reference.
	attack_system.initialize(grid_data, self)
	
	# Initialize deployment system.
	deployment_manager.initialize(grid_data)
	
	# Show the initial deployment area.
	show_deployment_area()
	
	# ------------------------------------------------------------------
	# Create initial heroes.
	# ------------------------------------------------------------------

	create_knight(Vector2i(-8, 4))
	# create_knight(Vector2i(-9, 4))
	# create_knight(Vector2i(-9, 5))
	# create_knight(Vector2i(-7, 4))
	
	create_spear_warrior(Vector2i(-9, 4))
	# create_spear_warrior(Vector2i(-7, 3))
	
	create_hellfire_rhino(Vector2i(-9, 3))
	
	# create_goblin(Vector2i(7, -4))
	create_goblin(Vector2i(-5, 1))
	create_goblin(Vector2i(-5, 0))
	

# ------------------------------------------------------------------
# Battle Phase Control
# ------------------------------------------------------------------

# Finish deployment and enter the hero action phase.
func start_battle() -> void:

	# Only allow the phase transition from deployment.
	if current_phase != BattlePhase.DEPLOYMENT:
		return

	# Make sure no unit is still being dragged.
	if deployment_manager.is_dragging:
		var unit := deployment_manager.get_selected_unit()

		if unit != null:
			unit.end_drag()

		deployment_manager.stop_drag()

	# Switch to the hero action phase.
	current_phase = BattlePhase.HERO_TURN
	# Hide the deployment area.
	for child in movement_overlay.get_children():
		child.queue_free()

	# Hide the deployment cursor after entering the action phase.
	selection.visible = false

	start_hero_turn()


# Start a new Hero Turn.
func start_hero_turn() -> void:

	current_phase = BattlePhase.HERO_TURN
	end_turn_button.visible = true

	# Clear any previous selection and undo marker.
	clear_unit_selection()
	clear_undo_position()

	print("Battle Phase: HERO_TURN")


# End the current Hero Turn.
func end_hero_turn() -> void:

	if current_phase != BattlePhase.HERO_TURN:
		return

	if is_unit_moving:
		return

	# Confirm the current unit's movement.
	if selected_unit != null and selected_unit.can_undo_move:
		selected_unit.can_undo_move = false
		selected_unit.update_grass_transparency()

	clear_undo_position()
	clear_unit_selection()

	start_enemy_turn()


# Start the Enemy Turn.
func start_enemy_turn() -> void:
	
	# Reset all heroes so they can act again next turn.
	for hero in heroes:
		hero.reset_action()
		hero.can_undo_move = false
		hero.update_grass_transparency()
	
	# Clear any previous selection and undo marker.
	# clear_unit_selection()
	# clear_undo_position()

	current_phase = BattlePhase.ENEMY_TURN
	end_turn_button.visible = false

	clear_unit_selection()
	clear_undo_position()

	print("Battle Phase: ENEMY_TURN")

	# Execute each enemy's turn in order.
	for enemy in enemies:
		await enemy.take_turn(
			heroes,
			pathfinding,
			deployment_manager,
			attack_system
		)

		# Check whether the battle ended during the enemy's attack.
		check_battle_result()

		if battle_finished:
			return

	end_enemy_turn()


# End the current Enemy Turn.
func end_enemy_turn() -> void:

	if current_phase != BattlePhase.ENEMY_TURN:
		return

	round_count += 1
	start_hero_turn()


# Handle the End Turn button.
func _on_end_turn_button_pressed() -> void:

	if current_phase != BattlePhase.HERO_TURN:
		return

	end_hero_turn()


# Enter attack target selection mode.
func _on_attack_button_pressed() -> void:
	if current_phase != BattlePhase.HERO_TURN:
		return

	if selected_unit == null:
		return

	if not selected_unit is Hero:
		return

	if is_unit_moving:
		return

	# Close the action menu while selecting an attack target.
	hide_action_menu()

	# Stop movement selection.
	is_movement_selection_active = false
	movement_cells.clear()

	# Calculate the selected Hero's attack range.
	attack_cells = attack_system.get_attack_cells(selected_unit as Hero)

	# Enable attack target selection.
	is_attack_selection_active = true

	# Show the attack range.
	show_attack_cells()


# Confirm the selected Hero's movement and end its action.
func _on_wait_button_pressed() -> void:

	if current_phase != BattlePhase.HERO_TURN:
		return

	if selected_unit == null:
		return

	# Confirm the latest movement so it can no longer be undone.
	selected_unit.can_undo_move = false

	# Update the unit's appearance after confirming the movement.
	selected_unit.update_grass_transparency()

	# Remove the undo marker.
	clear_undo_position()

	# Close the action menu and clear the current selection.
	clear_unit_selection()


func _on_cancel_button_pressed() -> void:
	if current_phase != BattlePhase.HERO_TURN:
		return

	if is_unit_moving:
		return

	undo_selected_unit_movement()


func _process(_delta: float) -> void:
	
	if is_action_menu_open and action_panel.get_global_rect().has_point(
		get_viewport().get_mouse_position()
	):
		selection.hide()
		return
	
	var world_position := get_global_mouse_position()
	var map_position := ground_layer.local_to_map(world_position)
	# print(map_position)
	
	# Update the piercing attack preview based on the mouse direction.
	if is_attack_selection_active and selected_unit is Hero:
		var hero := selected_unit as Hero

		if hero.attack_type == Hero.AttackType.PIERCE:
			var new_attack_cells := attack_system.get_pierce_attack_cells(
				hero,
				map_position
			)

			if new_attack_cells != attack_cells:
				attack_cells = new_attack_cells
				show_attack_cells()

	# when mouse on grid show the select
	if map_position == current_map_position:
		return

	current_map_position = map_position
	
	if not grid_data.has_cell(map_position):
		selection.visible = false
		return
	
	var cell := grid_data.get_cell_from_map(map_position)
	
	# Do not show the selection on environment obstacles.
	if cell.object != null:
		selection.visible = false
		return

	selection.visible = true
	selection.position = grid_data.map_to_world(map_position)
	# print(current_map_position)


func _on_unit_clicked(unit: Unit) -> void:
	
	# Ignore unit clicks after the battle has ended.
	if battle_finished:
		return
	
	# Ignore unit clicks while an attack is being executed.
	if is_unit_attacking:
		return
	
	# Ignore all unit clicks while selecting an attack target.
	if current_phase == BattlePhase.HERO_TURN and is_attack_selection_active:
		return
	
	# Keep the current information panel unchanged while the action menu is open.
	if current_phase == BattlePhase.HERO_TURN and is_action_menu_open:
		return

	# Show the clicked unit's information.
	unit_info_panel.show_unit(unit)

	# --------------------------------------------------------------
	# Hero Action Phase
	# --------------------------------------------------------------

	if current_phase == BattlePhase.HERO_TURN:
		
		# Ignore unit clicks while the action menu is open.
		if is_action_menu_open:
			return

		# Do not change selection while a unit is moving.
		if is_unit_moving:
			return

		# Clicking another unit confirms the currently selected Hero.
		if selected_unit != null and selected_unit != unit:

			if selected_unit.can_undo_move:
				selected_unit.can_undo_move = false
				selected_unit.update_grass_transparency()
				clear_undo_position()

			# Clear the old Hero's movement range.
			clear_unit_selection()

		# Only Heroes can be selected for movement.
		if not unit is Hero:
			return
		
		# A Hero that has completed both actions cannot be selected again this turn.
		if unit.has_finished_action():
			return
		
		# A Hero that has already moved can open the action menu immediately.
		if unit.has_moved:
			selected_unit = unit
			show_action_menu()
			return

		# Clicking the currently selected Hero again opens the action menu
		# only when the movement range is already active.
		if selected_unit == unit:
			if is_movement_selection_active:
				show_action_menu()
			else:
				select_hero_for_action(unit)
			return

		# Select the clicked Hero.
		select_hero_for_action(unit)
		return


	# --------------------------------------------------------------
	# Deployment Phase
	# --------------------------------------------------------------

	if current_phase != BattlePhase.DEPLOYMENT:
		return

	# Only Heroes can be dragged during deployment.
	if not unit is Hero:
		return

	# Ignore repeated clicks while already dragging.
	if deployment_manager.is_dragging:
		return

	deployment_manager.start_drag(unit)
	unit.begin_drag()


# Select a unit and display its movement range.
func select_hero_for_action(unit: Hero) -> void:

	# Clear the previous unit's selection.
	hide_action_menu()
	clear_unit_selection()

	# Select the newly clicked unit.
	selected_unit = unit
	
	# Do not show movement range if the unit has already moved.
	if not unit.can_move():
		return

	# Calculate reachable cells from the selected unit.
	movement_cells = pathfinding.get_reachable_cells(
		grid_data,
		unit.occupied_map_position,
		unit.move_range
	)
	
	# Enable movement selection.
	is_movement_selection_active = true

	# Show the new movement range.
	show_movement_cells()
	
	
# Show all cells that the selected unit can reach.
func show_movement_cells() -> void:

	# Remove previous movement indicators.
	for child in movement_overlay.get_children():
		child.queue_free()

	# Create an indicator for every reachable cell.
	for map_position in movement_cells:

		var indicator := Sprite2D.new()

		# Use the grid texture.
		indicator.texture = grid.texture

		# Make the movement indicator smaller.
		indicator.scale = Vector2(1.05, 1.05)
		
		# Make the movement range green.
		indicator.modulate = Color(0.0, 1.0, 0.0, 0.8)

		# Place the indicator on the corresponding map cell.
		indicator.position = grid_data.map_to_world(map_position)

		movement_overlay.add_child(indicator)


# Show all cells inside the selected Hero's attack range.
func show_attack_cells() -> void:

	# Remove previous attack indicators.
	for child in attack_overlay.get_children():
		child.queue_free()

	# Create an indicator for every attackable cell.
	for map_position in attack_cells:

		var indicator := Sprite2D.new()

		# Use the grid texture.
		indicator.texture = grid.texture

		# Make the attack indicator smaller.
		indicator.scale = Vector2(1.07, 1.07)

		# Make the attack range visually different.
		indicator.modulate = Color(1.0, 0.0, 0.0, 0.6)

		# Place the indicator on the corresponding map cell.
		indicator.position = grid_data.map_to_world(map_position)

		attack_overlay.add_child(indicator)

	# Hide the undo marker when its cell is covered by attack range.
	if selected_unit != null and selected_unit.can_undo_move:
		if attack_cells.has(selected_unit.previous_map_position):
			for child in undo_overlay.get_children():
				child.hide()


# Show the cell the unit can return to.
func show_undo_position(unit: Unit) -> void:

	# Remove any existing undo marker.
	clear_undo_position()

	var marker := Sprite2D.new()

	# Use the existing selection texture.
	marker.texture = selection.texture

	# Make the marker slightly smaller.
	marker.scale = Vector2(0.8, 0.8)

	# Make it visually different from normal movement cells.
	marker.modulate = Color(1.0, 0.85, 0.3, 0.9)

	# Place the marker at the unit's previous position.
	marker.position = grid_data.map_to_world(
		unit.previous_map_position
	)

	undo_overlay.add_child(marker)


# Remove the undo position marker.
func clear_undo_position() -> void:

	for child in undo_overlay.get_children():
		child.queue_free()


# Show the initial deployment area.
func show_deployment_area() -> void:

	# Remove any existing deployment indicators.
	for child in movement_overlay.get_children():
		child.queue_free()

	# Create an indicator for every deployment cell.
	for y in range(1, 5):
		for x in range(-9, -5):

			var map_position := Vector2i(x, y)

			# Make sure this is actually a valid deployment cell.
			if not deployment_manager.is_deployment_cell(map_position):
				continue

			var indicator := Sprite2D.new()

			# Use the existing selection texture.
			indicator.texture = selection.texture

			# Make it slightly transparent.
			indicator.modulate = Color(0.2, 0.5, 1.0, 0.65)

			# Place it on the corresponding map cell.
			indicator.position = grid_data.map_to_world(map_position)

			movement_overlay.add_child(indicator)


# Hide all movement indicators and clear the selected unit.
func clear_unit_selection() -> void:

	# Remove all movement indicators.
	for child in movement_overlay.get_children():
		child.queue_free()
	
	# Remove all attack indicators.
	for child in attack_overlay.get_children():
		child.queue_free()

	attack_cells.clear()
	is_attack_selection_active = false

	# Hide the action menu.
	hide_action_menu()

	# Disable movement selection.
	is_movement_selection_active = false

	# Clear the selected unit.
	selected_unit = null

	# Clear the cached movement cells.
	movement_cells.clear()


# Cancel attack target selection and return to the action menu.
func cancel_attack_selection() -> void:

	# Remove attack indicators.
	for child in attack_overlay.get_children():
		child.queue_free()

	attack_cells.clear()

	# Disable attack selection.
	is_attack_selection_active = false

	# Restore the undo marker if the latest movement can still be undone.
	if selected_unit != null and selected_unit.can_undo_move:
		for child in undo_overlay.get_children():
			child.show()

	# Return to the action menu.
	show_action_menu()


# Handle a cell click while selecting an attack target.
func select_attack_target(target_cell: Vector2i) -> void:

	if selected_unit == null:
		return

	if not selected_unit is Hero:
		return

	var hero := selected_unit as Hero

	# The clicked cell must be inside the current attack selection.
	if hero.attack_type != Hero.AttackType.PIERCE:
		if not attack_cells.has(target_cell):
			return

	# Prevent new attack commands while another attack is being executed.
	if is_unit_attacking:
		return

	# Calculate the cells affected by this attack.
	var target_cells := attack_system.get_target_cells(
		hero,
		target_cell
	)

	# Find all valid enemy targets inside the affected cells.
	var targets := attack_system.get_attack_targets(
		target_cells
	)

	# Do nothing if there are no valid enemies.
	# The attack selection remains active.
	if targets.is_empty():
		return

	# Face the selected attack direction before the attack animation starts.
	hero.face_toward_map_position(target_cell)

	# Remove the attack range before the attack animation starts.
	for child in attack_overlay.get_children():
		child.queue_free()

	attack_cells.clear()
	is_attack_selection_active = false
	
	# Lock unit input while the attack is being executed.
	is_unit_attacking = true

	# Execute the attack and wait until the animation finishes.
	await attack_system.execute_attack(hero, targets)

	# Check whether the battle ended after the attack completed.
	check_battle_result()

	# Unlock unit input after the attack is completed.
	is_unit_attacking = false
	
	# An attack cannot be undone, so confirm the latest movement.
	hero.can_undo_move = false
	clear_undo_position()
	
	# Update the Hero's appearance after the attack.
	hero.update_grass_transparency()


# Move the selected unit to the target cell.
func move_selected_unit(target_cell: Vector2i) -> void:

	if selected_unit == null:
		return

	if not is_movement_selection_active:
		return

	if is_unit_moving:
		return

	# The target must be inside the current movement range.
	# If it is not, cancel the current selection.
	if not movement_cells.has(target_cell):
		clear_unit_selection()
		return

	# Do not allow the unit to move onto its current cell.
	if target_cell == selected_unit.occupied_map_position:
		clear_unit_selection()
		return

	is_unit_moving = true

	var unit := selected_unit
	
	# Remember the position and facing direction before moving.
	unit.previous_map_position = unit.map_position
	unit.previous_facing_scale_x = unit.visual_root.scale.x

	# Find the shortest path to the target cell.
	var path := pathfinding.find_path(
		grid_data,
		unit.occupied_map_position,
		target_cell
	)

	# Stop if no valid path exists.
	if path.is_empty():
		is_unit_moving = false
		return

	# Update grid occupancy before the movement starts.
	var moved := deployment_manager.move_unit_to_occupied_cell(
		unit,
		target_cell
	)

	if not moved:
		is_unit_moving = false
		return

	# Clear only the movement range while the unit is moving.
	for child in movement_overlay.get_children():
		child.queue_free()

	# Move the unit along the calculated path.
	await unit.move_along_path(path)
	
	# Mark the unit as having moved this turn.
	unit.finish_move()
	
	# Show the position where the unit can undo to.
	show_undo_position(unit)

	is_unit_moving = false
	show_action_menu()


func undo_selected_unit_movement() -> bool:
	if selected_unit == null:
		return false

	if not selected_unit.can_undo_move:
		return false

	var undone := deployment_manager.undo_move(selected_unit)

	if not undone:
		return false

	clear_undo_position()
	hide_action_menu()

	movement_cells = pathfinding.get_reachable_cells(
		grid_data,
		selected_unit.occupied_map_position,
		selected_unit.move_range
	)

	is_movement_selection_active = true
	show_movement_cells()

	return true


# Handle right-click before UI controls consume the event.
func _input(event: InputEvent) -> void:
	
	# Ignore all input after the battle has ended.
	if battle_finished:
		get_viewport().set_input_as_handled()
		return
	
	# Ignore input while an attack is being executed.
	if is_unit_attacking:
		get_viewport().set_input_as_handled()
		return
	
	# Save the current battle when pressing 6.
	if event is InputEventKey:
		if event.pressed and not event.echo:
			if event.keycode == KEY_6 or event.keycode == KEY_KP_6:
				save_game()
				get_viewport().set_input_as_handled()
				return

	if not event.is_action_pressed("right_click"):
		return

	if current_phase != BattlePhase.HERO_TURN:
		return

	# Cancel attack target selection first.
	if is_attack_selection_active:
		cancel_attack_selection()
		get_viewport().set_input_as_handled()
		return

	# Ignore right-click input while the unit is moving.
	if is_unit_moving:
		get_viewport().set_input_as_handled()
		return

	# Undo the latest movement even when the mouse is over the action menu.
	if selected_unit != null and selected_unit.can_undo_move:
		undo_selected_unit_movement()

		get_viewport().set_input_as_handled()
		return

	# Close the action menu if there is no movement to undo.
	if is_action_menu_open:
		# hide_action_menu()
		clear_unit_selection()
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	
	# Ignore all input after the battle has ended.
	if battle_finished:
		get_viewport().set_input_as_handled()
		return
	
	# Ignore input while an attack is being executed.
	if is_unit_attacking:
		get_viewport().set_input_as_handled()
		return

	# --------------------------------------------------------------
	# Right click
	# --------------------------------------------------------------

	if event.is_action_pressed("right_click"):

		# Hero Action Phase
		if current_phase == BattlePhase.HERO_TURN:

			# Undo the latest movement if possible.
			if selected_unit != null and selected_unit.can_undo_move:
				undo_selected_unit_movement()

			else:
				# Otherwise, cancel the current selection.
				clear_unit_selection()

			get_viewport().set_input_as_handled()
			return

		# Deployment Phase
		if current_phase == BattlePhase.DEPLOYMENT:

			# Cancel dragging and restore the previous position.
			if deployment_manager.is_dragging:

				var dragging_unit := deployment_manager.get_selected_unit()

				if dragging_unit != null:
					dragging_unit.end_drag()
					dragging_unit.set_map_position(
						dragging_unit.previous_map_position
					)

				deployment_manager.stop_drag()

			get_viewport().set_input_as_handled()
			return


	# --------------------------------------------------------------
	# Hero Turn
	# --------------------------------------------------------------

	if current_phase == BattlePhase.HERO_TURN:
		# Press Enter to end the Hero Turn.
		if event.is_action_pressed("ui_accept"):
			end_hero_turn()
			get_viewport().set_input_as_handled()
			return
			
		# Ignore map input while the action menu is open.
		if is_action_menu_open:
			return

		# Handle attack target selection.
		if is_attack_selection_active:

			if not event.is_action_pressed("left_click"):
				return

			var attack_mouse_world := get_global_mouse_position()
			var attack_target_cell := ground_layer.local_to_map(
				attack_mouse_world
			)

			select_attack_target(attack_target_cell)

			get_viewport().set_input_as_handled()
			return

		if is_unit_moving:
			return

		if not event.is_action_pressed("left_click"):
			return

		# print("BATTLE CLICK")

		# ----------------------------------------------------------
		# Do not treat a Unit click as a movement command.
		# The Unit's ClickArea will handle the selection.
		# ----------------------------------------------------------

		var action_mouse_world := get_global_mouse_position()

		var space_state := get_world_2d().direct_space_state

		var query := PhysicsPointQueryParameters2D.new()
		query.position = action_mouse_world
		query.collide_with_areas = true
		query.collide_with_bodies = false

		var results := space_state.intersect_point(query)

		for result in results:

			var collider = result.get("collider")

			if collider == null:
				continue

			if collider.get_parent() is Unit:
				return

		# ----------------------------------------------------------
		# A left click on the map confirms the previous movement.
		# ----------------------------------------------------------

		if selected_unit != null and selected_unit.can_undo_move:
			selected_unit.can_undo_move = false
			selected_unit.update_grass_transparency()
			clear_undo_position()

		if selected_unit == null:
			return
			
		# Only allow movement while the movement range is active.
		if not is_movement_selection_active:
			return

		# Do not allow a Hero to move again after it has already moved.
		if selected_unit != null and not selected_unit.can_move():
			return

		# Get the clicked map cell.
		var action_target_cell := ground_layer.local_to_map(
			action_mouse_world
		)

		move_selected_unit(action_target_cell)

		get_viewport().set_input_as_handled()
		return


	# --------------------------------------------------------------
	# Deployment Phase
	# --------------------------------------------------------------

	if current_phase != BattlePhase.DEPLOYMENT:
		return

	# Press Enter to finish deployment.
	if event.is_action_pressed("ui_accept"):
		start_battle()
		get_viewport().set_input_as_handled()
		return

	# Only handle left mouse clicks.
	if not event.is_action_pressed("left_click"):
		return

	# Ignore input if no unit is being dragged.
	if not deployment_manager.is_dragging:
		return

	# Get the clicked deployment cell.
	var deployment_mouse_world := get_global_mouse_position()
	var deployment_map_position := ground_layer.local_to_map(
		deployment_mouse_world
	)

	# Get the currently dragged unit.
	var deployment_unit := deployment_manager.get_selected_unit()

	if deployment_unit == null:
		return

	# Stop dragging.
	deployment_unit.end_drag()

	# Try to place the unit in the selected deployment cell.
	if deployment_manager.is_deployment_cell(deployment_map_position):

		var deployment_moved := deployment_manager.move_unit(
			deployment_unit,
			deployment_map_position
		)

		# Restore the previous position if the move failed.
		if not deployment_moved:
			deployment_unit.set_map_position(
				deployment_unit.previous_map_position
			)

	else:
		# Restore the previous position if outside the deployment area.
		deployment_unit.set_map_position(
			deployment_unit.previous_map_position
		)

	deployment_manager.stop_drag()

	get_viewport().set_input_as_handled()


func show_action_menu() -> void:
	if selected_unit == null:
		return

	for child in movement_overlay.get_children():
		child.queue_free()

	# Movement selection ends when the action menu opens.
	is_movement_selection_active = false

	# Only show Cancel when the latest movement can be undone.
	cancel_button.visible = selected_unit.can_undo_move
	
	# Hide Attack after the unit has already attacked this turn.
	attack_button.visible = not selected_unit.has_attacked

	is_action_menu_open = true

	var screen_position := get_viewport().get_canvas_transform() * \
		selected_unit.global_position

	action_panel.position = screen_position + Vector2(20, 20)
	action_panel.show()


func hide_action_menu() -> void:
	is_action_menu_open = false
	attack_button.visible = true
	action_panel.hide()
