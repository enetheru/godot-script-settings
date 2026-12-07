@tool
extends RefCounted

##[codeblock]
##│ ___      _   _   _                _  _     _
##│/ __| ___| |_| |_(_)_ _  __ _ ___ | || |___| |_ __  ___ _ _
##│\__ \/ -_)  _|  _| | ' \/ _` (_-< | __ / -_) | '_ \/ -_) '_|
##│|___/\___|\__|\__|_|_||_\__, /__/ |_||_\___|_| .__/\___|_|
##╰────────────────────────|___/────────────────|_|──────────────
##[/codeblock] Bridge `@export` properties on a target object into [ProjectSettings].
## Plugin code reads [EditorSettings] and leaves the values alone. A write
## hangs the editor on open. See [code]EditorSettings.md[/code].
##
## Walks [method Object.get_property_list], maps [code]PROPERTY_USAGE_*[/code]
## groups, and keeps the target in sync when ProjectSettings change.
##[br]Intended for [EditorPlugin] (or similar) + options [Resource].
##[br][br]
## [b]== Usage ==[/b]
##[br][codeblock]
## func _enter_tree() -> void:
##     settings_mgr = SettingsHelper.new(opts, "plugin/my_plugin_name")
## [/codeblock]
##[br]
## [b]== Examples ==[/b]
##[br][codeblock]
## @export_custom( PROPERTY_HINT_NONE, "", PROPERTY_USAGE_EDITOR_BASIC_SETTING)
## var example:bool
##[/codeblock]
## Group / subgroup via [code]PROPERTY_USAGE_GROUP[/code] /
## [code]PROPERTY_USAGE_SUBGROUP[/code] (two layers). Underscores in names
## become path segments when prefixes match.
##[br][br]
## Not all property hints map 1:1 to Project Settings inspector widgets.
##[br][br]
## [method ProjectSettings.add_property_info] expects
## [code]name[/code], [code]type[/code], [code]hint[/code],
## [code]hint_string[/code].
##[br][br]
##[br]11/11/2025 10:41am ACT+930 - Created
##[br]09/02/2026 12:58am ACT+930 - Re-added settings_changed; docs
##[br]24/02/2026 2:45am ACT+930 - Usage-flag notes; tooltip link; removed erase
## on exit (wiped EditorSettings risk); merged editor-tweaks / flatbuffers
## differences (buttons, enabled_plugins)
##[br]2026-02-27 - ProjectSettings (was EditorSettings)
##[br]2026-03-08 - settings_changed emits new value, not old
##[br]2026-06-09 - Docs pass
##[br]24/07/2026 1:49am ACT+930 - Consolidated editor-tweaks + flatbuffers copies:
## rename handler to ProjectSettings; fuller get_all_plugins_info docs; tool
## buttons use full setting path; enabled flag checks plugin.cfg path; typed
## script path for target; keep local shh preload per host addon
##[br]2026-07-26 - reformated docstring, added the remote check idea, split log
## away from EneLog, and stubbed dependent methods, explicitly depend on
## refcounted
##[br]2026-07-27 - stripped logging for now, added lots of todo/fixmes
##[br]2026-12-07 - EditorSettings lock note; validate_settings warns without a logger;
## internal when usage lacks editor; initial value on first insert
##[br][br]
## Tooltip idea (brute force):[br]
## https://github.com/PiCode9560/Godot-Editor-Settings-Description/blob/main/editor_settings_description.gd
##[br]2026-12-07 - editor version check against godot-script-settings version.json

# This file must maintain independent of the hosting project.

# Versioning and source location. The version workflow rewrites V.
const V:String = "0.1.0"
const S:String = "https://github.com/enetheru/godot-script-settings"
const U:String = "https://raw.githubusercontent.com/enetheru/godot-script-settings/main/version.json"
const VERSION_CHECK_ENABLED:bool = true

static var online_version:Dictionary

