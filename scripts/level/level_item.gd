@tool
class_name LevelItem
extends MeshInstance3D
## One thing of a level that can be picked up, turned, copied or deleted in the editor: a tree, a crate, a lamp, an enemy,
## an exit. The game reads all of them when a raid begins (LevelLoad); the meshes shown here come from res://models.

@export var 类别 := "props"                    ## which list of MapData it belongs to
@export var 数据 := {}                         ## everything about it except where it stands
@export var 占地: Array[Vector2i] = []         ## cells nobody can walk through because of it, counted from its own
@export var 原朝向 := 0.0                      ## how it was turned when the level was baked
