class_name T4DFrame
extends RefCounted

## The maths of an opening. A socket frame is a rigid transform in its habitat: +Z points out of the habitat, +Y is up
## in the opening, +X = Y cross Z, and the origin is on the plane you cross. Joining two sockets turns the traveller half
## way round the destination's Y, so walking out of one is walking in through the other.

const FACES := {
	"px": Vector3i(1, 0, 0), "nx": Vector3i(-1, 0, 0), "py": Vector3i(0, 1, 0),
	"ny": Vector3i(0, -1, 0), "pz": Vector3i(0, 0, 1), "nz": Vector3i(0, 0, -1),
}


## The frame of a face of a lattice cell. `lane` slides it across the face (right, up). Floors and ceilings take +Z as up.
static func of_face(cell: Vector3i, face: String, pitch: float, lane := Vector2.ZERO) -> Transform3D:
	var out := Vector3(FACES[face])
	var up := Vector3.UP if absf(out.y) < 0.5 else Vector3.BACK
	var right := up.cross(out)
	var centre := (Vector3(cell) + Vector3.ONE * 0.5) * pitch + out * pitch * 0.5
	return Transform3D(Basis(right, up, out), centre + right * lane.x + up * lane.y)


## Carries a pose (or a point) at socket `from` to where it is at socket `to`.
static func between(from: Transform3D, to: Transform3D) -> Transform3D:
	return to * Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO) * from.affine_inverse()


## A socket may turn things but never mirror, stretch or shear them.
static func is_rigid(t: Transform3D, tolerance := 0.001) -> bool:
	var b := t.basis
	return absf(b.determinant() - 1.0) < tolerance and absf(b.x.length() - 1.0) < tolerance \
		and absf(b.y.length() - 1.0) < tolerance and absf(b.z.length() - 1.0) < tolerance \
		and absf(b.x.dot(b.y)) < tolerance and absf(b.y.dot(b.z)) < tolerance and absf(b.x.dot(b.z)) < tolerance
