import SwiftUI

/// Primeira tela: um adota o Bobinho, o outro entra com o código.
struct PairingView: View {
    @Environment(PetModel.self) private var model
    @State private var name = ""
    @State private var joinCode = ""

    private var nameOK: Bool { !name.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                BobinhoView(mood: .happy, size: 150, animated: true)
                    .padding(.top, 60)

                Text("Oi! Eu sou o Bobinho")
                    .font(Theme.font(30, .bold))
                    .foregroundStyle(Theme.yellow)

                Text("Vocês dois vão cuidar de mim,\ncada um no seu iPhone.")
                    .font(Theme.font(17, .regular))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Theme.cream.opacity(0.85))

                field("Seu nome", text: $name)

                Button {
                    model.setName(name)
                    Task { await model.create() }
                } label: {
                    Text("Adotar o Bobinho")
                        .font(Theme.font(18, .bold))
                        .foregroundStyle(Theme.night)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Theme.yellow, in: RoundedRectangle(cornerRadius: 16))
                }
                .disabled(!nameOK || model.busy)
                .opacity(nameOK ? 1 : 0.5)

                HStack {
                    line
                    Text("ou").font(Theme.font(15)).foregroundStyle(Theme.cream.opacity(0.6))
                    line
                }

                field("Código que seu amor te mandou", text: $joinCode)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()

                Button {
                    model.setName(name)
                    Task { await model.join(code: joinCode) }
                } label: {
                    Text("Entrar com o código")
                        .font(Theme.font(18, .bold))
                        .foregroundStyle(Theme.cream)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16))
                        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.yellow.opacity(0.6)))
                }
                .disabled(!nameOK || joinCode.count < 6 || model.busy)
                .opacity(nameOK && joinCode.count >= 6 ? 1 : 0.5)

                if model.busy { ProgressView().tint(Theme.yellow) }
            }
            .padding(24)
        }
        .background(StarryBackground().ignoresSafeArea())
    }

    private var line: some View {
        Rectangle().fill(Theme.cream.opacity(0.25)).frame(height: 1)
    }

    private func field(_ title: String, text: Binding<String>) -> some View {
        TextField("", text: text, prompt: Text(title).foregroundStyle(Theme.cream.opacity(0.5)))
            .font(Theme.font(17, .regular))
            .foregroundStyle(Theme.cream)
            .padding(14)
            .background(Theme.night.opacity(0.7), in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.sky.opacity(0.5)))
    }
}
