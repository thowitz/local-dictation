import Foundation
import Testing
@testable import LocalDictation

@Suite("MicKeyPassThrough")
struct MicKeyPassThroughTests {
    private let henry = MicKeyPassThroughApps.henryProd
    private let henryDev = MicKeyPassThroughApps.henryDev
    private let list = MicKeyPassThroughApps.defaults

    private func isolatedDefaults() -> UserDefaults {
        let name = "LocalDictation.MicKeyPassThroughTests.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: name) else {
            Issue.record("Failed to create isolated UserDefaults suite \(name)")
            return UserDefaults.standard
        }
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    // MARK: Routing decision

    @Test("Henry Prod and Dev in front get the press")
    func henryFrontmostPassesThrough() {
        #expect(MicKeyRouter.route(frontmostBundleID: henry, passThrough: list, localSessionInFlight: false)
            == .passThrough(bundleID: henry))
        #expect(MicKeyRouter.route(frontmostBundleID: henryDev, passThrough: list, localSessionInFlight: false)
            == .passThrough(bundleID: henryDev))
    }

    @Test("Any other app, or none, stays local")
    func otherAppsStayLocal() {
        #expect(MicKeyRouter.route(frontmostBundleID: "com.apple.TextEdit", passThrough: list, localSessionInFlight: false) == .local)
        #expect(MicKeyRouter.route(frontmostBundleID: nil, passThrough: list, localSessionInFlight: false) == .local)
        // The share extension's id is not Henry's app.
        #expect(MicKeyRouter.route(frontmostBundleID: "com.thowitz.henry.mac.share", passThrough: list, localSessionInFlight: false) == .local)
    }

    @Test("A local session in flight keeps the key, so the press can stop it")
    func localSessionKeepsKey() {
        #expect(MicKeyRouter.route(frontmostBundleID: henry, passThrough: list, localSessionInFlight: true) == .local)
    }

    @Test("An emptied list routes everything locally")
    func emptyListIsLocal() {
        #expect(MicKeyRouter.route(frontmostBundleID: henry, passThrough: [], localSessionInFlight: false) == .local)
    }

    // MARK: Press latch

    @Test("One pass-through press: repeats and its release are swallowed")
    func passThroughLatch() {
        var router = MicKeyRouter()
        #expect(router.keyDown(frontmostBundleID: henry, passThrough: list, localSessionInFlight: false)
            == .passThrough(bundleID: henry))
        // Auto-repeat while held: no second signal.
        #expect(router.keyDown(frontmostBundleID: henry, passThrough: list, localSessionInFlight: false) == nil)
        #expect(router.keyUp() == true)
        // Next press signals again (one press = one toggle).
        #expect(router.keyDown(frontmostBundleID: henry, passThrough: list, localSessionInFlight: false)
            == .passThrough(bundleID: henry))
        #expect(router.keyUp() == true)
    }

    @Test("A local press's release goes to the local interpreter")
    func localReleaseNotSwallowed() {
        var router = MicKeyRouter()
        #expect(router.keyDown(frontmostBundleID: "com.apple.Notes", passThrough: list, localSessionInFlight: false) == .local)
        #expect(router.keyUp() == false)
    }

    @Test("Reset clears a held pass-through press")
    func resetClears() {
        var router = MicKeyRouter()
        _ = router.keyDown(frontmostBundleID: henry, passThrough: list, localSessionInFlight: false)
        router.reset()
        #expect(router.keyUp() == false)
    }

    // MARK: Preference

    @Test("Missing preference defaults to Henry Prod and Dev")
    func defaultList() {
        #expect(MicKeyPassThroughApps.read(from: isolatedDefaults()) == [henry, henryDev])
    }

    @Test("Toggle removes and re-adds; an empty list stays empty; reset restores")
    func toggleAndReset() {
        let defaults = isolatedDefaults()
        MicKeyPassThroughApps.toggle(henryDev, in: defaults)
        #expect(MicKeyPassThroughApps.read(from: defaults) == [henry])
        MicKeyPassThroughApps.toggle(henry, in: defaults)
        #expect(MicKeyPassThroughApps.read(from: defaults) == [])
        MicKeyPassThroughApps.toggle("com.example.Other", in: defaults)
        #expect(MicKeyPassThroughApps.read(from: defaults) == ["com.example.Other"])
        MicKeyPassThroughApps.reset(in: defaults)
        #expect(MicKeyPassThroughApps.read(from: defaults) == [henry, henryDev])
    }

    @Test("Junk and duplicates in the stored list are dropped")
    func sanitises() {
        let defaults = isolatedDefaults()
        defaults.set([henry, 42, " ", henry, "com.example.X"], forKey: MicKeyPassThroughApps.preferenceKey)
        #expect(MicKeyPassThroughApps.read(from: defaults) == [henry, "com.example.X"])
    }

    // MARK: Signal

    @Test("The signal reaches an observer of the target bundle id only")
    func signalDelivered() async throws {
        let center = DistributedNotificationCenter.default()
        let target = "com.local-dictation.tests.\(UUID().uuidString)"
        final class Box: @unchecked Sendable { var hits = 0; var others = 0 }
        let box = Box()
        let mine = center.addObserver(forName: MicKeyPassThroughSignal.name, object: target, queue: .main) { _ in
            box.hits += 1
        }
        let other = center.addObserver(forName: MicKeyPassThroughSignal.name, object: target + ".other", queue: .main) { _ in
            box.others += 1
        }
        defer {
            center.removeObserver(mine)
            center.removeObserver(other)
        }
        MicKeyPassThroughSignal.post(to: target)
        for _ in 0..<40 where box.hits == 0 {
            try await Task.sleep(for: .milliseconds(50))
        }
        #expect(box.hits == 1)
        #expect(box.others == 0)
    }
}
