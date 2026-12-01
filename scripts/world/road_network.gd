class_name RoadNetwork
extends RefCounted

## Weighted shortest-path router across Ancient Greece road & sea-lane graph (binary min-heap Dijkstra).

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
		return {"ok": true, "node_ids": [from_id], "waypoints_uv": [], "total_cost": 0.0, "has_sea": false}
	if not adjacency.has(from_id) or not adjacency.has(to_id):
		return {"ok": false, "node_ids": [], "waypoints_uv": [], "total_cost": 0.0, "has_sea": false}

	var dist: Dictionary = {}
	var prev_node: Dictionary = {}
	var prev_edge: Dictionary = {}
	var visited: Dictionary = {}

	var heap_nodes: Array[String] = []
	var heap_costs: Array[float] = []

	dist[from_id] = 0.0
	_heap_push(heap_nodes, heap_costs, from_id, 0.0)

	while not heap_nodes.is_empty():
		var top: Dictionary = _heap_pop(heap_nodes, heap_costs)
		var cur: String = str(top["id"])
		if visited.has(cur):
			continue
		visited[cur] = true
		if cur == to_id:
			break

		var cur_dist: float = float(dist.get(cur, 1e12))
		var edges: Array = adjacency.get(cur, [])
		for edge_var in edges:
			var edge: Dictionary = edge_var
			var nxt: String = str(edge["to"])
			if visited.has(nxt):
				continue
			var alt: float = cur_dist + float(edge["cost"])
			if alt < float(dist.get(nxt, 1e12)):
				dist[nxt] = alt
				prev_node[nxt] = cur
				prev_edge[nxt] = edge
				_heap_push(heap_nodes, heap_costs, nxt, alt)

	if not prev_node.has(to_id):
		return {"ok": false, "node_ids": [], "waypoints_uv": [], "total_cost": 0.0, "has_sea": false}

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
	var has_sea: bool = false
	for e_d in edge_seq:
		if bool(e_d.get("is_sea_route", false)):
			has_sea = true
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
		"has_sea": has_sea,
	}


func get_path_turn_cost(from_id: String, to_id: String, moves_left: int, max_moves: int = 2) -> Dictionary:
	var res: Dictionary = find_shortest_path(from_id, to_id)
	if not bool(res.get("ok", false)):
		return {"ok": false, "steps": 0, "turns": 0, "has_sea": false}
	var node_ids: Array = res.get("node_ids", [])
	var steps: int = maxi(0, node_ids.size() - 1)
	if steps == 0:
		return {"ok": true, "steps": 0, "turns": 0, "has_sea": false}
	var rem_after_now: int = maxi(0, steps - maxi(0, moves_left))
	var turns: int = 0 if rem_after_now == 0 else int(ceil(float(rem_after_now) / float(maxi(1, max_moves))))
	return {
		"ok": true,
		"steps": steps,
		"turns": turns,
		"has_sea": bool(res.get("has_sea", false)),
		"total_cost": float(res.get("total_cost", 0.0)),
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


func _heap_push(nodes: Array[String], costs: Array[float], id: String, cost: float) -> void:
	nodes.append(id)
	costs.append(cost)
	var idx: int = nodes.size() - 1
	while idx > 0:
		var parent: int = (idx - 1) >> 1
		if costs[idx] < costs[parent]:
			var tn: String = nodes[idx]
			var tc: float = costs[idx]
			nodes[idx] = nodes[parent]
			costs[idx] = costs[parent]
			nodes[parent] = tn
			costs[parent] = tc
			idx = parent
		else:
			break


func _heap_pop(nodes: Array[String], costs: Array[float]) -> Dictionary:
	var top_id: String = nodes[0]
	var top_cost: float = costs[0]
	var last: int = nodes.size() - 1
	if last > 0:
		nodes[0] = nodes[last]
		costs[0] = costs[last]
	nodes.remove_at(last)
	costs.remove_at(last)
	var size: int = nodes.size()
	var idx: int = 0
	while true:
		var left: int = idx * 2 + 1
		var right: int = left + 1
		var smallest: int = idx
		if left < size and costs[left] < costs[smallest]:
			smallest = left
		if right < size and costs[right] < costs[smallest]:
			smallest = right
		if smallest == idx:
			break
		var tn: String = nodes[idx]
		var tc: float = costs[idx]
		nodes[idx] = nodes[smallest]
		costs[idx] = costs[smallest]
		nodes[smallest] = tn
		costs[smallest] = tc
		idx = smallest
	return {"id": top_id, "cost": top_cost}