## [enum PropertyHint] value to its global constant name.
## This build keeps global enums off ClassDB.
const _HINT_NAMES:Dictionary = {
	PROPERTY_HINT_NONE: &"PROPERTY_HINT_NONE",
	PROPERTY_HINT_RANGE: &"PROPERTY_HINT_RANGE",
	PROPERTY_HINT_ENUM: &"PROPERTY_HINT_ENUM",
	PROPERTY_HINT_ENUM_SUGGESTION: &"PROPERTY_HINT_ENUM_SUGGESTION",
	PROPERTY_HINT_EXP_EASING: &"PROPERTY_HINT_EXP_EASING",
	PROPERTY_HINT_LINK: &"PROPERTY_HINT_LINK",
	PROPERTY_HINT_FLAGS: &"PROPERTY_HINT_FLAGS",
	PROPERTY_HINT_LAYERS_2D_RENDER: &"PROPERTY_HINT_LAYERS_2D_RENDER",
	PROPERTY_HINT_LAYERS_2D_PHYSICS: &"PROPERTY_HINT_LAYERS_2D_PHYSICS",
	PROPERTY_HINT_LAYERS_2D_NAVIGATION: &"PROPERTY_HINT_LAYERS_2D_NAVIGATION",
	PROPERTY_HINT_LAYERS_3D_RENDER: &"PROPERTY_HINT_LAYERS_3D_RENDER",
	PROPERTY_HINT_LAYERS_3D_PHYSICS: &"PROPERTY_HINT_LAYERS_3D_PHYSICS",
	PROPERTY_HINT_LAYERS_3D_NAVIGATION: &"PROPERTY_HINT_LAYERS_3D_NAVIGATION",
	PROPERTY_HINT_FILE: &"PROPERTY_HINT_FILE",
	PROPERTY_HINT_DIR: &"PROPERTY_HINT_DIR",
	PROPERTY_HINT_GLOBAL_FILE: &"PROPERTY_HINT_GLOBAL_FILE",
	PROPERTY_HINT_GLOBAL_DIR: &"PROPERTY_HINT_GLOBAL_DIR",
	PROPERTY_HINT_RESOURCE_TYPE: &"PROPERTY_HINT_RESOURCE_TYPE",
	PROPERTY_HINT_MULTILINE_TEXT: &"PROPERTY_HINT_MULTILINE_TEXT",
	PROPERTY_HINT_EXPRESSION: &"PROPERTY_HINT_EXPRESSION",
	PROPERTY_HINT_PLACEHOLDER_TEXT: &"PROPERTY_HINT_PLACEHOLDER_TEXT",
	PROPERTY_HINT_COLOR_NO_ALPHA: &"PROPERTY_HINT_COLOR_NO_ALPHA",
	PROPERTY_HINT_OBJECT_ID: &"PROPERTY_HINT_OBJECT_ID",
	PROPERTY_HINT_TYPE_STRING: &"PROPERTY_HINT_TYPE_STRING",
	PROPERTY_HINT_NODE_PATH_TO_EDITED_NODE: &"PROPERTY_HINT_NODE_PATH_TO_EDITED_NODE",
	PROPERTY_HINT_OBJECT_TOO_BIG: &"PROPERTY_HINT_OBJECT_TOO_BIG",
	PROPERTY_HINT_NODE_PATH_VALID_TYPES: &"PROPERTY_HINT_NODE_PATH_VALID_TYPES",
	PROPERTY_HINT_SAVE_FILE: &"PROPERTY_HINT_SAVE_FILE",
	PROPERTY_HINT_GLOBAL_SAVE_FILE: &"PROPERTY_HINT_GLOBAL_SAVE_FILE",
	PROPERTY_HINT_INT_IS_OBJECTID: &"PROPERTY_HINT_INT_IS_OBJECTID",
	PROPERTY_HINT_INT_IS_POINTER: &"PROPERTY_HINT_INT_IS_POINTER",
	PROPERTY_HINT_ARRAY_TYPE: &"PROPERTY_HINT_ARRAY_TYPE",
	PROPERTY_HINT_LOCALE_ID: &"PROPERTY_HINT_LOCALE_ID",
	PROPERTY_HINT_LOCALIZABLE_STRING: &"PROPERTY_HINT_LOCALIZABLE_STRING",
	PROPERTY_HINT_NODE_TYPE: &"PROPERTY_HINT_NODE_TYPE",
	PROPERTY_HINT_HIDE_QUATERNION_EDIT: &"PROPERTY_HINT_HIDE_QUATERNION_EDIT",
	PROPERTY_HINT_PASSWORD: &"PROPERTY_HINT_PASSWORD",
	PROPERTY_HINT_LAYERS_AVOIDANCE: &"PROPERTY_HINT_LAYERS_AVOIDANCE",
	PROPERTY_HINT_DICTIONARY_TYPE: &"PROPERTY_HINT_DICTIONARY_TYPE",
	PROPERTY_HINT_TOOL_BUTTON: &"PROPERTY_HINT_TOOL_BUTTON",
	PROPERTY_HINT_ONESHOT: &"PROPERTY_HINT_ONESHOT",
	PROPERTY_HINT_GROUP_ENABLE: &"PROPERTY_HINT_GROUP_ENABLE",
	PROPERTY_HINT_INPUT_NAME: &"PROPERTY_HINT_INPUT_NAME",
	PROPERTY_HINT_FILE_PATH: &"PROPERTY_HINT_FILE_PATH",
}

