```
│ ___      _   _   _                _  _     _
│/ __| ___| |_| |_(_)_ _  __ _ ___ | || |___| |_ __  ___ _ _
│\__ \/ -_)  _|  _| | ' \/ _` (_-< | __ / -_) | '_ \/ -_) '_|
│|___/\___|\__|\__|_|_||_\__, /__/ |_||_\___|_| .__/\___|_|
╰────────────────────────|___/────────────────|_|──────────────
```

**Bridge `@export` properties on an options resource into Project Settings.**

> Plugin options belong in Project Settings. Leave Editor Settings alone.

## Overview

Settings is a small Godot script for editor plugins. It reads the exported properties on a target object and registers them under a path prefix in `ProjectSettings`. A saved value comes back onto the target. Edits on a `Resource` target go back into the project and save once.

## What it does

- Registers stored exports under a prefix you choose
- Builds two group levels from `PROPERTY_USAGE_GROUP` and `PROPERTY_USAGE_SUBGROUP`
- Applies a saved value when the project already has the key
- Stores the export value as the reset default the first time a key is created
- Hides a property that lacks `PROPERTY_USAGE_EDITOR` by marking it internal
- Registers a tool-button callable at the same full path as the other settings
- Pushes edits from a `Resource` target back into `ProjectSettings` and saves once
- On editor load, compares this copy with `version.json` on the published repo

## How it works (simple version)

The helper walks `get_property_list()`. The category whose name is the script filename is the start of that script's exports. Each later property with `PROPERTY_USAGE_STORAGE` becomes a Project Settings key.

The path is the prefix, then an optional category, then up to two group names, then the property name. A group prefix that matches the property name is stripped, so `log_verbose` under the prefix `log_` is stored as `verbose`.

## Features

- **One options object** — an `EditorPlugin` keeps a small `Resource` and hands it to the helper
- **Saved values win** — a key that already exists overwrites the export when the values differ
- **Reset** — the first insert records the export value with `set_initial_value`
- **Basic and hidden rows** — editor usage shows the row; without it the key is stored and marked internal
- **Tool buttons** — a callable with the tool-button hint is registered on the full setting path
- **Stay current** — the editor prints a link when `version.json` carries a different version

---

## Installation

Settings is not an addon. It is one script, copied into each plugin that uses it.

1. Copy `settings.gd` into the plugin (for example `res://addons/my_plugin/settings.gd`).
2. Keep a local copy. The script does not depend on a shared addon.
3. Construct it from the plugin's `_enter_tree()`.

## Quick Start

```gdscript
const SettingsHelper = preload("res://addons/my_plugin/settings.gd")

var settings_mgr: RefCounted

func _enter_tree() -> void:
    settings_mgr = SettingsHelper.new(opts, "plugin/my_plugin_name")
    settings_mgr.settings_changed.connect(_on_settings_changed)

func _on_settings_changed(setting_name: StringName, value: Variant) -> void:
    pass
```

`opts` is the target. It must be an `Object` with a `Script`. A `Resource` target also pushes inspector edits back into the project.

On the options resource:

```gdscript
@export var example: bool

@export_group("Logging", "log_")
@export var log_verbose: bool
```

`example` is stored at `plugin/my_plugin_name/example`. `log_verbose` is stored at `plugin/my_plugin_name/Logging/verbose`.

## Target exports

The helper reads the target. It does not declare the plugin's options itself.

| Flag | Role |
|------|------|
| `PROPERTY_USAGE_STORAGE` | Required. Properties without it are skipped. A normal `@export` has this flag. |
| `PROPERTY_USAGE_EDITOR` | Shows the row in Project Settings. Without it, the key is still stored and then marked internal. |
| `PROPERTY_USAGE_EDITOR_BASIC_SETTING` | Puts the row in the basic list when combined with the flags above. |
| `PROPERTY_USAGE_GROUP` | One path segment. The hint string is the name prefix to strip. |
| `PROPERTY_USAGE_SUBGROUP` | A second path segment under the group. Same prefix rule. |
| `PROPERTY_HINT_TOOL_BUTTON` | A callable export becomes a button at the full setting path. |

`ProjectSettings.add_property_info` takes `name`, `type`, `hint`, and `hint_string`. It does not take usage. That is why a non-editor property is marked internal after it is registered.

Some property hints do not map one-to-one onto the Project Settings widgets.

## Signals

| Signal | Description |
|--------|-------------|
| `settings_changed(setting_name: StringName, value: Variant)` | A mapped value was pulled onto the target. `setting_name` is the property on the target. `value` is the new value. |

## Public methods

### Lifecycle

```gdscript
func _init(target: Object, prefix: String = "plugin/un-named") -> void
func add_target_properties() -> void
func update_target() -> void
func push_target() -> void
func inspect_target() -> void
func validate_settings() -> void
```

`_init` records the prefix, requires a `Script` on the target, registers the properties, and connects `ProjectSettings.settings_changed`. A `Resource` target also connects `changed` to `push_target`.

`update_target` copies Project Settings onto the target and emits `settings_changed` for each value that differs. `push_target` writes the target back and calls `ProjectSettings.save()` once. `inspect_target` opens the target in the inspector. `validate_settings` warns where a project value and the target differ.

### Project scan and buttons

```gdscript
static func get_all_plugins_info(only_loaded: bool = false) -> Array[Dictionary]
static func add_callable_as_button(path: String, callable: Callable, label: String = callable.get_method().capitalize()) -> void
static func erase_prefix(prefix: String) -> void
static func version_check() -> void
```

`get_all_plugins_info` reads `res://addons` and `editor_plugins/enabled`. Each dictionary has `path`, `config`, and `enabled`. `only_loaded` keeps the enabled plugins.

`erase_prefix` clears Project Settings keys under that prefix. `TYPE_CALLABLE` entries are skipped. A tool button, once registered, is hard to remove because the usage flags cannot be cleared.

`version_check` runs from script load in the editor. It fetches `version.json` and prints a link when the published version differs from `V` in this file.

---

## Setting path

```text
<prefix> / [category] / [group] / [subgroup] / <setting name>
```

The script filename is the category marker that opens the export list. That filename is not kept as a path segment. A later `PROPERTY_USAGE_CATEGORY` is. Group names are kept. A matching group prefix is removed from the property name.

The full path is remembered in `setting_prop_map`, from Project Settings path to the original property name. Group trimming is why the original name has to be stored.

## How it works

1. `_init` checks that the target has a `Script`, and takes the filename from `resource_path`.
2. `add_target_properties` walks the property list until that filename appears as a category.
3. Group and subgroup entries update the current path. Two levels are supported.
4. A stored property is registered. An existing key applies its saved value to the target. A new key stores the export value and the reset default.
5. A property without `PROPERTY_USAGE_EDITOR` is marked internal.
6. Later changes in Project Settings call `update_target`. Edits on a `Resource` target call `push_target`.

---

## Notes

- Plugin code reads `EditorSettings` and leaves the values alone. A write can hang the editor. See [EditorSettings.md](EditorSettings.md).
- The 2026-02 move onto `ProjectSettings` was a serialization break. This script stays on that store.
- Callables do not serialise cleanly. `erase_prefix` skips them.
- The copy in a plugin is the one that runs. On editor load it asks the published repo whether `V` is current.
- `V` in `settings.gd` and `version.json` move together. The version workflow rewrites `const V:String`.
- A write to `EditorSettings` can hang the editor on open. The measurement and the lock order are in [EditorSettings.md](EditorSettings.md). This script uses the other store.

---

## License

MIT License © 2026 Samuel Nicholas
