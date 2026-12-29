extends NavigationRegion3D
## Works out where enemies can walk, from the solid shapes in the map.
## This happens every time the map loads, so it always fits the current layout.


func _ready() -> void:
	bake_navigation_mesh(false)