## Single-bit [enum PropertyUsageFlags] value to its global constant name.
## Combined flags such as [constant PROPERTY_USAGE_DEFAULT] are left out.
const _USAGE_BITS:Dictionary = {
	PROPERTY_USAGE_STORAGE: &"PROPERTY_USAGE_STORAGE",
	PROPERTY_USAGE_EDITOR: &"PROPERTY_USAGE_EDITOR",
	PROPERTY_USAGE_INTERNAL: &"PROPERTY_USAGE_INTERNAL",
	PROPERTY_USAGE_CHECKABLE: &"PROPERTY_USAGE_CHECKABLE",
	PROPERTY_USAGE_CHECKED: &"PROPERTY_USAGE_CHECKED",
	PROPERTY_USAGE_GROUP: &"PROPERTY_USAGE_GROUP",
	PROPERTY_USAGE_CATEGORY: &"PROPERTY_USAGE_CATEGORY",
	PROPERTY_USAGE_SUBGROUP: &"PROPERTY_USAGE_SUBGROUP",
	PROPERTY_USAGE_CLASS_IS_BITFIELD: &"PROPERTY_USAGE_CLASS_IS_BITFIELD",
	PROPERTY_USAGE_NO_INSTANCE_STATE: &"PROPERTY_USAGE_NO_INSTANCE_STATE",
	PROPERTY_USAGE_RESTART_IF_CHANGED: &"PROPERTY_USAGE_RESTART_IF_CHANGED",
	PROPERTY_USAGE_SCRIPT_VARIABLE: &"PROPERTY_USAGE_SCRIPT_VARIABLE",
	PROPERTY_USAGE_STORE_IF_NULL: &"PROPERTY_USAGE_STORE_IF_NULL",
	PROPERTY_USAGE_UPDATE_ALL_IF_MODIFIED: &"PROPERTY_USAGE_UPDATE_ALL_IF_MODIFIED",
	PROPERTY_USAGE_SCRIPT_DEFAULT_VALUE: &"PROPERTY_USAGE_SCRIPT_DEFAULT_VALUE",
	PROPERTY_USAGE_CLASS_IS_ENUM: &"PROPERTY_USAGE_CLASS_IS_ENUM",
	PROPERTY_USAGE_NIL_IS_VARIANT: &"PROPERTY_USAGE_NIL_IS_VARIANT",
	PROPERTY_USAGE_ARRAY: &"PROPERTY_USAGE_ARRAY",
	PROPERTY_USAGE_ALWAYS_DUPLICATE: &"PROPERTY_USAGE_ALWAYS_DUPLICATE",
	PROPERTY_USAGE_NEVER_DUPLICATE: &"PROPERTY_USAGE_NEVER_DUPLICATE",
	PROPERTY_USAGE_HIGH_END_GFX: &"PROPERTY_USAGE_HIGH_END_GFX",
	PROPERTY_USAGE_NODE_PATH_FROM_SCENE_ROOT: &"PROPERTY_USAGE_NODE_PATH_FROM_SCENE_ROOT",
	PROPERTY_USAGE_RESOURCE_NOT_PERSISTENT: &"PROPERTY_USAGE_RESOURCE_NOT_PERSISTENT",
	PROPERTY_USAGE_KEYING_INCREMENTS: &"PROPERTY_USAGE_KEYING_INCREMENTS",
	PROPERTY_USAGE_DEFERRED_SET_RESOURCE: &"PROPERTY_USAGE_DEFERRED_SET_RESOURCE",
	PROPERTY_USAGE_EDITOR_INSTANTIATE_OBJECT: &"PROPERTY_USAGE_EDITOR_INSTANTIATE_OBJECT",
	PROPERTY_USAGE_EDITOR_BASIC_SETTING: &"PROPERTY_USAGE_EDITOR_BASIC_SETTING",
	PROPERTY_USAGE_READ_ONLY: &"PROPERTY_USAGE_READ_ONLY",
	PROPERTY_USAGE_SECRET: &"PROPERTY_USAGE_SECRET",
}


