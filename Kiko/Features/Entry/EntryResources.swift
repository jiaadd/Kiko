import Foundation
import CryptoKit

/// Strict reader for the project's reproducible ZIP_STORED bundle, not a general ZIP extractor.
@MainActor
enum LKJfiDY3X {
    private static let names: Set<String> = ["index.html", "style.css", "feedback.js"]
    static func prepare(supportURL: URL?) throws -> URL {
        guard let zip = Bundle.main.url(forResource: "EntrySupport", withExtension: "zip"),
              let index = Bundle.main.url(forResource: "EntrySupportManifest", withExtension: "json") else { throw AccountError.invalidResponse }
        let manifestData = try Data(contentsOf: index)
        guard let hashes = try JSONSerialization.jsonObject(with: manifestData) as? [String: String], Set(hashes.keys) == names else { throw AccountError.invalidResponse }
        let digest = SHA256.hash(data: manifestData).map { String(format: "%02x", $0) }.joined()
        let manager = FileManager.default
        let base = try manager.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true).appendingPathComponent("EntryBundledResources", isDirectory: true)
        try manager.createDirectory(at: base, withIntermediateDirectories: true)
        var excluded = URLResourceValues(); excluded.isExcludedFromBackup = true; var excludedBase = base; try excludedBase.setResourceValues(excluded)
        let common = base.appendingPathComponent(digest, isDirectory: true)
        func valid(_ folder: URL) -> Bool {
            names.allSatisfy { name in
                let url = folder.appendingPathComponent(name)
                guard let attributes = try? manager.attributesOfItem(atPath: url.path), attributes[.type] as? FileAttributeType == .typeRegular,
                      let data = try? Data(contentsOf: url) else { return false }
                return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() == hashes[name]
            }
        }
        if !valid(common) {
            let bytes = [UInt8](try Data(contentsOf: zip))
            guard bytes.count <= 262_144 else { throw AccountError.invalidResponse }
            func number(_ offset: Int, _ count: Int) throws -> Int {
                guard offset >= 0, count <= 4, offset + count <= bytes.count else { throw AccountError.invalidResponse }
                return (0..<count).reduce(0) { $0 | Int(bytes[offset + $1]) << ($1 * 8) }
            }
            let staging = base.appendingPathComponent(UUID().uuidString, isDirectory: true)
            try manager.createDirectory(at: staging, withIntermediateDirectories: true)
            defer { try? manager.removeItem(at: staging) }
            var offset = 0; var extracted = Set<String>()
            while offset + 4 <= bytes.count, try number(offset, 4) == 0x04034b50 {
                let flags = try number(offset + 6, 2), method = try number(offset + 8, 2)
                let compressed = try number(offset + 18, 4), size = try number(offset + 22, 4)
                let nameLength = try number(offset + 26, 2), extraLength = try number(offset + 28, 2)
                let start = offset + 30, content = start + nameLength + extraLength
                guard flags == 0, method == 0, compressed == size, size <= 131_072, content <= bytes.count, size <= bytes.count - content,
                      start + nameLength <= bytes.count, let name = String(bytes: bytes[start..<(start + nameLength)], encoding: .utf8),
                      names.contains(name), !extracted.contains(name) else { throw AccountError.invalidResponse }
                let data = Data(bytes[content..<(content + size)])
                guard SHA256.hash(data: data).map({ String(format: "%02x", $0) }).joined() == hashes[name] else { throw AccountError.invalidResponse }
                try data.write(to: staging.appendingPathComponent(name), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
                extracted.insert(name); offset = content + size
            }
            guard extracted == names, try number(offset, 4) == 0x02014b50, valid(staging) else { throw AccountError.invalidResponse }
            if manager.fileExists(atPath: common.path) { try manager.removeItem(at: common) }
            try manager.moveItem(at: staging, to: common)
        }
        let sessions = manager.temporaryDirectory.appendingPathComponent("KikoEntrySessions", isDirectory: true)
        try manager.createDirectory(at: sessions, withIntermediateDirectories: true)
        let directory = sessions.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try manager.createDirectory(at: directory, withIntermediateDirectories: true)
        do {
            for name in names { try manager.copyItem(at: common.appendingPathComponent(name), to: directory.appendingPathComponent(name)) }
            let object: [String: String] = supportURL.map { ["url": $0.absoluteString] } ?? [:]
            let json = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys, .fragmentsAllowed])
            var script = Data("window.supportConfig = ".utf8); script.append(json); script.append(Data(";\n".utf8))
            try script.write(to: directory.appendingPathComponent("support-config.js"), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            return directory.appendingPathComponent("index.html")
        } catch { try? manager.removeItem(at: directory); throw error }
    }
    static func remove(_ index: URL) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("KikoEntrySessions", isDirectory: true).standardizedFileURL
        let directory = index.deletingLastPathComponent().standardizedFileURL
        guard directory.deletingLastPathComponent() == root else { return }
        try? FileManager.default.removeItem(at: directory)
    }
}
