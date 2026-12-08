extends Control
## 화면 관리자: 타이틀 → 딜러의 방 → 던전 지도 → (전투/정예/상점/휴식/보물/이벤트/보스) → 승리/패배.
## 규칙·진행은 core/game_run.gd, 전투는 ui/battle_screen.gd 가 담당하고 여기서는 화면 전환과 입력만 한다.

const GameData = preload("res://scripts/core/game_data.gd")
const RunState = preload("res://scripts/core/run_state.gd")
const GameRun = preload("res://scripts/core/game_run.gd")
const SaveManager = preload("res://scripts/core/save_manager.gd")
const Battle = preload("res://scripts/ui/battle_screen.gd")
const C = preload("res://scripts/ui/ui_kit.gd")

const NODE_KO := {"battle": "전투", "elite": "정예", "shop": "상점", "rest": "휴식", "treasure": "보물", "event": "사건", "boss": "보스"}
const NODE_ICON := {"battle": "battle", "elite": "battle", "shop": "shop", "rest": "rest", "treasure": "treasure", "event": "event", "boss": "boss"}

var data
var saves
var meta: Dictionary
var game                      # GameRun (진행 중일 때)
var screen: Control
var screen_name := ""
var battle: Control
var session
var overlay: Control          # 일시정지/설정/도움말
var overlay_name := ""
var notice := ""              # 다음 화면에 한 번 보여 줄 안내 (저장 복구 등)
var exp_label := ""
var fixed_seed := -1
var _overlay_back := false   # 설정·도움말을 일시정지 메뉴에서 열었는가


func _ready() -> void:
	theme = C.theme()
	size = Vector2(1920, 1080)
	process_mode = Node.PROCESS_MODE_ALWAYS   # Esc 는 일시정지 중에도 받는다 (화면들은 PAUSABLE)
	data = GameData.new()
	data.load_all("res://")
	# 실험판(--exp=)은 실제 세이브와 분리된 폴더를 쓴다 (실험 규칙으로 만든 런이 본 세이브를 덮어쓰지 않게)
	var save_base := "user://"
	for a0 in OS.get_cmdline_user_args():
		if a0.begins_with("--exp="):
			save_base = "user://exp/"
			DirAccess.make_dir_recursive_absolute(save_base)
	saves = SaveManager.new(save_base)
	meta = saves.load_meta()
	if saves.last_recovery == "bak":
		notice = "설정 파일이 손상되어 백업에서 복구했습니다."
	elif saves.last_recovery == "reset":
		notice = "설정 파일이 손상되어 기본값으로 시작합니다."
	apply_settings()
	randomize()
	var start := "title"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="):
			fixed_seed = int(a.substr(7))
		elif a.begins_with("--exp="):
			# 게임성 실험 (기본 전부 꺼짐). 예: --exp=resonance  /  --exp=recipe:water_light  /  --exp=golem
			var cfg := {}
			for tok in a.substr(6).split(","):
				if tok == "resonance":
					cfg["resonance"] = true
				elif tok == "golem":
					cfg["golem_break"] = true
				elif tok in ["fusion_roles", "growth_relics", "growth_rewards", "growth_relics_add"]:
					cfg[tok] = true
				elif tok.begins_with("recipe:"):
					cfg["recipe"] = tok.substr(7)
			data.set_experiments(cfg)
			var on: Array = []
			if data.exp["resonance"]: on.append("공명")
			if data.exp["recipe"] != "": on.append("신규 융합 " + data.exp["recipe"])
			if data.exp["golem_break"]: on.append("골렘 갑옷 균열")
			for flag in ["fusion_roles", "growth_relics", "growth_rewards", "growth_relics_add"]:
				if data.exp.get(flag, false): on.append(flag)
			exp_label = "실험판: " + (", ".join(on) if not on.is_empty() else "없음")
			if data.exp_error != "":
				exp_label = "실험판 거부 — " + data.exp_error
			DisplayServer.window_set_title("ELEMENTAL — " + exp_label)
		elif a == "--dev-battle":
			start = "dev"
		elif a.begins_with("--selfcheck="):
			_selfcheck.call_deferred(a.substr(12))
	if start == "dev":
		start_dev_battle()
	else:
		show_title()


func apply_settings() -> void:
	var st: Dictionary = meta["settings"]
	var a := C.audio()
	if a != null:
		a.volumes = {"Master": float(st["master"]), "BGM": float(st["bgm"]), "SFX": float(st["sfx"])}
		a.apply_volumes()
	var want := DisplayServer.WINDOW_MODE_FULLSCREEN if bool(st["fullscreen"]) else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.get_name() != "headless" and DisplayServer.window_get_mode() != want:
		DisplayServer.window_set_mode(want)
	if battle != null and is_instance_valid(battle):
		battle.quality = int(st["quality"])
		battle.shake_on = bool(st["shake"])
		battle.flash_on = bool(st.get("flash", true))
		battle.refresh()


func save_meta() -> void:
	saves.save_meta(meta)


func _swap(name_: String) -> Control:
	close_overlay()
	if screen != null and is_instance_valid(screen):
		screen.queue_free()
	battle = null
	screen = Control.new()
	screen.name = name_
	screen.size = Vector2(1920, 1080)
	screen.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(screen)
	screen_name = name_
	screen.modulate.a = 0.0
	create_tween().tween_property(screen, "modulate:a", 1.0, 0.25)
	return screen


func _title(parent: Control, text: String, y := 60.0, size_ := 56) -> Label:
	var l := C.serif(C.lbl(parent, text, size_, C.C_GOLD, Vector2(0, y), 1920, HORIZONTAL_ALIGNMENT_CENTER))
	l.add_theme_constant_override("outline_size", 10)
	return l


func _notice(parent: Control) -> void:
	if notice == "":
		return
	var p := C.panel(parent, Rect2(560, 1000, 800, 56), C.sb(Color(0.25, 0.08, 0.06, 0.95), C.C_RED, 2, 8))
	C.lbl(p, notice, 22, C.C_TEXT, Vector2(0, 10), 800, HORIZONTAL_ALIGNMENT_CENTER)
	notice = ""


