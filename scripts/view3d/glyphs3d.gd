class_name Glyphs3D
extends RefCounted
## The game's own letters: every character is a handful of strokes on a field of 16 x 16, drawn by hand for this game. Signs
## are cut from them in 3D, and tools/gen_posters.py reads the same table for what is painted on posters and walls.
## A stroke is a row of points, two hex digits each: x from the left, y from the top.

const G := {
	"文": "8083 04f4 c4a98c1f 457abefe", "化": "603508 353f e489 818d9eeefb", "宫": "8082 1512e2e5 56b6b95956 897b 4bcbcf4f4b",
	"消": "1032 0527 0e39 a0a5 6284 e2c4 6f66e6eece 69e9 6cec", "队": "010f 0151356c3b b0b68b5f b7dbff", "食": "8006 80f6 8486 4f47c7cb4b 49c9 4f7d db9d 8bfe",
	"堂": "8084 3254 d2b4 1715e5e7 47c7ca4a47 8a8f 3cdc 0fff", "冷": "0225 0d28 a057 a0f6 96a7 69d9bb9d 9cbf", "一": "08f8", "二": "24d4 0dfd", "三": "23d3 38c8 0dfd", "五": "12e2 725d 27c7bd 0dfd", "六": "7183 05f5 581e a8ee",
	"人": "80855a1f 86bafe", "入": "5081bafe 845b1f", "大": "05f5 80855a1f 86bafe", "天": "12e2 07f7 82875c1f 88bcfe",
	"小": "808e5d 441b b4eb", "上": "818e 88d8 0efe", "下": "02f2 828f 96c9", "中": "13e3ea1a13 808f", "日": "31d1df3f31 38d8",
	"白": "8063 23d3df2f23 29d9", "月": "41c1ceae 414a1f 45c5 49c9", "用": "21d1dfbe 212a0f 26d6 2bdb 818e",
	"水": "808f5d 15651d e396 86fd", "血": "8064 24d4dd 242d 646d a4ad 0dfd", "木": "04f4 808f 851d 85fd",
	"林": "0474 404f 440c 456a 84f4 b0bf b47d b5fd", "灯": "1428 7357 40470f 497e 82f2 c2ceac", "光": "8087 2145 d1b5 07f7 575a1f a7aefefb",
	"元": "22d2 07f7 575b1f a7aefefb", "公": "5118 a1f8 863ecd a9ef", "会": "8008 80f8 47b7 1aea 7a3ede bcef", "今": "8008 80f8 6797 3bcb7f",
	"全": "8007 80f7 38c8 3bcb 888f 1fef", "金": "8006 80f6 47b7 1aea 878f 3c4e ccbe 0fff", "价": "4007 454f b067 b1f7 989b7f d8df",
	"停": "4007 454f a0a2 62f2 84d4d68684 6a68f8fa 8bdb bbbf9e", "住": "4007 454f a0b2 73f3 88e8 b3be 6efe", "们": "3006 353f 6183 656f a2f2fede",
	"修": "3006 343f 646c 9076 83e3 d379 85f9 c98b db8d fd7f", "减": "0225 0d28 43f3 434a2f 6696 68989c6c68 b0b5cbfffc e69e d1e2",
	"到": "0191 411686 6387 1a7a 474e 0e9d b3ba e0efce", "别": "1171751511 08888e6d 454a0f b3ba e0efce", "加": "04646e4d 30380f 93f3fd9d93",
	"动": "1272 0686 461d7c 6a8e 94f4fedd c0c78f", "劳": "12e2 5054 a0a4 1816e6e8 3acacf9e 777b2f", "卖": "21d1 8084 14e4d6 4667 3859 0bfb 959b1f acef",
	"卫": "12d2d8b7 727e 0efe", "厂": "22e2 222a0f", "发": "4125e5 80680f 68c83f 69ef b1d3", "变": "8082 02f2 6267 9297 3417 c4e7 39c91f 4aef",
	"台": "7025d4 a2e6 38c8cf3f38", "号": "31c1c53531 08f8 584bcbcf9e", "听": "03535b0b03 e082895f 86f6 c6cf",
	"周": "21e1efbe 212a0f 54b4 8287 47c7 5aaaad5d5a", "哨": "03535b0b03 b0b5 7184 f1d4 757f 75f5ffde 79f9 7cfc",
	"园": "11e1ef1f11 44b4 37c7 67693d 979cccca", "团": "11e1ef1f11 35c5 939d6c 863b", "场": "0555 313c 0d6b 72d278f8efbe b86d d88f",
	"地": "0555 313c 0d6b 66e4e9ca b0bb 828efefb", "在": "03f3 7018 464f 78e8 b5be 6efe", "塔": "0555 313c 0d6b 62f2 9094 d0d4 b469 b4f9 99d9 8bebef8f8b",
	"好": "0575 30196e 654b0f 92f2c6cfae 88f8", "学": "2144 7084 d0b4 1715e5e7 48b88a8f6e 1cec", "守": "8082 1512e2e5 08f8 b5bf8e 4a6d",
	"安": "8082 1512e2e5 09f9 754bef b99c2f", "家": "8082 1512e2e5 36c6 8619 78ab9f7e 8a1d 9c2f d8ba b9ff",
	"宵": "8082 1512e2e5 8488 4557 c5b7 38c8cfae 383f 3aca 3ccc", "察": "8082 1412e2e4 5419 45752a 3768 95d58a 96fa 5aaa 2cdc 8c8f 4e2f cdef",
	"局": "21d1d525 212a0f 48e8efbe 5babae5e5b", "屋": "21d1d424 21290f 46e6 8659c9 b7da 5cdc 9a9f 3fff", "工": "12e2 828e 0efe",
	"店": "8092 22f2 222a0f 8388 85d5 58d8de5e58", "库": "8092 22f2 222a0f 45d5 8358e8 3bfb a6af",
	"影": "1070741410 1272 0686 18787b1b18 4b4f3e 2c0e 6c8e e1a4 e5a9 fa9f", "快": "303f 0418 4366 73e3e8 68f8 b0b86f b9ff",
	"怪": "303f 0418 4366 71e178 82f8 8beb b8bf 6fff", "意": "8081 21d1 5254 a2a4 04f4 46b6ba4a46 48b8 2c0f 4c5fafbd 7b8d dbfe",
	"戏": "02620d 147c 75f4 a0b8fffc e77f d1f3", "戴": "1181 4043 04f4 26767a2a26 2878 565a 1c8c 3a3e 6a6e 0e9e a0b9effc e69f c1e3",
	"房": "8092 23e3e626 232a0f 8697 48f8 887c4f 8bdbcf9e", "所": "60121a0f 15656919 e092997f 96f6 d6df", "招": "303f1e 0464 0a67 71e1d6b5 a177 89e9ef8f89",
	"撤": "303f1e 0454 0a57 7072 52a2 7255a5 57979f8e 575f 5a9a 5c9c c0a6 b3f3 e3af b6ff", "拆": "303f1e 0464 0a67 f082895f 86f6 c6cf dafc",
	"收": "121b58 505f a077 94f4 e47f 96ff", "新": "4042 0282 2335 6355 0686 0989 464f3e 3a0e 5a8d e0a2a98f a6f6 d6df", "旧": "202f 62e2ee6e62 68e8",
	"明": "02525c0c02 0757 81e1efce 818a6f 85e5 89e9", "晚": "02525c0c02 0757 a074 92d2b5 75f5f97975 b5aa6f c9cefefb", "书": "13d3d7 07e7ebca 707f b0e2",
	"有": "03f3 701a 56d6dfbe 565f 59d9 5cdc", "来": "22d2 08f8 808f 4457 c4a7 891e 89fe", "杂": "23b3b7f7f5 605318 1aea 878f6e 4c1e bcee",
	"校": "0464 303f 340b 3669 b0b2 73f3 9477 d4f7 d86f 98ff", "查": "03f3 8076 8317 84e7 47b7bc4c47 4aba 0fff",
	"桦": "0464 303f 340b 3669 a074 8388 b0b6f6f4 e1b4 6bfb b8bf", "楼": "0464 303f 340b 3669 b0b7 73f3 8192 e1d2 b487 b4f7 7afa a79cef da7f",
	"检": "0464 303f 340b 3669 b075 b0f5 96d6 899c b8bb e8dc 7efe", "止": "808e 87d7 363e 0efe", "毛": "c032 26d5 1ae9 717efefb",
	"民": "21d1d626 212e7c 29e9 869befec", "汽": "1032 0527 0e39 7045 73f3 76e6 59c9cdeffd", "油": "1032 0527 0e39 64f4fe6e64 a0ae 69f9",
	"注": "1032 0527 0e39 90b2 53f3 68e8 a3ae 5efe", "洞": "1032 0527 0e39 51f1ffde 515f 75d5 78d8dc7c78", "没": "1032 0527 0e39 717457 71d1d5f5 69e95f 8aff",
	"酒": "1032 0527 0e39 51f1 54f4ff5f54 818859 c1c8f8 5cfc", "煤": "1428 6457 40470f 497e 82f2 a0a6d6d0 a4d4 79f9 c6cf b97e c9fe",
	"献": "0282 4044 05858f7e 050f 2868 2b6b 474e 95f5 c0c68f c7ff e1f3", "球": "0252 0757 323d 0d6c 64f4 b0bf9e 7698 a96d e6c8 b8fd e0f2",
	"理": "0252 0757 323d 0d6c 81e1e78781 84e4 b1be 8aea 7efe", "生": "4016 34e4 39d9 808e 0efe", "电": "23d3db2b23 27d7 808efefb",
	"皮": "23e3d6 8087 23290f 37c73f 58ef", "知": "3014 2373 0787 43470e 498d a3f3fdada3", "研": "0161 3109 27575d2d27 81f1 78f8 a1a97f d1df",
	"禁": "0272 3037 3206 4366 82f2 b0b7 b286 c3f6 38c8 0bfb 8b8f6f 4c1f bcef", "离": "8082 02f2 5396 a356 2328d8d3 1f1aeaefce 785d9d abbe",
	"租": "6012 0575 414f 460c 4779 92e2ee 929e 96e6 9aea 7efe", "究": "8082 1512e2e5 5437 a4d6 29b9befefc 676a1f", "空": "8082 1512e2e5 5437 a4d7 39c9 898f 1fef",
	"站": "3043 0373 152b 655a 0d7c b0b8 b4f4 88e8ee8e88", "约": "401554 530968 0e6c a076 83f3efbe 97ba", "结": "401554 530968 0e6c 73f3 b0b7 87e7 8aeaef8f8a",
	"继": "401554 530968 0e6c 828efe c1cc a6f6 a2b4 e2d4 c7ab c7fa", "缉": "401554 530968 0e6c 90e0e49490 76f6 969d d6df 99d9 9bdb 7efd",
	"缝": "301443 430857 0e5c 6172 56767b 5e7d9fff b084 a2e296 a3f6 a7e7 a9e9 9bfb c6cd", "荣": "12e2 5054 a0a4 1816e6e8 2bdb 888f 7b2f 9bef",
	"营": "12e2 5053 a0a3 1614e4e6 56b6b95956 3bcbcf3f3b", "节": "03f3 5055 a0a5 17d7ddbc 777f", "街": "3003 3408 262f 5393 7177 5797 5a9a 787e 4eae b2f2 b6f6 d6dfbe",
	"表": "22d2 35c5 08f8 8088 780d 5b5f8d 78ff d9ab", "裁": "1282 4045 05f5 0888 480c 3a3f6d 498e 897b a0b9effc e79e c1e3",
	"警": "0181 3032 6062 2305 148477 2656582826 b094 a2f2 e287 a3f7 09f9 3bcb 4dbdbf4f4d", "请": "1032 05353d5b 71f1 83e3 66f6 b0b6 88e8efce 888f 8aea 8cec",
	"诊": "1032 05353d5b b066 b0f6 b588 c87c ea6f", "货": "4004 3338 d165 8086e6f4 3d39c9cd 8a7d1f 9dff", "购": "11616b 111b 434a0f 5b7f a085 94f4efbe b69bdb c8dc",
	"赛": "8081 1412e2e4 35c5 37c7 5359 a3a9 09f9 4e4bbbbe 8c7e2f 9eef", "走": "22d2 808d 05f5 89d9 483b0f 3b6efe",
	"路": "1161651511 454d 4979 181e 0e7c a075 92e269 94f9 9aeaef9f9a", "车": "12e2 6028d8 0bfb 858f", "辐": "0262 300767 454f 0c6b 71f1 93e3e69693 88f8ff8f88 8bfb b8bf",
	"射": "4032 12727f5e 121a 1575 1878 0b8a 6a0f 95f5 d0dfbe a8bb", "迎": "1133 06363c 0e3c6fff 81525b89 a2f2fada a2ad", "运": "1133 06363c 0e3c6fff 71e1 55f5 956bdb c8fc",
	"进": "1133 06363c 0e3c6fff 64f4 58f8 80886d c0cd", "通": "1133 06363c 0e3c6fff 61e1b3 64e4edcc 646d 67e7 6aea a4ad",
	"部": "4042 0282 2336 7366 0797 29797e2e29 b1bf b1f1c6faca", "铺": "3005 2363 1656 0969 363f6c 73f3 85f5ffde 858f 88f8 8bfb b0bf d0f2",
	"锯": "3005 2363 1656 0969 363f6c 81f1f484 81896f 97f7 c5ca aafaffafaa", "镇": "3005 2363 1656 0969 363f6c 72f2 b0b4 84e4ec 848c 86e6 88e8 8aea 7cfc 9d7f ddff",
	"防": "111f 1151365a2b a0b2 64f4 94985f 98e8dfbe", "险": "111f 1151365a2b b066 b0f6 97d7 799b b8bb e9db 6efe",
	"面": "01f1 8164 14e4ef1f14 545f a4af 57a7 5bab", "鞋": "0282 20246460 16767a1a16 444f 0c8c a3f3 c0c7 97f7 9bfb c8cf 9fff",
	"音": "8082 22d2 5365 b3a5 06f6 38c8cf3f38 3bcb", "乐": "d03227e7 848f6e 4a1e bafe", "马": "22c2b7 4337e7dfae 0bab",
	"具": "30c0cb 303b 34c4 37c7 0bfb 5c2f acdf", "包": "5006 43e3eaba 36969a3a 363efefb", "内": "141f 14e4efce 80873c 88cc", "出": "808f 2328d8d3 1a1fefea",
	"危": "6015 52b295 35f5 35390f 68c8ccac 686efefc", "南": "02f2 8085 15e5efce 151f 5769 a799 4aba 4dbd 898f", "北": "505f 0454 0e5b 909efefb f397",
	"东": "12e2 6037d7 848f6e 491d b9ed", "为": "3052 14e4dfae 80771f 88ab", "了": "22d2868f5e", "我": "6012 05f5 414f2e 0b78 90a9effc e77e c1e3",
	"欢": "02620d 147c a076 93f3d6 b5b96f b9ff", "仓": "8007 80f7 47b7bb9a 474eeeec", "农": "1513e3d5 80660c 575f9d 76abff d6b9",
	"产": "8082 12e2 4355 b3a5 26e6 262b0f", "区": "12e2 121eee b44b 54bb", "高": "8082 02f2 54b4b65654 1f18e8efce 5bbbbe5e5b", "压": "21f1 212a0f 57d7 939e 3efe bacc",
	"舞": "3013 22e2 06f6 4246 7276 a2a6 d2d6 471b 38781f 3a5c 98f8 989bfb d7df", "寻": "30c0c636 33c3 09f9 b6bf8e 4b6d",
	"门": "4052 232f 72d2debd", "饭": "3005 236355 363e6b f182 82886f 86e6cb7f 98ff", "报": "303f1e 0464 0a67 717f 71e1e6c6 79d9bc8f 99ff",
	"点": "8085 82e2 35d5da3a35 2c0f 5c6f 9caf dcff", "方": "7082 03f3 63591f 67d7ce9d", "去": "23d3 8087 07f7 773ecd aaef", "灰": "02f2 50470f 674a d6b9 958a4f 9aff",
	"松": "0464 303f 340b 3669 9168 c1f8 a77edd caff", "看": "d021 24d4 07f7 71570d 59d9df5f59 5bdb 5ddd", "声": "12e2 8085 35c5 28d8db2b 888b 282b0f",
	"0": "20020d2f6f8d826020", "1": "13404f 1f7f", "2": "03206083850f8f", "3": "02206082856737 67898d6f2f0d", "4": "600a9a 656f", "5": "80100656787d5f1f0d",
	"6": "725020030d2f6f8d89672709", "7": "00803f", "8": "206082856727050220 27090d2f6f8d8967", "9": "86682806022060828c5f1f",
	"先": "3015 23d3 8088 08f8 585b1f a8aefefb", "的": "3023 13636e1e13 1868 a085 93f3eebd a7cb", "买": "21d1d3 3547 6487 09f9 958b1f 9cff", "饮": "3005 236355 363e6b a074 83f3d6 b5b96f b9ff",
}
static var _cache := {}


