extends Node2D
class_name SaveManager

var knight_position : Vector2
var enemy_position: Vector2
var saved = false
var spikeball_positions: Array[Vector2]
var spikeball_velocities: Array[Vector2]
var player_health

#func _ready() -> void:
	#FGBGM1.play()


func print_all_children(node: Node) -> void:
	for child in node.get_children():
		
		if child.name == 'Enemy':
			
			enemy_position = child.get_node("CharacterBody2D").position

			
		if child.name == 'Knight':
			knight_position = child.position
			player_health = child.health
		
		if child is Spikeball:
			spikeball_positions.append(child.position) 
			spikeball_velocities.append(child.linear_velocity)
		
		print_all_children(child)
func _input(event):
	if event.is_action_pressed("switch_wc"):

		save()
		get_tree().change_scene_to_file("res://Scenes/WC/Battle/battle.tscn")
func save():
	spikeball_positions = []
	spikeball_velocities = []
	print_all_children(get_tree().current_scene)


	#save_vectors(knight_position, enemy_position)

#func save_vectors(vec1: Vector2, vec2: Vector2) -> void:
	## Use "user://" so it works in exported builds
	#var file = FileAccess.open("user://vectors.txt", FileAccess.WRITE)
	#
	#if file != null:
		## Format as "x,y" on separate lines for easy reading later
		#file.store_line("%f,%f" % [vec1.x, vec1.y])
		#file.store_line("%f,%f" % [vec2.x, vec2.y])
		#file.close()
#
	#else:
		#print("Error opening file: ", FileAccess.get_open_error())
