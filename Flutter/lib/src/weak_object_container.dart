import 'lifecycle_registry.dart';

/// Holds one object weakly inside a box that can be stored strongly: in a
/// field, a map, a closure.
///
/// [target] is the object, or null once it is gone. Gone means collected by the
/// garbage collector, or torn down: when the object is an owner whose teardown
/// blocks ran ([LifecycleRegistry.runDealloc], from `dispose`), the box reports
/// null from then on, without waiting for the garbage collector, as a `weak`
/// reference does on iOS after `dealloc`.
///
/// The box is a plain holder: it forwards nothing to the object, and it keeps
/// the identity `==` / `hashCode` of [Object], so it can be a member of a set
/// or a key of a map for its whole life.
///
/// As with [WeakReference], the object cannot be a number, a string, a bool, a
/// record or null.
class WeakObjectContainer<T extends Object> {
  WeakObjectContainer(T target) : _ref = WeakReference<T>(target);

  final WeakReference<T> _ref;

  /// The object, or null once it was collected or torn down.
  T? get target {
    final o = _ref.target;
    if (o == null || LifecycleRegistry.isOwnerTornDown(o)) return null;
    return o;
  }

  /// True while [target] is an object.
  bool get isAlive => target != null;

  /// True when the box holds [other] (by identity); false once the object is
  /// gone.
  bool refersTo(Object? other) => other != null && identical(target, other);
}
