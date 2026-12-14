import SwiftUI

struct AboutView: View {
    static let version = "1.0"
    static let author = "Lewis Martin"
    static let website = "etsah.de"

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "timer")
                .font(.system(size: 30))
                .foregroundStyle(.secondary)

            Text("TimeTracker")
                .font(.system(size: 15, weight: .semibold))
            Text("Version \(Self.version)")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)

            Divider().padding(.vertical, 2)

            VStack(spacing: 3) {
                Text(Self.author)
                    .font(.system(size: 12, weight: .medium))
                Link(Self.website, destination: URL(string: "https://\(Self.website)")!)
                    .font(.system(size: 12))
            }

            Text("Zeiten liegen lokal unter\n~/Library/Application Support/TimeTracker")
                .font(.system(size: 9))
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
                .padding(.top, 2)
        }
        .padding(16)
        .frame(width: 230)
    }
}
