extends Node

func play_sound(stream: AudioStream) -> void:
	if not stream:
		return
		
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.bus = &"SFX"
	
	add_child(player)
	player.play()
	player.finished.connect(player.queue_free)
