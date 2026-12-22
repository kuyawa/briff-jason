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
            if let bundled = bundledSamplesURL() {
                do {
                    try installMissingSamples(from: bundled, to: vault)
                } catch {
                    throw VaultError(
                        message: "New bundled JSON samples couldn’t be added. \(error.localizedDescription)"
                    )
                }
            }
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

    /// True for the app-managed Sample Vault (or the isolated UI-test vault).
    /// Used when the last open folder is restored, so newly bundled samples
    /// are added without overwriting any edits already in the user's vault.
    static func isManagedVault(_ url: URL) -> Bool {
        let target = url.standardizedFileURL.path
        if let override = ProcessInfo.processInfo.environment["JASON_SAMPLE_VAULT_PATH"],
           !override.isEmpty {
            return URL(fileURLWithPath: override, isDirectory: true)
                .standardizedFileURL.path == target
        }
        guard let support = try? FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: false
        ) else { return false }
        let managed = support
            .appendingPathComponent("Briff Jason", isDirectory: true)
            .appendingPathComponent(folderName, isDirectory: true)
            .standardizedFileURL.path
        return managed == target
    }

    /// Add only sample files that are not already in the vault. Existing
    /// files are left alone so user edits survive app updates.
    private static func installMissingSamples(from bundled: URL, to vault: URL) throws {
        let manager = FileManager.default
        let samples = try manager.contentsOfDirectory(
            at: bundled,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        )
        for source in samples where JSONFileSupport.isSupported(source) {
            let destination = vault.appendingPathComponent(source.lastPathComponent)
            guard !manager.fileExists(atPath: destination.path) else { continue }
            try manager.copyItem(at: source, to: destination)
        }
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
