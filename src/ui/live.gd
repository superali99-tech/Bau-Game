class_name LivePanel
extends PanelContainer
## Tafel mit Inhalten, die sich laufend erneuern: live() merkt sich kleine Aktualisierungen.

var _live: Array[Callable] = []

func live(c: Callable) -> void:
	_live.append(c)
	c.call()

func refresh() -> void:
	for c in _live:
		if c.is_valid():
			c.call()

func reset_live() -> void:
	_live.clear()
