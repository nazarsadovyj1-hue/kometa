import Foundation

enum Config {
    /// API ID с https://my.telegram.org → API development tools
    static let apiId: Int = 0

    /// API Hash с https://my.telegram.org → API development tools
    static let apiHash: String = ""

    static var isConfigured: Bool {
        apiId != 0 && !apiHash.isEmpty
    }
}
