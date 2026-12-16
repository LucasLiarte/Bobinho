import SwiftUI

@main
struct BobinhoApp: App {
    @State private var model = PetModel()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(model)
                .preferredColorScheme(.dark)
        }
    }
}

struct ContentView: View {
    @Environment(PetModel.self) private var model

    var body: some View {
        Group {
            if model.code == nil {
                PairingView()
            } else {
                PetScreen()
            }
        }
        .alert(
            "Ops",
            isPresented: Binding(
                get: { model.errorMessage != nil },
                set: { if !$0 { model.errorMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.errorMessage ?? "")
        }
    }
}
