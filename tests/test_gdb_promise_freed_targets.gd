extends GutTest
## Late completions must not reach a released promise.
##
## Each test settles a promise early and releases it before its timer, signal,
## callable, source or input completes. Then the test lets that completion
## happen. A call to the released promise is an engine error here and a
## [code]null function[/code] trap in Web release builds.

signal _release_gate

const RELEASED = "The settled promise must be released before the late completion"

var _emitter: SignalEmitter


class SignalEmitter extends RefCounted:
	signal succeeded(value: Variant)
	signal failed(reason: Variant)
	signal done
	signal aborted


func before_each() -> void:
	_emitter = SignalEmitter.new()


func test_sleep_ignores_timer_after_early_release() -> void:
	var promise := GdbPromise.sleep(0.05)
	var promise_id := promise.get_instance_id()

	promise.reject("cancelled")
	await _flush_tracking_release()
	promise = null

	assert_false(is_instance_id_valid(promise_id), RELEASED)
	await get_tree().create_timer(0.1).timeout


func test_timeout_ignores_timer_after_early_release() -> void:
	var promise := GdbPromise.timeout(0.05)
	var promise_id := promise.get_instance_id()

	promise.resolve("done")
	await _flush_tracking_release()
	promise = null

	assert_false(is_instance_id_valid(promise_id), RELEASED)
	await get_tree().create_timer(0.1).timeout


func test_signal_promise_ignores_emission_after_release() -> void:
	var promise := GdbPromise.to_promise(_emitter.succeeded)
	var promise_id := promise.get_instance_id()

	promise.reject("cancelled")
	await _flush_tracking_release()
	promise = null
	assert_false(is_instance_id_valid(promise_id), RELEASED)

	_emitter.succeeded.emit("late")


func test_callable_promise_ignores_completion_after_release() -> void:
	var promise := GdbPromise.to_promise(_await_gate)
	var promise_id := promise.get_instance_id()

	promise.reject("cancelled")
	await _flush_tracking_release()
	promise = null
	assert_false(is_instance_id_valid(promise_id), RELEASED)

	_release_gate.emit()


func test_then_ignores_source_resolution_after_release() -> void:
	var source := _new_pending()
	var derived := source.then(_identity)
	var derived_id := derived.get_instance_id()

	derived.reject("cancelled")
	await _flush_tracking_release()
	derived = null
	assert_false(is_instance_id_valid(derived_id), RELEASED)

	source.resolve("late")


func test_then_ignores_suspended_callback_after_release() -> void:
	var source := _new_pending()
	var derived := source.then(_await_gate_with_value)
	source.resolve("value")
	var derived_id := derived.get_instance_id()

	derived.reject("cancelled")
	await _flush_tracking_release()
	derived = null
	assert_false(is_instance_id_valid(derived_id), RELEASED)

	_release_gate.emit()


func test_then_ignores_returned_promise_settlement_after_release() -> void:
	var source := _new_pending()
	var returned := _new_pending()
	var derived := source.then(func(_value: Variant) -> GdbPromise: return returned)
	source.resolve("value")
	var derived_id := derived.get_instance_id()

	derived.reject("cancelled")
	await _flush_tracking_release()
	derived = null
	assert_false(is_instance_id_valid(derived_id), RELEASED)

	returned.resolve("late")


func test_catch_ignores_source_rejection_after_release() -> void:
	var source := _new_pending()
	var derived := source.catch(_identity)
	var derived_id := derived.get_instance_id()

	derived.reject("cancelled")
	await _flush_tracking_release()
	derived = null
	assert_false(is_instance_id_valid(derived_id), RELEASED)

	source.reject("late")


func test_catch_ignores_suspended_callback_after_release() -> void:
	var source := _new_pending()
	var derived := source.catch(_await_gate_with_value)
	source.reject("reason")
	var derived_id := derived.get_instance_id()

	derived.reject("cancelled")
	await _flush_tracking_release()
	derived = null
	assert_false(is_instance_id_valid(derived_id), RELEASED)

	_release_gate.emit()


func test_all_ignores_input_resolution_after_release() -> void:
	var first := _new_pending()
	var second := _new_pending()
	var derived := GdbPromise.all([first, second])
	var derived_id := derived.get_instance_id()

	derived.reject("cancelled")
	await _flush_tracking_release()
	derived = null
	assert_false(is_instance_id_valid(derived_id), RELEASED)

	first.resolve("late")
	second.resolve("late")


func test_all_ignores_input_rejection_after_release() -> void:
	var first := _new_pending()
	var second := _new_pending()
	var derived := GdbPromise.all([first, second])
	var derived_id := derived.get_instance_id()

	derived.reject("cancelled")
	await _flush_tracking_release()
	derived = null
	assert_false(is_instance_id_valid(derived_id), RELEASED)

	first.reject("late")
	second.resolve("late")


func test_race_ignores_input_settlement_after_release() -> void:
	var first := _new_pending()
	var second := _new_pending()
	var derived := GdbPromise.race([first, second])
	var derived_id := derived.get_instance_id()

	derived.reject("cancelled")
	await _flush_tracking_release()
	derived = null
	assert_false(is_instance_id_valid(derived_id), RELEASED)

	first.resolve("late")
	second.reject("late")


