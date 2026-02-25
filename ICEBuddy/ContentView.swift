import SwiftUI

struct ContentView: View {
    @StateObject private var viewModel = TrainViewModel()

    var body: some View {
        NavigationStack {
            Group {
                if viewModel.isLoading && viewModel.status == nil {
                    ProgressView("Verbinde mit ICE WLAN…")
                        .padding()
                } else if viewModel.isConnectedToICE {
                    TrainDashboardView(viewModel: viewModel)
                } else {
                    NotConnectedView {
                        Task { await viewModel.loadLiveData() }
                    }
                }
            }
            .navigationTitle("ICEBuddy")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    NavigationLink {
                        DebugLogView()
                    } label: {
                        Image(systemName: "terminal")
                    }
                }
            }
        }
        .onAppear {
            viewModel.startRefreshing()
        }
        .onDisappear {
            viewModel.stopRefreshing()
        }
    }
}

// MARK: - Dashboard

struct TrainDashboardView: View {
    @ObservedObject var viewModel: TrainViewModel

    var body: some View {
        List {
            if let status = viewModel.status {
                StatusSection(status: status)
            }
            if let trip = viewModel.trip {
                TripSection(trip: trip)
            }
        }
        .refreshable {
            await viewModel.loadLiveData()
        }
    }
}

// MARK: - Status Section

struct StatusSection: View {
    let status: TrainStatus

    var body: some View {
        Section("Zug") {
            if let name = status.trainName {
                LabeledContent("Zug", value: name)
            }
            if let type_ = status.trainType {
                LabeledContent("Typ", value: type_)
            }
            if let speed = status.speed {
                LabeledContent("Geschwindigkeit", value: "\(Int(speed)) km/h")
            }
            if let internet = status.internet {
                LabeledContent("Internet", value: internetLabel(internet))
            }
        }
    }

    private func internetLabel(_ value: String) -> String {
        switch value.uppercased() {
        case "HIGH":   return "✅ Hoch"
        case "MEDIUM": return "🟡 Mittel"
        case "LOW":    return "🔴 Niedrig"
        case "WEAK":   return "🔴 Schwach"
        default:       return value
        }
    }
}

// MARK: - Trip Section

struct TripSection: View {
    let trip: TripInfo

    private var upcomingStops: [Stop] {
        (trip.stops ?? []).filter { $0.info?.passed == false || $0.info?.passed == nil }
    }

    var body: some View {
        Section("Nächste Halte") {
            if upcomingStops.isEmpty {
                Text("Keine Halte verfügbar")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(upcomingStops.prefix(5)) { stop in
                    StopRow(stop: stop)
                }
            }
        }
    }
}

struct StopRow: View {
    let stop: Stop

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(stop.station.name ?? "Unbekannt")
                .font(.headline)
            if let delay = stop.timetable?.arrivalDelay, delay != "0" {
                Text("Verspätung: +\(delay) min")
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
        .padding(.vertical, 2)
    }
}

// MARK: - Not Connected

struct NotConnectedView: View {
    let onRetry: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "wifi.slash")
                .font(.system(size: 60))
                .foregroundStyle(.secondary)
            Text("Nicht mit ICE WLAN verbunden")
                .font(.title2)
                .multilineTextAlignment(.center)
            Text("Bitte verbinde dein Gerät mit dem WLAN des Zuges und tippe auf „Erneut versuchen".")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
            Button("Erneut versuchen", action: onRetry)
                .buttonStyle(.borderedProminent)
        }
        .padding()
    }
}

// MARK: - Debug Log View

struct DebugLogView: View {
    @ObservedObject private var logger = DebugLogger.shared
    @State private var showShareSheet = false
    @State private var exportText = ""

    var body: some View {
        List(logger.entries.reversed()) { entry in
            VStack(alignment: .leading, spacing: 2) {
                Text("[\(entry.category.rawValue)] \(entry.message)")
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(color(for: entry.category))
                if let detail = entry.detail {
                    Text("↳ \(detail)")
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
            }
            .listRowSeparator(.hidden)
        }
        .navigationTitle("Debug-Log")
        .toolbar {
            ToolbarItemGroup(placement: .navigationBarTrailing) {
                Button {
                    exportText = logger.export()
                    showShareSheet = true
                } label: {
                    Image(systemName: "square.and.arrow.up")
                }
                Button(role: .destructive) {
                    logger.clear()
                } label: {
                    Image(systemName: "trash")
                }
            }
        }
        .sheet(isPresented: $showShareSheet) {
            ShareSheet(items: [exportText])
        }
    }

    private func color(for category: DebugLogger.Category) -> Color {
        switch category {
        case .networkOK:      return .green
        case .networkError:   return .red
        case .networkWarning: return .orange
        case .network:        return .blue
        default:              return .primary
        }
    }
}

// MARK: - Share Sheet

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

#Preview {
    ContentView()
}
