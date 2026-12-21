import SwiftUI

struct GarminConnectionView: View {
    @State private var key = KeychainStore.get(GarminKeychain.keyAccount) ?? ""
    @State private var testing = false
    @State private var status: String?
    @State private var confirmingDisconnect = false

    var body: some View {
        Form {
            Section {
                SecureField("Garmin personal API key", text: $key)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .onChange(of: key) { _, value in save(value) }
                Button(testing ? "Testing…" : "Test connection", action: test)
                    .disabled(key.isEmpty || testing)
                if let status {
                    Text(status).font(.footnote).foregroundStyle(.secondary)
                }
            } header: {
                Text("Garmin key")
            } footer: {
                Text("Create it in Garmin Connect on the web, under personal API token. It is kept in the iOS Keychain on this device and sent only to Garmin.")
            }
            Section {
                Link("Open Garmin Connect", destination: URL(string: "https://connect.garmin.com/app/settings/personalApiToken")!)
                if !key.isEmpty {
                    Button("Disconnect", role: .destructive) { confirmingDisconnect = true }
                }
            }
            PulseAISection()
        }
        .navigationTitle("Garmin")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Disconnect Garmin?", isPresented: $confirmingDisconnect, titleVisibility: .visible) {
            Button("Disconnect", role: .destructive) {
                Task {
                    await PulseModel.shared.disconnect()
                    key = ""
                }
            }
        } message: {
            Text("Removes the key and your Garmin data from this iPhone. The key itself stays valid until you delete it in Garmin Connect.")
        }
    }

    private func save(_ value: String) {
        PulseModel.shared.keyChanged(value.trimmingCharacters(in: .whitespacesAndNewlines))
        status = nil
    }

    private func test() {
        let tested = key
        testing = true
        Task {
            defer { testing = false }
            let result: String
            do {
                try await GarminClient().renew()
                result = "Connected."
            } catch {
                result = error.localizedDescription
            }
            if key == tested { status = result }
        }
    }
}
