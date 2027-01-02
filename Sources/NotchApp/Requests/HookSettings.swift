import Foundation
import NotchCore

struct HookSettings {
    let url: URL
    let hook: AgentHook
    let defaults: UserDefaults

    @discardableResult
    func update(install: Bool) throws -> Bool {
        let file = url.resolvingSymlinksInPath()
        let folder = file.deletingLastPathComponent()
        let backup = file.appendingPathExtension("notch-backup")
        let manager = FileManager.default
        let createdKey = "NotchCreated." + file.path
        if hook.kind == .codex && !manager.fileExists(atPath: folder.path) { return false }
        var info = stat()
        let exists = lstat(file.path, &info) == 0
        guard exists ? info.st_mode & S_IFMT == S_IFREG : errno == ENOENT else { throw CocoaError(.fileReadUnknown) }
        if !exists && !install { return false }
        let current = exists ? try Data(contentsOf: file) : Data("{}".utf8)
        let original = manager.fileExists(atPath: backup.path) ? try Data(contentsOf: backup) : nil
        let updated = try hook.updating(current, install: install, original: original)
        guard updated != current else { return install }
        let created = defaults.bool(forKey: createdKey)
        if !install, hook.kind == .codex, created,
           let root = try JSONSerialization.jsonObject(with: updated) as? [String: Any], root.isEmpty {
            guard try Data(contentsOf: file) == current else { throw CocoaError(.fileWriteUnknown) }
            try manager.removeItem(at: file)
            defaults.removeObject(forKey: createdKey)
            return false
        }
        try manager.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])

        let temp = folder.appending(path: UUID().uuidString)
        let mode = exists ? info.st_mode & 0o777 : 0o600
        func write(_ data: Data, to destination: URL, replace: Bool) throws {
            let fd = open(temp.path, O_WRONLY | O_CREAT | O_EXCL, 0o600)
            guard fd >= 0 else { throw CocoaError(.fileWriteUnknown) }
            let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
            defer { try? manager.removeItem(at: temp) }
            try handle.write(contentsOf: data)
            guard fchmod(fd, mode) == 0 else { throw CocoaError(.fileWriteUnknown) }
            try handle.close()
            guard renamex_np(temp.path, destination.path, replace ? 0 : UInt32(RENAME_EXCL)) == 0
            else { throw CocoaError(.fileWriteUnknown) }
        }
        if exists && original == nil && !created { try write(current, to: backup, replace: false) }
        if exists {
            // Do not overwrite edits made while we prepared the change.
            guard try Data(contentsOf: file) == current else { throw CocoaError(.fileWriteUnknown) }
        }
        try write(updated, to: file, replace: exists)
        if !exists { defaults.set(true, forKey: createdKey) }
        if !install { defaults.removeObject(forKey: createdKey) }
        return install
    }
}
