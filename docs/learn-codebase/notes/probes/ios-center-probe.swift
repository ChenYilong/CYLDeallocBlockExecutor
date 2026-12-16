// Temporary probe for F8 and the key spaces. In a scratch copy, add to Tests/LifecycleTests/main.swift,
// call runProbe() at the start of runTests, then run Tests/run-lifecycle-tests.sh and read the PROBE lines.
func runProbe() {
    CYLLifecycleCenter.reset()
    var calls: [String] = []
    CYLLifecycleCenter.addCallback(for: .didEnterScreen) { _, _, _ in
        calls.append("A")
        CYLLifecycleCenter.cancelCallback(key: "probe.b")
    }
    CYLLifecycleCenter.addCallback(for: .didEnterScreen, key: "probe.b") { _, _, _ in calls.append("B") }
    let one = NSObject()
    one.cylFireDerived(.didEnterScreen)
    print("PROBE F8 first dispatch: \(calls)")
    calls = []
    one.cylFireDerived(.didEnterScreen)
    print("PROBE F8 second dispatch: \(calls)")
    CYLLifecycleCenter.reset()
    calls = []
    let two = NSObject()
    two.cylAddLifecycleCallback(for: .didEnterScreen, key: "probe.k") { _, _, _ in calls.append("lifecycle") }
    two.cylAddLifecycleCallback(forCustomEvent: "probe.event", key: "probe.k") { _, _, _ in calls.append("custom") }
    two.cylFireDerived(.didEnterScreen)
    two.cylPostLifecycleEvent("probe.event")
    print("PROBE B same key, lifecycle then custom: \(calls)")
}
