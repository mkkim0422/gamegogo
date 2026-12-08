extends RefCounted
## 분기형 던전 생성 (시드 고정 → 같은 지도). 데이터: data/dungeon.json 의 layers.
## 결과: {"layers": [[{type, enemy, next:[다음 층 인덱스]}]]}. 모든 노드는 부모·자식이 1개 이상.

static func _pick_weighted(rng: RandomNumberGenerator, weights: Dictionary, exclude: Array) -> String:
	var keys: Array = []
	var total := 0.0
	for k in weights.keys():
		if k in exclude:
			continue
		keys.append(k)
		total += float(weights[k])
	if keys.is_empty():
		return String(weights.keys()[0])
	var r := rng.randf() * total
	for k in keys:
		r -= float(weights[k])
		if r <= 0.0:
			return k
	return keys[-1]


static func generate(data, seed_value: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var cfg: Dictionary = data.dungeon
	var layers: Array = []
	var pool: Dictionary = cfg["enemy_pool"]
	var bi := rng.randi_range(0, 2)
	for lc in cfg["layers"]:
		var n := rng.randi_range(int(lc["count"][0]), int(lc["count"][1]))
		var layer: Array = []
		var used: Array = []
		for k in n:
			var t := _pick_weighted(rng, lc["types"], used if lc.get("distinct", false) else [])
			used.append(t)
			var node := {"type": t, "enemy": "", "next": []}
			if pool.has(t):
				var p: Array = pool[t]
				node["enemy"] = p[bi % p.size()]
				bi += 1
			layer.append(node)
		layers.append(layer)
	for li in layers.size() - 1:
		var a: Array = layers[li]
		var b: Array = layers[li + 1]
		for i in a.size():
			# 위치 비례로 가까운 노드에 연결 (선이 덜 꼬이게)
			var j := int(round(float(i) / maxf(1.0, a.size() - 1.0) * (b.size() - 1))) if a.size() > 1 else rng.randi_range(0, b.size() - 1)
			a[i]["next"].append(j)
			if b.size() > 1 and rng.randf() < 0.5:
				var j2 := clampi(j + (1 if rng.randf() < 0.5 else -1), 0, b.size() - 1)
				if not (j2 in a[i]["next"]):
					a[i]["next"].append(j2)
		for j in b.size():
			var has_parent := false
			for i in a.size():
				if j in a[i]["next"]:
					has_parent = true
			if not has_parent:
				a[clampi(j, 0, a.size() - 1)]["next"].append(j)
		for i in a.size():
			a[i]["next"].sort()
	return {"layers": layers}


## 검증: 시작에서 보스까지 모든 노드가 도달 가능하고 막다른 길이 없는가
static func validate(map: Dictionary) -> Array:
	var errs: Array = []
	var layers: Array = map["layers"]
	if layers.is_empty() or layers[-1].size() != 1 or layers[-1][0]["type"] != "boss":
		errs.append("마지막 층은 보스 1개여야 함")
	for li in layers.size() - 1:
		var reach := {}
		for n in layers[li]:
			if n["next"].is_empty():
				errs.append("막다른 노드: 층 %d" % li)
			for j in n["next"]:
				if j < 0 or j >= layers[li + 1].size():
					errs.append("잘못된 연결: 층 %d" % li)
				reach[j] = true
		if reach.size() != layers[li + 1].size():
			errs.append("도달 불가 노드: 층 %d" % (li + 1))
	return errs
