import SwiftUI

struct AmbientSetupButton: View {
    @State private var showing = false
    var body: some View {
        Button { showing = true } label: {
            Label("Ambiente einrichten", systemImage: "lightbulb.led")
                .font(.footnote.weight(.semibold))
                .padding(.horizontal, 12).padding(.vertical, 7)
        }
        .buttonStyle(.bordered)
        .tint(.blue)
        .sheet(isPresented: $showing) { AmbientSetupView() }
    }
}

@MainActor
private struct AmbientSetupView: View {
    @ObservedObject private var controller = AmbientCommandController.shared
    @Environment(\.dismiss) private var dismiss
    @State private var visualCheck = false
    private var state: AmbientSnapshot { controller.snapshot }

    var body: some View {
        NavigationStack {
            Form {
                Section("LED-Steuergerät") {
                    LabeledContent("Gerät", value: LEDCARProfile.advertisedName)
                    LabeledContent("BLE", value: "FFE0 / FFE1 / FFF4")
                    Text(state.message).font(.footnote).foregroundStyle(state.delivery == .failed ? Color.red : Color.secondary)
                    Button(state.paired ? "Gerät erneut identifizieren" : "Gerät finden") {
                        visualCheck = false
                        Task { await controller.pair() }
                    }.disabled(controller.busy)
                    Text("Während das Fahrzeug steht, LED LAMP und nRF Connect trennen. Die Suche sendet keine Lichtbefehle.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Section("Kanal testen") {
                    Picker("Ausgang", selection: Binding(get: { state.output }, set: { value in
                        visualCheck = false; controller.setOutput(value)
                    })) {
                        ForEach(LEDCAROutput.allCases) { Text($0.label).tag($0) }
                    }
                    .disabled(controller.busy)
                    HStack {
                        Button(state.desired.isOn ? "Ausschalten" : "Einschalten") { run(.togglePower) }
                            .buttonStyle(.bordered)
                        Spacer()
                        Text(state.desired.isOn ? "Soll: AN" : "Soll: AUS")
                            .font(.caption.monospaced()).foregroundStyle(.secondary)
                    }
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 10) {
                        ForEach(AmbientPreset.allCases, id: \.self) { preset in
                            Button { run(.select(preset)) } label: {
                                HStack(spacing: 3) {
                                    ForEach(0..<4, id: \.self) { _ in
                                        Rectangle().fill(preset.swatch).frame(width: 6, height: 20).rotationEffect(.degrees(14))
                                    }
                                }.frame(maxWidth: .infinity, minHeight: 34)
                            }.buttonStyle(.bordered).accessibilityLabel(preset.label)
                        }
                    }
                    HStack {
                        Button("−") { run(.adjustBrightness(-10)) }.buttonStyle(.bordered)
                        Spacer()
                        Text("\(state.desired.brightness)%").monospacedDigit()
                        Spacer()
                        Button("+") { run(.adjustBrightness(10)) }.buttonStyle(.bordered)
                    }
                    Text("Ein GATT-Schreib-ACK beweist nicht, dass die LEDs reagieren. Prüfe jede Aktion am Fahrzeug. Keine Effekte oder Konfigurationsbefehle werden geschickt.")
                        .font(.caption).foregroundStyle(.secondary)
                }.disabled(!state.paired || controller.busy)
                Section("CarPlay-Freigabe") {
                    if !AmbientStore.sharedAvailable {
                        Text("App-Gruppe fehlt in der Signierung. App-Test möglich, Widget noch gesperrt.").foregroundStyle(.red).font(.footnote)
                    }
                    Label("Ein/Aus gesendet", systemImage: controller.testedPower ? "checkmark.circle.fill" : "circle")
                    Label("Farbe gesendet", systemImage: controller.testedColor ? "checkmark.circle.fill" : "circle")
                    Label("Helligkeit gesendet", systemImage: controller.testedBrightness ? "checkmark.circle.fill" : "circle")
                    Toggle("Alle drei Aktionen sichtbar geprüft", isOn: $visualCheck)
                        .disabled(!(controller.testedPower && controller.testedColor && controller.testedBrightness) || controller.busy)
                    Button(state.widgetEnabled ? "Widget-Steuerung sperren" : "Widget-Steuerung freigeben") {
                        controller.enableWidgetAfterVisualCheck(!state.widgetEnabled)
                        visualCheck = false
                    }.disabled(controller.busy || (!state.widgetEnabled && (!visualCheck || !controller.canUseWidget)))
                    Text("Widget zeigt Sollwerte und den letzten Sendeversuch; keine bestätigte LED-Telemetrie. Nur im Stand testen.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Section {
                    Button("LED-Gerät entfernen", role: .destructive) { visualCheck = false; controller.forget() }
                        .disabled(controller.busy)
                }
            }
            .navigationTitle("E92 Ambiente")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Fertig") { dismiss() } } }
            .onAppear { controller.refresh() }
        }
    }
    private func run(_ action: AmbientCommand) { Task { await controller.perform(action) } }
}

private extension AmbientPreset {
    var swatch: Color {
        let c = rgb
        return Color(red: Double(c.r)/255, green: Double(c.g)/255, blue: Double(c.b)/255)
    }
}
