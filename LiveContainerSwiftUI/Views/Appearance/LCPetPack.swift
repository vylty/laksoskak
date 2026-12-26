//
//  LCPetPack.swift
//  LC-COMBINED: pets made for OpenPets and Codex: a zip with pet.json and a sheet of
//  192x208 frames, 8 across and 9 rows (11 with the look-around rows).
//

import UIKit

struct LCPetPack {
    static let folder = LCPath.docPath.appendingPathComponent("LCAppearance/petpack")

    let name: String
    private let sheet: CGImage
    var canLook: Bool { sheet.height == 2288 }

    enum Row: Int {
        case idle, runRight, runLeft, wave, jump, failed, waiting

        /// Milliseconds each frame stays up.
        var times: [Double] {
            switch self {
            case .idle: return [280, 110, 110, 140, 140, 320]
            case .runRight, .runLeft: return Array(repeating: 120, count: 7) + [220]
            case .wave: return Array(repeating: 140, count: 3) + [280]
            case .jump: return Array(repeating: 140, count: 4) + [280]
            case .failed: return Array(repeating: 140, count: 7) + [240]
            case .waiting: return Array(repeating: 150, count: 5) + [260]
            }
        }
    }

    init?(folder: URL = LCPetPack.folder) {
        guard let json = Self.manifest(folder.appendingPathComponent("pet.json")),
              let file = Self.sheetName(json),
              let image = UIImage(contentsOfFile: folder.appendingPathComponent(file).path),
              let size = image.cgImage, size.width == 1536, size.height == 1872 || size.height == 2288,
              // Decoded once, so cutting out frames is cheap.
              let ready = image.preparingForDisplay()?.cgImage else { return nil }
        name = json["displayName"] as? String ?? "your pet"
        sheet = ready
    }

    func frame(_ row: Row, at time: Double) -> CGImage? {
        let times = row.times
        var left = (time * 1000).truncatingRemainder(dividingBy: times.reduce(0, +))
        var column = 0
        while column < times.count - 1, left >= times[column] {
            left -= times[column]
            column += 1
        }
        return cell(column, row.rawValue)
    }

    /// One of 16 poses, clockwise from looking straight up.
    func look(dx: CGFloat, dy: CGFloat) -> CGImage? {
        let turn = atan2(dx, -dy) / (2 * .pi)
        let index = (Int((turn * 16).rounded()) + 16) % 16
        return cell(index % 8, 9 + index / 8)
    }

    private func cell(_ column: Int, _ row: Int) -> CGImage? {
        sheet.cropping(to: CGRect(x: column * 192, y: row * 208, width: 192, height: 208))
    }

    /// Unpacks a downloaded pet and makes it the current one. Returns what went wrong, or nil.
    static func install(_ zip: URL) -> String? {
        let fm = FileManager.default
        let staging = fm.temporaryDirectory.appendingPathComponent("pet-" + UUID().uuidString)
        let clean = staging.appendingPathComponent("clean")
        defer { try? fm.removeItem(at: staging) }
        do {
            let raw = staging.appendingPathComponent("raw")
            try fm.createDirectory(at: raw, withIntermediateDirectories: true)
            try fm.createDirectory(at: clean, withIntermediateDirectories: true)
            guard extractUntrusted(zip.path, raw.path, 60_000_000) == 0 else {
                return "That zip could not be unpacked."
            }
            let found = fm.enumerator(at: raw, includingPropertiesForKeys: nil)?
                .compactMap { $0 as? URL }.first { $0.lastPathComponent == "pet.json" }
            guard let found, let json = manifest(found), let file = sheetName(json) else {
                return "This isn't a sprite sheet pet. It needs pet.json and a .webp or .png sheet; SVG and motion pets aren't supported."
            }
            // Only these two files are kept.
            for (from, name) in [(found, "pet.json"),
                                 (found.deletingLastPathComponent().appendingPathComponent(file), file)] {
                guard try fm.attributesOfItem(atPath: from.path)[.type] as? FileAttributeType == .typeRegular else {
                    return "That pet has a file that can't be used."
                }
                try fm.copyItem(at: from, to: clean.appendingPathComponent(name))
            }
            guard LCPetPack(folder: clean) != nil else {
                return "The sprite sheet has to be 1536 × 1872 or 1536 × 2288."
            }
            try fm.createDirectory(at: folder.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? fm.removeItem(at: folder)
            try fm.moveItem(at: clean, to: folder)
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    private static func manifest(_ url: URL) -> [String: Any]? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    /// A plain file name beside pet.json, never a path.
    private static func sheetName(_ json: [String: Any]) -> String? {
        guard let file = json["spritesheetPath"] as? String, file == (file as NSString).lastPathComponent,
              ["webp", "png"].contains((file as NSString).pathExtension.lowercased()) else { return nil }
        return file
    }
}
