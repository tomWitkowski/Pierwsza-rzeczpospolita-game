class_name DeploymentModal
extends ModalLayer
## Okno „Rozstawienie" otwierane przed bitwą (okno spotkania na mapie) i w fazie
## rozstawienia w bitwie. Treść: DeploymentEditor. Po zamknięciu wysyła `closed`.

signal closed


func _init() -> void:
	super()
	layer = 11


## Otwiera okno w podanym węźle (np. korzeń sceny).
static func show_in(parent: Node) -> DeploymentModal:
	var m := DeploymentModal.new()
	parent.add_child(m)
	m.open_editor()
	return m


func open_editor() -> void:
	_build()
	open_anim()


func _build() -> void:
	clear_body()
	DeploymentEditor.populate(self, func(): call_deferred("_build"), "Gotowe", close)


func close() -> void:
	super()
	closed.emit()
	get_tree().create_timer(0.3).timeout.connect(queue_free)