# ================================================================ 타이틀

func show_title() -> void:
	var s := _swap("title")
	C.backdrop(s, "assets/backgrounds/title/moonlit_citadel.png", 0.35)
	C.bgm("title")
	C.image(s, "assets/ui/title/title_crest.svg", Rect2(820, 70, 280, 280))
	var t := C.serif(C.lbl(s, "ELEMENTAL", 132, C.C_GOLD_HI, Vector2(0, 330), 1920, HORIZONTAL_ALIGNMENT_CENTER))
	t.add_theme_constant_override("outline_size", 16)
	C.lbl(s, "딜러가 건네는 여섯 장, 네 번의 선택", 30, C.C_TEXT, Vector2(0, 520), 1920, HORIZONTAL_ALIGNMENT_CENTER)
	var y := 610.0
	var b_cont := C.btn(s, "이어하기", Rect2(760, y, 400, 68), continue_run, 28)
	b_cont.name = "BtnContinue"
	b_cont.disabled = not saves.has_run()
	C.btn(s, "새 게임 — 딜러의 방", Rect2(760, y + 80, 400, 68), show_dealer, 28).name = "BtnNew"
	C.btn(s, "설정", Rect2(760, y + 160, 194, 60), open_settings, 24)
	C.btn(s, "도움말", Rect2(966, y + 160, 194, 60), open_help, 24)
	C.btn(s, "종료", Rect2(760, y + 232, 400, 56), func(): get_tree().quit(), 22)
	C.lbl(s, "에테르 %d  ·  완주 %d / %d회" % [int(meta["aether"]), int(meta["wins"]), int(meta["runs"])], 22, C.C_DIM, Vector2(30, 1030), 600)
	C.lbl(s, "통합 알파 v1.0", 20, C.C_DIM, Vector2(1620, 1032), 270, HORIZONTAL_ALIGNMENT_RIGHT)
	_notice(s)


# ================================================================ 딜러의 방 (런 시작 전 거점)

func show_dealer() -> void:
	var s := _swap("dealer")
	C.backdrop(s, "assets/backgrounds/shop/dealer_room_hd.png", 0.45)
	C.bgm("dealer")
	_title(s, "딜러의 방", 40)
	var pp := C.panel(s, Rect2(90, 190, 560, 420), C.sb(Color(0.05, 0.04, 0.07, 0.9), C.C_GOLD, 3, 12))
	pp.clip_contents = true
	C.image(pp, "assets/characters/dealer/dealer_portrait.png", Rect2(6, 6, 548, 408), true)
	var sp := C.panel(s, Rect2(90, 630, 560, 200))
	C.bold(C.lbl(sp, "딜러", 26, C.C_GOLD, Vector2(22, 12)))
	C.text(sp, "\"덱은 내 것이오, 마도사. 당신은 내가 건네는 여섯 장으로 판을 읽으면 되오.\n순서가 전부라는 걸 잊지 마시오.\"", 23, Rect2(22, 52, 516, 140))
	C.lbl(s, "보유 에테르", 24, C.C_DIM, Vector2(90, 850))
	C.image(s, "assets/icons/interface/aether.png", Rect2(232, 842, 44, 44))
	C.bold(C.lbl(s, str(int(meta["aether"])), 30, C.C_PURPLE, Vector2(282, 846), 120)).name = "AetherLabel"

	var rp := C.panel(s, Rect2(720, 190, 1110, 640))
	C.bold(C.lbl(rp, "던전 — %s" % data.dungeon["region"]["ko"], 30, C.C_GOLD, Vector2(30, 18), 700))
	C.text(rp, "7개 층의 갈림길을 지나 보스를 쓰러뜨리세요. 전투 · 정예 · 상점 · 휴식 · 보물 · 사건.\n골드는 이번 도전에서만, 에테르는 영구히 남습니다. 덱·마나·카드 제거는 없습니다.", 22, Rect2(30, 66, 1050, 80), C.C_TEXT)
	C.bold(C.lbl(rp, "영구 해금 (에테르)", 26, C.C_PURPLE, Vector2(30, 160), 500))
	var y := 204.0
	for u in data.dungeon["meta"]["unlocks"]:
		var owned: bool = u["id"] in meta["unlocks"]
		var row := C.panel(rp, Rect2(30, y, 1050, 84), C.sb(Color(0.1, 0.08, 0.14, 0.9), C.C_PURPLE if owned else C.C_GOLD.darkened(0.3), 2, 8))
		C.bold(C.lbl(row, u["ko"], 24, C.C_TEXT, Vector2(18, 8), 400))
		C.lbl(row, u["desc"], 21, C.C_DIM, Vector2(18, 44), 760)
		var b := C.btn(row, "보유 중" if owned else "해금 (에테르 %d)" % int(u["cost"]), Rect2(800, 14, 234, 56), buy_unlock.bind(u["id"]), 21, C.C_PURPLE)
		b.disabled = owned or int(meta["aether"]) < int(u["cost"])
		b.name = "Unlock_" + u["id"]
		y += 96.0
	C.btn(rp, "던전 입장", Rect2(30, 520, 520, 90), start_run, 34).name = "BtnStart"
	var bd := C.btn(rp, "개발용 4연전 (테스트 모드)", Rect2(580, 536, 500, 60), start_dev_battle, 22)
	bd.tooltip_text = "v0.2 의 4전투 연속 모드. 던전·상점 없이 전투만 확인합니다."
	if saves.has_run():
		C.lbl(rp, "※ 새로 입장하면 저장된 도전은 지워집니다.", 20, C.C_RED, Vector2(30, 484), 700)
	C.btn(s, "← 타이틀", Rect2(90, 940, 240, 60), show_title, 24)
	C.btn(s, "설정", Rect2(1390, 940, 210, 60), open_settings, 24)
	C.btn(s, "도움말", Rect2(1620, 940, 210, 60), open_help, 24)
	_notice(s)