# ██████  ██████   ██████  ██████  ███████ ██████  ████████ ██ ███████ ███████ #
# ██   ██ ██   ██ ██    ██ ██   ██ ██      ██   ██    ██    ██ ██      ██      #
# ██████  ██████  ██    ██ ██████  █████   ██████     ██    ██ █████   ███████ #
# ██      ██   ██ ██    ██ ██      ██      ██   ██    ██    ██ ██           ██ #
# ██      ██   ██  ██████  ██      ███████ ██   ██    ██    ██ ███████ ███████ #
func                        ________PROPERTIES_______              ()->void:pass

# ProjectSettings path prefix (e.g. my-addon-name/).
var _prefix:String

# Resource or Object whose exported properties mirror ProjectSettings.
var _target:Object

# Script filename used as the category marker for exported props.
var _target_file:String

# Full ProjectSettings path → target property name (grouping prefixes).
var setting_prop_map:Dictionary = {}

# True while [method push_target] writes ProjectSettings (avoid re-entry).
var _pushing:bool = false

# TODO: per-setting callables when a setting changes.
#var setting_func_map:Dictionary = {}

# == SIGNALS ==

## Emitted when a mapped ProjectSettings key changes ([param setting_name], [param value]).
signal settings_changed( setting_name:StringName, value:Variant )


#             ███████ ██    ██ ███████ ███    ██ ████████ ███████              #
#             ██      ██    ██ ██      ████   ██    ██    ██                   #
#             █████   ██    ██ █████   ██ ██  ██    ██    ███████              #
#             ██       ██  ██  ██      ██  ██ ██    ██         ██              #
#             ███████   ████   ███████ ██   ████    ██    ███████              #
func                        __________EVENTS_________              ()->void:pass

# ProjectSettings changed: defer [method update_target] to refresh [member _target].
func _on_project_settings_changed() -> void:
	if _pushing:
		return
	update_target.call_deferred()


# Resource target mutated: project fields into ProjectSettings.
func _on_target_changed() -> void:
	if _pushing:
		return
	push_target()


#      ██████  ██    ██ ███████ ██████  ██████  ██ ██████  ███████ ███████     #
#     ██    ██ ██    ██ ██      ██   ██ ██   ██ ██ ██   ██ ██      ██          #
#     ██    ██ ██    ██ █████   ██████  ██████  ██ ██   ██ █████   ███████     #
#     ██    ██  ██  ██  ██      ██   ██ ██   ██ ██ ██   ██ ██           ██     #
#      ██████    ████   ███████ ██   ██ ██   ██ ██ ██████  ███████ ███████     #
func                        ________OVERRIDES________              ()->void:pass

static func _static_init() -> void:
	if VERSION_CHECK_ENABLED and online_version.is_empty():
		version_check()


## initialise the settings manager using the [param target] as the source of
## properties, and an optional [param prefix] in the form of a path.
func _init( target:Object, prefix:String = "plugin/un-named" ) -> void:
	_prefix = prefix
	_target = target

	var script_var:Variant = _target.get_script()
	if not script_var is Script:
		push_error("SettingsHelper._init: target needs a Script")
		return
	var script:Script = script_var
	_target_file = script.resource_path.get_file()

	add_target_properties()

	_connect_signal(ProjectSettings.settings_changed, _on_project_settings_changed)
	if _target is Resource:
		_connect_signal( (_target as Resource).changed, _on_target_changed )


#         ███    ███ ███████ ████████ ██   ██  ██████  ██████  ███████         #
#         ████  ████ ██         ██    ██   ██ ██    ██ ██   ██ ██              #
#         ██ ████ ██ █████      ██    ███████ ██    ██ ██   ██ ███████         #
#         ██  ██  ██ ██         ██    ██   ██ ██    ██ ██   ██      ██         #
#         ██      ██ ███████    ██    ██   ██  ██████  ██████  ███████         #
func                        _________METHODS_________              ()->void:pass

