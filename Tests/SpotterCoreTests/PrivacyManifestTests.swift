import Foundation
import Testing

@testable import SpotterCore

/// Guards privacy: no keycodes or characters, and the code never drifts from the manifest.
@Suite struct PrivacyManifestTests {
    private let sample = EventRecord(
        t: 0, tap: "annotated", type: 10, pid: 0, state: 1, ud: 0, tgtPid: 0, flags: 0, x: 0, y: 0,
        kbType: 0, dx: 0, dy: 0)

    @Test func everyEventFieldIsInManifestAndViceVersa() {
        let modelFields = Set(Mirror(reflecting: sample).children.compactMap(\.label))
        let manifestFields = Set(CollectionManifest.fields.map(\.name))
        #expect(modelFields == manifestFields)
    }

    @Test func noKeycodeOrTextFieldInManifest() {
        let forbidden = ["keycode", "char", "unicode", "text", "string"]
        for field in CollectionManifest.fields {
            let name = field.name.lowercased()
            #expect(!forbidden.contains(where: { name.contains($0) }), "forbidden field: \(name)")
            #expect(name != "key")
        }
    }

    @Test func sourcesNeverReadKeycodesOrCharacters() throws {
        // Walk Sources/ (relative to this file) for APIs that expose which key was pressed.
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources")
        let banned = [
            "keyboardEventKeycode", "keyboardGetUnicodeString", "charactersIgnoringModifiers",
            "keyCode",
        ]
        let files = try #require(FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil))
        var scanned = 0
        for case let url as URL in files where url.pathExtension == "swift" {
            let text = try String(contentsOf: url, encoding: .utf8)
            scanned += 1
            for word in banned {
                #expect(!text.contains(word), "\(url.lastPathComponent) uses banned API: \(word)")
            }
        }
        #expect(scanned > 0, "scanner found no source files (path logic broke)")
    }

    @Test func manifestTextListsEveryField() {
        for f in CollectionManifest.fields {
            #expect(CollectionManifest.text.contains(f.name))
        }
    }
}
