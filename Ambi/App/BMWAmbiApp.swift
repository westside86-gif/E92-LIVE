import SwiftUI

@main
struct BMWAmbiApp: App {
    var body: some Scene {
        WindowGroup { AmbiView().preferredColorScheme(.dark) }
    }
}

struct AmbiView: View {
    @State private var selected = AmbientStore.color
    @State private var message = "LED LAMP vorher schließen"
    @Environment(\.scenePhase) private var phase

    var body: some View {
        VStack(spacing: 28) {
            Text("BMW AMBI").font(.system(size: 28, weight: .heavy)).tracking(4)
            row(0)
            GlowLine(selected: selected).padding(.vertical, 20)
            row(3)
            Button { send(AmbientColor.off) } label: {
                Text("AUS").font(.system(size: 20, weight: .bold))
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(Slant().fill(Color.white.opacity(0.25)))
            }
            Text(message).font(.footnote).foregroundStyle(.secondary)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(red: 14 / 255, green: 16 / 255, blue: 20 / 255).ignoresSafeArea())
        // Farbe kann auch im Widget geändert worden sein
        .onChange(of: phase) { selected = AmbientStore.color }
    }

    private func row(_ start: Int) -> some View {
        HStack(spacing: 6) {
            ForEach(AmbientColor.all[start ..< start + 3]) { item in
                Button { send(item.id) } label: {
                    Slant().fill(item.color).frame(maxWidth: .infinity).frame(height: 90)
                }
            }
        }
    }

    private func send(_ color: Int) {
        message = "Sende..."
        Task { @MainActor in
            let ok = await LightController.shared.send(color)
            if ok { selected = color }
            message = ok ? "Gesendet" : "Beleuchtung nicht gefunden"
        }
    }
}
