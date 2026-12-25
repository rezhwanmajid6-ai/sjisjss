extends Node3D

const PORT = 7777
enum {HERO, SWORD, SPEAR, ARCHER, HORSE, CAMEL, WALL}
# hp, damage, range, speed
const STATS = [[300,30,3.0,8.0],[80,12,2.0,5.0],[90,11,3.0,4.5],[50,9,13.0,4.5],[130,16,2.6,9.0],[150,14,2.8,7.5],[400,0,0.0,0.0]]
const COST = {SWORD: [10,0], SPEAR: [15,0], ARCHER: [20,5], HORSE: [30,10], CAMEL: [30,15]}
const T = {
 "ku": {"solo":"دروستکردنی ژوور","join":"چوونە ژوور","ip":"IPـی ژوور بنووسە","coop":"پێکەوە","vs":"دژی یەکتر","lang":"زمان: کوردی","q":"کوالێتی","hit":"لێدان","follow":"دوام بکەون","hold":"بوەستن","charge":"هێرش","wall":"دیوار","view":"دیمەن","wood":"دار","stone":"بەرد","level":"لیڤڵ","wave":"شەپۆل","win":"سەرکەوتیت","lose":"دۆڕایت","u1":"شمشێر","u2":"ڕم","u3":"تیر","u4":"ئەسپ","u5":"وشتر","p0":"فارس","p1":"ڕۆم","p2":"خاچپەرست","p3":"مەغۆل"},
 "ar": {"solo":"إنشاء غرفة","join":"دخول غرفة","ip":"اكتب IP الغرفة","coop":"تعاون","vs":"تنافس","lang":"اللغة: العربية","q":"الجودة","hit":"ضرب","follow":"اتبعوني","hold":"اثبتوا","charge":"هجوم","wall":"سور","view":"المنظر","wood":"خشب","stone":"حجر","level":"المستوى","wave":"الموجة","win":"انتصرت","lose":"خسرت","u1":"سيف","u2":"رمح","u3":"رامي","u4":"فرس","u5":"جمل","p0":"الفرس","p1":"الروم","p2":"الصليبيون","p3":"المغول"},
 "en": {"solo":"Host game","join":"Join game","ip":"Enter host IP","coop":"Co-op","vs":"Versus","lang":"Language: English","q":"Quality","hit":"Attack","follow":"Follow","hold":"Hold","charge":"Charge","wall":"Wall","view":"View","wood":"Wood","stone":"Stone","level":"Level","wave":"Wave","win":"Victory","lose":"Defeat","u1":"Sword","u2":"Spear","u3":"Archer","u4":"Horse","u5":"Camel","p0":"Persians","p1":"Romans","p2":"Crusaders","p3":"Mongols"}}
const PEOPLE = [Color(0.45,0.1,0.55), Color(0.7,0.08,0.08), Color(0.85,0.85,0.9), Color(0.45,0.28,0.1)]

var lang = "ku"
var mode = "coop"
var people = 0
var high = true
var playing = false
var me = 0
var units = {}
var nodes = {}
var next_id = 3
var res = [[60,20],[60,20]]
var kills = [0,0]
var deaths = [0,0]
var wave = 0
var winner = -1
var inputs = [Vector2.ZERO, Vector2.ZERO]
var resources = []
var cam: Camera3D
var sun: DirectionalLight3D
var ui: CanvasLayer
var info: Label
var buttons = {}
var joy_id = -1
var joy_start = Vector2.ZERO
var joy = Vector2.ZERO
var top_view = false
var tick = 0.0
var cache = {}

func tr_(k):
	return T[lang][k]

