class_name BuildInfo
## tools/build_web.sh 가 생성하는 res://build_info.txt 를 읽어 화면에 표시할 빌드 정보를 돌려준다.

const PATH := "res://build_info.txt"


static func read() -> String:
	if not FileAccess.file_exists(PATH):
		return "dev build"
	return FileAccess.get_file_as_string(PATH).strip_edges()
