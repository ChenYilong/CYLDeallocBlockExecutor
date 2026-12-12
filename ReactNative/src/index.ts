export * from './types.ts';
export { LifecycleRegistry } from './registry.ts';
export { LifecycleCenter } from './center.ts';
export { LifecycleLog } from './log.ts';
export type { LogSink } from './log.ts';
export type { CenterOptions, KeyOptions } from './center.ts';
export type { AddOptions, CustomOptions, DeallocOptions } from './registry.ts';
export { LifecycleController, mountLifecycle, dispatchTouchStart, MEMORY_WARNING_EVENT } from './controller.ts';
export type { ControllerOptions, PlatformSources, TouchStart } from './controller.ts';
