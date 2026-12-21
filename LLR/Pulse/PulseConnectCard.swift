import SwiftUI

struct PulseConnectCard: View {
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "applewatch").font(.system(size: 44, weight: .light)).foregroundStyle(Theme.accent)
            Text("Connect your Garmin").font(.title3.weight(.semibold)).multilineTextAlignment(.center)
            Text("See your recovery, sleep and training load next to your lifts. LLR reads them from Garmin with your own key and keeps them on this iPhone.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            NavigationLink("Connect") { GarminConnectionView() }
                .buttonStyle(.primaryRole)
        }
        .frame(maxWidth: .infinity)
        .surfaceCard()
    }
}
