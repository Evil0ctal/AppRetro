import Foundation

/// Persists a one-step undo trail: before any downgrade, snapshot the
/// currently-installed `external_identifier` so the user can repurchase
/// it if the new version is broken.
protocol BackupManaging: Sendable {
    func saveBackup(_ backup: DowngradeBackup)
    func backup(for bundleId: String) -> DowngradeBackup?
    func removeBackup(for bundleId: String)
    func allBackups() -> [DowngradeBackup]
    var useLocalBackup: Bool { get set }
}

final class BackupManager: BackupManaging, @unchecked Sendable {
    private let defaults: UserDefaults
    private let backupsKey = "AppRetro.downgradeBackups"
    private let timeKey = "AppRetro.downgradeBackupTime"
    private let enabledKey = "AppRetro.useLocalBackup"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var useLocalBackup: Bool {
        get { (defaults.object(forKey: enabledKey) as? Bool) ?? true }
        set { defaults.set(newValue, forKey: enabledKey) }
    }

    func saveBackup(_ backup: DowngradeBackup) {
        guard useLocalBackup else { return }
        var all = loadAll()
        all[backup.bundleIdentifier] = backup
        persist(all)
        defaults.set(Date(), forKey: timeKey)
    }

    func backup(for bundleId: String) -> DowngradeBackup? {
        loadAll()[bundleId]
    }

    func removeBackup(for bundleId: String) {
        var all = loadAll()
        all.removeValue(forKey: bundleId)
        persist(all)
    }

    func allBackups() -> [DowngradeBackup] {
        Array(loadAll().values).sorted { $0.createdAt > $1.createdAt }
    }

    // MARK: - Private

    private func loadAll() -> [String: DowngradeBackup] {
        guard let data = defaults.data(forKey: backupsKey),
              let dict = try? JSONDecoder().decode([String: DowngradeBackup].self, from: data)
        else { return [:] }
        return dict
    }

    private func persist(_ dict: [String: DowngradeBackup]) {
        let data = (try? JSONEncoder().encode(dict)) ?? Data()
        defaults.set(data, forKey: backupsKey)
    }
}
