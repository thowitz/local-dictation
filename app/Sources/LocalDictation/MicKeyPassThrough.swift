import Foundation

// MARK: - Mic key pass-through
//
// Some apps run their own dictation (Henry's composer, with live text and a
// spoken "send"). While one of them is frontmost, a mic-key press does not
// start local dictation: it is handed to that app as a distributed
// notification instead, and the app toggles its own dictation. Every other
// app keeps today's behaviour.
//
// Protocol (any app can adopt it, no permissions needed on either side):
//   name:   "com.local-dictation.mic-key-pressed"
//   object: the receiving app's bundle identifier (observe with your own)
//   userInfo: none
// One notification per physical press. In Hold to Talk mode the release is
// swallowed: the receiving app treats every press as a toggle.

/// Persisted list of bundle ids that receive the mic key instead of local dictation.
enum MicKeyPassThroughApps {
    static let preferenceKey = "micKeyPassThroughBundleIDs"

    /// Henry Mac (Prod) and Henry Dev.
    static let henryProd = "com.thowitz.henry.mac"
    static let henryDev = "com.thowitz.henry.mac.dev"
    static let defaults: [String] = [henryProd, henryDev]

    /// Missing preference → Henry Prod and Dev. An explicit empty list stays empty.
    static func read(from store: UserDefaults) -> [String] {
        guard let raw = store.array(forKey: preferenceKey) else { return defaults }
        var seen = Set<String>()
        return raw.compactMap { $0 as? String }
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    static func write(_ ids: [String], to store: UserDefaults) {
        store.set(ids, forKey: preferenceKey)
    }

    /// Adds or removes one bundle id, keeping the rest in order.
    static func toggle(_ id: String, in store: UserDefaults) {
        var ids = read(from: store)
        if let index = ids.firstIndex(of: id) {
            ids.remove(at: index)
        } else {
            ids.append(id)
        }
        write(ids, to: store)
    }

    static func reset(in store: UserDefaults) {
        store.removeObject(forKey: preferenceKey)
    }

    /// Menu title for a bundle id: the installed app's name when known.
    static func displayName(for id: String) -> String {
        switch id {
        case henryProd: return "Henry"
        case henryDev: return "Henry Dev"
        default: return id
        }
    }
}

/// Where one mic-key press goes.
enum MicKeyRoute: Equatable, Sendable {
    /// Local dictation handles it (today's behaviour).
    case local
    /// Hand the press to this app; local dictation stays out of it.
    case passThrough(bundleID: String)
}

/// Decides each press's route on key-down and latches it, so the matching
/// release goes to the same place (a Hold to Talk release after a pass-through
/// must not end a local hold, and vice versa).
struct MicKeyRouter: Equatable, Sendable {
    private var passedThroughDown = false

    /// The routing decision alone.
    /// - A local session already in flight (listening, flushing, or queued to
    ///   start) keeps the key, so a press can always stop what it started,
    ///   even after switching to a pass-through app.
    static func route(
        frontmostBundleID: String?,
        passThrough: [String],
        localSessionInFlight: Bool
    ) -> MicKeyRoute {
        guard !localSessionInFlight,
              let id = frontmostBundleID,
              passThrough.contains(id)
        else { return .local }
        return .passThrough(bundleID: id)
    }

    /// Key-down. Returns nil for a repeated down while a passed-through key is still held.
    mutating func keyDown(
        frontmostBundleID: String?,
        passThrough: [String],
        localSessionInFlight: Bool
    ) -> MicKeyRoute? {
        if passedThroughDown { return nil }
        let route = Self.route(
            frontmostBundleID: frontmostBundleID,
            passThrough: passThrough,
            localSessionInFlight: localSessionInFlight
        )
        if case .passThrough = route { passedThroughDown = true }
        return route
    }

    /// Key-up. True when it belongs to a passed-through press (swallow it).
    mutating func keyUp() -> Bool {
        guard passedThroughDown else { return false }
        passedThroughDown = false
        return true
    }

    mutating func reset() {
        passedThroughDown = false
    }
}

/// Posts the pass-through signal.
enum MicKeyPassThroughSignal {
    static let name = Notification.Name("com.local-dictation.mic-key-pressed")

    static func post(
        to bundleID: String,
        center: DistributedNotificationCenter = .default()
    ) {
        // deliverImmediately: the receiver is frontmost, but its delivery must
        // not wait on any suspension state.
        center.postNotificationName(
            name,
            object: bundleID,
            userInfo: nil,
            deliverImmediately: true
        )
    }
}
