class_name MirageSprite
## Frame tables for Mirage Realms character strips. A strip is one row of square frames; its height is the
## frame size and the frame count tells the layout. Verified by pixel comparison against the extracted art:
##   11 frames (18 px people, overlays): 0 up idle, 1-2 up step, 3 down idle, 4-5 down step,
##       6 left idle, 7 left step, 8 right idle, 9 right step, 10 lying down.
##   15 frames (Troll 22 px, Cyclops 32 px): up, down, left, right in groups of three (idle, step, step),
##       then 12 dead, 13-14 decay.
##   19 frames (big insects): groups of four per direction, then 16 dead.
## Never flip_h: the strips already hold both side directions (that was the old "walks backwards" bug).

const FRAME_SIZE := 18
const DEAD_FRAME := 10
const LOOPING_FRAMES := 16
const LOOP_FRAME_S := 0.1
const DIRS: Array[Vector2i] = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
const SMALL_IDLE: Dictionary[Vector2i, int] = {
	Vector2i.UP: 0, Vector2i.DOWN: 3, Vector2i.LEFT: 6, Vector2i.RIGHT: 8,
}
const SMALL_STEPS: Dictionary[Vector2i, Array] = {
	Vector2i.UP: [1, 2], Vector2i.DOWN: [4, 5], Vector2i.LEFT: [7], Vector2i.RIGHT: [9],
}


static func frame_size(strip: Texture2D) -> int:
	return strip.get_height() if strip != null else FRAME_SIZE


static func frame_count(strip: Texture2D) -> int:
	return strip.get_width() / maxi(frame_size(strip), 1) if strip != null else 11


static func region(frame: int, size: int = FRAME_SIZE) -> Rect2:
	return Rect2(frame * size, 0, size, size)


## Frames per direction group in the bigger layouts (3 for 13/15-frame strips, 4 for 16/19).
static func _group(count: int) -> int:
	return 4 if count >= LOOPING_FRAMES else 3


static func idle_frame(dir: Vector2i, count: int = 11) -> int:
	if count <= 11:
		return SMALL_IDLE.get(dir, SMALL_IDLE[Vector2i.DOWN])
	return maxi(DIRS.find(dir), 0) * _group(count)


## The Mirage client picks the frame from the step's progress (0-1), not from time:
##   11 frames, up/down: second step pose up to half way, then the first; left/right: the step pose
##   between 20% and 80%, idle at both ends. 13/15 frames: first pose 0.1-0.4, second 0.6-0.9.
##   16/19 frames loop on their own (looping_frame).
static func walk_frame(dir: Vector2i, progress: float, count: int = 11) -> int:
	if count <= 11:
		var frames: Array = SMALL_STEPS.get(dir, SMALL_STEPS[Vector2i.DOWN])
		if frames.size() == 2:
			return frames[1] if progress <= 0.5 else frames[0]
		return frames[0] if progress >= 0.2 and progress <= 0.8 else idle_frame(dir, count)
	if count >= LOOPING_FRAMES:
		return idle_frame(dir, count)
	var base := maxi(DIRS.find(dir), 0) * _group(count)
	if progress >= 0.1 and progress <= 0.4:
		return base + 1
	if progress >= 0.6 and progress <= 0.9:
		return base + 2
	return base


## 16- and 19-frame strips (insects) cycle their four frames per direction at LOOP_FRAME_S, even idle.
static func looping_frame(dir: Vector2i, time_s: float, count: int) -> int:
	return maxi(DIRS.find(dir), 0) * _group(count) + int(time_s / LOOP_FRAME_S) % _group(count)


static func dead_frame(count: int = 11) -> int:
	if count <= 11:
		return DEAD_FRAME
	return 4 * _group(count)
