class_name SimHostNames
extends RefCounted
## Slot name rule shared by the save screen and SimHost: 1 to 32 letters, digits, "-" and "_".

const MAX := 32


static func valid(name: String) -> bool:
	if name.is_empty() or name.length() > MAX:
		return false
	for i in name.length():
		var c := name.unicode_at(i)
		if not ((c >= 48 and c <= 57) or (c >= 65 and c <= 90) or (c >= 97 and c <= 122) or c == 95 or c == 45):
			return false
	return true
