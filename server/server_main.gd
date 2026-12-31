extends Node
## Dedicated server bootstrap：解析 CLI / --config，建立 GameServer 子節點。
## 由 main.gd（headless/dedicated_server build）或 server/server.tscn 建立。

const ServerConfig = preload("res://server/server_config.gd")
const GameServer = preload("res://server/game_server.gd")

var config: Dictionary = {}
var server = null


func _ready() -> void:
	var args: Array = OS.get_cmdline_args()
	var user_args: Array = OS.get_cmdline_user_args()
	config = ServerConfig.parse(args, user_args)
	if bool(config.get("help", false)):
		print(ServerConfig.USAGE)
		if is_inside_tree():
			get_tree().quit(0)
		return
	server = GameServer.new()
	server.name = "GameServer"
	add_child(server)
	var err: int = server.start(config)
	if err != OK:
		if is_inside_tree():
			get_tree().quit(1)
