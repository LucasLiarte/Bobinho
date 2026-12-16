import AppIntents

/// Os cuidados que dá pra fazer com o Bobinho.
enum CareAction: String, Codable, CaseIterable, AppEnum {
    case feed, pet, bath, sleep

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Cuidado"

    static var caseDisplayRepresentations: [CareAction: DisplayRepresentation] = [
        .feed: "Dar comida",
        .pet: "Fazer carinho",
        .bath: "Dar banho",
        .sleep: "Pôr pra dormir",
    ]

    var label: String {
        switch self {
        case .feed: return "Comida"
        case .pet: return "Carinho"
        case .bath: return "Banho"
        case .sleep: return "Dormir"
        }
    }

    var emoji: String {
        switch self {
        case .feed: return "🍓"
        case .pet: return "💛"
        case .bath: return "🫧"
        case .sleep: return "🌙"
        }
    }

    var pastTense: String {
        switch self {
        case .feed: return "deu comidinha"
        case .pet: return "fez carinho"
        case .bath: return "deu banho"
        case .sleep: return "pôs pra dormir"
        }
    }
}
