extends RefCounted
## The plain numbers of a mesh. Asking the mesh itself makes a phone stop until
## its graphics chip has sent them back, so each one is asked once: for trees
## while the game loads (first_look.gd), so felling one costs no wait.
static var _kept := {}

static func arrays(mesh: Mesh, surface: int) -> Array:
	var key := "%d/%d"%[mesh.get_instance_id(),surface]
	var entry: Array = _kept.get(key,[])
	if entry.is_empty() or (entry[0] as WeakRef).get_ref()!=mesh:
		entry = [weakref(mesh),mesh.surface_get_arrays(surface)];_kept[key] = entry
	return entry[1]

## Numbers that are already known, for a mesh just made from them.
static func keep(mesh: Mesh, surface: int, arrays_of: Array) -> void: _kept["%d/%d"%[mesh.get_instance_id(),surface]] = [weakref(mesh),arrays_of]

## Reads the trunks and crowns of all trees that stand in the world.
static func prepare(tree: SceneTree) -> void:
	for key in _kept.keys(): if (_kept[key][0] as WeakRef).get_ref()==null: _kept.erase(key)
	var parts := preload("res://scripts/wood_split.gd")
	for grown in tree.get_nodes_in_group("biome_resource"):
		if grown.required_tool!="Axe" or not is_instance_valid(grown.visual): continue
		for part in parts.parts_of(grown.visual):
			for surface in part.mesh.get_surface_count(): arrays(part.mesh,surface)
	for garden in tree.get_nodes_in_group("island_wild_plants"):
		for entry in garden.records:
			var standing: Node3D = garden._original_tree(entry)
			if standing==null: continue
			for part in parts.parts_of(standing):
				for surface in part.mesh.get_surface_count(): arrays(part.mesh,surface)
	# Every leaflet of the crowns too: the sword cuts them where it passes.
	for crown in tree.get_nodes_in_group("palm_crown"): arrays((crown as MeshInstance3D).mesh,0)
	for plant in tree.get_nodes_in_group("plant"):
		for part in plant.find_children("*","MeshInstance3D",true,false): if part.mesh!=null: for surface in part.mesh.get_surface_count(): arrays(part.mesh,surface)