func _ready():
	seed(7)
	var env = WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.45,0.68,0.92)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6,0.58,0.55)
	add_child(env)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50,35,0)
	sun.shadow_enabled = true
	add_child(sun)
	cam = Camera3D.new()
	cam.position = Vector3(0,12,35)
	cam.rotation_degrees.x = -20
	add_child(cam)
	box(self, Vector3(160,1,160), Vector3(0,-0.5,0), Color(0.82,0.68,0.44))
	box(self, Vector3(14,0.1,160), Vector3(-55,0.05,0), Color(0.12,0.4,0.6))
	for i in 24:
		var p = Vector3(randf_range(-42,42), 0, randf_range(-30,30))
		var tree = i % 2 == 0
		if tree:
			cyl(self, 0.25, 4.0, p + Vector3(0,2,0), Color(0.42,0.27,0.12))
			for a in 6:
				var leaf = box(self, Vector3(2.4,0.1,0.5), p + Vector3(0,4,0), Color(0.15,0.45,0.15))
				leaf.rotation = Vector3(0, a * TAU / 6, -0.3)
		else:
			box(self, Vector3(1.8,1.2,1.6), p + Vector3(0,0.6,0), Color(0.45,0.42,0.38)).rotation.y = randf() * 3
		resources.append([p, 0 if tree else 1])
	for i in 14:
		cyl(self, 0.0, randf_range(9,18), Vector3(-72 + i * 11, 5, -72), Color(0.65,0.5,0.32)).scale = Vector3(16,1,8)
	ui = CanvasLayer.new()
	add_child(ui)
	multiplayer.peer_connected.connect(_on_peer)
	multiplayer.connected_to_server.connect(_connected)
	multiplayer.connection_failed.connect(menu)
	multiplayer.server_disconnected.connect(func(): get_tree().reload_current_scene())
	menu()

func _connected():
	playing = true
	me = 1
	game_ui()

func mat(c):
	if not cache.has(c):
		var m = StandardMaterial3D.new()
		m.albedo_color = c
		cache[c] = m
	return cache[c]

func mesh_at(parent, mesh, pos, c):
	var n = MeshInstance3D.new()
	n.mesh = mesh
	n.material_override = mat(c)
	n.position = pos
	parent.add_child(n)
	return n

func box(parent, size, pos, c):
	var m = BoxMesh.new()
	m.size = size
	return mesh_at(parent, m, pos, c)

func cyl(parent, top, h, pos, c):
	var m = CylinderMesh.new()
	m.top_radius = top
	m.bottom_radius = max(top, 0.3)
	m.height = h
	m.radial_segments = 8
	m.rings = 1
	return mesh_at(parent, m, pos, c)

func button(text, rect, action):
	var b = Button.new()
	b.text = text
	b.position = rect.position
	b.size = rect.size
	b.add_theme_font_size_override("font_size", 26)
	ui.add_child(b)
	if action != null:
		b.pressed.connect(action)
	return b

func clear_ui():
	for c in ui.get_children():
		c.queue_free()
	buttons = {}

func menu():
	multiplayer.multiplayer_peer = null
	clear_ui()
	var ip = LineEdit.new()
	button(tr_("lang"), Rect2(440,300,400,70), func(): lang = {"ku":"ar","ar":"en","en":"ku"}[lang]; menu())
	button(tr_(mode), Rect2(440,385,400,70), func(): mode = "vs" if mode == "coop" else "coop"; menu())
	button(tr_("p%d" % people), Rect2(440,470,400,70), func(): people = (people + 1) % 4; menu())
	button(tr_("q") + (": ★★★" if high else ": ★"), Rect2(440,555,400,70), func(): set_quality(not high); menu())
	button(tr_("solo"), Rect2(440,200,400,80), host)
	ip.placeholder_text = tr_("ip")
	ip.position = Vector2(440,30)
	ip.size = Vector2(400,70)
	ui.add_child(ip)
	button(tr_("join"), Rect2(440,110,400,80), func(): join(ip.text))

func set_quality(v):
	high = v
	sun.shadow_enabled = v
	get_viewport().msaa_3d = Viewport.MSAA_2X if v else Viewport.MSAA_DISABLED
	get_viewport().scaling_3d_scale = 1.0 if v else 0.7

func host():
	var peer = ENetMultiplayerPeer.new()
	if peer.create_server(PORT, 1) != OK:
		return
	multiplayer.multiplayer_peer = peer
	playing = true
	for p in 2:
		if p == 1 and mode == "vs":
			res[p] = [60,20]
		var team = 1 if (p == 1 and mode == "vs") else 0
		units[p + 1] = make(HERO, team, p, Vector3(p * 6 - 3, 0, 25 if team == 0 else -25))
		for i in 8:
			spawn(SWORD if i < 4 else (SPEAR if i < 6 else ARCHER), team, p, units[p+1].p + Vector3(i % 4 * 2 - 3, 0, 2 + i / 4 * 2))
	game_ui()

