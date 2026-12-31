class_name CosbUltraProps
extends PropBatch
## Objects of the detailed school. Only what is drawn changes: every collision shape still
## comes from the objects of the standard map. The meshes are kept here and not in the
## shared store, so that they leave together with the map.

## Meshes drawn in place of the usual ones (name -> Mesh).
var visuals := {}
## Materials used in place of the usual ones (name -> Material).
var replacements := {}
var _own := {}              # [name, colour] -> Mesh


func _get_visual(prop: String, color: String) -> Mesh:
	if visuals.has(prop):
		return visuals[prop]
	var key := [prop, color]
	if not _own.has(key):
		var usual := get_mesh(prop, color)
		_own[key] = usual
		for i in usual.get_surface_count():
			var name := (get_item(prop)["mesh"] as Mesh).surface_get_material(i).resource_name
			if replacements.has(name):
				if _own[key] == usual:
					_own[key] = usual.duplicate()
				_own[key].surface_set_material(i, replacements[name])
	return _own[key]
