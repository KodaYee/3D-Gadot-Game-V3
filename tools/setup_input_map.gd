@tool
extends EditorScript
## Open this file in the Script editor and press File > Run (Ctrl+Shift+X).
## Writes the default controls into Project Settings > Input Map so you can see and rebind them.
## Existing actions are left untouched.

func _run() -> void:
	var added := 0
	for entry in InputBootstrap.defaults():
		var key := "input/%s" % String(entry[0])
		if ProjectSettings.has_setting(key):
			continue
		ProjectSettings.set_setting(key, {"deadzone": entry[3], "events": entry[1] + entry[2]})
		added += 1
	ProjectSettings.save()
	print("Input map: added %d actions. Reopen Project Settings > Input Map to see them." % added)
