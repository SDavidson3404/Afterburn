extends Node3D


@export var animation_player: AnimationPlayer

func play_anim(Anim_Name):
	animation_player.play(Anim_Name)
