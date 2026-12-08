import Foundation

extension PaymentProvider {
    /// Maps the provider name the backend sends (`"trustly"`, `"swish"`, `"kivra"`, …) to a `PaymentProvider`.
    public static func from(providerString: String?) -> PaymentProvider {
        guard let provider = providerString?.lowercased() else { return .unknown }
        if provider == "kivra" || provider == "invoice" {
            return .invoice
        } else if provider.hasPrefix("trustly") {
            return .trustly
        } else if provider == "swish" || provider.contains("swish") {
            return .swish
        } else if provider == "nordea" {
            return .nordea
        } else {
            return .unknown
        }
    }
}