func join(address):
	var peer = ENetMultiplayerPeer.new()
	if peer.create_client(address.strip_edges(), PORT) == OK:
		multiplayer.multiplayer_peer = peer

func _on_peer(id):
	if multiplayer.is_server():
		setup.rpc_id(id, mode, people)

@rpc("authority", "reliable")
func setup(m, pe):
	mode = m
	people = pe

func make(type, team, owner_id, pos):
	var hp = STATS[type][0] * (1.0 + 0.1 * (kills[team] / 10))
	return {"type": type, "team": team, "owner": owner_id, "p": pos, "yaw": 0.0, "hp": hp, "cd": 0.0, "cmd": 0}

func spawn(type, team, owner_id, pos):
	units[next_id] = make(type, team, owner_id, pos)
	next_id += 1

func game_ui():
	clear_ui()
	info = Label.new()
	info.position = Vector2(20,10)
	info.add_theme_font_size_override("font_size", 28)
	ui.add_child(info)
	var w = get_viewport().get_visible_rect().size.x
	var list = [["hit",w-200,560], ["charge",w-390,610], ["hold",w-580,610], ["follow",w-770,610], ["wall",w-200,440], ["view",w-200,20]]
	for i in 5:
		list.append(["u%d" % (i+1), w-190, 100 + i * 66])
	for l in list:
		var h = 130 if l[0] == "hit" else 62
		var b = button(tr_(l[0]), Rect2(l[1], l[2], 180, h), null)
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		buttons[l[0]] = b

func _input(e):
	if not playing:
		return
	if e is InputEventScreenTouch:
		if e.pressed:
			for k in buttons:
				if buttons[k].get_global_rect().has_point(e.position):
					press(k)
					return
			if e.position.x < get_viewport().get_visible_rect().size.x / 2:
				joy_id = e.index
				joy_start = e.position
		elif e.index == joy_id:
			joy_id = -1
			joy = Vector2.ZERO
	elif e is InputEventScreenDrag and e.index == joy_id:
		joy = ((e.position - joy_start) / 100.0).limit_length(1.0)

func press(k):
	if k == "view":
		top_view = not top_view
	elif multiplayer.is_server():
		act(0, k)
	else:
		request.rpc_id(1, k)

@rpc("any_peer", "reliable")
func request(k):
	if multiplayer.is_server():
		act(1, k)

func act(p, k):
	var h = units.get(p + 1)
	if h == null or h.hp <= 0:
		return
	var front = h.p + Vector3(sin(h.yaw), 0, cos(h.yaw)) * 3.0
	if k == "hit":
		if h.cd > 0:
			return
		h.cd = 0.5
		for id in units.keys():
			var u = units[id]
			if u.team != h.team and u.p.distance_to(front) < 3.0:
				damage(u, 30, h.team)
		for r in resources:
			if r[0].distance_to(h.p) < 4.0:
				res[p][r[1]] += 3
	elif k in ["follow", "hold", "charge"]:
		for u in units.values():
			if u.owner == p:
				u.cmd = ["follow", "hold", "charge"].find(k)
	elif k == "wall":
		if res[p][1] >= 10:
			res[p][1] -= 10
			spawn(WALL, h.team, -1, front)
			units[next_id - 1].yaw = h.yaw
	elif k.begins_with("u"):
		var type = int(k.substr(1))
		if units.size() < 90 and res[p][0] >= COST[type][0] and res[p][1] >= COST[type][1]:
			res[p][0] -= COST[type][0]
			res[p][1] -= COST[type][1]
			spawn(type, h.team, p, h.p - (front - h.p))

func damage(u, amount, by_team):
	if u.hp <= 0:
		return
	u.hp -= amount * (1.0 + 0.1 * (kills[by_team] / 10))
	if u.hp <= 0:
		u.cd = 0.0
		kills[by_team] += 1

