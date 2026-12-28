/// The picture of a role or a chore.
///
/// Stored is the number of one of Google's Material icons, which is what the
/// Android app and the website show. This app shows the one of Apple's symbols
/// that comes closest.
public struct Icon: Identifiable, Sendable {
    /// The number it is stored as.
    public let id: Int

    /// The name of Apple's symbol.
    public let symbol: String

    /// What VoiceOver says.
    public let name: String

    private init(_ id: Int, _ symbol: String, _ name: String) {
        self.id = id
        self.symbol = symbol
        self.name = name
    }

    /// All to choose from. The same as `pickerIcons` in
    /// lib/utils/chore_icons.dart, plus the ones the template uses.
    public static let all: [Icon] = [
        // Home and rooms
        Icon(0xe318, "house", "home"),
        Icon(0xe328, "house.lodge", "house"),
        Icon(0xe089, "building.2", "apartment"),
        Icon(0xe0da, "bed.double", "bedroom"),
        Icon(0xe6e1, "sofa", "living room"),
        Icon(0xe35e, "refrigerator", "kitchen"),
        Icon(0xe0ce, "sink", "bathroom"),
        Icon(0xe5a0, "shower", "shower"),
        Icon(0xe0cf, "bathtub", "bathtub"),
        Icon(0xe6dc, "toilet", "toilet"),
        Icon(0xe2d2, "door.garage.closed", "garage"),
        Icon(0xe0ca, "sun.max", "balcony"),
        Icon(0xe1fc, "door.left.hand.closed", "door"),
        Icon(0xe6f0, "window.casement", "window"),
        Icon(0xe5f8, "stairs", "stairs"),
        Icon(0xe3da, "door.left.hand.open", "hallway"),

        // Cleaning
        Icon(0xe167, "bubbles.and.sparkles", "cleaning"),
        Icon(0xe5d0, "hands.and.sparkles", "soap"),
        Icon(0xe6cd, "spigot", "wash hands"),
        Icon(0xe20d, "wind", "dry"),
        Icon(0xe54e, "cross.vial", "sanitizer"),
        Icon(0xf05a2, "drop", "water drop"),

        // Kitchen and food
        Icon(0xe532, "fork.knife", "cooking"),
        Icon(0xe2aa, "takeoutbag.and.cup.and.straw", "food bank"),
        Icon(0xe178, "cup.and.saucer", "coffee"),
        Icon(0xe2ca, "mug", "breakfast"),
        Icon(0xe3c2, "carrot", "lunch"),
        Icon(0xe1d0, "frying.pan", "dinner"),
        Icon(0xe3e6, "microwave", "microwave"),
        Icon(0xe0e0, "fanblades", "blender"),
        Icon(0xe19c, "oven", "countertop"),
        Icon(0xe538, "fork.knife.circle", "rice bowl"),
        Icon(0xe395, "basket", "grocery"),

        // Laundry
        Icon(0xe398, "washer", "laundry"),
        Icon(0xe34e, "dryer", "iron"),
        Icon(0xe20e, "tshirt", "dry cleaning"),
        Icon(0xe15d, "hanger", "wardrobe"),

        // Trash
        Icon(0xe1b9, "trash", "trash"),
        Icon(0xe1bb, "xmark.bin", "delete outline"),
        Icon(0xf055a, "arrow.3.trianglepath", "recycling"),
        Icon(0xf04d4, "leaf.circle", "compost"),
        Icon(0xe1ba, "arrow.up.trash", "garbage"),

        // Outdoors
        Icon(0xe6fb, "camera.macro", "yard"),
        Icon(0xe2e4, "laurel.leading", "grass"),
        Icon(0xe478, "tree", "park"),
        Icon(0xe41a, "mountain.2", "nature"),
        Icon(0xe217, "leaf", "eco"),
        Icon(0xf07a0, "leaf.arrow.circlepath", "leaf"),

        // Shopping and errands
        Icon(0xe59c, "cart", "shopping cart"),
        Icon(0xe59a, "bag", "shopping bag"),
        Icon(0xe60a, "storefront", "store"),
        Icon(0xe39e, "cross.case", "pharmacy"),
        Icon(0xe3c3, "envelope", "mail"),
        Icon(0xe34a, "shippingbox", "package"),
        Icon(0xe3a6, "truck.box", "delivery"),

        // People
        Icon(0xe491, "person", "person"),
        Icon(0xe2eb, "person.2", "group"),
        Icon(0xe257, "figure.2.and.child.holdinghands", "family"),
        Icon(0xe160, "figure.and.child.holdinghands", "child care"),
        Icon(0xe4a1, "pawprint", "pets"),

        // Tools and repair
        Icon(0xe116, "wrench.adjustable", "build"),
        Icon(0xe2f2, "wrench.and.screwdriver", "handyman"),
        Icon(0xe4d5, "pipe.and.drop", "plumbing"),
        Icon(0xe228, "powerplug", "electrical"),
        Icon(0xe189, "hammer", "construction"),

        // Home systems
        Icon(0xe037, "snowflake", "ac"),
        Icon(0xe28a, "fireplace", "fireplace"),
        Icon(0xe6d0, "water.waves", "water"),
        Icon(0xe37b, "lightbulb", "lightbulb"),
        Icon(0xe4e0, "bolt", "power"),
        Icon(0xe6e7, "wifi", "wifi"),
        Icon(0xe3ae, "lock", "lock"),
        Icon(0xe569, "shield", "security"),

        // Furniture
        Icon(0xe14d, "chair", "chair"),
        Icon(0xe0d7, "bed.double.circle", "bed"),
        Icon(0xf0584, "table.furniture", "table"),
        Icon(0xf079a, "lamp.desk", "desk"),

        // Everything else
        Icon(0xe5f9, "star", "star"),
        Icon(0xe25b, "heart", "favorite"),
        Icon(0xe159, "checkmark.circle", "check circle"),
        Icon(0xe646, "checkmark.seal", "task"),
        Icon(0xe556, "clock", "schedule"),
        Icon(0xe122, "calendar", "calendar"),
        Icon(0xe072, "alarm", "alarm"),
        Icon(0xe44f, "bell", "notification"),
        Icon(0xe28e, "flag", "flag"),
        Icon(0xe0f1, "bookmark", "bookmark"),
        Icon(0xe360, "tag", "label"),
        Icon(0xe6f2, "briefcase", "work"),
        Icon(0xe0b2, "dollarsign.circle", "money"),
        Icon(0xe481, "creditcard", "payment"),
        Icon(0xe1d7, "car", "car"),
        Icon(0xe1d2, "bicycle", "bike"),
        Icon(0xe4a2, "phone", "phone"),
        Icon(0xe185, "desktopcomputer", "computer"),
        Icon(0xe687, "tv", "tv"),
        Icon(0xe3dd, "book", "book"),
        Icon(0xe5e3, "sportscourt", "sports"),
        Icon(0xe149, "party.popper", "celebration"),
        Icon(0xe120, "birthday.cake", "cake"),
        Icon(0xe6c6, "hand.thumbsup", "volunteer"),
        Icon(0xe33c, "info.circle", "info"),
        Icon(0xe309, "questionmark.circle", "help"),
        Icon(0xe5d8, "sparkles", "spa"),
        Icon(0xe28d, "dumbbell", "fitness"),
        Icon(0xe389, "ticket", "local activity"),
        Icon(0xe349, "list.clipboard", "inventory"),
        Icon(0xe396, "cross", "hospital"),
        Icon(0xe3d9, "pills", "medication"),
        Icon(0xe38e, "car.side", "car wash"),
        Icon(0xf07a5, "heater.vertical", "heat"),

        // In the template
        Icon(0xf0541, "newspaper", "newspaper"),
        Icon(0xe6f1, "wineglass", "glass"),
        Icon(0xe391, "waterbottle", "bottle"),
        Icon(0xe36d, "square.3.layers.3d", "layers"),
        Icon(0xe645, "checklist", "chore"),
    ]

    /// What a chore gets that nobody has picked one for.
    public static let chore = all.last!

    private static let byID = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    /// The one stored as `id`. Another one stands in for those this version
    /// does not know.
    public static func stored(_ id: Int?) -> Icon? {
        id.map { byID[$0] ?? chore }
    }
}

extension Role {
    /// The name of Apple's symbol to show for it.
    public var symbol: String { Icon.stored(icon)?.symbol ?? "briefcase" }
}

extension Chore {
    /// The name of Apple's symbol to show for it.
    public var symbol: String { (Icon.stored(icon) ?? .chore).symbol }
}
