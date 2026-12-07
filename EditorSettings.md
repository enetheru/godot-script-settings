# Editor settings lock

Plugin code reads `EditorSettings`. It leaves the values alone. A write hangs the editor on open. The engine stays as it is. This was measured on the LLVM Tracy editor, Godot 4.7.2, built 2026-10-25.

Addon options stay on `ProjectSettings` through `settings.gd`. That store is a different object. The 2026-02 move off `EditorSettings` was a serialization break. This note is the lock for every copy of the helper.

A text-file extension is a hand edit in Editor Settings. The setting is `docks/filesystem/textfile_extensions`. The saved editor-settings resource does not store that key until a person edits it, so the built-in list is the one in force until then.

## What it looks like

The editor is open and then stops answering. CPU stays near idle. The main stack is a deep `Node::propagate_notification`, which is the editor tree, not a script loop.

Main thread: `EditorSettingsDialog::_settings_save` → `EditorSettings::notify_changes` (holds the settings mutex) → `ScriptEditor::_apply_editor_settings` → `_update_members_overview` → `ScriptTextEditor::get_functions` → `GDScriptLanguage::validate` → `GDScriptCache::get_parser` (waiting).

Other thread: `GDScriptCache::get_parser` (holds the cache mutex) → `raise_status` → parse → `GDScriptTokenizerText` constructor → `EditorSettings::get_setting("text_editor/behavior/indent/size")` (waiting).

## Lock order

`EditorSettings::notify_changes` takes the settings mutex and holds it across `propagate_notification(NOTIFICATION_EDITOR_SETTINGS_CHANGED)`. `get_setting` takes the same mutex. The settings mutex is recursive, so the thread that already holds it can call `get_setting`.

`GDScriptCache::get_parser` holds a `SafeBinaryMutex` across `raise_status`. That mutex counts reentry on the same thread only. The `std::mutex` under it does not yield to another thread.

`ScriptEditor` runs `_apply_editor_settings` when the generated theme is outdated, or when the changed groups include `interface/editor/fonts`, `text_editor`, or `docks/filesystem`. That path validates the open script and waits on the cache mutex.

A parser thread already inside `get_parser` then calls `get_setting` and waits on the settings mutex. Opposite order, two threads, the editor stays there.

`set_setting` emits `settings_changed`. The settings dialog starts a one-shot 1.5 second timer. Timeout runs `notify_changes`, then `save()`. The hang is inside `notify_changes`, so `save()` never runs and the new value never lands in the saved editor settings.

A filesystem scan starts script-doc reload on a worker, and the language server parses on its own thread. Either worker is the cache side of the pair. An `EditorSettings` write in that window is the settings side. Startup is that window.

## The write that does it

A plugin `_enter_tree` that appends a token to `docks/filesystem/textfile_extensions` whenever the list lacks it, and an `_exit_tree` that erases the token and calls `scan()`, takes this path. The key sits in `docks/filesystem`, so the flush validates the open script.

The key is absent from the saved editor settings, so every launch appends it. The flush dies before `save()`. A clean exit erases the token anyway, so the next launch appends it again. Killing the hung process skips `_exit_tree` and leaves the saved file unchanged, which is the same missing key.

`EditorFileSystem.reimport_files` on a `.gd` file queues an import that has no importer (`importer for type ''`) and opens a progress dialog. `update_file` parses the script under the cache lock, and the tokenizer takes the settings lock. `EditorProgress` pumps the main loop, so the settings timer can run while that parse holds the cache.

A reload that only calls `ResourceLoader.load` with `CACHE_MODE_REPLACE` stays off that path. Load a generated script before any script that preloads it. A step that scans the new files opens the window.

## Leave these alone

`EditorSettings::notify_changes` keeps the mutex across the notification. Patching that function is an engine change, and this editor build does not carry one.

`get_setting` from plugin code is safe. `ProjectSettings.set_setting` in `settings.gd` is the other store. A hand edit in the Editor Settings window is how an extra extension gets onto the text-file list.
