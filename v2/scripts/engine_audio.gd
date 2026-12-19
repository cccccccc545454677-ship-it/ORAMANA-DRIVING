extends Node

# Procedural prototype engine sound; generated locally, no external audio asset.
var player: AudioStreamPlayer
var playback: AudioStreamGeneratorPlayback
var phase := 0.0
const SAMPLE_RATE := 22050.0

func _ready() -> void:
    player = AudioStreamPlayer.new()
    var stream := AudioStreamGenerator.new()
    stream.mix_rate = SAMPLE_RATE
    stream.buffer_length = 0.25
    player.stream = stream
    player.volume_db = -13.0
    add_child(player)
    player.play()
    playback = player.get_stream_playback() as AudioStreamGeneratorPlayback

func _process(_delta: float) -> void:
    if playback == null or not is_instance_valid(get_parent()):
        return
    var car = get_parent()
    var frames := playback.get_frames_available()
    var rpm := clampf(float(car.engine_rpm), 700.0, 6500.0)
    var throttle := clampf(float(car.throttle_input), 0.0, 1.0)
    var frequency := 24.0 + rpm / 60.0 * 2.0
    var amplitude := 0.035 + throttle * 0.11
    for i in range(frames):
        phase += TAU * frequency / SAMPLE_RATE
        if phase > TAU:
            phase = fposmod(phase, TAU)
        var tone := sin(phase) * 0.62 + sin(phase * 2.0) * 0.24 + sin(phase * 3.0) * 0.10
        var sample := clampf(tone * amplitude, -0.8, 0.8)
        playback.push_frame(Vector2(sample, sample))
