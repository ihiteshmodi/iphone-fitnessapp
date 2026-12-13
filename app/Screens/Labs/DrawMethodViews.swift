import FitnessCore
import SwiftUI

/// Red flag beside the gold star: the routine collection or assay would mislead this person, so the draw needs a specific request.
struct SpecialDrawPill: View {
    let marker: LabMarker
    let context: LabAssayContext

    var body: some View {
        if LabAssayAdvisor.isSpecialDraw(marker, context: context) {
            Pill(text: "⚑ Special draw", tone: .red)
                .accessibilityIdentifier("labs-special-draw-\(marker.id)")
        }
    }
}

/// The methods that fit this person: required first in red, preferred in amber, routine ones muted.
struct DrawMethodCard: View {
    let marker: LabMarker
    let context: LabAssayContext

    var body: some View {
        let advice = LabAssayAdvisor.advice(for: marker, context: context)
        if !advice.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                SectionLabel("How to draw it")
                ForEach(Array(advice.enumerated()), id: \.offset) { _, item in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(item.matrix).font(.system(size: 13, weight: .semibold)).foregroundColor(Theme.text)
                            switch item.level {
                            case .required: Pill(text: "Required for you", tone: .red)
                            case .preferred: Pill(text: "Ask for this", tone: .amber)
                            case .standard: EmptyView()
                            }
                        }
                        Text(item.preferredAssay).font(.system(size: 13)).foregroundColor(Theme.text).fixedSize(horizontal: false, vertical: true)
                        ForEach(item.contextNotes, id: \.self) { note in
                            Text("• \(note)").font(.system(size: 12, weight: .semibold)).foregroundColor(Theme.amber)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        if !item.assayPitfall.isEmpty {
                            Text(item.assayPitfall).font(.system(size: 12)).foregroundColor(Theme.muted).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(item.level == .required ? Theme.red.opacity(0.10) : item.level == .preferred ? Theme.amber.opacity(0.10) : Theme.card2)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
            .accessibilityIdentifier("labs-draw-method-card")
        }
    }
}