## Global constant name for [param hint].
func _hint_name( hint:int ) -> String:
	# Unknown hints stay as the integer.
	var key:Variant = _HINT_NAMES.get( hint )
	if key == null:
		return str( hint )
	return str( key )


## Single-bit usage names set in [param usage].
func _usage_names( usage:int ) -> PackedStringArray:
	# The map holds only powers of two, so a combined flag is never named whole.
	var names := PackedStringArray()
	for bit:int in _USAGE_BITS:
		if usage & bit:
			if not names.push_back( str( _USAGE_BITS[bit] ) ):
				break
	return names


## Register target properties as ProjectSettings under [member _prefix].
func add_target_properties() -> void:
	var category:String
	var group:String
	var group_prefix:String
	var subgroup:String
	var subgroup_prefix:String
	var is_inside_script:bool = false

	# From observations of how the existing grouping works in the inspector.
	# If a group or subgroup prefix exists, and is not used in a property name
	# then the flow is broken, and the grouping and grouping prefix tags are reset.
	for property:Dictionary in _target.get_property_list():
		var property_name:String = property.name
		var property_type:int    = property.type
		var property_hint:int    = property.hint
		var hint_string:String = property.hint_string
		var usage:int = property.usage
		var property_value:Variant = _target.get( property_name )

		if property.usage & PROPERTY_USAGE_CATEGORY:
			# When the category that matches the script name shows up, then we
			# are looking at our exported variables.
			if property_name == _target_file:
				is_inside_script = true
				category = "" # We dont want to keep the main category
				continue
			if not is_inside_script:
				continue
			category = property_name
			group = ""
			group_prefix = ""
			subgroup = ""
			subgroup_prefix = ""
			continue

		if not is_inside_script:
			continue

		if property.usage & PROPERTY_USAGE_GROUP:
			group = property_name
			group_prefix = hint_string
			subgroup = ""
			subgroup_prefix = ""
			continue

		if property.usage & PROPERTY_USAGE_SUBGROUP:
			subgroup = property_name
			subgroup_prefix = hint_string
			continue

		# Skip any setting that doesnt have the store flag.
		if not (usage & PROPERTY_USAGE_STORAGE):
			continue

		var group_level:int = 0 # top level
		var _trimmed:bool = false
		var setting_name:String

		# Match SubGroups
		# failure to match a prefix reset's the prefix for that level.
		if subgroup and subgroup_prefix:
			if property_name.begins_with( subgroup_prefix ):
				setting_name = property_name.trim_prefix( subgroup_prefix )
				_trimmed = true
				group_level = 2
			else:
				subgroup_prefix = ""
		elif subgroup:
			group_level = 2

		# match Groups
		if group_level == 0:
			if group_prefix:
				if property_name.begins_with( group_prefix ):
					setting_name = property_name.trim_prefix( group_prefix )
					_trimmed = true
					group_level = 1
				else:
					group_prefix = ""
			elif group:
				group_level = 1

		if group_level == 0:
			setting_name = property_name

		# Append group levels to parts.
		var parts:Array = [_prefix]
		if category:
			parts.append( category )
		if group_level > 0:
			parts.append( group )
			if group_level > 1:
				parts.append( subgroup )

		# Join settings parts
		var setting_path:String = "/".join( parts )
		var setting_full:String = setting_path.path_join( setting_name )

		# Handle TOOL_BUTTON hint
		if property_value \
		and property_type == TYPE_CALLABLE \
		and property_hint & PROPERTY_HINT_TOOL_BUTTON:
			var button_func:Callable = property_value
			# Full path so buttons sit under the same prefix as other settings.
			add_callable_as_button( setting_full, button_func, hint_string )
			continue

		# NOTE: if the name has been trimmed due to grouping prefixes, then we cant
		# derive the name from the settings path without additional info.
		# so we keep the original in a map
		# NOTE: because there is no help in determining what has changed, we'll
		# chuck all the settings in here and refer to it later.
		#if trimmed:
		setting_prop_map[setting_full] = property_name

		# Construct setting info.
		var setting_info:Dictionary = {
			&"name": setting_full,
			&"type": property_type,
			&"hint": property_hint,
			&"hint_string": hint_string,
		}

		if ProjectSettings.has_setting( setting_full ):
			# apply the saved value
			var setting_value:Variant = ProjectSettings.get_setting( setting_full )
			ProjectSettings.add_property_info( setting_info )
			if setting_value != property_value:
				_target.set( property_name, setting_value )
		else:
			# add the settings. Initial value is what Reset restores.
			ProjectSettings.set_setting( setting_full, property_value )
			ProjectSettings.set_initial_value( setting_full, property_value )
			ProjectSettings.add_property_info( setting_info )

		# add_property_info does not take usage. Internal keeps a stored
		# setting out of the Project Settings list.
		if not ( usage & PROPERTY_USAGE_EDITOR ):
			ProjectSettings.set_as_internal( setting_full, true )


