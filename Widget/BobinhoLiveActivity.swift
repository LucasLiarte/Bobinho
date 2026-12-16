import ActivityKit
import SwiftUI
import WidgetKit

/// O Bobinho grande e colorido na tela de bloqueio (e na Ilha Dinâmica).
struct BobinhoLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: BobinhoAttributes.self) { context in
            LiveLockView(pet: context.state.pet, code: context.attributes.code)
                .padding(14)
                .activityBackgroundTint(Theme.night.opacity(0.92))
                .activitySystemActionForegroundColor(Theme.yellow)
        } dynamicIsland: { context in
            let pet = context.state.pet
            let code = context.attributes.code
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    BobinhoView(mood: pet.mood, size: 52)
                }
                DynamicIslandExpandedRegion(.center) {
                    Text("\(pet.name) \(pet.mood.title)")
                        .font(Theme.font(15, .bold))
                        .foregroundStyle(Theme.yellow)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    LiveButtons(code: code)
                }
            } compactLeading: {
                BobinhoView(mood: pet.mood, size: 20, glow: false)
            } compactTrailing: {
                Text(pet.mood.emoji)
            } minimal: {
                BobinhoView(mood: pet.mood, size: 20, glow: false)
            }
        }
    }
}

struct LiveLockView: View {
    let pet: PetState
    let code: String

    var body: some View {
        HStack(spacing: 14) {
            BobinhoView(mood: pet.mood, size: 74)
            VStack(alignment: .leading, spacing: 6) {
                Text("\(pet.name) \(pet.mood.title)")
                    .font(Theme.font(16, .bold))
                    .foregroundStyle(Theme.yellow)
                HStack(spacing: 10) {
                    mini("🍓", pet.hunger)
                    mini("🌙", pet.energy)
                    mini("💛", pet.love)
                    mini("🫧", pet.clean)
                }
                LiveButtons(code: code)
            }
        }
    }

    private func mini(_ emoji: String, _ value: Double) -> some View {
        Text("\(emoji)\(Int(value.rounded()))")
            .font(Theme.font(12, .semibold))
            .foregroundStyle(Theme.cream)
    }
}

struct LiveButtons: View {
    let code: String

    var body: some View {
        HStack(spacing: 8) {
            ForEach(CareAction.allCases, id: \.self) { action in
                Button(intent: CareLiveIntent(action: action, code: code)) {
                    Text(action.emoji)
                        .font(.system(size: 17))
                        .frame(width: 36, height: 30)
                        .background(Theme.yellow.opacity(0.9), in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }
}