func test_all_releases_inputs_after_settlement() -> void:
	var first := _new_pending()
	var second := _new_pending()
	var first_id := first.get_instance_id()
	var second_id := second.get_instance_id()
	var combined := GdbPromise.all([first, second])

	first.resolve(1)
	second.resolve(2)
	assert_eq(combined.value, [1, 2])
	await _flush_tracking_release()
	first = null
	second = null

	assert_false(is_instance_id_valid(first_id), "First input must be released")
	assert_false(is_instance_id_valid(second_id), "Second input must be released")


func test_race_releases_inputs_after_settlement() -> void:
	var first := _new_pending()
	var second := _new_pending()
	var first_id := first.get_instance_id()
	var second_id := second.get_instance_id()
	var raced := GdbPromise.race([first, second])

	first.resolve(1)
	second.resolve(2)
	assert_eq(raced.value, 1)
	await _flush_tracking_release()
	first = null
	second = null

	assert_false(is_instance_id_valid(first_id), "First input must be released")
	assert_false(is_instance_id_valid(second_id), "Second input must be released")


func test_from_signals_disconnects_failure_when_success_emits() -> void:
	var promise := GdbPromise.from_signals(_emitter.succeeded, _emitter.failed)
	var promise_id := promise.get_instance_id()

	_emitter.succeeded.emit("value")

	assert_true(promise.is_resolved)
	assert_eq(promise.value, "value")
	assert_eq(_emitter.succeeded.get_connections().size(), 0)
	assert_eq(_emitter.failed.get_connections().size(), 0)
	await _flush_tracking_release()
	promise = null
	assert_false(is_instance_id_valid(promise_id), RELEASED)
	_emitter.failed.emit("late")


func test_from_signals_disconnects_success_when_failure_emits() -> void:
	var promise := GdbPromise.from_signals(_emitter.succeeded, _emitter.failed)
	var promise_id := promise.get_instance_id()

	_emitter.failed.emit("reason")

	assert_true(promise.is_rejected)
	assert_eq(promise.value, "reason")
	assert_eq(_emitter.succeeded.get_connections().size(), 0)
	assert_eq(_emitter.failed.get_connections().size(), 0)
	await _flush_tracking_release()
	promise = null
	assert_false(is_instance_id_valid(promise_id), RELEASED)
	_emitter.succeeded.emit("late")


func test_from_signals_disconnects_both_signals_on_external_settlement() -> void:
	var promise := GdbPromise.from_signals(_emitter.succeeded, _emitter.failed)
	var promise_id := promise.get_instance_id()

	promise.reject("cancelled")

	assert_eq(_emitter.succeeded.get_connections().size(), 0)
	assert_eq(_emitter.failed.get_connections().size(), 0)
	await _flush_tracking_release()
	promise = null
	assert_false(is_instance_id_valid(promise_id), RELEASED)
	_emitter.succeeded.emit("late")
	_emitter.failed.emit("late")


func test_from_signals_without_failure_signal_disconnects_on_external_settlement() -> void:
	var promise := GdbPromise.from_signals(_emitter.succeeded)

	promise.resolve("cancelled")

	assert_eq(_emitter.succeeded.get_connections().size(), 0)
	assert_eq(promise.value, "cancelled")


func test_from_signals_tolerates_freed_signal_owner() -> void:
	var emitter := SignalEmitter.new()
	var emitter_id := emitter.get_instance_id()
	var promise := GdbPromise.from_signals(emitter.succeeded, emitter.failed)
	emitter = null
	assert_false(is_instance_id_valid(emitter_id), "Emitter must be released")

	promise.reject("cancelled")

	assert_true(promise.is_rejected)
	assert_eq(promise.value, "cancelled")


func test_from_signals_accepts_argumentless_signals() -> void:
	var resolved := GdbPromise.from_signals(_emitter.done, _emitter.aborted)
	_emitter.done.emit()
	var rejected := GdbPromise.from_signals(_emitter.done, _emitter.aborted)
	_emitter.aborted.emit()

	assert_true(resolved.is_resolved)
	assert_null(resolved.value)
	assert_true(rejected.is_rejected)
	assert_null(rejected.value)


func test_from_signals_settles_every_promise_on_a_shared_signal() -> void:
	var first := GdbPromise.from_signals(_emitter.succeeded, _emitter.failed)
	var second := GdbPromise.from_signals(_emitter.succeeded, _emitter.failed)

	_emitter.succeeded.emit("value")

	assert_eq(first.value, "value")
	assert_eq(second.value, "value")
	assert_eq(_emitter.failed.get_connections().size(), 0)


func _flush_tracking_release() -> void:
	await get_tree().process_frame
	await get_tree().process_frame


func _new_pending() -> GdbPromise:
	return GdbPromise.new(func(_resolve: Callable, _reject: Callable) -> void: pass)


func _identity(value: Variant) -> Variant:
	return value


func _await_gate() -> String:
	await _release_gate
	return "late"


func _await_gate_with_value(value: Variant) -> Variant:
	await _release_gate
	return value
