import AppIntents
import SwiftUI
import WidgetKit

@main
struct BobinhoWidgetBundle: WidgetBundle {
    var body: some Widget {
        BobinhoWidget()
        BobinhoLiveActivity()
    }
}

/// Opção ao editar o widget. Só precisa preencher se o widget não achar o Bobinho sozinho.
struct BobinhoConfigIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Bobinho"
    static var description = IntentDescription("Mostra o Bobinho de vocês.")

    @Parameter(title: "Código do casal (opcional)")
    var code: String?

    init() {}
}

struct PetEntry: TimelineEntry {
    let date: Date
    let pet: PetState?
    let code: String?
}

struct Provider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> PetEntry {
        PetEntry(date: Date(), pet: .preview, code: nil)
    }

    func snapshot(for configuration: BobinhoConfigIntent, in context: Context) async -> PetEntry {
        let code = resolvedCode(configuration)
        let pet = cached(for: code) ?? (context.isPreview ? .preview : nil)
        return PetEntry(date: Date(), pet: pet?.decayed(), code: code)
    }

    func timeline(for configuration: BobinhoConfigIntent, in context: Context) async -> Timeline<PetEntry> {
        let code = resolvedCode(configuration)
        var pet = cached(for: code)
        if let code, let fresh = try? await BobinhoAPI.fetch(code: code) {
            pet = fresh
            if code == SharedStore.code { SharedStore.cachedPet = fresh }
        }

        // Uma "foto" a cada 15 min, já com as necessidades caindo, e busca de novo em 30 min.
        let now = Date()
        let entries = (0..<8).map { i -> PetEntry in
            let date = now.addingTimeInterval(Double(i) * 15 * 60)
            return PetEntry(date: date, pet: pet?.decayed(at: date), code: code)
        }
        return Timeline(entries: entries, policy: .after(now.addingTimeInterval(30 * 60)))
    }

    private func resolvedCode(_ config: BobinhoConfigIntent) -> String? {
        if let typed = config.code?.trimmingCharacters(in: .whitespaces).uppercased(), !typed.isEmpty {
            return typed
        }
        return SharedStore.code
    }

    private func cached(for code: String?) -> PetState? {
        guard let code, let pet = SharedStore.cachedPet, pet.code == code else { return nil }
        return pet
    }
}

struct BobinhoWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "BobinhoWidget", intent: BobinhoConfigIntent.self, provider: Provider()) { entry in
            BobinhoWidgetView(entry: entry)
                .containerBackground(for: .widget) {
                    StarryBackground(showMoon: false)
                }
        }
        .configurationDisplayName("Bobinho")
        .description("Cuide do Bobinho direto da tela.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct BobinhoWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: PetEntry

    var body: some View {
        if let pet = entry.pet, let code = entry.code {
            switch family {
            case .systemSmall: small(pet, code)
            case .systemMedium: medium(pet, code)
            case .accessoryCircular: circular(pet)
            case .accessoryRectangular: rectangular(pet)
            case .accessoryInline: Text("\(pet.mood.emoji) \(pet.name) \(pet.mood.title)")
            default: small(pet, code)
            }
        } else {
            empty
        }
    }

    // MARK: Tela inicial

    private func small(_ pet: PetState, _ code: String) -> some View {
        VStack(spacing: 4) {
            BobinhoView(mood: pet.mood, size: 56)
            Text(pet.mood.title)
                .font(Theme.font(12, .bold))
                .foregroundStyle(Theme.yellow)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            buttons(code, size: 27, spacing: 3)
        }
    }

    private func medium(_ pet: PetState, _ code: String) -> some View {
        HStack(spacing: 14) {
            VStack(spacing: 2) {
                BobinhoView(mood: pet.mood, size: 82)
                Text(pet.name)
                    .font(Theme.font(14, .bold))
                    .foregroundStyle(Theme.yellow)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(pet.mood.title)
                    .font(Theme.font(14, .bold))
                    .foregroundStyle(Theme.cream)
                StatBar(emoji: "🍓", value: pet.hunger, height: 7)
                StatBar(emoji: "🌙", value: pet.energy, height: 7)
                StatBar(emoji: "💛", value: pet.love, height: 7)
                StatBar(emoji: "🫧", value: pet.clean, height: 7)
                buttons(code, size: 32, spacing: 8)
                    .padding(.top, 2)
            }
        }
    }

    private func buttons(_ code: String, size: CGFloat, spacing: CGFloat) -> some View {
        HStack(spacing: spacing) {
            ForEach(CareAction.allCases, id: \.self) { action in
                Button(intent: CareIntent(action: action, code: code)) {
                    Text(action.emoji)
                        .font(.system(size: size * 0.55))
                        .frame(width: size, height: size)
                        .background(Theme.yellow.opacity(0.9), in: Circle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: Tela de bloqueio

    private func circular(_ pet: PetState) -> some View {
        ZStack {
            AccessoryWidgetBackground()
            BobinhoView(mood: pet.mood, size: 40, glow: false)
        }
    }

    private func rectangular(_ pet: PetState) -> some View {
        HStack(spacing: 6) {
            BobinhoView(mood: pet.mood, size: 38, glow: false)
            VStack(alignment: .leading, spacing: 1) {
                Text(pet.name).font(Theme.font(15, .bold))
                Text("\(pet.mood.title) \(pet.mood.emoji)").font(Theme.font(12, .medium))
                if let text = pet.lastActionText {
                    Text(text).font(Theme.font(10, .regular)).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder private var empty: some View {
        switch family {
        case .accessoryInline:
            Text("Bobinho 💛")
        case .accessoryCircular, .accessoryRectangular:
            BobinhoView(mood: .sleepy, size: 36, glow: false)
        default:
            VStack(spacing: 6) {
                BobinhoView(mood: .sleepy, size: 56)
                Text("Abra o app pra adotar o Bobinho")
                    .font(Theme.font(12, .semibold))
                    .foregroundStyle(Theme.cream)
                    .multilineTextAlignment(.center)
            }
        }
    }
}
