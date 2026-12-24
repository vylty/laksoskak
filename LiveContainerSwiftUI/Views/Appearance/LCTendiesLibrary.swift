//
//  LCTendiesLibrary.swift
//  LC-COMBINED: the grid of imported .tendies wallpapers.
//  Tap to use one. Hold one to make them shake, then drag to rearrange, delete or rename.
//

import SwiftUI
import UniformTypeIdentifiers

struct LCTendiesLibrary: View {
    @ObservedObject private var style = LCStyle.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var editing = false
    @State private var wiggle = false
    @State private var dragged: String?
    @State private var picking = false
    @State private var renaming: LCTendiesItem?
    @State private var message: String?

    private let columns = [GridItem(.adaptive(minimum: 100), spacing: 14)]

    var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 18) {
                addTile
                ForEach(style.tendies) { tile($0) }
            }
            .padding()
            if !style.tendies.isEmpty {
                Text(editing ? "Drag to move. Tap a name to rename." : "Tap to use. Hold to edit.")
                    .font(.footnote)
                    .foregroundColor(.secondary)
            }
        }
        .navigationTitle("Tendies")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                if !style.tendies.isEmpty {
                    Button(editing ? "Done" : "Edit") { editing.toggle() }
                }
            }
        }
        .onChange(of: editing) { wiggle = $0 }
        // Any file: .tendies has no registered type.
        .betterFileImporter(isPresented: $picking, types: [.item], multiple: true, callback: { urls in
            let problems = urls.compactMap { url in
                style.importTendies(url).map { "\(url.lastPathComponent): \($0)" }
            }
            if !problems.isEmpty { message = problems.joined(separator: "\n") }
        }, onDismiss: {
            picking = false
        })
        .sheet(item: $renaming) { LCTendiesRename(item: $0) }
        .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("lc.common.ok".loc) {}
        }
    }

    private var frame: some Shape { RoundedRectangle(cornerRadius: 16, style: .continuous) }

    private var addTile: some View {
        Button { picking = true } label: {
            VStack(spacing: 8) {
                frame.fill(Color.primary.opacity(0.08))
                    .aspectRatio(9 / 19.5, contentMode: .fit)
                    .overlay(Image(systemName: "plus").font(.title))
                Text("Add tendies").font(.caption).lineLimit(1)
            }
        }
        .buttonStyle(.plain)
    }

    private func tile(_ item: LCTendiesItem) -> some View {
        let active = style.data.wallpaper == .tendies && style.activeTendies == item.id
        return VStack(spacing: 8) {
            // shortcut: every visible preview is live; save still pictures if a big library gets slow.
            LCTendiesWallpaper(folder: style.tendiesFolder(of: item), zoom: active ? style.data.zoom : item.zoom)
                .aspectRatio(9 / 19.5, contentMode: .fit)
                .background(Color.black)
                .clipShape(frame)
                .overlay(frame.stroke(Color.accentColor, lineWidth: active ? 3 : 0))
                .overlay(alignment: .bottomTrailing) {
                    if active {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.title3)
                            .foregroundColor(.accentColor)
                            .background(Circle().fill(Color.white))
                            .padding(6)
                    }
                }
                .contentShape(frame)
                .onTapGesture {
                    if editing { renaming = item } else { message = style.use(item) }
                }
                .accessibilityElement()
                .accessibilityLabel(item.name)
                .accessibilityAddTraits(active ? [.isButton, .isSelected] : .isButton)
            Text(item.name)
                .font(.caption)
                .lineLimit(1)
                .onTapGesture { if editing { renaming = item } }
        }
        .overlay(alignment: .topLeading) {
            if editing {
                Button { withAnimation { style.delete(item) } } label: {
                    Image(systemName: "minus.circle.fill")
                        .font(.title2)
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(Color.white, Color.red)
                }
                .offset(x: -8, y: -8)
                .accessibilityLabel("Delete \(item.name)")
            }
        }
        .rotationEffect(.degrees(editing && !reduceMotion ? (wiggle ? 1.6 : -1.6) : 0))
        .animation(editing ? .easeInOut(duration: 0.13).repeatForever(autoreverses: true) : .default, value: wiggle)
        // Lifting a tile starts edit mode, like holding an app on the Home Screen.
        .onDrag {
            editing = true
            dragged = item.id
            return NSItemProvider(object: item.id as NSString)
        }
        .onDrop(of: [UTType.text], delegate: LCTendiesMove(target: item.id, dragged: $dragged))
    }
}

private struct LCTendiesMove: DropDelegate {
    let target: String
    @Binding var dragged: String?

    func dropEntered(info: DropInfo) {
        let style = LCStyle.shared
        guard let dragged, dragged != target,
              let from = style.tendies.firstIndex(where: { $0.id == dragged }),
              let to = style.tendies.firstIndex(where: { $0.id == target }) else { return }
        withAnimation {
            style.tendies.move(fromOffsets: [from], toOffset: to > from ? to + 1 : to)
        }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }

    func performDrop(info: DropInfo) -> Bool {
        dragged = nil
        return true
    }
}

private struct LCTendiesRename: View {
    let item: LCTendiesItem
    @State private var name: String
    @Environment(\.dismiss) private var dismiss

    init(item: LCTendiesItem) {
        self.item = item
        _name = State(initialValue: item.name)
    }

    var body: some View {
        NavigationView {
            Form {
                TextField("Name", text: $name)
            }
            .navigationTitle("Rename")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("lc.common.cancel".loc) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("lc.common.ok".loc) {
                        let style = LCStyle.shared
                        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !trimmed.isEmpty, let index = style.tendies.firstIndex(where: { $0.id == item.id }) {
                            style.tendies[index].name = String(trimmed.prefix(30))
                        }
                        dismiss()
                    }
                }
            }
        }
    }
}
