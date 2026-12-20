import Vision

/// 截图识别：系统的 `screencapture` 交互框选，再在本机识别文字。图片只放在临时目录，识别后立即删除，不上传
enum ScreenCapture {
    /// 返回截图文件；用户按 esc 取消时返回 nil
    static func capture() async throws -> URL? {
        let file = FileManager.default.temporaryDirectory.appending(path: "daycatch-\(UUID().uuidString).png")
        let process = Process()
        process.executableURL = URL(filePath: "/usr/sbin/screencapture")
        // -i 交互框选（空格切换窗口模式）  -x 不播放声音  -o 窗口截图不带阴影
        process.arguments = ["-i", "-x", "-o", file.path]
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            process.terminationHandler = { _ in continuation.resume() }
            do { try process.run() } catch {
                process.terminationHandler = nil
                continuation.resume(throwing: error)
            }
        }
        return FileManager.default.fileExists(atPath: file.path) ? file : nil
    }

    /// 识别图里的简体中文和英文，按阅读顺序拼起来
    @concurrent static func text(in file: URL) async throws -> String {
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            throw Failure(L("无法读取截图", "Couldn’t read the screenshot"))
        }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["zh-Hans", "en-US"]
        request.usesLanguageCorrection = true
        try VNImageRequestHandler(cgImage: image).perform([request])
        return lines((request.results ?? []).compactMap { result in result.topCandidates(1).first.map { (result.boundingBox, $0.string) } })
    }

    /// 从上到下，同一行从左到右。Vision 的坐标原点在左下角
    static func lines(_ boxes: [(box: CGRect, text: String)]) -> String {
        var rows: [[(box: CGRect, text: String)]] = []
        for item in boxes.sorted(by: { $0.box.midY > $1.box.midY }) {
            if let first = rows.last?.first?.box, abs(first.midY - item.box.midY) < min(first.height, item.box.height) * 0.5 {
                rows[rows.count - 1].append(item)
            } else {
                rows.append([item])
            }
        }
        return rows.map { $0.sorted { $0.box.minX < $1.box.minX }.map(\.text).joined(separator: " ") }.joined(separator: "\n")
    }
}
