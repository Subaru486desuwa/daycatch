import AVFoundation

/// 用麦克风录音，边录边听写
@MainActor
final class SpeechRecorder {
    private let transcription: SpeechTranscription
    private let onFailure: @MainActor @Sendable () -> Void
    private var engine: AVAudioEngine?
    private var observer: (any NSObjectProtocol)?
    private var reconnecting: Task<Void, Never>?

    /// - Parameter onFailure: 听到一半断了，之后说的不会再有文字
    init(onText: @escaping @MainActor @Sendable (String) -> Void, onFailure: @escaping @MainActor @Sendable () -> Void) async throws {
        self.onFailure = onFailure
        transcription = try await SpeechTranscription(onText: onText, onFailure: onFailure)
        do {
            // 准备的时候就取消了：不要再打开麦克风
            try Task.checkCancellation()
            try start()
        } catch {
            cancel()
            throw error
        }
    }

    /// 说完了：关掉麦克风，等最后几个字出来
    func finish() async throws {
        stop()
        try await transcription.finish()
    }

    func cancel() {
        stop()
        transcription.cancel()
    }

    private func start() throws {
        let engine = AVAudioEngine(), microphone = engine.inputNode
        // 没有麦克风时采样率是 0，直接装 tap 会崩溃
        guard microphone.outputFormat(forBus: 0).sampleRate > 0 else { throw Failure.noMicrophone }
        self.engine = engine
        // 换麦克风、蓝牙耳机切到通话模式都会让引擎停下。设备刚出现时可能还没准备好，所以多试几次，
        // 还不行就说出来，不能让界面一直显示在听
        let id = ObjectIdentifier(engine)
        observer = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                // 通知可能在停止录音之后才送到，那时不能再打开麦克风
                guard let self, self.engine.map(ObjectIdentifier.init) == id else { return }
                self.stop()
                self.reconnecting = Task {
                    for delay in [0, 0.5, 1, 2] {
                        try? await Task.sleep(for: .seconds(delay))
                        guard !Task.isCancelled else { return }
                        do { return try self.start() } catch { self.closeMicrophone() }
                    }
                    self.onFailure()
                }
            }
        }
        microphone.installTap(onBus: 0, bufferSize: 4096, format: nil, block: transcription.makeTap())
        try engine.start()
    }

    private func stop() {
        reconnecting?.cancel()
        closeMicrophone()
    }

    private func closeMicrophone() {
        observer.map(NotificationCenter.default.removeObserver)
        observer = nil
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
    }
}
