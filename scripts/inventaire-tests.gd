extends GutHookScript
## Utilise la découverte GUT de la suite complète, sans exécuter les tests.


func run() -> void:
	var counts: Dictionary[String, int] = {}
	for suite: Variant in gut.get_test_collector().get_scripts():
		var path: String = suite.path
		counts[path] = counts.get(path, 0) + suite.tests.size()
	if gut.logger.get_errors().is_empty():
		print("KART_TESTS=", JSON.stringify(counts))
	abort()
