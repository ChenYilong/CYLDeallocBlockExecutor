# Hand-over for a macOS session: weak object container on iOS

**Done on 2026-12-25** (pull request 101). What was built and where it differs from the other platforms: [Cross-Platform-API.md](../../Cross-Platform-API.md), "Weak object container". The text below is the hand-over as written.

Written 2026-12-12 by the Windows session (branch `feat/weak-object-container`). Windows sessions do not write iOS code. Nothing below is written or compiled yet.

## What the other platforms have now

See [Cross-Platform-API.md](../../Cross-Platform-API.md), "Weak object container", and the task log entry of 2026-12-12 in [Lifecycle-Callbacks.md](../../Lifecycle-Callbacks.md).

## Proposal for iOS (the macOS session decides the final names, by `.agents/skills/cyl-naming/SKILL.md`)

1. `public final class CYLWeakObjectContainer<T: AnyObject>` with `public private(set) weak var target: T?`, `isAlive`, `refersTo(_:)`. A plain class, not an `NSProxy`: no `forwardingTargetForSelector:`, no `forwardInvocation:`. For Objective-C callers, a non-generic `@objc(CYLWeakObjectContainer)` form may be needed: check what the Objective-C consumer test can import.
2. On `NSObject`: `cylSetWeakObject(_:forKey:)` and `cylWeakObject(forKey:)`, stored as containers in one associated dictionary (`OBJC_ASSOCIATION_RETAIN`), under the lock that `CYLCallbackModel` already uses.
3. No "torn down" rule is needed: `weak` becomes nil at `dealloc`. Decide and test what `target` gives inside a dealloc callback of the same object (a `weak` load of a deallocating object gives nil; the other platforms still give the object during the teardown blocks). Write the difference into the documents if it stays.

## Why not copy the QMUI class as it is (from reading its code; not run)

- After the object is gone, `methodSignatureForSelector:` answers with the signature of `init`, and `forwardInvocation:` writes back one null pointer. A caller of a method that returns a struct or a floating-point number then reads a value nobody set.
- `hash` and `isEqual:` are forwarded. When the object goes, the hash of the container changes to 0, so a container inside an `NSSet` or used as an `NSDictionary` key can no longer be found or removed.
- `class`, `isKindOfClass:` and `description` are forwarded too, which hides the container in the debugger.

## Checks to add

- `Tests/LifecycleTests/main.swift`: target nil after the object is released; the container stays in a `Set` after that; weak object by key set, replaced, removed; the owner's keys are released with the owner; no retain cycle when two objects store each other weakly.
- `Tests/LifecycleTests/CYLObjCCompatTests.m`: the Objective-C names, if any are exported.
- `bash Tests/run-local-ci.sh <head>`, and the result as a pull request comment (rule `ci-cd`).

## After iOS is done

Add the iOS column to the section in `Cross-Platform-API.md`, then decide with the owner whether the rows join the scored table.
