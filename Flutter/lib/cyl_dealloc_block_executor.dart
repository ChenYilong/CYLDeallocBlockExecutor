/// Lifecycle and teardown blocks for any object, aligned with the iOS
/// `CYLDeallocBlockExecutor` API (see `docs/Cross-Platform-API.md`).
library;

export 'src/lifecycle_center.dart';
export 'src/lifecycle_event.dart';
export 'src/lifecycle_log.dart';
export 'src/lifecycle_mixin.dart';
export 'src/lifecycle_registry.dart' hide forwardToHost;
export 'src/weak_object_container.dart';
export 'src/web_page.dart';
