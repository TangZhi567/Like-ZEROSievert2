extends Node
## Basic smoke test: boot, wait, screenshot.


func run() -> void:
	await AutoTest.frames(10)
	await AutoTest.shot("boot")
	AutoTest.finish(0)
