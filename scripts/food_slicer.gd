extends RefCounted
## Режет меш продукта плоскостью на две части: оставшуюся и отрезанный кусок.
## Все вычисления — в локальных координатах меша. Плоскость: n·p + c = 0,
## сторона s > 0 — отрезаемая (кусок), сторона s <= 0 — остаётся у предмета.
## На срезе строится «крышка» цвета мякоти (выпуклая), чтобы срез не был пустым.

const EPS := 1e-5


static func slice_mesh(mesh: Mesh, n_local: Vector3, c_local: float, cut_material: Material) -> Dictionary:
	var kept_mesh := ArrayMesh.new()
	var piece_mesh := ArrayMesh.new()
	var kept_surfaces := 0
	var piece_surfaces := 0
	var cut_points: Array = []
	for s in mesh.get_surface_count():
		if mesh.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		var arrays: Array = mesh.surface_get_arrays(s)
		if arrays == null or arrays.is_empty():
			continue
		var res: Dictionary = _slice_surface(arrays, n_local, c_local, cut_points)
		var mat: Material = mesh.surface_get_material(s)
		if res["kept_arrays"] != null:
			kept_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, res["kept_arrays"])
			kept_mesh.surface_set_material(kept_mesh.get_surface_count() - 1, mat)
			kept_surfaces += 1
		if res["piece_arrays"] != null:
			piece_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, res["piece_arrays"])
			piece_mesh.surface_set_material(piece_mesh.get_surface_count() - 1, mat)
			piece_surfaces += 1
	if cut_points.size() >= 3 and cut_material != null:
		var n_unit := n_local.normalized()
		if kept_surfaces > 0:
			var kept_cap = _build_cap_arrays(cut_points, n_unit, 1.0)
			if kept_cap != null:
				kept_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, kept_cap)
				kept_mesh.surface_set_material(kept_mesh.get_surface_count() - 1, cut_material)
		if piece_surfaces > 0:
			var piece_cap = _build_cap_arrays(cut_points, n_unit, -1.0)
			if piece_cap != null:
				piece_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, piece_cap)
				piece_mesh.surface_set_material(piece_mesh.get_surface_count() - 1, cut_material)
	return {
		"kept": kept_mesh if kept_surfaces > 0 else null,
		"piece": piece_mesh if piece_surfaces > 0 else null,
	}


static func _slice_surface(arrays: Array, n_local: Vector3, c_local: float, cut_points: Array) -> Dictionary:
	var src_pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var src_nrm = arrays[Mesh.ARRAY_NORMAL]
	var src_tan = arrays[Mesh.ARRAY_TANGENT]
	var src_uv = arrays[Mesh.ARRAY_TEX_UV]
	var src_uv2 = arrays[Mesh.ARRAY_TEX_UV2]
	var src_col = arrays[Mesh.ARRAY_COLOR]
	var src_idx = arrays[Mesh.ARRAY_INDEX]
	if src_pos == null or src_pos.is_empty():
		return {"kept_arrays": null, "piece_arrays": null}
	var dist := PackedFloat32Array()
	dist.resize(src_pos.size())
	for i in src_pos.size():
		dist[i] = n_local.dot(src_pos[i]) + c_local
	var has_n := src_nrm != null
	var has_t := src_tan != null
	var has_uv := src_uv != null
	var has_uv2 := src_uv2 != null
	var has_col := src_col != null
	var kept := _new_writer(has_n, has_t, has_uv, has_uv2, has_col)
	var piece := _new_writer(has_n, has_t, has_uv, has_uv2, has_col)
	var has_idx: bool = src_idx != null and src_idx.size() > 0
	var tri_count: int = int((src_idx.size() if has_idx else src_pos.size()) / 3)
	for t in tri_count:
		var i0: int
		var i1: int
		var i2: int
		if has_idx:
			i0 = int(src_idx[t * 3])
			i1 = int(src_idx[t * 3 + 1])
			i2 = int(src_idx[t * 3 + 2])
		else:
			i0 = t * 3
			i1 = t * 3 + 1
			i2 = t * 3 + 2
		var s0: float = dist[i0]
		var s1: float = dist[i1]
		var s2: float = dist[i2]
		var smax := maxf(s0, maxf(s1, s2))
		var smin := minf(s0, minf(s1, s2))
		if smax <= EPS:
			_emit_source(kept, i0, src_pos, src_nrm, src_tan, src_uv, src_uv2, src_col)
			_emit_source(kept, i1, src_pos, src_nrm, src_tan, src_uv, src_uv2, src_col)
			_emit_source(kept, i2, src_pos, src_nrm, src_tan, src_uv, src_uv2, src_col)
			continue
		if smin >= -EPS:
			_emit_source(piece, i0, src_pos, src_nrm, src_tan, src_uv, src_uv2, src_col)
			_emit_source(piece, i1, src_pos, src_nrm, src_tan, src_uv, src_uv2, src_col)
			_emit_source(piece, i2, src_pos, src_nrm, src_tan, src_uv, src_uv2, src_col)
			continue
		# Треугольник пересекает плоскость — режем его на две части.
		var recs: Array = [
			_make_record(i0, src_pos, src_nrm, src_tan, src_uv, src_uv2, src_col, s0),
			_make_record(i1, src_pos, src_nrm, src_tan, src_uv, src_uv2, src_col, s1),
			_make_record(i2, src_pos, src_nrm, src_tan, src_uv, src_uv2, src_col, s2),
		]
		var poly_kept: Array = _clip_poly(recs, true)
		var poly_piece: Array = _clip_poly(recs, false)
		_emit_poly(kept, poly_kept)
		_emit_poly(piece, poly_piece)
		for r in poly_kept:
			if r.has("cut"):
				cut_points.append(r["p"])
	return {"kept_arrays": _writer_to_arrays(kept), "piece_arrays": _writer_to_arrays(piece)}


