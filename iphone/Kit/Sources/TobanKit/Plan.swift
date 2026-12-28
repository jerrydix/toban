/// Role, then chore, then whether it is done.
public typealias Ticks = [String: [String: Bool]]

public struct Chore: Codable, Equatable, Sendable {
    public var name: String

    /// See `Icon`.
    public var icon: Int?

    /// What it is called on the server. Differs from `name` between a rename
    /// and the save, which is how the server finds the chore's tick.
    let was: String

    public init(name: String, icon: Int?) {
        self.name = name
        self.icon = icon
        was = name
    }
}

public struct Role: Codable, Equatable, Sendable {
    public var name: String
    public var icon: Int?
    public var chores: [Chore]

    /// See `Chore.was`.
    let was: String

    public init(name: String, icon: Int?, chores: [Chore] = []) {
        self.name = name
        self.icon = icon
        self.chores = chores
        was = name
    }
}

/// The people in an apartment, as the server has them.
struct Member: Codable, Equatable {
    let id: String
    let user: String
    let name: String
    let active: Bool
}

/// What an apartment has agreed on, and what is done of it.
struct Plan: Codable, Equatable {
    let id: String
    let apartment: String
    var week: Int
    var ticks: Ticks

    /// The order matters: the rota goes by it.
    var roles: [Role]
    var algorithm: Algorithm
    let noRepeatWindow: Int
}

// MARK: - The way the server writes it

/// Skips what does not fit instead of failing altogether.
private struct Tolerant<Value: Decodable>: Decodable {
    let value: Value?
    init(from decoder: any Decoder) throws { value = try? Value(from: decoder) }
}

struct TicksRecord: Decodable {
    let ticks: Ticks

    init(from decoder: any Decoder) throws {
        let all = try [String: Tolerant<[String: Tolerant<Bool>]>](from: decoder)
        ticks = all.compactMapValues { $0.value?.mapValues { $0.value ?? false } }
    }
}

struct RoleRecord: Codable {
    struct Task: Codable {
        let name: String
        var was: String?
        let codePoint: Int?
        let fontFamily: String?
    }
    let name: String
    var was: String?
    let iconCodePoint: Int?
    let iconFontFamily: String?
    let tasks: [Task]?

    init(_ role: Role) {
        func font(_ icon: Int?) -> String? { icon == nil ? nil : "MaterialIcons" }
        name = role.name
        was = role.was
        iconCodePoint = role.icon
        iconFontFamily = font(role.icon)
        tasks = role.chores.map {
            Task(name: $0.name, was: $0.was, codePoint: $0.icon, fontFamily: font($0.icon))
        }
    }

    var role: Role {
        Role(name: name, icon: iconCodePoint, chores: (tasks ?? []).map { Chore(name: $0.name, icon: $0.codePoint) })
    }
}

struct PlanRecord: Decodable {
    struct Expand: Decodable {
        struct Apartment: Decodable { let name: String }
        let wg: Apartment?
    }
    let id: String
    let week: Int?
    let ticks: TicksRecord?
    let roles: [RoleRecord]?
    let algorithm: String?
    let noRepeatWindow: Int?
    let expand: Expand?

    var plan: Plan {
        Plan(
            id: id, apartment: expand?.wg?.name ?? "", week: week ?? -1, ticks: ticks?.ticks ?? [:],
            roles: (roles ?? []).map(\.role), algorithm: algorithm.flatMap(Algorithm.init) ?? .rotating,
            noRepeatWindow: noRepeatWindow ?? 1)
    }
}
