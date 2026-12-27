class_name PeopleData
extends Resource
## Body, clothes and hair as made by art/scripts/people.py and packed by tools/pack_people.gd.

@export var cage: Dictionary     ## the body: points, shape changes, skin, eyes, joints
@export var parts: Dictionary    ## "top_tee@f" -> arrays; a name without @m or @f fits everybody
@export var food: Dictionary     ## things held in the hand
@export var normals: Dictionary  ## surface directions of the figures the clothes were cut for, "f" and "m"
@export var heels: Dictionary    ## shoes that tip the foot, and how far
@export var motions: AnimationLibrary ## motion capture, see art/scripts/motions.py
@export var motion_info: Dictionary   ## name -> {speed in leg lengths per second, length, loop}
