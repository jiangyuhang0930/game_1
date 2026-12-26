extends Node
class_name WCSaveManager

# Get the save file path under the Windows LocalLow directory.
func get_save_path() -> String:
	var user_profile := OS.get_environment("USERPROFILE")

	var save_directory := user_profile.path_join(
		"AppData/LocalLow/WarChess"
	)

	return save_directory.path_join("war_chess_save.json")


# Save the provided dictionary to the save file.
func save_data(data: Dictionary) -> bool:
	var save_path := get_save_path()
	var save_directory := save_path.get_base_dir()

	# Create the save directory if it does not exist.
	var directory_error := DirAccess.make_dir_recursive_absolute(
		save_directory
	)

	if directory_error != OK and directory_error != ERR_ALREADY_EXISTS:
		push_error("Failed to create save directory.")
		return false

	var file := FileAccess.open(
		save_path,
		FileAccess.WRITE
	)

	if file == null:
		push_error("Failed to open save file for writing.")
		return false

	var json_text := JSON.stringify(data, "\t")
	file.store_string(json_text)
	file.close()

	print("Game saved successfully.")
	return true


# Load the save file and return its data.
func load_data() -> Dictionary:
	var save_path := get_save_path()

	if not FileAccess.file_exists(save_path):
		push_warning("Save file does not exist.")
		return {}

	var file := FileAccess.open(
		save_path,
		FileAccess.READ
	)

	if file == null:
		push_error("Failed to open save file for reading.")
		return {}

	var json_text := file.get_as_text()
	file.close()

	var json := JSON.new()
	var parse_result := json.parse(json_text)

	if parse_result != OK:
		push_error("Failed to parse save file: " + json.get_error_message())
		return {}

	if not json.data is Dictionary:
		push_error("Invalid save file format.")
		return {}

	print("Game loaded successfully.")
	return json.data