## Pull ProjectSettings values into the target; emit [signal settings_changed].
func update_target() -> void:
	if _pushing:
		return
	for setting_name:String in setting_prop_map.keys():
		var new_val:Variant = ProjectSettings.get( setting_name )
		var prop_name:StringName = setting_prop_map[setting_name]
		if new_val == _target.get( prop_name ):
			continue
		_target.set( prop_name, new_val )
		settings_changed.emit( prop_name, new_val )


## Write all mapped target properties into ProjectSettings and save once.
func push_target() -> void:
	if not is_instance_valid( _target ) \
	or setting_prop_map.is_empty():
		return
	_pushing = true
	var dirty:bool = false
	for setting_full:String in setting_prop_map.keys():
		var prop_name:StringName = setting_prop_map[setting_full]
		var property_value:Variant = _target.get( prop_name )
		if ProjectSettings.has_setting( setting_full ) \
		and ProjectSettings.get_setting( setting_full ) == property_value:
			continue
		ProjectSettings.set_setting( setting_full, property_value )
		dirty = true
	if dirty:
		var err:Error = ProjectSettings.save()
		if err != OK:
			push_warning(
					"Settings.push_target: ProjectSettings.save failed (%s)"
					% error_string( err ) )
	_pushing = false


## Inspect the target settings source
func inspect_target() -> void:
	EditorInterface.inspect_object( _target )


func validate_settings() -> void:
	for setting_name:String in setting_prop_map.keys():
		var prop_val:Variant = ProjectSettings.get(setting_name)
		var prop_name:StringName = setting_prop_map[setting_name]
		var res_val:Variant = _target.get(prop_name)
		if typeof(prop_val) == typeof(res_val) \
		and prop_val == res_val:
			continue
		push_warning(
				"Settings.validate_settings: %s: %s != %s"
				% [ prop_name, str(prop_val), str(res_val) ] )


#       ██ ███    ██ ████████ ███████ ██████  ███    ██  █████  ██             #
#       ██ ████   ██    ██    ██      ██   ██ ████   ██ ██   ██ ██             #
#       ██ ██ ██  ██    ██    █████   ██████  ██ ██  ██ ███████ ██             #
#       ██ ██  ██ ██    ██    ██      ██   ██ ██  ██ ██ ██   ██ ██             #
#       ██ ██   ████    ██    ███████ ██   ██ ██   ████ ██   ██ ███████        #
func                        ________INTERNAL_________              ()->void:pass

# signal helper method so i dont have to ignore outputs.
func _connect_signal(
			sig: Signal, cb: Callable, flags: int = 0,
			ctx: String = "" ) -> void:
	# FIXME, its a little more nuanced than this, check the CONNECT flags.
	# we should be connecting when refcounted?
	if sig.is_connected( cb ):
		return
	var err: int = sig.connect( cb, flags )
	if err != OK:
		push_error("Settings: connect failed (%s): code %d" % [ctx, err])


# signal helper method so i dont ahave to repeat so much boilerplate.
func _disconnect_signal( sig: Signal, cb: Callable ) -> void:
	if sig.is_connected( cb ):
		sig.disconnect( cb )


#                 ███████ ████████  █████  ████████ ██  ██████                 #
#                 ██         ██    ██   ██    ██    ██ ██                      #
#                 ███████    ██    ███████    ██    ██ ██                      #
#                      ██    ██    ██   ██    ██    ██ ██                      #
#                 ███████    ██    ██   ██    ██    ██  ██████                 #
func                        __________STATIC_________              ()->void:pass

