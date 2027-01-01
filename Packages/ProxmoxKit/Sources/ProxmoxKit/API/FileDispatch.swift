import Foundation

/// A form with a file in it, written as it is sent: the file may be larger than the memory.
final class FileDispatch: NSObject, URLSessionTaskDelegate, Sendable {
    private let boundary = "trame-\(UUID().uuidString)"
    private let (head, tail): (Data, Data)
    private let file: URL
    private let length: Int64
    private let progress: @Sendable (Double) -> Void

    /// - Parameters:
    ///   - fields: Proxmox reads them only when they come before the file.
    ///   - progress: from 0 to 1, from any thread.
    init(_ file: LocalFile, with fields: KeyValuePairs<String, String>, progress: @escaping @Sendable (Double) -> Void) {
        var text = ""
        for (name, value) in fields { text += "--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n" }
        text += "--\(boundary)\r\nContent-Disposition: form-data; name=\"filename\"; filename=\"\(file.name)\"\r\nContent-Type: application/octet-stream\r\n\r\n"
        (head, tail) = (Data(text.utf8), Data("\r\n--\(boundary)--\r\n".utf8))
        (self.file, self.progress) = (file.url, progress)
        length = Int64(head.count) + file.size + Int64(tail.count)
    }

    func fill(_ request: inout URLRequest) {
        request.httpBody = nil
        request.httpBodyStream = stream()
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        // Proxmox takes no file whose length it does not know.
        request.setValue(String(length), forHTTPHeaderField: "Content-Length")
        // Once it has everything, it still has to put it down.
        request.timeoutInterval = 120
    }

    /// A new one each time: what has been read is gone.
    private func stream() -> InputStream? {
        var (input, output): (InputStream?, OutputStream?)
        Stream.getBoundStreams(withBufferSize: 1 << 20, inputStream: &input, outputStream: &output)
        guard let output, let handle = try? FileHandle(forReadingFrom: file) else { return nil }
        nonisolated(unsafe) let mouth = output
        let (head, tail) = (head, tail)
        // Writing waits for whoever reads at the other end, so it has a thread of its own.
        Thread {
            mouth.open()
            defer {
                mouth.close()
                try? handle.close()
            }
            guard mouth.takes(head) else { return }
            while let piece = try? handle.read(upToCount: 1 << 20), !piece.isEmpty {
                guard mouth.takes(piece) else { return }
            }
            _ = mouth.takes(tail)
        }.start()
        return input
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, needNewBodyStream completionHandler: @escaping @Sendable (InputStream?) -> Void) { completionHandler(stream()) }

    func urlSession(_ session: URLSession, task: URLSessionTask, didSendBodyData bytesSent: Int64, totalBytesSent: Int64, totalBytesExpectedToSend: Int64) {
        progress(min(1, Double(totalBytesSent) / Double(length)))
    }
}

extension OutputStream {
    /// `false` when nobody reads any more.
    fileprivate func takes(_ data: Data) -> Bool {
        data.withUnsafeBytes { bytes in
            guard let start = bytes.bindMemory(to: UInt8.self).baseAddress else { return true }
            var written = 0
            while written < bytes.count {
                let count = write(start + written, maxLength: bytes.count - written)
                guard count > 0 else { return false }
                written += count
            }
            return true
        }
    }
}
