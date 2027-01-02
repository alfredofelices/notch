import Foundation
import NotchCore

struct ClaudeSettings {
    let url: URL
    let hook: ClaudeHook

    func update(install: Bool) throws {
        let file = url.resolvingSymlinksInPath()
        let folder = file.deletingLastPathComponent()
        let backup = file.appendingPathExtension("notch-backup")
        let manager = FileManager.default
        var info = stat()
        let exists = lstat(file.path, &info) == 0
        guard exists ? info.st_mode & S_IFMT == S_IFREG : errno == ENOENT else { throw CocoaError(.fileReadUnknown) }
        if !exists && !install { return }
        let current = exists ? try Data(contentsOf: file) : Data("{}".utf8)
        let original = manager.fileExists(atPath: backup.path) ? try Data(contentsOf: backup) : nil
        let updated = try hook.updating(current, install: install, original: original)
        guard updated != current else { return }
        try manager.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])

        let temp = folder.appending(path: UUID().uuidString)
        let mode = exists ? info.st_mode & 0o777 : 0o600
        func write(_ data: Data, to destination: URL, replace: Bool) throws {
            try data.write(to: temp, options: .withoutOverwriting)
            defer { try? manager.removeItem(at: temp) }
            guard chmod(temp.path, mode) == 0,
                  renamex_np(temp.path, destination.path, replace ? 0 : UInt32(RENAME_EXCL)) == 0
            else { throw CocoaError(.fileWriteUnknown) }
        }
        if exists && original == nil { try write(current, to: backup, replace: false) }
        if exists {
            // Do not overwrite edits made while we prepared the change.
            guard try Data(contentsOf: file) == current else { throw CocoaError(.fileWriteUnknown) }
        }
        try write(updated, to: file, replace: exists)
    }
}
