//
//  LCJiggle.swift
//  LC-COMBINED: edit mode like the Home Screen's. Items shake out of step, get a
//  gray minus badge, and can be dragged into a new order.
//

import SwiftUI
import UniformTypeIdentifiers

/// Whether the app list is being edited. The cards and the list's toolbar share it.
final class LCEditMode: ObservableObject {
    static let shared = LCEditMode()
    @Published var apps = false
    var dragged: String?
}

struct LCJiggle: ViewModifier {
    var active: Bool
    /// Degrees each way. Wide cards need much less than small tiles.
    var angle: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var swung = false
    // Each item gets its own pace, so they don't move as one.
    @State private var duration = Double.random(in: 0.11...0.15)
    @State private var delay = Double.random(in: 0...0.12)

    func body(content: Content) -> some View {
        let moving = active && !reduceMotion
        content
            .rotationEffect(.degrees(moving ? (swung ? angle : -angle) : 0))
            .offset(y: moving ? (swung ? 0.6 : -0.6) : 0)
            .animation(moving ? .easeInOut(duration: duration).repeatForever(autoreverses: true).delay(delay)
                              : .easeOut(duration: 0.15), value: swung)
            .onAppear { start(active) }
            .onChange(of: active) { start($0) }
    }

    private func start(_ on: Bool) {
        // A tick later, so an item that just appeared still animates.
        DispatchQueue.main.async { swung = on }
    }
}

/// The gray minus in an item's corner.
struct LCRemoveBadge: View {
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "minus")
                .font(.system(size: 13, weight: .heavy))
                .foregroundColor(.black.opacity(0.75))
                .frame(width: 24, height: 24)
                .background(Circle().fill(Color(white: 0.72)))
                .padding(6)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// Moves the dragged item into the place of whatever it passes over.
struct LCReorderDrop: DropDelegate {
    let target: String
    let move: (_ target: String) -> Void

    func dropEntered(info: DropInfo) { move(target) }
    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }
    func performDrop(info: DropInfo) -> Bool { true }
}

extension LCAppSortManager {
    /// Moves one app to another's place, switching to the custom order on the first move.
    func move(_ dragged: String, to target: String) {
        let shown = (sortedApps + sortedHiddenApps).compactMap { getUniqueIdentifier(for: $0) }
        // Keeps the places of hidden apps that are locked away right now.
        var order = shown + customSortOrder.filter { !shown.contains($0) }
        guard dragged != target, let from = order.firstIndex(of: dragged),
              let to = order.firstIndex(of: target) else { return }
        order.move(fromOffsets: [from], toOffset: to > from ? to + 1 : to)
        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
            customSortOrder = order
            if appSortType != .custom { appSortType = .custom }
        }
    }
}