func _physics_process(dt):
	if not playing:
		return
	var side = -1.0 if units.has(me + 1) and units[me + 1].team == 1 else 1.0
	var move = joy * side
	if multiplayer.is_server():
		inputs[0] = move
		simulate(dt)
		tick += dt
		if tick > 0.08 and multiplayer.get_peers().size() > 0:
			tick = 0.0
			var data = PackedFloat32Array()
			for id in units:
				var u = units[id]
				data.append_array([id, u.type, u.team, u.p.x, u.p.z, u.yaw, u.hp])
			snapshot.rpc(data, res, kills, wave, winner)
	else:
		send_input.rpc_id(1, move)

@rpc("any_peer", "unreliable_ordered")
func send_input(v):
	if multiplayer.is_server():
		inputs[1] = v.limit_length(1.0)

@rpc("authority", "unreliable_ordered")
func snapshot(data, r, k, w, win):
	res = r
	kills = k
	wave = w
	winner = win
	units = {}
	for i in range(0, data.size(), 7):
		units[int(data[i])] = {"type": int(data[i+1]), "team": int(data[i+2]), "p": Vector3(data[i+3], 0, data[i+4]), "yaw": data[i+5], "hp": data[i+6]}

func simulate(dt):
	if winner >= 0:
		return
	if mode == "coop" and not units.values().any(func(u): return u.team == 1):
		wave += 1
		for i in min(6 + wave * 4, 40):
			spawn([SWORD,SPEAR,ARCHER,HORSE][i % min(wave + 1, 4)], 1, -1, Vector3(i % 10 * 2.5 - 12, 0, -35 - i / 10 * 3))
	for id in units.keys():
		var u = units[id]
		if u.hp <= 0:
			if u.type == HERO:
				u.cd -= dt
				if u.cd < -5.0:
					u.hp = STATS[HERO][0]
					u.p = Vector3(0, 0, 30 if u.team == 0 else -30)
					deaths[u.team] += 1
					if mode == "vs" and deaths[u.team] >= 3:
						winner = 1 - u.team
			else:
				units.erase(id)
			continue
		u.cd -= dt
		if u.type == WALL:
			continue
		var s = STATS[u.type]
		if u.type == HERO:
			var v = Vector3(inputs[u.owner].x, 0, inputs[u.owner].y)
			if v.length() > 0.1:
				u.yaw = atan2(v.x, v.z)
				u.p += v * s[3] * dt
		else:
			var target = null
			var best = 1000.0 if (u.owner < 0 or u.cmd == 2) else (s[2] + 1.0 if u.cmd == 1 else 14.0)
			for o in units.values():
				if o.team != u.team and o.hp > 0:
					var d = u.p.distance_to(o.p)
					if d < best:
						best = d
						target = o
			var goal = u.p
			if target != null:
				u.yaw = atan2(target.p.x - u.p.x, target.p.z - u.p.z)
				if best > s[2]:
					goal = target.p
				elif u.cd <= 0:
					u.cd = 1.0
					damage(target, s[1], u.team)
			elif u.owner >= 0 and u.cmd == 0:
				var lead = units[u.owner + 1]
				var spot = lead.p + Vector3(id % 6 * 1.6 - 4, 0, 3 + id % 4 * 1.6)
				if u.p.distance_to(spot) > 0.5:
					goal = spot
					u.yaw = atan2(spot.x - u.p.x, spot.z - u.p.z)
			u.p = u.p.move_toward(goal, s[3] * dt)
		for o in units.values():
			if o != u and o.hp > 0:
				var away = u.p - o.p
				var gap = 1.8 if o.type == WALL else 0.9
				if away.length() < gap and away.length() > 0.01:
					u.p = o.p + away.normalized() * gap
		u.p.x = clamp(u.p.x, -46.0, 46.0)
		u.p.z = clamp(u.p.z, -46.0, 46.0)

