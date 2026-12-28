import TobanKit

/// What a new apartment can start with. The same as in the Android app, see
/// `buildTemplateRolesConfig` in lib/views/wg_selection.dart.
///
/// The names are saved in the language of whoever creates the apartment.
enum Template {
    static var roles: [Role] {
        [
            Role(
                name: String(localized: "Garbage Master"), icon: 0xe1b9,
                chores: [
                    Chore(name: String(localized: "Plastic waste"), icon: 0xf055a),
                    Chore(name: String(localized: "Residual waste"), icon: 0xe1bb),
                    Chore(name: String(localized: "Organic waste"), icon: 0xf04d4),
                    Chore(name: String(localized: "Paper waste"), icon: 0xf0541),
                    Chore(name: String(localized: "Glass waste"), icon: 0xe6f1),
                    Chore(name: String(localized: "Return bottles"), icon: 0xe391),
                ]),
            Role(
                name: String(localized: "Bathroom Master"), icon: 0xe0cf,
                chores: [
                    Chore(name: String(localized: "Clean mirrors"), icon: 0xe167),
                    Chore(name: String(localized: "Clean sink"), icon: 0xe6cd),
                    Chore(name: String(localized: "Clean bath"), icon: 0xe0cf),
                    Chore(name: String(localized: "Clean toilet"), icon: 0xe6dc),
                    Chore(name: String(localized: "Wipe dust on shelf and surfaces"), icon: 0xe167),
                    Chore(name: String(localized: "Change carpet"), icon: 0xe36d),
                    Chore(name: String(localized: "Change towel"), icon: 0xe20e),
                    Chore(name: String(localized: "Take out bathroom waste"), icon: 0xe1bb),
                ]),
            Role(
                name: String(localized: "Kitchen Chef"), icon: 0xe19c,
                chores: [
                    Chore(name: String(localized: "Clean (glass) surfaces, including table"), icon: 0xe167),
                    Chore(name: String(localized: "Clean stove and oven"), icon: 0xe3e6),
                    Chore(name: String(localized: "Empty and clean fridge"), icon: 0xe35e),
                    Chore(name: String(localized: "Wash cloths, towel and carpet"), icon: 0xe398),
                ]),
            Role(
                name: String(localized: "Vacuumator"), icon: 0xe167,
                chores: [
                    Chore(name: String(localized: "Vacuum kitchen"), icon: 0xe19c),
                    Chore(name: String(localized: "Vacuum bathroom"), icon: 0xe0cf),
                    Chore(name: String(localized: "Vacuum living room"), icon: 0xe6e1),
                    Chore(name: String(localized: "Vacuum stairs"), icon: 0xe5f8),
                    Chore(name: String(localized: "Vacuum corridor"), icon: 0xe3da),
                    Chore(name: String(localized: "Wipe floor"), icon: 0xf05a2),
                ]),
        ]
    }
}
