extends "res://tests/test_case.gd"
## #272 src/game/art/goalpost.gd: a goalpost hides only while the camera is past it looking back
## at the field (the follow camera backed up on your own 1). A camera past the posts looking
## outward (a field-goal replay chasing the ball through) and any camera on the field side
## still see it. The real follow camera on the own 1 is covered in
## tests/visual/goalpost_camera_test.gd.

const Goalpost := preload("res://src/game/art/goalpost.gd")
const NEAR_Z := 11.5     # behind the offense: away from the field is +z
const FAR_Z := -111.5    # the end it attacks: away from the field is -z

func test_hides_only_when_the_camera_is_past_it_looking_at_the_field() -> void:
	# [camera, look at, near post blocks, far post blocks, what]
	for c in [
		[Vector3(26.7, 6, 13.0), Vector3(26.7, 0, 4.0), true, false, "backed up on the own 1, looking downfield"],
		[Vector3(26.7, 6, 11.3), Vector3(26.7, 0, 2.0), true, false, "level with the pad's front face"],
		[Vector3(26.7, 6, 10.0), Vector3(26.7, 0, 1.0), false, false, "inside the posts: the post is behind the lens"],
		[Vector3(26.7, 6, -20.0), Vector3(26.7, 0, 5.0), false, false, "defense looking back at the backed-up offense"],
		[Vector3(-12.0, 10, -113.0), Vector3(26.7, 8, -116.0), false, false, "broadcast replay past the far posts, ball flying outward"],
		[Vector3(26.7, 6, -122.0), Vector3(26.7, 0, -105.0), false, true, "defense backed up on its own 1 (far end)"],
	]:
		var cam := Transform3D(Basis.looking_at(c[1] - c[0]), c[0])
		assert_eq(Goalpost.blocks_view(cam, NEAR_Z, 1.0), c[2], "%s: near post" % c[4])
		assert_eq(Goalpost.blocks_view(cam, FAR_Z, -1.0), c[3], "%s: far post" % c[4])