func model(u):
	var n = Node3D.new()
	add_child(n)
	var c = Color(0.05,0.45,0.2) if u.team == 0 else PEOPLE[people]
	if u.type == WALL:
		box(n, Vector3(4,2.5,1), Vector3(0,1.25,0), Color(0.6,0.5,0.35))
		return n
	var y = 0.0
	if u.type == HORSE or u.type == CAMEL or u.type == HERO:
		var coat = Color(0.75,0.6,0.35) if u.type == CAMEL else Color(0.3,0.18,0.1)
		y = 1.1 if u.type != CAMEL else 1.6
		box(n, Vector3(0.7,0.7,1.8), Vector3(0,y,0), coat)
		box(n, Vector3(0.35,1.0,0.4), Vector3(0,y+0.6,1.0), coat)
		for x in [-0.25,0.25]:
			for z in [-0.7,0.7]:
				box(n, Vector3(0.18,y,0.18), Vector3(x,y/2,z), coat)
		if u.type == CAMEL:
			box(n, Vector3(0.6,0.5,0.6), Vector3(0,y+0.5,-0.4), coat)
		y += 0.1
	cyl(n, 0.28, 1.0, Vector3(0,y+0.8,0), c)
	cyl(n, 0.2, 0.35, Vector3(0,y+1.5,0), Color(0.8,0.6,0.45))
	cyl(n, 0.0, 0.45, Vector3(0,y+1.85,0), Color(1,0.8,0.2) if u.type == HERO else Color(0.65,0.68,0.72))
	box(n, Vector3(0.1,0.7,0.6), Vector3(0.38,y+0.9,0.1), c.lightened(0.35))
	if u.type == SPEAR or u.type == CAMEL:
		box(n, Vector3(0.07,0.07,2.8), Vector3(-0.4,y+1.0,0.8), Color(0.4,0.25,0.1))
	elif u.type == ARCHER:
		box(n, Vector3(0.08,1.3,0.08), Vector3(-0.4,y+1.0,0.3), Color(0.4,0.25,0.1))
	else:
		box(n, Vector3(0.08,0.08,1.1), Vector3(-0.4,y+0.9,0.6), Color(0.9,0.92,0.95))
	if u.type == HERO:
		box(n, Vector3(0.08,3,0.08), Vector3(0,y+2,-0.4), Color(0.3,0.2,0.1))
		box(n, Vector3(0.06,0.8,1.2), Vector3(0,y+3.1,-1.0), c)
		var grey = Color(0.45,0.42,0.4)
		box(n, Vector3(0.5,0.5,1.1), Vector3(1.8,0.8,-1.5), grey)
		box(n, Vector3(0.25,0.6,0.3), Vector3(1.8,1.2,-0.9), grey)
		for z in [-1.9,-1.1]:
			box(n, Vector3(0.4,0.6,0.12), Vector3(1.8,0.3,z), grey)
		box(n, Vector3(0.8,0.4,0.6), Vector3(1.8,1.25,-1.6), Color(0.42,0.27,0.12))
	return n

func _process(dt):
	for id in nodes.keys():
		if not units.has(id):
			nodes[id].queue_free()
			nodes.erase(id)
	for id in units:
		var u = units[id]
		if not nodes.has(id):
			nodes[id] = model(u)
			nodes[id].position = u.p
		var n = nodes[id]
		n.visible = u.hp > 0
		n.position = n.position.lerp(u.p, min(1.0, dt * 15))
		n.rotation.y = lerp_angle(n.rotation.y, u.yaw, min(1.0, dt * 12))
	if not playing or not nodes.has(me + 1) or not is_instance_valid(info):
		return
	var at = nodes[me + 1].position
	var team = units[me + 1].team
	var side = -1.0 if team == 1 else 1.0
	var goal = at + (Vector3(0,35,18 * side) if top_view else Vector3(0,7,11 * side))
	cam.position = cam.position.lerp(goal, min(1.0, dt * 6))
	cam.look_at(at + Vector3(0,1.5,-3 * side))
	var text = "❤ %d   %s: %d   %s: %d   %s: %d" % [max(0, units[me+1].hp), tr_("wood"), res[me][0], tr_("stone"), res[me][1], tr_("level"), 1 + kills[team] / 10]
	if mode == "coop":
		text += "   %s: %d" % [tr_("wave"), wave]
	if winner >= 0:
		text += "\n" + tr_("win" if winner == team else "lose")
	if multiplayer.is_server():
		for a in IP.get_local_addresses():
			if a.begins_with("192.") or a.begins_with("10.") or a.begins_with("172."):
				text += "\nIP: " + a
	info.text = text
