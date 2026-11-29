class_name SimHostNames
extends RefCounted
## Slot name rule shared by the save screen and SimHost: 1 to 32 letters, digits, "-" and "_".

const MAX := 32
## Windows device names: a file called CON, NUL, COM1 ... (with or without an extension) is the device, not a file.
const RESERVED := ["CON", "PRN", "AUX", "NUL", "COM1", "COM2", "COM3", "COM4", "COM5", "COM6", "COM7", "COM8", "COM9",
	"LPT1", "LPT2", "LPT3", "LPT4", "LPT5", "LPT6", "LPT7", "LPT8", "LPT9"]


static func reserved(name: String) -> bool:
	return RESERVED.has(name.get_slice(".", 0).to_upper())


static func valid(name: String) -> bool:
	if name.is_empty() or name.length() > MAX:
		return false
	for i in name.length():
		var c := name.unicode_at(i)
		if not ((c >= 48 and c <= 57) or (c >= 65 and c <= 90) or (c >= 97 and c <= 122) or c == 95 or c == 45):
			return false
	return not reserved(name)
