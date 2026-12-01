class_name RoadNetwork
extends RefCounted

## Weighted shortest-path router across Ancient Greece road & sea-lane graph.

var nodes_by_id: Dictionary = {}
var adjacency: Dictionary = {}  # node_id -> Array[Dictionary]


func configure(data: Dictionary) -> void:
	nodes_by_id.clear()
	adjacency.clear()

	for n_var in data.get("nodes", []):
		var n: Dictionary = n_var
		var nid: String = str(n["id"])
		nodes_by_id[nid] = n
		adjacency[nid] = []

	for e_var in data.get("edges", []):
		var e: Dictionary = e_var
		var a: String = str(e["from"])
		var b: String = str(e["to"])
		var cost: float = float(e.get("cost", 10.0))
		var is_sea: bool = bool(e.get("is_sea_route", false))
		var pts: Array = e.get("points_uv", [])

		if adjacency.has(a):
			var rev_pts: Array = pts.duplicate()
			rev_pts.reverse()
			(adjacency[a] as Array).append({
				"to": b,
				"cost": cost,
				"is_sea_route": is_sea,
				"points_uv": pts,
			})
			if adjacency.has(b):
				(adjacency[b] as Array).append({
					"to": a,
					"cost": cost,
					"is_sea_route": is_sea,
					"points_uv": rev_pts,
				})


func find_shortest_path(from_id: String, to_id: String) -> Dictionary:
	if from_id == to_id:
		return {"ok": true, "node_ids": [from_id], "waypoints_uv": [], "total_cost": 0.0}
	if not adjacency.has(from_id) or not adjacency.has(to_id):
		return {"ok": false, "node_ids": [], "waypoints_uv": [], "total_cost": 0.0}

	var dist: Dictionary = {}
	var prev_node: Dictionary = {}
	var prev_edge: Dictionary = {}
	var visited: Dictionary = {}
	var queue: Array[String] = []

	for nid_var in nodes_by_id.keys():
		dist[str(nid_var)] = 1e12
	dist[from_id] = 0.0
	queue.append(from_id)

	while not queue.is_empty():
		var best_idx: int = 0
		var best_d: float = float(dist[queue[0]])
		for i in range(1, queue.size()):
			var d_i: float = float(dist[queue[i]])
			if d_i < best_d:
				best_d = d_i
				best_idx = i
		var cur: String = queue[best_idx]
		queue.remove_at(best_idx)

		if visited.has(cur):
			continue
		visited[cur] = true
		if cur == to_id:
			break

		var edges: Array = adjacency.get(cur, [])
		for edge_var in edges:
			var edge: Dictionary = edge_var
			var nxt: String = str(edge["to"])
			if visited.has(nxt):
				continue
			var alt: float = float(dist[cur]) + float(edge["cost"])
			if alt < float(dist.get(nxt, 1e12)):
				dist[nxt] = alt
				prev_node[nxt] = cur
				prev_edge[nxt] = edge
				queue.append(nxt)

	if not prev_node.has(to_id):
		return {"ok": false, "node_ids": [], "waypoints_uv": [], "total_cost": 0.0}

	var node_seq: Array[String] = []
	var edge_seq: Array[Dictionary] = []
	var walk: String = to_id
	while walk != from_id:
		node_seq.append(walk)
		edge_seq.append(prev_edge[walk])
		walk = str(prev_node[walk])
	node_seq.append(from_id)
	node_seq.reverse()
	edge_seq.reverse()

	var waypoints: Array[Vector2] = []
	for e_d in edge_seq:
		var pts: Array = e_d.get("points_uv", [])
		for pt_var in pts:
			var pt: Array = pt_var
			var uv_p: Vector2 = Vector2(float(pt[0]), float(pt[1]))
			if waypoints.is_empty() or waypoints[waypoints.size() - 1].distance_to(uv_p) > 0.0005:
				waypoints.append(uv_p)

	return {
		"ok": true,
		"node_ids": node_seq,
		"waypoints_uv": waypoints,
		"total_cost": float(dist[to_id]),
	}


func get_edge_points(from_id: String, to_id: String) -> Array[Vector2]:
	var edges: Array = adjacency.get(from_id, [])
	for e_var in edges:
		var e: Dictionary = e_var
		if str(e["to"]) == to_id:
			var out: Array[Vector2] = []
			for pt_var in e.get("points_uv", []):
				var pt: Array = pt_var
				out.append(Vector2(float(pt[0]), float(pt[1])))
			return out
	return []
