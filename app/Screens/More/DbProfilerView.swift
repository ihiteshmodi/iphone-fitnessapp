import FitnessCore
import SwiftUI

/// More → Diagnostics → DB Call Profiler: recent and running database calls, who asked, how many rows, how long.
struct DbProfilerView: View {
    @AppStorage("dbProfilerEnabled") private var enabled = false
    @State private var recent: [DbCall] = []
    @State private var active: [DbCall] = []
    @State private var slowestFirst = false
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var shown: [DbCall] { slowestFirst ? recent.sorted { $0.milliseconds > $1.milliseconds } : recent }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 8) {
                    Toggle("Record database calls", isOn: $enabled)
                        .onChange(of: enabled) { DbCallProfiler.shared.isEnabled = $0 }
                        .accessibilityIdentifier("db-profiler-toggle")
                    Text("Off by default. When on, the last 300 reads and writes are listed here; calls over 100 ms are red.")
                        .font(.system(size: 12)).foregroundColor(Theme.muted)
                    HStack {
                        Picker("Order", selection: $slowestFirst) {
                            Text("Newest").tag(false)
                            Text("Slowest").tag(true)
                        }
                        .pickerStyle(.segmented)
                        Button("Clear") { DbCallProfiler.shared.clear(); refresh() }.buttonStyle(CompactButtonStyle())
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .card()

                if !active.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        SectionLabel("Running now (\(active.count))")
                        ForEach(active) { call in row(call, running: true) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card()
                }

                VStack(alignment: .leading, spacing: 6) {
                    SectionLabel("Recent calls (\(recent.count))")
                    if recent.isEmpty {
                        Text(enabled ? "Nothing yet. Use the app and come back." : "Switch recording on to see calls.")
                            .font(.system(size: 13)).foregroundColor(Theme.muted)
                    }
                    ForEach(shown) { call in row(call, running: false) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .card()
            }
            .padding(16)
        }
        .screenBackground()
        .navigationTitle("DB Call Profiler")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { DbCallProfiler.shared.isEnabled = enabled; refresh() }
        .onReceive(timer) { _ in refresh() }
    }

    private func refresh() {
        recent = DbCallProfiler.shared.recent()
        active = DbCallProfiler.shared.active()
    }

    private func row(_ call: DbCall, running: Bool) -> some View {
        let slow = call.milliseconds >= 100 || call.failed
        return VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Text(running ? "running" : String(format: "%.1f ms", call.milliseconds))
                    .font(.system(size: 13, weight: .bold)).foregroundColor(slow ? Theme.red : Theme.text)
                Text("\(call.kind == .read ? "read" : "write") · \(call.rowCount) rows · \(call.database)")
                    .font(.system(size: 11)).foregroundColor(Theme.muted)
                if call.failed { Pill(text: "failed", tone: .red) }
            }
            Text(call.sql).font(.system(size: 11, design: .monospaced)).foregroundColor(Theme.text).lineLimit(2)
            Text(call.caller).font(.system(size: 10)).foregroundColor(Theme.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
