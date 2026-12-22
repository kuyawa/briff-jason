import Foundation
import XCTest
@testable import BriffJason

@MainActor
final class SampleVaultTests: XCTestCase {
    private func makeTemporaryFolder() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("BriffJasonSampleVaultTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        return url
    }

    private func withVaultOverride<T>(
        _ path: String,
        _ body: () throws -> T
    ) rethrows -> T {
        let key = "JASON_SAMPLE_VAULT_PATH"
        let old = ProcessInfo.processInfo.environment[key]
        setenv(key, path, 1)
        defer {
            if let old { setenv(key, old, 1) } else { unsetenv(key) }
        }
        return try body()
    }

    private func waitForScan(_ model: AppModel, timeout: TimeInterval = 5) async {
        let deadline = Date().addingTimeInterval(timeout)
        while (model.isLoadingFolder || model.hasPendingDocumentLoads) && Date() < deadline {
            try? await Task.sleep(for: .milliseconds(25))
        }
        XCTAssertFalse(model.isLoadingFolder)
        XCTAssertFalse(model.hasPendingDocumentLoads)
    }

    func testExistingVaultGetsMissingBundledSamplesWithoutOverwritingEdits() throws {
        let root = try makeTemporaryFolder()
        let vault = root.appendingPathComponent("Sample Vault", isDirectory: true)
        try FileManager.default.createDirectory(at: vault, withIntermediateDirectories: true)
        let welcome = vault.appendingPathComponent("01-welcome.json")
        let custom = #"{"edited":true,"note":"keep this edit"}"# + "\n"
        try custom.write(to: welcome, atomically: true, encoding: .utf8)

        let prepared = try withVaultOverride(vault.path) { () -> URL in
            XCTAssertTrue(SampleVault.isManagedVault(vault))
            return try SampleVault.prepare()
        }

        XCTAssertEqual(prepared.standardizedFileURL, vault.standardizedFileURL)
        XCTAssertEqual(try String(contentsOf: welcome, encoding: .utf8), custom)
        let names = try FileManager.default
            .contentsOfDirectory(atPath: vault.path)
            .filter { $0.hasSuffix(".json") }
            .sorted()
        XCTAssertEqual(names.count, 7)
        XCTAssertEqual(names, [
            "01-welcome.json",
            "02-syntax-lab.json",
            "03-nested-catalog.json",
            "04-numbers.json",
            "05-empty-containers.json",
            "06-unicode-and-escapes.json",
            "07-compact-request.json",
        ])
        let compact = try String(
            contentsOf: vault.appendingPathComponent("07-compact-request.json"),
            encoding: .utf8
        )
        XCTAssertEqual(compact.split(whereSeparator: \.isNewline).count, 1)

        // A second prepare is idempotent and still preserves the user's edit.
        _ = try withVaultOverride(vault.path) { try SampleVault.prepare() }
        XCTAssertEqual(try String(contentsOf: welcome, encoding: .utf8), custom)
        XCTAssertEqual(
            try FileManager.default.contentsOfDirectory(atPath: vault.path)
                .filter { $0.hasSuffix(".json") }.count,
            7
        )
    }

    func testOpeningARestoredManagedVaultMergesMissingSamples() async throws {
        let root = try makeTemporaryFolder()
        let vault = root.appendingPathComponent("Sample Vault", isDirectory: true)
        try FileManager.default.createDirectory(at: vault, withIntermediateDirectories: true)
        let welcome = vault.appendingPathComponent("01-welcome.json")
        let custom = #"{"edited":true}"#
        try custom.write(to: welcome, atomically: true, encoding: .utf8)
        let suite = "BriffJasonSampleRestoreTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        setenv("JASON_SAMPLE_VAULT_PATH", vault.path, 1)
        defer { unsetenv("JASON_SAMPLE_VAULT_PATH") }
        let model = AppModel(defaults: defaults, launchArguments: ["BriffJason"])
        model.openFolder(vault)
        await waitForScan(model)

        XCTAssertEqual(model.documents.count, 7)
        XCTAssertEqual(model.documents.first?.relativePath, "01-welcome.json")
        XCTAssertEqual(model.documents.first?.content, custom)
        XCTAssertTrue(model.documents.contains { $0.relativePath == "07-compact-request.json" })
    }
}
