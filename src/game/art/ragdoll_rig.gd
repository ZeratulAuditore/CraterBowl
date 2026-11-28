extends RefCounted
## Physical-bone ragdoll builder shared by tackle_fall.gd (#367, whole body down) and
## stumble_ragdoll.gd (#390, loose upper body while stumbling). View-only.
##
## Rows: [bone, child (capsule end), radius, mass, bend lower, bend upper (deg), side bend +-
## (deg), twist +- (deg)]. Bend is about the bone's anatomical X, in the rest pose: the athlete's
## left for the spine, head and legs (+ bends the spine and head forward, swings a leg back, bends
## the knee and points the toes); the athlete's back-to-front axis for bones that lie along X in
## the T-pose rest (the arms). A zero side bend and twist makes a hinge.

const LAYER_BONES := 1 << 9
const LAYER_TURF := 1 << 10
const LINEAR_DAMP := 0.4
const ANGULAR_DAMP := 4.0   # high: limbs settle instead of flailing

## Adds one PhysicalBone3D per row the rig has to `sim` (already a child of `sk`, in the tree),
## colliding with `mask`. Returns the bone names added.
static func build(sk: Skeleton3D, sim: PhysicalBoneSimulator3D, rows: Array, mask: int) -> Array[StringName]:
	var names: Array[StringName] = []
	for b in rows:
		if sk.find_bone(b[0]) < 0:
			continue
		var pb := PhysicalBone3D.new()
		pb.name = "PB_" + b[0]
		pb.bone_name = b[0]
		# Capsule from the bone to its child (or a head-sized one), as the editor's
		# "Create Physical Skeleton" lays it out.
		var child := sk.find_bone(b[1]) if b[1] != "" else -1
		var tip: Vector3 = sk.get_bone_rest(child).origin if child >= 0 else Vector3(0, 0.22, 0.02)
		var half := tip.length() * 0.5
		var up := Vector3.UP if not Vector3.UP.cross(tip).is_zero_approx() else Vector3.BACK
		var body_xf := Transform3D(Basis.looking_at(tip, up), Vector3.ZERO)
		body_xf.origin = body_xf.basis * Vector3(0, 0, -half)
		pb.body_offset = body_xf
		pb.joint_offset = Transform3D(Basis(), Vector3(0, 0, half))
		var cs := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = b[2]
		cap.height = half * 2.0 + b[2] * 2.0
		cs.shape = cap
		cs.basis = Basis(Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0))   # capsule Y along the body's Z
		pb.add_child(cs)
		pb.mass = b[3]
		pb.friction = 0.9
		pb.bounce = 0.0
		pb.linear_damp = LINEAR_DAMP
		pb.angular_damp = ANGULAR_DAMP
		pb.collision_layer = LAYER_BONES
		pb.collision_mask = mask
		var anchor: bool = b[0] == "pelvis"   # the root of the chain: no joint
		if not anchor:
			# 6DOF joint in an anatomical frame: X = the bend axis (above), Y = along the bone,
			# Z = X x Y. Joints are built in the rest pose (PhysicalBone3D resets to rest on
			# entering the tree), so limits are measured from standing straight, not from the
			# frame the ragdoll starts on.
			var id := sk.find_bone(b[0])
			var rest := sk.get_bone_global_rest(id)
			var y: Vector3 = ((sk.get_bone_global_rest(child).origin - rest.origin) if child >= 0 else Vector3.UP).normalized()
			var ref := Vector3.RIGHT if absf(y.dot(Vector3.RIGHT)) < 0.7 else Vector3.BACK
			var x := (ref - y * y.dot(ref)).normalized()
			var anat := Basis(x, y, x.cross(y))
			pb.joint_offset = Transform3D((rest.basis * body_xf.basis).inverse() * anat, pb.joint_offset.origin)
		sim.add_child(pb)
		if not anchor:
			# Joint creation reads the bodies' world transforms. Wait until the bone has entered the tree.
			pb.joint_type = PhysicalBone3D.JOINT_TYPE_6DOF
			# Godot measures the bend the other way round from the table: negate it.
			for a in [["x", -b[5], -b[4]], ["y", -b[7], b[7]], ["z", -b[6], b[6]]]:
				pb.set("joint_constraints/%s/angular_limit_enabled" % a[0], true)
				pb.set("joint_constraints/%s/angular_limit_lower" % a[0], a[1])
				pb.set("joint_constraints/%s/angular_limit_upper" % a[0], a[2])
		names.append(StringName(b[0]))
	return names

## Speed caps (yd/s, rad/s): a bone faster than this is the solver fighting a joint limit, not
## the hit. Capping every physics tick keeps a bad contact from launching the body. `bodies`:
## the simulator's PhysicalBone3Ds, cached once (no array per tick).
static func cap_speeds(bodies: Array, max_speed: float, max_spin: float) -> void:
	for b: PhysicalBone3D in bodies:
		if b.linear_velocity.length() > max_speed:
			b.linear_velocity = b.linear_velocity.limit_length(max_speed)
		if b.angular_velocity.length() > max_spin:
			b.angular_velocity = b.angular_velocity.limit_length(max_spin)
