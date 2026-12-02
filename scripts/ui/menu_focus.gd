extends RefCounted
## 界面会在行动后重新生成。先找同一控件，其次找稳定名称，最后落到相邻的可用操作。

static func controls(scope: Control) -> Array[Control]:
	var result: Array[Control] = []
	for child: Control in scope.find_children("*", "Control", true, false):
		if child.get_viewport() != scope.get_viewport() or not child.is_visible_in_tree():
			continue
		if child.get_focus_mode_with_override() != Control.FOCUS_ALL or (child is BaseButton and child.disabled):
			continue
		result.append(child)
	return result


static func cycle(scope: Control, owner: Control, backward: bool) -> void:
	var options := controls(scope)
	if options.is_empty():
		return
	var index := options.find(owner)
	if index < 0:
		index = options.size() - 1 if backward else 0
	else:
		index = posmod(index + (-1 if backward else 1), options.size())
	options[index].grab_focus()


static func remember(scope: Control) -> Dictionary:
	var owner := scope.get_viewport().gui_get_focus_owner()
	if owner == null or not scope.is_ancestor_of(owner):
		return {}
	return {"owner": weakref(owner), "name": owner.name, "index": controls(scope).find(owner),
		"hidden": not owner.has_focus(true)}


static func restore(scope: Control, bookmark: Dictionary = {}) -> bool:
	var options := controls(scope)
	if options.is_empty():
		return false
	var target := options[0]
	if not bookmark.is_empty():
		var original = bookmark.owner.get_ref()
		if original in options:
			target = original
		else:
			target = options[clampi(bookmark.index, 0, options.size() - 1)]
			var saved_name := str(bookmark.name)
			if not saved_name.begins_with("@"):
				for option in options:
					if option.name == saved_name and saved_name != option.get_class():
						target = option
						break
	target.grab_focus(bookmark.get("hidden", false))
	return true
