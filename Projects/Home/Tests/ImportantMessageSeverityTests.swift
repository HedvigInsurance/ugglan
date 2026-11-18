import Foundation
import Testing

@testable import Home

struct ImportantMessageSeverityTests {
    @Test
    func importantMessageEncodedWithoutSeverityDecodesAsWarning() throws {
        let json = Data(#"{"id":"1","message":"m"}"#.utf8)

        let message = try JSONDecoder().decode(ImportantMessage.self, from: json)

        #expect(message.id == "1")
        #expect(message.message == "m")
        #expect(message.linkInfo == nil)
        #expect(message.severity == .warning)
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
