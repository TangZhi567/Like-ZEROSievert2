@tool
class_name LevelGrid
extends Resource
## What a level knows cell by cell (1 cell = 1 m) without its houses (LevelHouse): ground, garden walls, where nobody can
## walk; and what the builders of the 3D view found out about its wires when the level was baked. Written by LevelBake, read by LevelLoad.

@export var cw := 0
@export var ch := 0
@export var terrain := PackedByteArray()      # MapData.T, two by two per cell
@export var walls := PackedInt32Array()
@export var inside := PackedByteArray()
@export var solid := PackedByteArray()        # walls, water, the rim; what things block is kept with them (LevelItem.block)
@export var rest := {}                        # other fields of MapData that belong to no single thing: fences, windows ...
@export var view := {}                        # hot: where its wires spark (Wires3D)
