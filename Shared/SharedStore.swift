import Foundation

/// O que o app e o widget dividem no próprio iPhone (código do casal, seu nome, último estado).
enum SharedStore {
    static let appGroup = "group.com.bobinho.app"

    static var defaults: UserDefaults { UserDefaults(suiteName: appGroup) ?? .standard }

    static var code: String? {
        get { defaults.string(forKey: "code") }
        set { defaults.set(newValue, forKey: "code") }
    }

    static var myName: String? {
        get { defaults.string(forKey: "myName") }
        set { defaults.set(newValue, forKey: "myName") }
    }

    static var cachedPet: PetState? {
        get {
            guard let data = defaults.data(forKey: "pet") else { return nil }
            return try? JSONCoding.decoder.decode(PetState.self, from: data)
        }
        set {
            defaults.set(newValue.flatMap { try? JSONCoding.encoder.encode($0) }, forKey: "pet")
        }
    }
}
