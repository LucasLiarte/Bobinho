import AppIntents
import Foundation
import WidgetKit

/// Faz um cuidado e avisa widget e tela de bloqueio. Usado pelo app, pelo widget e pela Atividade ao Vivo.
enum CareService {
    @discardableResult
    static func perform(_ action: CareAction, code: String) async throws -> PetState {
        let actor = SharedStore.myName ?? "Alguém"
        guard let pet = try await BobinhoAPI.care(code: code, action: action, actor: actor) else {
            throw APIError.notFound
        }
        if pet.code == SharedStore.code {
            SharedStore.cachedPet = pet
        }
        WidgetCenter.shared.reloadAllTimelines()
        await LiveActivityManager.update(pet)
        return pet
    }
}

/// Botões do widget da tela inicial.
struct CareIntent: AppIntent {
    static var title: LocalizedStringResource = "Cuidar do Bobinho"
    static var isDiscoverable: Bool = false

    @Parameter(title: "Cuidado") var action: CareAction
    @Parameter(title: "Código") var code: String

    init() {}

    init(action: CareAction, code: String) {
        self.action = action
        self.code = code
    }

    func perform() async throws -> some IntentResult {
        try await CareService.perform(action, code: code)
        return .result()
    }
}

/// Botões da Atividade ao Vivo (tela de bloqueio). Roda dentro do app, em segundo plano.
struct CareLiveIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Cuidar do Bobinho"
    static var isDiscoverable: Bool = false

    @Parameter(title: "Cuidado") var action: CareAction
    @Parameter(title: "Código") var code: String

    init() {}

    init(action: CareAction, code: String) {
        self.action = action
        self.code = code
    }

    func perform() async throws -> some IntentResult {
        try await CareService.perform(action, code: code)
        return .result()
    }
}
