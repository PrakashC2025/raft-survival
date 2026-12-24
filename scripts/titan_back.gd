extends RefCounted
## The walkable back of a boss machine: height (torso +Z) over a grid of x
## (across) and y (along the spine), written by tools/modelling/colossus.py into
## titan_frames.gd. -9 is no footing.
const NX := 25
const NY := 23
const Y0 := -0.1
const DY := 3.2/22.0
var half := 1.8
var z := PackedFloat32Array()

func _init(kind: String) -> void:
	var data := preload("res://scripts/titan_frames.gd")
	half = float(data.FRAMES[kind].back_half);z = PackedFloat32Array(data.BACKS[kind])

func height(x: float, y: float) -> float:
	var dx := half*2.0/(NX-1)
	var u := clampf((x+half)/dx,0.0,NX-1.001);var v := clampf((y-Y0)/DY,0.0,NY-1.001)
	var i := int(u);var j := int(v);var f := u-i;var g := v-j
	return lerpf(lerpf(z[j*NX+i],z[j*NX+i+1],f),lerpf(z[(j+1)*NX+i],z[(j+1)*NX+i+1],f),g)

## Firm footing: plating in all four corners and not off the edge.
func firm(x: float, y: float) -> bool:
	if absf(x)>half or y<Y0 or y>Y0+DY*(NY-1): return false
	return height(x,y)>-.1

func point(at: Vector2) -> Vector3: return Vector3(at.x,at.y,height(at.x,at.y))