## Scan project [code]addons[/code] for [code]plugin.cfg[/code] entries.[br]
## Each dict: [code]path[/code], [code]config[/code], [code]enabled[/code].[br]
##[br][color=yellow_green]NOTE[/color]: Uses engine project-root path form
## ([code]res://addons[/code]) so results match
## [code]editor_plugins/enabled[/code]. Whole-project discovery — not this
## helper's install path.
static func get_all_plugins_info( only_loaded:bool = false ) -> Array[Dictionary]:
	var enabled_plugins:PackedStringArray = ProjectSettings.get_setting(
		"editor_plugins/enabled" )
	var plugins_info:Array[Dictionary] = []

	# Open the addons directory
	var addons_path:String = "res://addons"
	var dir:DirAccess = DirAccess.open( addons_path )
	if not is_instance_valid( dir ):
		push_error("Settings.get_all_plugins_info: cannot open project addons dir")
		return plugins_info

	# Get list of subdirectories (plugin folders)
	var err:Error = dir.list_dir_begin()
	if err != OK:
		push_warning(
			"Settings.get_all_plugins_info: list_dir_begin failed (%s)" % error_string(err))
		return plugins_info

	var folder_name:String = dir.get_next()
	while not folder_name.is_empty():
		if dir.current_is_dir():
			var plugin_path:String = addons_path.path_join( folder_name )
			var cfg_path:String = plugin_path.path_join( "plugin.cfg" )

			if only_loaded \
			and not cfg_path in enabled_plugins:
				folder_name = dir.get_next()
				continue

			if FileAccess.file_exists( cfg_path ):
				var config:ConfigFile = ConfigFile.new()
				err = config.load( cfg_path )
				if err != OK:
					push_warning("Failed to load " + cfg_path + " (error: " + error_string(err) + ")")
					folder_name = dir.get_next()
					continue

				var config_props:Dictionary = {}
				var keys:PackedStringArray = config.get_section_keys( "plugin" )
				for key:String in keys:
					config_props[key] = config.get_value( "plugin", key )

				plugins_info.append({
					&"path": plugin_path,
					&"config": config_props,
					&"enabled": cfg_path in enabled_plugins,
				})

		folder_name = dir.get_next()
	dir.list_dir_end()
	return plugins_info


## Register a TOOL_BUTTON callable under [param path].[br]
## FIXME: Callables do not serialise cleanly; once set they are hard to erase.
static func add_callable_as_button(
			path:String,
			callable:Callable,
			label:String = callable.get_method().capitalize() ) -> void:
	ProjectSettings.set( path, callable )
	ProjectSettings.add_property_info({
		&"name": path,
		&"type": TYPE_CALLABLE,
		&"hint": PROPERTY_HINT_TOOL_BUTTON,
		&"hint_string": label,
	})


## Clear ProjectSettings under [param prefix] (skips TYPE_CALLABLE).
static func erase_prefix( prefix:String ) -> void:
	for property:Dictionary in ProjectSettings.get_property_list():
		# ignore properties outside of our prefix.
		var setting_name:String = property.get( &"name" )
		if not setting_name.begins_with( prefix ):
			continue
		# CALLABLES aren't serialisable, but we are unable to change the usage flags.
		# if we try to erase it here we get following error
		# ERROR: property(settings-helper_rebuild) invalid for target(FlatBuffers)
		if property.type == TYPE_CALLABLE:
			continue
		# the dictionary provided here, while mutable, is a copy.
		# there appears to be no way to change the property usage flags.
		# this set's up a situation where once set, a callable cannot be unset.
		ProjectSettings.set_setting( setting_name, null )


## Fetch [code]version.json[/code] and print a link when this copy is behind [constant V].
static func version_check() -> void:
	if not Engine.is_editor_hint():
		return
	var http := HTTPRequest.new()
	var tree:SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or not is_instance_valid( tree.root ):
		return
	tree.root.add_child( http )
	if http.request( U ) != OK:
		print_rich( "Settings version check: HTTPRequest error" )
		http.queue_free()
		return
	var result:Array = await http.request_completed
	http.queue_free()
	if result[1] != 200:
		print( "Settings version check: HTTP response:", result[1] )
		return
	var body:PackedByteArray = result[3]
	var parsed:Variant = JSON.parse_string( body.get_string_from_utf8() )
	if not parsed is Dictionary:
		return
	online_version = parsed
	if online_version.get( "version", "" ) != V:
		print_rich(
				"[color=yellow][url=%s]Settings update available: %s → %s[/url][/color]"
				% [ S, V, online_version.version ] )
