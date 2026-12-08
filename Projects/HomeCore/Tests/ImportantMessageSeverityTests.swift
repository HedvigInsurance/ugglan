import AppStateContainer
import Foundation
import Testing

@testable import HomeCore

extension HomeDependencySuite {
    @MainActor
    final class ImportantMessageSeverityTests {
        init() {
            globalAppStateContainer.clearPersistence()
        }

        /// A snapshot written before `severity` existed restores every other property; only the messages
        /// fall back to the store's default and are fetched again.
        @Test
        func restoringSnapshotWithMessageMissingSeverityKeepsOtherPropertiesAndDropsMessages() throws {
            let json = Data(
                #"{"importantMessages":[{"id":"1","message":"m"}],"showChatNotification":true}"#.utf8
            )
            let store = HomeStore()
            let decoder = JSONDecoder()
            decoder.userInfo[.snapshotDefaults] = store.snapshot

            store.apply(snapshot: try decoder.decode(HomeStore.Snapshot.self, from: json))

            #expect(store.importantMessages.isEmpty)
            #expect(store.showChatNotification)
        }

        /// Without the store's defaults to fall back to, a stale message still fails the decode.
        @Test
        func decodingSnapshotWithMessageMissingSeverityWithoutDefaultsThrows() {
            let json = Data(#"{"importantMessages":[{"id":"1","message":"m"}]}"#.utf8)

            #expect(throws: DecodingError.self) {
                try JSONDecoder().decode(HomeStore.Snapshot.self, from: json)
            }
        }

        @Test
        func importantMessageRoundTripsItsSeverity() throws {
            let message = ImportantMessage(id: "1", message: "m", linkInfo: nil, severity: .error)

            let decoded = try JSONDecoder().decode(ImportantMessage.self, from: JSONEncoder().encode(message))

            #expect(decoded == message)
        }

        @Test
        func eachGraphQLSeverityMapsToItsCaseAnythingElseToWarning() {
            #expect(ImportantMessageSeverity(graphQLValue: "INFO") == .info)
            #expect(ImportantMessageSeverity(graphQLValue: "WARNING") == .warning)
            #expect(ImportantMessageSeverity(graphQLValue: "ERROR") == .error)
            #expect(ImportantMessageSeverity(graphQLValue: "CRITICAL") == .warning)
            #expect(ImportantMessageSeverity(graphQLValue: "") == .warning)
        }
    }
}
