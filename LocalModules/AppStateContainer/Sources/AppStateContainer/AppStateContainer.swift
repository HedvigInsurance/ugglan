import Foundation
import Observation
import SwiftUI

@MainActor
public protocol AppStore: AnyObject, Observable, Sendable {
    init()
}

@MainActor
public protocol PersistableAppStore: AppStore {
    associatedtype Snapshot: Codable & Sendable
    var snapshot: Snapshot { get }
    func apply(snapshot: Snapshot)
}

@MainActor
public final class AppStateContainer {
    private var stores: [ObjectIdentifier: AnyObject] = [:]
    private var persistedStores: Set<ObjectIdentifier> = []
    private var pendingWrites: [ObjectIdentifier: Task<Void, Never>] = [:]

    public nonisolated init() {}

    public func get<S: AppStore>() -> S {
        get(S.self)
    }

    public func get<S: AppStore>(_: S.Type) -> S {
        let key = ObjectIdentifier(S.self)
        if let existing = stores[key] as? S {
            return existing
        }
        let store = S()
        stores[key] = store
        attachPersistence(store)
        return store
    }

    public func register<S: AppStore>(_ store: S) {
        let key = ObjectIdentifier(S.self)
        persistedStores.remove(key)
        pendingWrites[key]?.cancel()
        pendingWrites[key] = nil
        stores[key] = store
        attachPersistence(store)
    }

    public func reset() {
        stores.removeAll()
        persistedStores.removeAll()
        pendingWrites.values.forEach { $0.cancel() }
        pendingWrites.removeAll()
    }

    public func clearPersistence(preserving preserved: [any AppStore.Type] = []) {
        let preservedNames = Set(preserved.map { String(describing: $0) })
        if preservedNames.isEmpty {
            try? FileManager.default.removeItem(at: Self.directory)
        } else {
            let contents =
                (try? FileManager.default.contentsOfDirectory(
                    at: Self.directory,
                    includingPropertiesForKeys: nil
                )) ?? []
            for file in contents where !preservedNames.contains(file.lastPathComponent) {
                try? FileManager.default.removeItem(at: file)
            }
        }
        // Also wipe the old PresentableStore directory so logged-out users don't keep
        // pre-migration snapshots on disk after `restore` has already drained them.
        // Preserved stores are new-directory-only, so no exclusions are needed here.
        try? FileManager.default.removeItem(at: Self.legacyDirectory)
    }

    private func attachPersistence<S: AppStore>(_ store: S) {
        guard let persistable = store as? any PersistableAppStore else { return }
        restore(persistable)
        observe(persistable)
    }

    /// The store still holds its initial values here, so its current snapshot is the per-property fallback a
    /// `@PersistableStore` decoder uses when one persisted value no longer decodes (see `decodePersisted`).
    private func restore<S: PersistableAppStore>(_ store: S) {
        let data =
            (try? Data(contentsOf: Self.url(for: S.self)))
            ?? (try? Data(contentsOf: Self.legacyURL(for: S.self)))
        let decoder = JSONDecoder()
        decoder.userInfo[.snapshotDefaults] = store.snapshot
        guard
            let data,
            let snapshot = try? decoder.decode(S.Snapshot.self, from: data)
        else { return }
        store.apply(snapshot: snapshot)
    }

    private func observe<S: PersistableAppStore>(_ store: S) {
        persistedStores.insert(ObjectIdentifier(S.self))
        track(store)
    }

    /// Writes a snapshot 250ms after the store settles.
    ///
    /// Reading `snapshot` inside the tracking scope subscribes to every property it is built from,
    /// which is exactly the set worth persisting - a `@Transient` property no longer schedules a
    /// write of bytes that cannot have changed. `withObservationTracking` reports one change and
    /// then stops, so this arms itself again each time.
    private func track<S: PersistableAppStore>(_ store: S) {
        let key = ObjectIdentifier(S.self)
        let url = Self.url(for: S.self)
        withObservationTracking { [weak store] in
            _ = store?.snapshot
        } onChange: { [weak self, weak store] in
            Task { @MainActor in
                guard let self, let store, self.persistedStores.contains(key) else { return }
                self.pendingWrites[key]?.cancel()
                self.pendingWrites[key] = Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(250))
                    guard !Task.isCancelled else { return }
                    let snapshot = store.snapshot
                    Task.detached(priority: .background) {
                        Self.persist(snapshot, to: url)
                    }
                }
                self.track(store)
            }
        }
    }

    private nonisolated static func persist<Snapshot: Encodable & Sendable>(_ snapshot: Snapshot, to url: URL) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? data.write(to: url)
    }

    nonisolated static var directory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("AppStateContainer")
    }

    nonisolated static func url<S: PersistableAppStore>(for _: S.Type) -> URL {
        directory.appendingPathComponent(String(describing: S.self))
    }

    nonisolated static var legacyDirectory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("PresentableStore")
    }

    nonisolated static func legacyURL<S: PersistableAppStore>(for _: S.Type) -> URL {
        legacyDirectory.appendingPathComponent(String(describing: S.self))
    }
}

@MainActor
public var globalAppStateContainer = AppStateContainer()

@MainActor
@propertyWrapper
public struct AppObservedObject<T: AppStore>: DynamicProperty {
    @State private var store: T
    public init() {
        _store = State(wrappedValue: globalAppStateContainer.get())
    }

    public var wrappedValue: T {
        store
    }

    public var projectedValue: Bindable<T> {
        Bindable(store)
    }
}

@propertyWrapper
@MainActor
public struct AppState<S: AppStore> {
    public var wrappedValue: S { globalAppStateContainer.get() }
    public init() {}
}

@attached(
    extension,
    conformances: PersistableAppStore,
    names: named(Snapshot),
    named(snapshot),
    named(apply)
)
public macro PersistableStore() =
    #externalMacro(module: "AppStateContainerMacros", type: "PersistableStoreMacro")

@attached(peer)
public macro Transient() =
    #externalMacro(module: "AppStateContainerMacros", type: "TransientMacro")

extension CodingUserInfoKey {
    /// A `Snapshot` with the values a store starts from. `AppStateContainer` sets it when restoring, and the
    /// decoder `@PersistableStore` generates reads it to fall back per property instead of failing as a whole.
    public static let snapshotDefaults = CodingUserInfoKey(rawValue: "AppStateContainer.snapshotDefaults")!
}

extension KeyedDecodingContainer {
    /// Decodes one persisted property, keeping the rest of the snapshot usable when this one has gone stale.
    ///
    /// Model changes (a new non-optional field, a renamed case) would otherwise fail the whole snapshot and
    /// reset every property of the store. An absent key for an optional property is `nil`, as synthesized
    /// `Decodable` has it; any other failure returns `fallback` when there is one and rethrows otherwise, so
    /// decoding without `.snapshotDefaults` stays strict.
    public func decodePersisted<T: Decodable>(_ type: T.Type, forKey key: Key, fallback: T?) throws -> T {
        do {
            return try decode(type, forKey: key)
        } catch {
            if case DecodingError.keyNotFound = error,
                let nilType = T.self as? any ExpressibleByNilLiteral.Type,
                let value = nilType.init(nilLiteral: ()) as? T
            {
                return value
            }
            if let fallback { return fallback }
            throw error
        }
    }
}
