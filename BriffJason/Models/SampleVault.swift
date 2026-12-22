import Foundation

/// The sample vault is copied out of the read-only app bundle into Application
/// Support the first time it is opened, so its files can be edited and saved.
enum SampleVault {
    static let folderName = "Sample Vault"

    private struct VaultError: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    static func prepare() throws -> URL {
        let manager = FileManager.default
        let vault: URL
        if let override = ProcessInfo.processInfo.environment["JASON_SAMPLE_VAULT_PATH"],
           !override.isEmpty {
            // UI tests use an isolated copy so they never depend on (or
            // modify) the Sample Vault the user may have edited.
            vault = URL(fileURLWithPath: override, isDirectory: true)
        } else {
            let support = try manager.url(
                for: .applicationSupportDirectory,
                in: .userDomainMask,
                appropriateFor: nil,
                create: true
            )
            vault = support
                .appendingPathComponent("Briff Jason", isDirectory: true)
                .appendingPathComponent(folderName, isDirectory: true)
        }

        if manager.fileExists(atPath: vault.path) {
            return vault
        }

        guard let bundled = bundledSamplesURL() else {
            throw VaultError(message: "The bundled JSON samples couldn’t be found.")
        }

        do {
            try manager.createDirectory(
                at: vault.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try manager.copyItem(at: bundled, to: vault)
        } catch {
            throw VaultError(message: "The sample JSON files couldn’t be prepared. \(error.localizedDescription)")
        }
        return vault
    }

    private static func bundledSamplesURL() -> URL? {
        if let url = Bundle.main.url(forResource: "Samples", withExtension: nil),
           FileManager.default.fileExists(atPath: url.path) {
            return url
        }
        if let resources = Bundle.main.resourceURL {
            let url = resources.appendingPathComponent("Samples", isDirectory: true)
            if FileManager.default.fileExists(atPath: url.path) {
                return url
            }
        }
        return nil
    }
}