static func _new_writer(has_n: bool, has_t: bool, has_uv: bool, has_uv2: bool, has_col: bool) -> Dictionary:
	return {
		"pos": [], "nrm": [], "tan": [], "uv": [], "uv2": [], "col": [],
		"has_n": has_n, "has_t": has_t, "has_uv": has_uv, "has_uv2": has_uv2, "has_col": has_col,
	}


static func _make_record(idx: int, src_pos: PackedVector3Array, src_nrm, src_tan, src_uv, src_uv2, src_col, d: float) -> Dictionary:
	var rec := {"p": src_pos[idx], "s": d}
	if src_nrm != null:
		rec["n"] = src_nrm[idx]
	if src_tan != null:
		var tan: PackedFloat32Array = src_tan
		rec["t"] = Vector4(tan[idx * 4], tan[idx * 4 + 1], tan[idx * 4 + 2], tan[idx * 4 + 3])
	if src_uv != null:
		rec["uv"] = src_uv[idx]
	if src_uv2 != null:
		rec["uv2"] = src_uv2[idx]
	if src_col != null:
		rec["c"] = src_col[idx]
	return rec


static func _interp_record(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var r := {}
	r["p"] = (a["p"] as Vector3).lerp(b["p"], t)
	r["s"] = lerpf(float(a["s"]), float(b["s"]), t)
	if a.has("n"):
		r["n"] = (a["n"] as Vector3).lerp(b["n"], t).normalized()
	if a.has("t"):
		r["t"] = (a["t"] as Vector4).lerp(b["t"] as Vector4, t)
	if a.has("uv"):
		r["uv"] = (a["uv"] as Vector2).lerp(b["uv"] as Vector2, t)
	if a.has("uv2"):
		r["uv2"] = (a["uv2"] as Vector2).lerp(b["uv2"] as Vector2, t)
	if a.has("c"):
		r["c"] = (a["c"] as Color).lerp(b["c"] as Color, t)
	r["cut"] = true
	return r


static func _clip_poly(poly: Array, keep_negative: bool) -> Array:
	var out: Array = []
	var n := poly.size()
	for i in n:
		var a: Dictionary = poly[i]
		var b: Dictionary = poly[(i + 1) % n]
		var sa: float = a["s"]
		var sb: float = b["s"]
		var a_in: bool = sa <= EPS if keep_negative else sa >= -EPS
		var b_in: bool = sb <= EPS if keep_negative else sb >= -EPS
		if a_in:
			out.append(a)
		if a_in != b_in:
			var denom := sa - sb
			var t := sa / denom if absf(denom) > 0.0000001 else 0.5
			out.append(_interp_record(a, b, t))
	return out


static func _emit_source(w: Dictionary, idx: int, src_pos: PackedVector3Array, src_nrm, src_tan, src_uv, src_uv2, src_col) -> void:
	(w["pos"] as Array).append(src_pos[idx])
	if w["has_n"]:
		(w["nrm"] as Array).append(src_nrm[idx])
	if w["has_t"]:
		var tan: PackedFloat32Array = src_tan
		var tl: Array = w["tan"]
		tl.append(tan[idx * 4])
		tl.append(tan[idx * 4 + 1])
		tl.append(tan[idx * 4 + 2])
		tl.append(tan[idx * 4 + 3])
	if w["has_uv"]:
		(w["uv"] as Array).append(src_uv[idx])
	if w["has_uv2"]:
		(w["uv2"] as Array).append(src_uv2[idx])
	if w["has_col"]:
		(w["col"] as Array).append(src_col[idx])


static func _emit_record(w: Dictionary, rec: Dictionary) -> void:
	(w["pos"] as Array).append(rec["p"])
	if w["has_n"]:
		(w["nrm"] as Array).append(rec["n"])
	if w["has_t"]:
		var t: Vector4 = rec["t"]
		var tl: Array = w["tan"]
		tl.append(t.x)
		tl.append(t.y)
		tl.append(t.z)
		tl.append(t.w)
	if w["has_uv"]:
		(w["uv"] as Array).append(rec["uv"])
	if w["has_uv2"]:
		(w["uv2"] as Array).append(rec["uv2"])
	if w["has_col"]:
		(w["col"] as Array).append(rec["c"])


static func _emit_poly(w: Dictionary, poly: Array) -> void:
	if poly.size() < 3:
		return
	for i in range(1, poly.size() - 1):
		_emit_record(w, poly[0])
		_emit_record(w, poly[i])
		_emit_record(w, poly[i + 1])


static func _to_packed_vec3(src: Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize(src.size())
	for i in src.size():
		out[i] = src[i]
	return out


static func _to_packed_vec2(src: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(src.size())
	for i in src.size():
		out[i] = src[i]
	return out


static func _to_packed_color(src: Array) -> PackedColorArray:
	var out := PackedColorArray()
	out.resize(src.size())
	for i in src.size():
		out[i] = src[i]
	return out


static func _writer_to_arrays(w: Dictionary) -> Variant:
	var pos_list: Array = w["pos"]
	if pos_list.is_empty():
		return null
	var out: Array = []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = _to_packed_vec3(pos_list)
	if w["has_n"]:
		out[Mesh.ARRAY_NORMAL] = _to_packed_vec3(w["nrm"] as Array)
	if w["has_t"]:
		var tl: Array = w["tan"]
		var tf := PackedFloat32Array()
		tf.resize(tl.size())
		for i in tl.size():
			tf[i] = float(tl[i])
		out[Mesh.ARRAY_TANGENT] = tf
	if w["has_uv"]:
		out[Mesh.ARRAY_TEX_UV] = _to_packed_vec2(w["uv"] as Array)
	if w["has_uv2"]:
		out[Mesh.ARRAY_TEX_UV2] = _to_packed_vec2(w["uv2"] as Array)
	if w["has_col"]:
		out[Mesh.ARRAY_COLOR] = _to_packed_color(w["col"] as Array)
	return out


static func _cross2(a: Vector2, b: Vector2, c: Vector2) -> float:
	return (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)


static func _build_cap_arrays(cut_points: Array, n_unit: Vector3, side_sign: float) -> Variant:
	if cut_points.size() < 3:
		return null
	var ref: Vector3 = cut_points[0]
	var u: Vector3
	if absf(n_unit.dot(Vector3.UP)) < 0.95:
		u = n_unit.cross(Vector3.UP).normalized()
	else:
		u = n_unit.cross(Vector3.RIGHT).normalized()
	var v: Vector3 = n_unit.cross(u).normalized()
	var ref2 := Vector2(ref.dot(u), ref.dot(v))
	var pts2: Array[Vector2] = []
	for p in cut_points:
		var q: Vector3 = p
		pts2.append(Vector2(q.dot(u), q.dot(v)))
	# сортировка вставками по (x, y)
	for i in range(1, pts2.size()):
		var cur: Vector2 = pts2[i]
		var j := i - 1
		while j >= 0 and (pts2[j].x > cur.x + 1e-7 or (absf(pts2[j].x - cur.x) <= 1e-7 and pts2[j].y > cur.y)):
			pts2[j + 1] = pts2[j]
			j -= 1
		pts2[j + 1] = cur
	# убрать почти совпадающие точки
	var uniq: Array[Vector2] = []
	for q in pts2:
		if uniq.is_empty() or uniq[uniq.size() - 1].distance_squared_to(q) > 1e-10:
			uniq.append(q)
	if uniq.size() < 3:
		return null
	# выпуклая оболочка (монотонная цепочка)
	var lower: Array[Vector2] = []
	for q in uniq:
		while lower.size() >= 2 and _cross2(lower[lower.size() - 2], lower[lower.size() - 1], q) <= 1e-10:
			lower.pop_back()
		lower.append(q)
	var upper: Array[Vector2] = []
	for i in range(uniq.size() - 1, -1, -1):
		var q: Vector2 = uniq[i]
		while upper.size() >= 2 and _cross2(upper[upper.size() - 2], upper[upper.size() - 1], q) <= 1e-10:
			upper.pop_back()
		upper.append(q)
	var hull: Array[Vector2] = []
	for i in range(lower.size() - 1):
		hull.append(lower[i])
	for i in range(upper.size() - 1):
		hull.append(upper[i])
	if hull.size() < 3:
		return null
	var pos_out: Array = []
	var nrm_out: Array = []
	var uv_out: Array = []
	var normal_out := n_unit * side_sign
	for i in range(1, hull.size() - 1):
		var tri_idx: Array = [0, i, i + 1] if side_sign > 0.0 else [0, i + 1, i]
		for k in tri_idx:
			var q: Vector2 = hull[k]
			pos_out.append(ref + u * (q.x - ref2.x) + v * (q.y - ref2.y))
			nrm_out.append(normal_out)
			uv_out.append(q)
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = _to_packed_vec3(pos_out)
	arr[Mesh.ARRAY_NORMAL] = _to_packed_vec3(nrm_out)
	arr[Mesh.ARRAY_TEX_UV] = _to_packed_vec2(uv_out)
	return arr
