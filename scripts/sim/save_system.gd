extends RefCounted
## 저장 / 불러오기 3슬롯 (alpha.4) — user://saves/slot_1.json ~ slot_3.json
##
## 한 파일에 JSON으로 앱 상태 전체(원소 격자·매질·강체·기계)를 담는다.
## 큰 배열은 각 모듈에서 base64로 묶어 넘기므로 여기서는 파일 입출력과 슬롯 정보만 다룬다.

const SLOT_COUNT := 3
const SAVE_VERSION := 1
const SAVE_DIR := "user://saves"


static func slot_path(slot: int) -> String:
	return "%s/slot_%d.json" % [SAVE_DIR, clampi(slot, 1, SLOT_COUNT)]


static func ensure_dir() -> bool:
	var abs_dir := ProjectSettings.globalize_path(SAVE_DIR)
	if DirAccess.dir_exists_absolute(abs_dir):
		return true
	return DirAccess.make_dir_recursive_absolute(abs_dir) == OK


static func save_slot(slot: int, data: Dictionary) -> Dictionary:
	if slot < 1 or slot > SLOT_COUNT:
		return {"ok": false, "message": "슬롯 번호는 1~3이어야 합니다."}
	if not ensure_dir():
		return {"ok": false, "message": "저장 폴더(user://saves)를 만들지 못했습니다."}
	var path := slot_path(slot)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return {"ok": false, "message": "슬롯 %d 파일을 열지 못했습니다 (오류 %d)." % [slot, FileAccess.get_open_error()]}
	var text := JSON.stringify(data)
	f.store_string(text)
	f.close()
	return {"ok": true, "message": "슬롯 %d에 저장했습니다 (%d 글자)." % [slot, text.length()], "bytes": text.length(), "path": path}


static func load_slot(slot: int) -> Dictionary:
	if slot < 1 or slot > SLOT_COUNT:
		return {"ok": false, "message": "슬롯 번호는 1~3이어야 합니다."}
	var path := slot_path(slot)
	if not FileAccess.file_exists(path):
		return {"ok": false, "message": "슬롯 %d에는 저장한 내용이 없습니다." % slot}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {"ok": false, "message": "슬롯 %d 파일을 읽지 못했습니다." % slot}
	var text := f.get_as_text()
	f.close()
	var json := JSON.new()
	var err := json.parse(text)
	if err != OK or typeof(json.data) != TYPE_DICTIONARY:
		return {"ok": false, "message": "슬롯 %d 파일이 손상되어 읽을 수 없습니다." % slot}
	var parsed: Dictionary = json.data
	if not parsed.has("grid") or not parsed.has("rigid") or not parsed.has("machines"):
		return {"ok": false, "message": "슬롯 %d 파일에 필요한 항목이 없습니다." % slot}
	return {"ok": true, "data": parsed, "message": "슬롯 %d를 불러왔습니다." % slot, "path": path}


static func slot_info(slot: int) -> Dictionary:
	var path := slot_path(slot)
	if not FileAccess.file_exists(path):
		return {"exists": false, "saved_at": "", "summary": "", "bytes": 0}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {"exists": true, "saved_at": "", "summary": "읽기 실패", "bytes": 0}
	var text := f.get_as_text()
	f.close()
	var json := JSON.new()
	if json.parse(text) != OK or typeof(json.data) != TYPE_DICTIONARY:
		return {"exists": true, "saved_at": "", "summary": "손상된 파일", "bytes": text.length()}
	var parsed: Dictionary = json.data
	return {
		"exists": true,
		"saved_at": str(parsed.get("saved_at", "")),
		"summary": str(parsed.get("summary", "")),
		"bytes": text.length(),
	}


static func delete_slot(slot: int) -> void:
	var path := slot_path(slot)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
