extends Node
## Every player-visible text lives in locales/<code>/*.json as key -> text.
## To add a language, add a folder with the same files as locales/en: nothing else changes.
## Keys missing from a language fall back to English. "language.name" is its name in Settings.

const ROOT := "res://locales"
const FALLBACK := "en"

var languages: Dictionary = {} ## code -> native name

func _enter_tree() -> void:
	for entry in ResourceLoader.list_directory(ROOT):
		if entry.ends_with("/"):
			_load_language(entry.trim_suffix("/"))

func _load_language(code: String) -> void:
	var translation := Translation.new()
	translation.locale = code
	for key: String in texts(code):
		translation.add_message(key, texts_cache[code][key])
	TranslationServer.add_translation(translation)
	languages[code] = String(texts_cache[code].get("language.name", code))

var texts_cache: Dictionary = {}

## All key -> text pairs of one language, merged from its files.
func texts(code: String) -> Dictionary:
	if not texts_cache.has(code):
		var merged := {}
		for file in ResourceLoader.list_directory("%s/%s" % [ROOT, code]):
			if file.ends_with(".json"):
				merged.merge((load("%s/%s/%s" % [ROOT, code, file]) as JSON).data)
		texts_cache[code] = merged
	return texts_cache[code]

func set_language(code: String) -> void:
	TranslationServer.set_locale(code if languages.has(code) else FALLBACK)

func current() -> String:
	var code := TranslationServer.get_locale().get_slice("_", 0)
	return code if languages.has(code) else FALLBACK

func system_language() -> String:
	var code := OS.get_locale_language()
	return code if languages.has(code) else FALLBACK

## Names of ingredients etc. joined for display, e.g. list("ingredient", ["mustard"], " + ").
func list(prefix: String, ids: Array, separator: String) -> String:
	var names: Array[String] = []
	for id in ids:
		names.append(tr("%s.%s" % [prefix, id]))
	return separator.join(names)

## One of the numbered lines prefix.1, prefix.2, ... never the same one twice running.
func line(prefix: String) -> String:
	var count := 1
	while texts(FALLBACK).has("%s.%d" % [prefix, count + 1]):
		count += 1
	var number := randi() % count + 1
	if count > 1 and number == _last_lines.get(prefix, 0):
		number = number % count + 1
	_last_lines[prefix] = number
	return tr("%s.%d" % [prefix, number])

var _last_lines: Dictionary = {}
