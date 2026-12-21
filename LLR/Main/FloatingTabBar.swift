import SwiftUI

enum AppTab: CaseIterable {
    case home, workout, pulse, fuel, profile

    var title: String {
        switch self {
        case .home: "Home"
        case .workout: "Workout"
        case .pulse: "Pulse"
        case .fuel: "Fuel"
        case .profile: "Profile"
        }
    }

    var icon: String {
        switch self {
        case .home: "house"
        case .workout: "dumbbell"
        case .pulse: "waveform.path.ecg"
        case .fuel: "fork.knife"
        case .profile: "person"
        }
    }
}

struct FloatingTabBar: View {
    @Binding var selection: AppTab

    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases, id: \.self) { tab in
                Button {
                    selection = tab
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: tab.icon).font(.title2).frame(height: 28)
                        Text(tab.title).font(.caption).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .foregroundStyle(selection == tab ? Theme.accent : Color.primary)
                    // Shares the width instead of fixing it: five items must also fit a 375 pt iPhone.
                    .frame(maxWidth: .infinity, minHeight: 60, maxHeight: 60)
                    .background {
                        if selection == tab {
                            Capsule().fill(Color(.systemGray5))
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        // The bar's height is fixed, so larger icons would spill out of it, as in the system tab bar.
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .padding(4)
        .frame(maxWidth: 440)
        .background(.regularMaterial, in: Capsule())
        .overlay(Capsule().stroke(Theme.border))
        .shadow(color: .black.opacity(0.08), radius: 16, y: 4)
        .padding(.horizontal, 12)
        .padding(.bottom, 4)
        .sensoryFeedback(.selection, trigger: selection)
    }
}
