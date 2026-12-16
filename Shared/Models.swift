import Foundation

/// Como o Bobinho está se sentindo.
enum Mood: String, Codable, Hashable {
    case happy, ok, hungry, sleepy, lonely, dirty, sad

    var title: String {
        switch self {
        case .happy: return "tá feliz da vida"
        case .ok: return "tá de boa"
        case .hungry: return "tá com fome"
        case .sleepy: return "tá com sono"
        case .lonely: return "quer carinho"
        case .dirty: return "tá sujinho"
        case .sad: return "tá tristinho"
        }
    }

    var emoji: String {
        switch self {
        case .happy: return "🥰"
        case .ok: return "🙂"
        case .hungry: return "🍓"
        case .sleepy: return "😴"
        case .lonely: return "🥺"
        case .dirty: return "🫧"
        case .sad: return "😢"
        }
    }
}

/// Quanto cada necessidade cai por hora. Tem que bater com supabase/schema.sql.
enum Decay {
    static let hunger = 4.0
    static let energy = 3.0
    static let love = 3.0
    static let clean = 2.0
}

struct PetState: Codable, Hashable {
    var code: String
    var name: String
    var hunger: Double
    var energy: Double
    var love: Double
    var clean: Double
    var updatedAt: Date
    var lastAction: String?
    var lastActor: String?
    var lastActionAt: Date?

    /// O estado do Bobinho num certo momento, já descontando o tempo que passou.
    func decayed(at date: Date = Date()) -> PetState {
        let hours = max(0, date.timeIntervalSince(updatedAt) / 3600)
        var p = self
        p.hunger = max(0, hunger - Decay.hunger * hours)
        p.energy = max(0, energy - Decay.energy * hours)
        p.love = max(0, love - Decay.love * hours)
        p.clean = max(0, clean - Decay.clean * hours)
        p.updatedAt = max(date, updatedAt)
        return p
    }

    var lowest: Double { min(hunger, energy, love, clean) }

    var mood: Mood {
        if lowest < 15 { return .sad }
        if lowest >= 70 { return .happy }
        if lowest >= 45 { return .ok }
        if hunger == lowest { return .hungry }
        if energy == lowest { return .sleepy }
        if love == lowest { return .lonely }
        return .dirty
    }

    /// Ex.: "Lucas deu comidinha 🍓"
    var lastActionText: String? {
        guard let action = lastAction.flatMap(CareAction.init(rawValue:)) else { return nil }
        let who = (lastActor?.isEmpty == false) ? lastActor! : "Alguém"
        return "\(who) \(action.pastTense) \(action.emoji)"
    }

    static let preview = PetState(
        code: "ABC123", name: "Bobinho",
        hunger: 80, energy: 60, love: 90, clean: 70,
        updatedAt: Date(), lastAction: "feed", lastActor: "Você", lastActionAt: Date()
    )
}