func buy_unlock(id: String) -> bool:
	for u in data.dungeon["meta"]["unlocks"]:
		if u["id"] == id and not (id in meta["unlocks"]) and int(meta["aether"]) >= int(u["cost"]):
			meta["aether"] = int(meta["aether"]) - int(u["cost"])
			meta["unlocks"].append(id)
			save_meta()
			C.sfx("reward")
			show_dealer()
			return true
	return false


# ================================================================ 런 시작 / 이어하기

func start_run() -> void:
	game = GameRun.new(data)
	var sd := fixed_seed if fixed_seed >= 0 else int(randi() % 1000000000)   # 일반 게임 = 무작위 시드
	game.start(sd, meta)
	meta["runs"] = int(meta["runs"]) + 1
	save_meta()
	saves.save_run(game)
	route()


func continue_run() -> void:
	var g = GameRun.new(data)
	if not saves.load_run(g):
		saves.clear_run()
		notice = "저장된 도전을 불러올 수 없어 지웠습니다. 새로 시작해 주세요." if saves.last_recovery == "reset" else "저장된 도전이 없습니다."
		show_title()
		return
	if saves.last_recovery == "bak":
		notice = "저장 파일이 손상되어 직전 백업에서 복구했습니다."
	game = g
	route()


## 런의 현재 단계에 맞는 화면으로
func route() -> void:
	match game.phase:
		"map":
			show_map()
		"battle":
			start_battle()
		"reward", "treasure", "start_relic":
			show_reward()
		"shop":
			show_shop()
		"rest":
			show_rest()
		"event":
			show_event()
		"victory", "defeat":
			show_result()


func _checkpoint() -> void:
	if game != null and not (game.phase in ["victory", "defeat"]):
		saves.save_run(game)


## 런 화면 공통 상단 바: HP / 골드 / 에테르 / 보유 유물(툴팁)
func _run_bar(s: Control) -> void:
	var st := C.sb(Color(0.06, 0.05, 0.08, 0.94), C.C_GOLD, 0, 0)
	st.border_width_bottom = 2
	var bar := C.panel(s, Rect2(0, 0, 1920, 76), st)
	bar.name = "RunBar"
	C.serif(C.lbl(bar, "ELEMENTAL", 34, C.C_GOLD, Vector2(26, 12)))
	C.bold(C.lbl(bar, "HP %d / %d" % [game.hp, game.max_hp], 26, C.C_RED.lightened(0.2), Vector2(280, 18), 220))
	C.image(bar, "assets/icons/interface/gold.png", Rect2(500, 14, 46, 46))
	C.bold(C.lbl(bar, str(game.gold), 26, C.C_GOLD_HI, Vector2(550, 18), 110)).name = "GoldLabel"
	C.image(bar, "assets/icons/interface/aether.png", Rect2(660, 14, 46, 46))
	C.bold(C.lbl(bar, "+%d" % game.aether_earned, 26, C.C_PURPLE, Vector2(710, 18), 90))
	C.lbl(bar, "유물 %d" % game.relics.size(), 22, C.C_DIM, Vector2(810, 22), 110)
	var x := 910.0
	for id in game.relics:
		var r: Dictionary = data.relic_by_id[id]
		var p := C.panel(bar, Rect2(x, 12, 52, 52), C.sb(Color(0.05, 0.04, 0.07, 0.9), C.C_GOLD if r["rarity"] == "common" else C.C_PURPLE, 2, 6))
		p.clip_contents = true
		p.tooltip_text = "%s\n%s" % [r["ko"], r["desc"]]
		C.image(p, r["icon"], Rect2(3, 3, 46, 46), true)
		x += 56.0
		if x > 1640:
			break
	C.btn(bar, "메뉴 (Esc)", Rect2(1724, 14, 180, 48), open_pause, 20)


# ================================================================ 지도

