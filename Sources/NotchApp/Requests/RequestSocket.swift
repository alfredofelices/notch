import Foundation

final class RequestSocket {
    private let path: String
    private let inode: ino_t
    private let source: DispatchSourceRead

    init(url: URL, queue: DispatchQueue, acceptClient: @escaping @Sendable (Int32) -> Void) throws {
        let folder = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        // Serialize the stale check and bind, including the moment before listen().
        let directory = open(folder.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_EXLOCK | O_NONBLOCK)
        guard directory >= 0 else { throw POSIXError(.EADDRINUSE) }
        defer { close(directory) }
        var info = stat()
        guard fstat(directory, &info) == 0, info.st_uid == geteuid(), fchmod(directory, 0o700) == 0 else {
            throw POSIXError(.EACCES)
        }

        path = url.path
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        address.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        let bytes = Array(url.path.utf8) + [0]
        guard bytes.count <= MemoryLayout.size(ofValue: address.sun_path) else { throw POSIXError(.ENAMETOOLONG) }
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: bytes) }

        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw POSIXError(.EMFILE) }
        var listening = false
        defer { if !listening { close(fd) } }
        guard fcntl(fd, F_SETFL, O_NONBLOCK) == 0 else { throw POSIXError(.EIO) }
        try withUnsafePointer(to: address) { pointer in
            try pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { addr in
                let size = socklen_t(address.sun_len)
                if lstat(url.path, &info) == 0 {
                    guard info.st_mode & S_IFMT == S_IFSOCK, info.st_uid == geteuid(),
                          connect(fd, addr, size) < 0, errno == ECONNREFUSED,
                          Self.remove(url.path, inode: info.st_ino) else { throw POSIXError(.EADDRINUSE) }
                }
                guard bind(fd, addr, size) == 0 else { throw POSIXError(.EADDRINUSE) }
            }
        }
        guard lstat(url.path, &info) == 0, info.st_mode & S_IFMT == S_IFSOCK else { throw POSIXError(.EIO) }
        inode = info.st_ino
        guard chmod(url.path, 0o600) == 0, listen(fd, 16) == 0 else {
            _ = Self.remove(url.path, inode: inode)
            throw POSIXError(.EACCES)
        }
        listening = true
        source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
        source.setCancelHandler { close(fd) }
        source.setEventHandler {
            let client = accept(fd, nil, nil)
            guard client >= 0 else { return }
            var uid = uid_t(), gid = gid_t(), yes: Int32 = 1
            guard getpeereid(client, &uid, &gid) == 0, uid == geteuid(),
                  fcntl(client, F_SETFL, O_NONBLOCK) == 0,
                  setsockopt(client, SOL_SOCKET, SO_NOSIGPIPE, &yes, socklen_t(MemoryLayout.size(ofValue: yes))) == 0
            else { close(client); return }
            acceptClient(client)
        }
        source.resume()
    }

    private static func remove(_ path: String, inode: ino_t) -> Bool {
        var info = stat()
        return lstat(path, &info) == 0 && info.st_mode & S_IFMT == S_IFSOCK && info.st_ino == inode && unlink(path) == 0
    }

    deinit {
        source.cancel()
        _ = Self.remove(path, inode: inode)
    }
}
