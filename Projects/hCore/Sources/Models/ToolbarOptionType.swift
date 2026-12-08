public enum ToolbarOptionType: Hashable, Codable, Equatable, Sendable {
    case crossSell(hasNewOffer: Bool)
    case firstVet
    case chat(hasUnread: Bool)
    case travelCertificate
    case insuranceEvidence
}