func show_map() -> void:
	var s := _swap("map")
	C.backdrop(s, "assets/backgrounds/title/moonlit_citadel.png", 0.72)
	C.bgm("dealer")
	_run_bar(s)
	_title(s, data.dungeon["region"]["ko"], 96, 44)
	var layers: Array = game.map["layers"]
	var avail: Array = game.available_nodes()
	var pos := {}
	for li in layers.size():
		var n: int = layers[li].size()
		for i in n:
			pos[Vector2i(li, i)] = Vector2(210 + li * 250, 560 + (i - (n - 1) / 2.0) * 210)
	for li in layers.size() - 1:
		for i in layers[li].size():
			for j in layers[li][i]["next"]:
				var on_path: bool = li < game.path.size() - 1 and game.path[li] == i and game.path[li + 1] == j
				var open: bool = li == game.layer and i == game.node and j in avail
				var ln := Line2D.new()
				ln.points = PackedVector2Array([pos[Vector2i(li, i)], pos[Vector2i(li + 1, j)]])
				ln.width = 7.0 if (on_path or open) else 4.0
				ln.default_color = C.C_GOLD_HI if open else (C.C_GOLD if on_path else Color(0.5, 0.47, 0.42, 0.45))
				s.add_child(ln)
	for li in layers.size():
		C.lbl(s, "%d층" % (li + 1), 20, C.C_DIM, Vector2(210 + li * 250 - 60, 196), 120, HORIZONTAL_ALIGNMENT_CENTER)
		for i in layers[li].size():
			var nd: Dictionary = layers[li][i]
			var p: Vector2 = pos[Vector2i(li, i)]
			var can: bool = li == game.layer + 1 and i in avail
			var visited: bool = li < game.path.size() and game.path[li] == i
			var t: String = nd["type"]
			var accent := C.C_RED if t in ["elite", "boss"] else C.C_GOLD
			var sz := 128.0 if t == "boss" else 104.0
			var b := C.btn(s, "", Rect2(p.x - sz / 2, p.y - sz / 2, sz, sz), enter_node.bind(i), 20, accent)
			b.name = "Node_%d_%d" % [li, i]
			b.disabled = not can
			var fill := Color(0.2, 0.15, 0.06, 0.98) if can else (Color(0.1, 0.16, 0.1, 0.95) if visited else Color(0.09, 0.08, 0.11, 0.92))
			var border := C.C_GOLD_HI if can else (C.C_GREEN.darkened(0.2) if visited else accent.darkened(0.45))
			for stn in ["normal", "disabled"]:
				b.add_theme_stylebox_override(stn, C.sb(fill, border, 4 if can else 2, int(sz / 2)))
			b.add_theme_stylebox_override("hover", C.sb(Color(0.34, 0.26, 0.1, 1.0), Color.WHITE, 4, int(sz / 2)))
			var ic := C.image(b, "assets/ui/map/%s.svg" % NODE_ICON[t], Rect2(sz * 0.2, sz * 0.14, sz * 0.6, sz * 0.6))
			ic.modulate = (Color(1.0, 0.55, 0.5) if t == "elite" else Color.WHITE) if (can or visited or li > game.layer) else Color(0.6, 0.6, 0.6)
			if not can and not visited and li <= game.layer:
				b.modulate = Color(1, 1, 1, 0.4)
			var nm: String = NODE_KO[t]
			var tip: String = nm
			if nd["enemy"] != "":
				var e: Dictionary = data.enemy_by_id[nd["enemy"]]
				tip = "%s — %s (%s 속성, 약점 %s)" % [nm, e["ko"], GameData.ELEMENT_KO[e["element"]], GameData.ELEMENT_KO[data.weakness_of(e["element"])]]
			b.tooltip_text = tip
			C.bold(C.lbl(s, nm, 22, C.C_GOLD_HI if can else C.C_TEXT, Vector2(p.x - 80, p.y + sz / 2 + 2), 160, HORIZONTAL_ALIGNMENT_CENTER))
			if nd["enemy"] != "":
				C.lbl(s, data.enemy_by_id[nd["enemy"]]["ko"], 18, C.C_DIM, Vector2(p.x - 100, p.y + sz / 2 + 32), 200, HORIZONTAL_ALIGNMENT_CENTER)
			if visited and li == game.layer:
				C.bold(C.lbl(s, "▲ 현재 위치", 18, C.C_GREEN, Vector2(p.x - 80, p.y - sz / 2 - 30), 160, HORIZONTAL_ALIGNMENT_CENTER))
			if can:
				b.pivot_offset = Vector2(sz / 2, sz / 2)
				var tw := b.create_tween().set_loops()
				tw.tween_property(b, "scale", Vector2(1.08, 1.08), 0.6).set_trans(Tween.TRANS_SINE)
				tw.tween_property(b, "scale", Vector2.ONE, 0.6).set_trans(Tween.TRANS_SINE)
	C.lbl(s, "밝게 빛나는 칸을 눌러 다음 길을 고르세요. 칸에 마우스를 올리면 적의 속성과 약점이 보입니다.", 22, C.C_TEXT, Vector2(0, 1010), 1920, HORIZONTAL_ALIGNMENT_CENTER)
	_notice(s)


func enter_node(i: int) -> void:
	if game == null or not game.enter(i):
		return
	C.sfx("card_select")
	_checkpoint()
	route()


# ================================================================ 전투

func start_battle() -> void:
	var s := _swap("battle")
	session = game.make_battle()
	battle = Battle.new()
	var tier: String = game.battle_tier()
	battle.setup(data, session, "dungeon", {"settings": meta["settings"], "gold": game.gold,
		"label": "%d층 %s" % [game.layer + 1, {"boss": "보스전", "elite": "정예 전투", "normal": "전투"}[tier]]})
	battle.finished.connect(_on_battle_finished)
	battle.pause_requested.connect(open_pause)
	s.add_child(battle)


func start_dev_battle() -> void:
	var s := _swap("battle")
	game = null
	session = RunState.new(data, fixed_seed)      # 개발 테스트 = 고정 시드(rules.seed), --seed 로 변경
	battle = Battle.new()
	battle.setup(data, session, "gauntlet", {"settings": meta["settings"]})
	battle.pause_requested.connect(open_pause)
	s.add_child(battle)


func _on_battle_finished(_outcome: String) -> void:
	save_meta()   # 전투 중 바꾼 속도·효과 설정 보존
	game.finish_battle(session)
	if game.phase in ["victory", "defeat"]:
		_finish_run()
	else:
		_checkpoint()
	route()


func _finish_run() -> void:
	meta["aether"] = int(meta["aether"]) + game.aether_earned
	if game.phase == "victory":
		meta["wins"] = int(meta["wins"]) + 1
	save_meta()
	saves.clear_run()


# ================================================================ 보상 / 보물 / 시작 유물

