import SwiftUI

/// The opt-in, next to the Garmin key because that is where people look for what leaves the phone.
struct PulseAISection: View {
    @AppStorage(StorageKey.pulseAI) private var enabled = false

    var body: some View {
        Section {
            Toggle("AI wording for suggestions", isOn: $enabled)
        } header: {
            Text("AI")
        } footer: {
            Text("Off by default. When on, tapping “Reword with AI” sends the suggestions and your 7-day averages (HRV, resting heart rate, sleep, number of sessions) to OpenRouter with your key from Fuel settings. Free models may keep what they receive. Your Garmin key and daily records are never sent.")
        }
    }
}
