import ActivityKit

struct E92Attributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var water: Int?
        var count: Int
        var oil: Int? = nil
        var fuel: Int? = nil
        var consumption: Double? = nil
    }
}