## The strokes of a character as rows of points: x 0..1 from the left, y 0..1 from below. Digits are half as wide.
static func strokes(ch: String) -> Array:
	if _cache.has(ch):
		return _cache[ch]
	var out: Array = []
	if G.has(ch):
		for s: String in (G[ch] as String).split(" "):
			var row: Array = []
			for k in s.length() / 2:
				row.append(Vector2(s.substr(k * 2, 1).hex_to_int() / 15.0, 1.0 - s.substr(k * 2 + 1, 1).hex_to_int() / 15.0))
			out.append(row)
	_cache[ch] = out
	return out


static func width(txt: String) -> float:
	var w := 0.0
	for c in txt:
		w += 0.78 if c.is_valid_int() else (0.5 if c == " " else 1.18)
	return w - 0.18


## How bold a character may be drawn so that its strokes do not run together (part of its height).
static func weight(ch: String) -> float:
	var n := 0.0
	for s: Array in strokes(ch):
		n += 0.6 + 0.4 * (s.size() - 1)
	return clampf(0.172 - 0.0062 * n, 0.084, 0.135)


## One raised letter, standing on the plane z = p.z and looking to +Z. p: lower left corner, h: height, d: thickness.
static func letter(b: MB, ch: String, p: Vector3, h: float, d: float, col: Color, bold := 1.0, round_ := false) -> void:
	var w := weight(ch) * h * bold
	for s: Array in strokes(ch):
		for k in s.size() - 1:
			var a := Vector3(p.x + s[k].x * h, p.y + s[k].y * h, p.z)
			var e := Vector3(p.x + s[k + 1].x * h, p.y + s[k + 1].y * h, p.z)
			var u := (e - a).normalized()
			if round_:
				b.tube(a + Vector3(0, 0, d * 0.5), e + Vector3(0, 0, d * 0.5), w * 0.5, w * 0.5, col, 6)
				continue
			var q := u * w * 0.42
			var n := Vector3(-u.y, u.x, 0) * w * (0.5 if absf(u.x) < absf(u.y) else 0.42)      # level strokes are thinner
			var z := Vector3(0, 0, d + k * 0.001)
			a -= q
			e += q
			b.hexa([a - n, e - n, e - n + z, a - n + z, a + n, e + n, e + n + z, a + n + z], col, 0.0)


## A row of letters centred on x = p.x. skip: places that are empty.
static func write(b: MB, txt: String, p: Vector3, h: float, d: float, col: Color, bold := 1.0, skip: Array = []) -> void:
	var x := p.x - width(txt) * h * 0.5
	for i in txt.length():
		if not i in skip and txt[i] != " ":
			letter(b, txt[i], Vector3(x, p.y, p.z), h, d, col, bold)
		x += (0.78 if txt[i].is_valid_int() else (0.5 if txt[i] == " " else 1.18)) * h


## The same from above to below; p: middle of the upper edge.
static func column(b: MB, txt: String, p: Vector3, h: float, d: float, col: Color, bold := 1.0, skip: Array = []) -> void:
	for i in txt.length():
		if not i in skip:
			letter(b, txt[i], Vector3(p.x - h * 0.5, p.y - h - i * h * 1.14, p.z), h, d, col, bold)
