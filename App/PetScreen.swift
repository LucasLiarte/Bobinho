import SwiftUI

/// Tela principal: o Bobinho, as necessidades e os botões de cuidar.
struct PetScreen: View {
    @Environment(PetModel.self) private var model
    @State private var showSettings = false

    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: .now, by: 30)) { context in
                let pet = model.pet?.decayed(at: context.date)
                ScrollView {
                    if let pet {
                        content(pet)
                    } else {
                        ProgressView().tint(Theme.yellow).padding(.top, 120)
                    }
                }
                .refreshable { await model.refresh() }
            }
            .background(StarryBackground().ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showSettings = true } label: {
                        Image(systemName: "gearshape.fill").foregroundStyle(Theme.cream)
                    }
                }
            }
            .sheet(isPresented: $showSettings) { SettingsView() }
        }
        // Enquanto o app está aberto, olha a cada 5 s se seu amor cuidou dele.
        .task {
            while !Task.isCancelled {
                await model.refresh()
                try? await Task.sleep(for: .seconds(5))
            }
        }
        .sensoryFeedback(.success, trigger: model.pet?.lastActionAt)
    }

    @ViewBuilder
    private func content(_ pet: PetState) -> some View {
        VStack(spacing: 20) {
            BobinhoView(mood: pet.mood, size: 190, animated: true)
                .padding(.top, 20)

            VStack(spacing: 6) {
                Text("\(pet.name) \(pet.mood.title)")
                    .font(Theme.font(26, .bold))
                    .foregroundStyle(Theme.yellow)
                    .multilineTextAlignment(.center)

                if let text = pet.lastActionText, let at = pet.lastActionAt {
                    Text("\(text) · \(at.formatted(.relative(presentation: .named)))")
                        .font(Theme.font(14, .regular))
                        .foregroundStyle(Theme.cream.opacity(0.75))
                }
            }

            VStack(spacing: 14) {
                StatBar(emoji: "🍓", value: pet.hunger, label: "Barriguinha")
                StatBar(emoji: "🌙", value: pet.energy, label: "Energia")
                StatBar(emoji: "💛", value: pet.love, label: "Carinho")
                StatBar(emoji: "🫧", value: pet.clean, label: "Limpeza")
            }
            .padding(18)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 22))
            .overlay(RoundedRectangle(cornerRadius: 22).stroke(Theme.sky.opacity(0.4)))

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                ForEach(CareAction.allCases, id: \.self) { action in
                    Button {
                        Task { await model.care(action) }
                    } label: {
                        VStack(spacing: 6) {
                            Text(action.emoji).font(.system(size: 34))
                            Text(action.label)
                                .font(Theme.font(16, .bold))
                                .foregroundStyle(Theme.night)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(
                            LinearGradient(colors: [Theme.yellow, Theme.gold], startPoint: .top, endPoint: .bottom),
                            in: RoundedRectangle(cornerRadius: 20)
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(model.busy)
                }
            }

            Button {
                Task { await model.toggleLiveActivity() }
            } label: {
                Label(
                    model.liveActivityOn ? "Tirar da tela de bloqueio" : "Mostrar na tela de bloqueio",
                    systemImage: "lock.iphone"
                )
                .font(Theme.font(16, .semibold))
                .foregroundStyle(Theme.cream)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.yellow.opacity(0.5)))
            }
            .buttonStyle(.plain)
        }
        .padding(20)
    }
}

struct SettingsView: View {
    @Environment(PetModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Código do casal") {
                    Text(model.code ?? "-")
                        .font(.system(.title, design: .monospaced).bold())
                        .foregroundStyle(Theme.yellow)
                        .textSelection(.enabled)
                    ShareLink(item: "Vem cuidar do Bobinho comigo! 💛 Código: \(model.code ?? "")") {
                        Label("Mandar pro meu amor", systemImage: "square.and.arrow.up")
                    }
                }

                Section("Seu nome") {
                    TextField("Seu nome", text: $name)
                }

                Section {
                    Button("Desconectar deste Bobinho", role: .destructive) {
                        model.leave()
                        dismiss()
                    }
                } footer: {
                    Text("O Bobinho continua existindo. Dá pra voltar com o mesmo código.")
                }
            }
            .navigationTitle("Ajustes")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Pronto") {
                        model.setName(name)
                        dismiss()
                    }
                }
            }
            .onAppear { name = model.myName }
        }
    }
}
