import ActivityKit
import Foundation

struct BobinhoAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        var pet: PetState
    }

    var code: String
}

/// Liga, atualiza e desliga o Bobinho na tela de bloqueio.
enum LiveActivityManager {
    static var isRunning: Bool { !Activity<BobinhoAttributes>.activities.isEmpty }

    static func start(_ pet: PetState) async throws {
        await stop()
        let content = ActivityContent(state: BobinhoAttributes.ContentState(pet: pet.decayed()), staleDate: nil)
        _ = try Activity<BobinhoAttributes>.request(
            attributes: BobinhoAttributes(code: pet.code),
            content: content,
            pushType: nil
        )
    }

    static func update(_ pet: PetState) async {
        let content = ActivityContent(state: BobinhoAttributes.ContentState(pet: pet.decayed()), staleDate: nil)
        for activity in Activity<BobinhoAttributes>.activities where activity.attributes.code == pet.code {
            await activity.update(content)
        }
    }

    static func stop() async {
        for activity in Activity<BobinhoAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}