func _relic_card(parent: Control, id: String, r: Rect2, btn_text: String, cb: Callable, enabled := true) -> Button:
	var rel: Dictionary = data.relic_by_id[id]
	var rare: bool = rel["rarity"] != "common"
	var p := C.panel(parent, r, C.sb(Color(0.09, 0.07, 0.12, 0.96), C.C_PURPLE if rare else C.C_GOLD, 3, 12))
	var ip := C.panel(p, Rect2(r.size.x / 2 - 70, 22, 140, 140), C.sb(Color(0.03, 0.02, 0.05), C.C_GOLD.darkened(0.3), 2, 10))
	ip.clip_contents = true
	C.image(ip, rel["icon"], Rect2(4, 4, 132, 132), true)
	C.bold(C.lbl(p, rel["ko"], 26, C.C_GOLD_HI, Vector2(0, 172), r.size.x, HORIZONTAL_ALIGNMENT_CENTER))
	C.lbl(p, "%s · %s" % ["희귀" if rare else "일반", rel["category"]], 19, C.C_PURPLE if rare else C.C_DIM, Vector2(0, 208), r.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	C.text(p, rel["desc"], 21, Rect2(18, 240, r.size.x - 36, r.size.y - 330), C.C_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	var b := C.btn(p, btn_text, Rect2(24, r.size.y - 78, r.size.x - 48, 58), cb, 23)
	b.disabled = not enabled
	b.name = "Take_" + id
	return b


func show_reward() -> void:
	var s := _swap("reward")
	C.backdrop(s, "assets/backgrounds/shop/dealer_room_hd.png", 0.7)
	C.bgm("victory" if game.phase == "reward" else "dealer")
	_run_bar(s)
	C.image(s, "assets/ui/results/reward_emblem.svg", Rect2(880, 90, 160, 160))
	_title(s, game.pending.get("title", "보상"), 250, 52)
	var line := ""
	if int(game.pending.get("gold", 0)) > 0:
		line += "골드 +%d" % int(game.pending["gold"])
	if int(game.pending.get("aether", 0)) > 0:
		line += ("   ·   " if line != "" else "") + "에테르 +%d" % int(game.pending["aether"])
	C.bold(C.lbl(s, line, 30, C.C_GOLD_HI, Vector2(0, 330), 1920, HORIZONTAL_ALIGNMENT_CENTER))
	var ch: Array = game.pending.get("relic_choices", [])
	if game.pending.has("taken"):
		var rel: Dictionary = data.relic_by_id[game.pending["taken"]]
		C.bold(C.lbl(s, "유물 획득: %s" % rel["ko"], 34, C.C_GOLD_HI, Vector2(0, 470), 1920, HORIZONTAL_ALIGNMENT_CENTER))
		C.lbl(s, rel["desc"], 24, C.C_TEXT, Vector2(0, 530), 1920, HORIZONTAL_ALIGNMENT_CENTER)
	elif ch.is_empty():
		C.lbl(s, "이번에는 유물이 없습니다.", 24, C.C_DIM, Vector2(0, 500), 1920, HORIZONTAL_ALIGNMENT_CENTER)
	else:
		C.lbl(s, "유물 하나를 고르세요 (효과는 다음 전투부터 자동 적용)", 24, C.C_TEXT, Vector2(0, 384), 1920, HORIZONTAL_ALIGNMENT_CENTER)
		var w := 340.0
		var x0 := 960.0 - (ch.size() * (w + 30) - 30) / 2.0
		for i in ch.size():
			_relic_card(s, ch[i], Rect2(x0 + i * (w + 30), 430, w, 440), "이 유물 선택", take_relic.bind(ch[i]))
	var b := C.btn(s, "계속 →" if (ch.is_empty() or game.pending.has("taken")) else "받지 않고 계속", Rect2(760, 920, 400, 70), leave_node, 28)
	b.name = "BtnLeave"


func take_relic(id: String) -> void:
	if game.take_reward_relic(id):
		C.sfx("reward")
		_checkpoint()
		show_reward()


func leave_node() -> void:
	game.leave_node()
	_checkpoint()
	route()


# ================================================================ 상점 (딜러)

func show_shop() -> void:
	var s := _swap("shop")
	C.backdrop(s, "assets/backgrounds/shop/dealer_room_hd.png", 0.6)
	C.bgm("dealer")
	_run_bar(s)
	var pp := C.panel(s, Rect2(40, 100, 330, 250), C.sb(Color(0.05, 0.04, 0.07, 0.9), C.C_GOLD, 3, 12))
	pp.clip_contents = true
	C.image(pp, "assets/characters/dealer/dealer_portrait.png", Rect2(4, 4, 322, 242), true)
	C.serif(C.lbl(s, "딜러의 상점", 46, C.C_GOLD, Vector2(400, 104), 600))
	C.text(s, "\"골드는 이 판에서만 쓸 수 있소. 덱은 팔지 않소 — 대신 운과 힘을 팔지.\"", 23, Rect2(400, 176, 900, 70), C.C_TEXT)
	C.bold(C.lbl(s, "유물", 28, C.C_GOLD, Vector2(400, 262)))
	var x := 400.0
	for id in game.pending["relics"]:
		var sold: bool = id in game.pending["sold"]
		var price: int = game.price_of("relic", id)
		_relic_card(s, id, Rect2(x, 304, 320, 420), "판매 완료" if sold else "구매 — %d 골드" % price, buy.bind("relic", id), game.can_buy("relic", id)).name = "Buy_" + id
		x += 340.0
	var sv := C.panel(s, Rect2(1440, 262, 440, 462))
	C.bold(C.lbl(sv, "딜러의 서비스", 26, C.C_GOLD, Vector2(20, 12)))
	var cfg: Dictionary = data.dungeon["shop"]
	var bh := C.btn(sv, "치료  HP +%d   —  %d 골드" % [int(cfg["heal_amount"]), game.price_of("heal")], Rect2(20, 60, 400, 64), buy.bind("heal", ""), 22, C.C_GREEN)
	bh.disabled = not game.can_buy("heal")
	bh.name = "BuyHeal"
	var br := C.btn(sv, "재배분 부적 (전투당 +1)  —  %d 골드" % game.price_of("redeal"), Rect2(20, 134, 400, 64), buy.bind("redeal", ""), 21, C.C_BLUE)
	br.disabled = not game.can_buy("redeal")
	br.name = "BuyRedeal"
	C.lbl(sv, "보유 부적 %d / %d" % [game.redeal_charms, int(cfg["redeal_charm_max"])], 19, C.C_DIM, Vector2(24, 202), 380)
	C.bold(C.lbl(sv, "마법 강화 (수치 +%d, %d 골드)" % [int(cfg["upgrade_bonus"]), game.price_of("upgrade")], 22, C.C_PURPLE, Vector2(20, 240), 410))
	var y := 278.0
	for cid in game.pending["upgrades"]:
		var c: Dictionary = data.card_by_id[cid]
		var lv := int(game.upgrades.get(cid, 0))
		var done: bool = ("up:" + cid) in game.pending["sold"]
		var bu := C.btn(sv, "%s  (강화 %d → %d)%s" % [c["ko"], lv - (1 if done else 0), lv + (0 if done else 1), "  ✓" if done else ""], Rect2(20, y, 400, 52), buy.bind("upgrade", cid), 21, GameData.ELEMENT_COLOR[c["element"]])
		bu.disabled = not game.can_buy("upgrade", cid)
		bu.name = "Up_" + cid
		y += 58.0
	C.lbl(s, "보유 강화: " + _upgrade_text(), 21, C.C_DIM, Vector2(400, 740), 1400)
	C.btn(s, "상점 나가기 →", Rect2(760, 920, 400, 70), leave_node, 28).name = "BtnLeave"


func _upgrade_text() -> String:
	var parts: Array = []
	for k in game.upgrades.keys():
		parts.append("%s +%d" % [data.card_by_id[k]["ko"], int(game.upgrades[k]) * game.upgrade_bonus()])
	return "없음" if parts.is_empty() else ", ".join(parts)


func buy(kind: String, id: String) -> void:
	if game.buy(kind, id):
		C.sfx("reward")
		_checkpoint()
	else:
		C.sfx("warning")
	show_shop()


# ================================================================ 휴식

func show_rest() -> void:
	var s := _swap("rest")
	C.backdrop(s, "assets/backgrounds/title/moonlit_citadel.png", 0.6)
	C.bgm("rest")
	_run_bar(s)
	C.image(s, "assets/ui/map/rest.svg", Rect2(860, 170, 200, 200))
	_title(s, "휴식처", 380, 56)
	var done: bool = game.pending.get("done", false)
	C.lbl(s, "모닥불 곁에서 숨을 고릅니다." if not done else "충분히 쉬었습니다. HP %d / %d" % [game.hp, game.max_hp], 28, C.C_TEXT, Vector2(0, 480), 1920, HORIZONTAL_ALIGNMENT_CENTER)
	var b := C.btn(s, "쉰다 — HP +%d" % int(game.pending["heal"]), Rect2(710, 580, 500, 90), do_rest, 32, C.C_GREEN)
	b.disabled = done
	b.name = "BtnRest"
	C.btn(s, "떠난다 →", Rect2(760, 920, 400, 70), leave_node, 28).name = "BtnLeave"


func do_rest() -> void:
	var g: int = game.do_rest()
	C.sfx("heal")
	notice = "HP +%d 회복" % g
	_checkpoint()
	show_rest()


# ================================================================ 선택형 사건

func show_event() -> void:
	var s := _swap("event")
	C.backdrop(s, "assets/backgrounds/shop/dealer_room.png", 0.72)
	C.bgm("dealer")
	_run_bar(s)
	var e: Dictionary = game.current_event()
	C.image(s, "assets/ui/map/event.svg", Rect2(880, 120, 160, 160))
	_title(s, e.get("ko", "사건"), 290, 52)
	C.text(s, e.get("text", ""), 26, Rect2(460, 390, 1000, 110), C.C_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	if game.pending.has("result"):
		C.bold(C.lbl(s, game.pending["result"], 32, C.C_GOLD_HI, Vector2(0, 580), 1920, HORIZONTAL_ALIGNMENT_CENTER))
		C.btn(s, "계속 →", Rect2(760, 920, 400, 70), leave_node, 28).name = "BtnLeave"
		return
	var y := 540.0
	var i := 0
	for c in e.get("choices", []):
		var b := C.btn(s, c["ko"], Rect2(560, y, 800, 72), choose_event.bind(i), 25)
		b.disabled = not game.can_choose(i)
		b.name = "Choice_%d" % i
		if b.disabled:
			b.tooltip_text = "HP 또는 골드가 부족합니다"
		y += 86.0
		i += 1


func choose_event(i: int) -> void:
	if game.choose_event(i) != "":
		C.sfx("reward")
		_checkpoint()
	show_event()


# ================================================================ 승리 / 패배

func show_result() -> void:
	var s := _swap("result")
	var win: bool = game.phase == "victory"
	C.backdrop(s, "assets/backgrounds/title/moonlit_citadel.png", 0.5 if win else 0.8)
	C.bgm("victory" if win else "rest")
	C.image(s, "assets/ui/results/%s_emblem.svg" % ("victory" if win else "defeat"), Rect2(820, 90, 280, 280))
	var t := _title(s, "던전 돌파" if win else "패배", 380, 92)
	t.add_theme_color_override("font_color", C.C_GOLD_HI if win else C.C_RED)
	var where := ""
	if not win:
		var n: Dictionary = game.current_node()
		where = "%d층 %s 에게 쓰러졌습니다.\n" % [game.layer + 1, data.enemy_by_id[n["enemy"]]["ko"] if n.get("enemy", "") != "" else ""]
	C.text(s, "%s%s\n처치한 적 %d  ·  지나온 칸 %d  ·  모은 유물 %d  ·  남은 HP %d" % [where, "용암 골렘을 쓰러뜨리고 성당을 지났습니다." if win else "순서와 방어 배치를 바꿔 다시 도전하세요.",
		game.battles_won, game.path.size(), game.relics.size(), game.hp], 26, Rect2(360, 520, 1200, 130), C.C_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	C.image(s, "assets/icons/interface/aether.png", Rect2(800, 672, 56, 56))
	C.bold(C.lbl(s, "에테르 +%d  (보유 %d)" % [game.aether_earned, int(meta["aether"])], 32, C.C_PURPLE, Vector2(866, 678), 500))
	C.btn(s, "딜러의 방으로", Rect2(540, 820, 400, 76), show_dealer, 28).name = "BtnDealer"
	C.btn(s, "바로 다시 도전", Rect2(980, 820, 400, 76), start_run, 28).name = "BtnRetry"
	C.btn(s, "타이틀", Rect2(810, 920, 300, 56), show_title, 22)


# ================================================================ 오버레이: 일시정지 / 설정 / 도움말

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		if overlay != null:
			close_overlay()
		elif screen_name != "title":
			open_pause()
		get_viewport().set_input_as_handled()


func _open_overlay(name_: String, w: float, h: float) -> Panel:
	close_overlay()
	overlay = Control.new()
	overlay.name = "Overlay_" + name_
	overlay_name = name_
	overlay.size = Vector2(1920, 1080)
	overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(overlay)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.7)
	dim.size = Vector2(1920, 1080)
	overlay.add_child(dim)
	get_tree().paused = true
	return C.panel(overlay, Rect2(960 - w / 2, 540 - h / 2, w, h), C.sb(Color(0.08, 0.07, 0.1, 0.98), C.C_GOLD, 3, 14))


func close_overlay() -> void:
	if overlay != null and is_instance_valid(overlay):
		overlay.queue_free()
	overlay = null
	overlay_name = ""
	get_tree().paused = false


func open_pause() -> void:
	if battle != null and is_instance_valid(battle) and battle.busy:
		battle.request_skip()    # 연출 중 정지 요청 → 남은 연출을 건너뛰고(결과는 이미 확정) 메뉴를 연다
	var p := _open_overlay("pause", 560, 600)
	C.serif(C.lbl(p, "일시정지", 48, C.C_GOLD, Vector2(0, 30), 560, HORIZONTAL_ALIGNMENT_CENTER))
	C.btn(p, "계속하기", Rect2(80, 130, 400, 68), close_overlay, 26).name = "BtnResume"
	C.btn(p, "설정", Rect2(80, 212, 400, 68), open_settings, 26)
	C.btn(p, "도움말", Rect2(80, 294, 400, 68), open_help, 26)
	var txt := "저장하고 타이틀로" if game != null else "타이틀로"
	C.btn(p, txt, Rect2(80, 376, 400, 68), _quit_to_title, 26).name = "BtnToTitle"
	C.btn(p, "게임 종료", Rect2(80, 458, 400, 60), func(): get_tree().quit(), 22)
	if game != null and screen_name == "battle":
		C.lbl(p, "전투 중 나가면 이 전투는 처음부터 다시 시작됩니다", 18, C.C_DIM, Vector2(0, 540), 560, HORIZONTAL_ALIGNMENT_CENTER)


func _quit_to_title() -> void:
	save_meta()
	if game != null and not (game.phase in ["victory", "defeat"]):
		saves.save_run(game)
	game = null
	show_title()


func open_settings() -> void:
	if overlay_name == "pause":
		_overlay_back = true
	elif overlay_name == "":
		_overlay_back = false
	var back := _overlay_back
	var p := _open_overlay("settings", 760, 680)
	C.serif(C.lbl(p, "설정", 48, C.C_GOLD, Vector2(0, 24), 760, HORIZONTAL_ALIGNMENT_CENTER))
	var st: Dictionary = meta["settings"]
	var y := 120.0
	for row in [["master", "전체 음량"], ["bgm", "배경음악"], ["sfx", "효과음"]]:
		C.lbl(p, row[1], 26, C.C_TEXT, Vector2(60, y + 4), 200)
		var sl := HSlider.new()
		sl.name = "Slider_" + row[0]
		sl.min_value = 0.0
		sl.max_value = 1.0
		sl.step = 0.05
		sl.value = float(st[row[0]])
		sl.position = Vector2(270, y + 8)
		sl.size = Vector2(340, 36)
		p.add_child(sl)
		var vl := C.lbl(p, "%d%%" % int(round(float(st[row[0]]) * 100)), 24, C.C_GOLD_HI, Vector2(630, y + 4), 90)
		sl.value_changed.connect(func(v: float):
			st[row[0]] = v
			vl.text = "%d%%" % int(round(v * 100))
			apply_settings()
			if row[0] == "sfx":
				C.sfx("card_select"))
		y += 70.0
	C.lbl(p, "효과 품질", 26, C.C_TEXT, Vector2(60, y + 8), 200)
	var names := ["끔", "낮음", "높음"]
	for i in 3:
		var b := C.btn(p, names[i], Rect2(270 + i * 150, y, 140, 54), _set_setting.bind("quality", i), 22)
		b.name = "Quality_%d" % i
		C.set_toggle(b, int(st["quality"]) == i)
	y += 80.0
	C.lbl(p, "화면 흔들림", 26, C.C_TEXT, Vector2(60, y + 8), 200)
	var bs := C.btn(p, "켜짐" if bool(st["shake"]) else "꺼짐", Rect2(270, y, 200, 54), _set_setting.bind("shake", not bool(st["shake"])), 22)
	bs.name = "BtnShake"
	C.set_toggle(bs, bool(st["shake"]))
	C.lbl(p, "섬광", 26, C.C_TEXT, Vector2(490, y + 8), 80)
	var fl_on := bool(st.get("flash", true))
	var bfl := C.btn(p, "켜짐" if fl_on else "꺼짐", Rect2(560, y, 150, 54), _set_setting.bind("flash", not fl_on), 22)
	bfl.name = "BtnFlash"
	bfl.tooltip_text = "명중 순간 화면이 번쩍이는 효과. 눈이 피로하면 끄세요."
	C.set_toggle(bfl, fl_on)
	y += 80.0
	C.lbl(p, "전체 화면", 26, C.C_TEXT, Vector2(60, y + 8), 200)
	var bf := C.btn(p, "켜짐" if bool(st["fullscreen"]) else "꺼짐", Rect2(270, y, 200, 54), _set_setting.bind("fullscreen", not bool(st["fullscreen"])), 22)
	C.set_toggle(bf, bool(st["fullscreen"]))
	C.btn(p, "닫기", Rect2(230, 596, 300, 60), (open_pause if back else _close_settings), 24).name = "BtnClose"


func _set_setting(key: String, value) -> void:
	meta["settings"][key] = value
	apply_settings()
	save_meta()
	open_settings()


func _close_settings() -> void:
	save_meta()
	close_overlay()


func open_help() -> void:
	_overlay_back = overlay_name == "pause"
	var back := _overlay_back
	var p := _open_overlay("help", 1500, 900)
	C.serif(C.lbl(p, "도움말", 48, C.C_GOLD, Vector2(0, 20), 1500, HORIZONTAL_ALIGNMENT_CENTER))
	C.bold(C.lbl(p, "전투", 28, C.C_GOLD_HI, Vector2(50, 100)))
	C.text(p, "· 매 턴 딜러가 6장을 건넵니다. 그중 최대 4장을 순서대로 놓습니다 (최소 1행동).\n· 각 칸: 내 행동 → 적 행동. 적이 언제 얼마로 때리는지는 미리 보입니다.\n· 인접한 2장은 '융합'할 수 있습니다. 순서가 다르면 다른 마법이 됩니다.\n· 융합은 뒤 칸에서 발동합니다. ◀ ▶ 로 묶음째 옮길 수 있습니다.\n· 적을 쓰러뜨리면 그 뒤의 적 공격은 취소됩니다.\n· 방어는 그 턴에만 유지됩니다. 7턴째부터 적이 격노해 공격이 강해집니다.\n· 키: 1~6 카드, G 방어, Space 실행, R 재배분, Backspace 취소.", 22, Rect2(50, 142, 700, 330))
	C.bold(C.lbl(p, "던전", 28, C.C_GOLD_HI, Vector2(50, 490)))
	C.text(p, "· 갈림길에서 다음 칸을 고릅니다: 전투·정예·상점·휴식·보물·사건·보스.\n· 골드는 이번 도전에서만, 에테르는 영구 해금에 씁니다.\n· 유물은 자동으로 발동하며 같은 유물은 하나만 가질 수 있습니다.\n· 칸을 옮길 때마다 자동 저장됩니다.", 22, Rect2(50, 532, 700, 200))
	C.bold(C.lbl(p, "원소와 약점 (약점 피해 ×%s)" % str(data.rules["weakness_multiplier"]), 28, C.C_GOLD_HI, Vector2(800, 100)))
	var sts: Dictionary = data.statuses()
	var y := 146.0
	for el in GameData.ELEMENTS:
		C.image(p, "assets/icons/elements/%s.png" % el, Rect2(800, y, 52, 52))
		var strong := ""
		for d in data.rules["weakness"].keys():
			if data.rules["weakness"][d] == el:
				strong = GameData.ELEMENT_KO[d]
		C.bold(C.lbl(p, GameData.ELEMENT_KO[el], 25, GameData.ELEMENT_COLOR[el].lightened(0.3), Vector2(862, y - 2), 90))
		C.lbl(p, "→ %s 속성 적에게 강함" % strong, 21, C.C_TEXT, Vector2(950, y), 300)
		var eff := ""
		for sn in sts.keys():
			if sts[sn].get("element", "") == el:
				eff = "%s: %s" % [sts[sn]["ko"], sts[sn]["desc"]]
		if el == "water":
			eff = "노출: 적 고정 방어를 깎음 (전투 동안 유지)"
		elif el == "light":
			eff = "회복 / 정화(빛 피해)"
		C.text(p, eff, 19, Rect2(862, y + 30, 600, 56), C.C_DIM)
		y += 94.0
	C.btn(p, "닫기", Rect2(600, 816, 300, 60), (open_pause if back else close_overlay), 24).name = "BtnClose"


# ================================================================ 빌드 자체 점검 (--selfcheck=폴더): 타이틀→딜러→지도→전투를 열고 화면을 저장한 뒤 종료
# 저장 파일은 건드리지 않는다 (임시 폴더 사용).

func _selfcheck(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	DirAccess.make_dir_recursive_absolute("user://selfcheck/")
	saves = SaveManager.new("user://selfcheck/")
	saves.clear_run()
	meta = SaveManager.default_meta()
	fixed_seed = 7
	var steps := [["title", show_title], ["dealer", show_dealer], ["map", start_run], ["battle", func(): enter_node(0)]]
	var lines: Array = []
	for st in steps:
		st[1].call()
		await get_tree().create_timer(1.6).timeout
		await RenderingServer.frame_post_draw
		var err := get_viewport().get_texture().get_image().save_png(dir.path_join("build_%s.png" % st[0]))
		lines.append("%s: screen=%s save=%s" % [st[0], screen_name, "ok" if err == OK else "fail"])
	battle.on_card_pressed(0)
	battle.on_card_pressed(1)
	battle.on_execute()
	await get_tree().create_timer(1.5).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dir.path_join("build_battle_exec.png"))
	lines.append("exec: busy=%s cards=%d relics=%d fonts=%s bgm=%s" % [str(battle.busy), data.cards.size(), data.relics.size(), str(C.font is FontFile), C.audio().current_bgm()])
	# 연출 리소스가 빌드에 실제로 들어 있는지 (v1.1 빌드에서 profile.json 이 빠져 화염구 그림이 안 나오던 문제의 재발 방지)
	while battle.busy:
		await get_tree().process_frame
	var fset: Dictionary = battle.fx._load_set("fireball")
	var nfr := 0
	for t in fset.get("frames", []):
		if t != null:
			nfr += 1
	lines.append("vfx: fireball frames=%d phases=%d presentation=%s actor_scale=%s power=%.2f/%.2f experiments=%s exp_recipes=%d" % [nfr, fset.get("profile", {}).get("phases", []).size(), str(not battle.presentation.is_empty()), str(battle.actor_scale), battle.fx.power_basic, battle.fx.power_fusion, str(data.exp), data.exp_def.get("recipes", []).size()])
	battle.run.state.hand = ["fireball", "fireball", "wall", "heal", "blade", "bolt"]
	battle.run.plan.clear()
	battle.refresh()
	battle.on_card_pressed(0)
	battle.on_execute()
	for k in 3:
		await get_tree().create_timer(0.27 + 0.2 * k).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(dir.path_join("build_fireball_%d.png" % k))
	var f := FileAccess.open(dir.path_join("build_selfcheck.txt"), FileAccess.WRITE)
	f.store_string("
".join(lines))
	f.close()
	saves.clear_run()
	get_tree().quit()
