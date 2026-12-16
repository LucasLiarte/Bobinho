import Observation
import SwiftUI
import WidgetKit

@MainActor
@Observable
final class PetModel {
    var pet: PetState? = SharedStore.cachedPet
    var code: String? = SharedStore.code
    var myName: String = SharedStore.myName ?? ""
    var errorMessage: String?
    var busy = false
    var liveActivityOn = LiveActivityManager.isRunning

    // MARK: Juntar o casal

    func create() async {
        await run {
            guard let p = try await BobinhoAPI.createPet(name: "Bobinho") else { throw APIError.notFound }
            connect(p)
        }
    }

    func join(code raw: String) async {
        let code = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        await run {
            guard let p = try await BobinhoAPI.fetch(code: code) else { throw APIError.notFound }
            connect(p)
        }
    }

    private func connect(_ p: PetState) {
        setName(myName)
        SharedStore.code = p.code
        code = p.code
        apply(p)
    }

    func setName(_ name: String) {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        myName = clean
        SharedStore.myName = clean.isEmpty ? nil : clean
    }

    func leave() {
        SharedStore.code = nil
        SharedStore.cachedPet = nil
        code = nil
        pet = nil
        Task {
            await LiveActivityManager.stop()
            liveActivityOn = false
        }
        WidgetCenter.shared.reloadAllTimelines()
    }

    // MARK: Cuidar

    func refresh() async {
        guard let code else { return }
        if let p = try? await BobinhoAPI.fetch(code: code) {
            apply(p)
        }
    }

    func care(_ action: CareAction) async {
        guard let code else { return }
        await run {
            let p = try await CareService.perform(action, code: code)
            apply(p)
        }
    }

    private func apply(_ p: PetState) {
        let changed = p != pet
        pet = p
        SharedStore.cachedPet = p
        if changed {
            WidgetCenter.shared.reloadAllTimelines()
        }
        Task { await LiveActivityManager.update(p) }
    }

    // MARK: Tela de bloqueio

    func toggleLiveActivity() async {
        if LiveActivityManager.isRunning {
            await LiveActivityManager.stop()
        } else if let pet {
            do {
                try await LiveActivityManager.start(pet)
            } catch {
                errorMessage = "Não deu pra colocar na tela de bloqueio. Vê se as Atividades ao Vivo estão ligadas em Ajustes > Bobinho."
            }
        }
        liveActivityOn = LiveActivityManager.isRunning
    }

    private func run(_ work: () async throws -> Void) async {
        busy = true
        errorMessage = nil
        do {
            try await work()
        } catch {
            errorMessage = error.localizedDescription
        }
        busy = false
    }
}
