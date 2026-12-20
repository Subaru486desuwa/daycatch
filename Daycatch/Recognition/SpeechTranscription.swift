import AVFoundation
import Speech

extension Failure {
    static var noMicrophone: Failure { Failure(L("没有找到麦克风。请在「系统设置 → 声音 → 输入」里选一个。", "No microphone found. Choose one in System Settings → Sound → Input.")) }
    static var noDictation: Failure { Failure(L("这台 Mac 不支持中文听写。", "Chinese dictation isn’t available on this Mac.")) }
}

/// 一次听写：陆续喂进音频，实时给出到目前为止的全文。在本机完成，不保存录音。
/// 不碰麦克风（见 `SpeechRecorder`），这样可以拿录音文件走同一段代码测试
final class SpeechTranscription: Sendable {
    /// 常说的英文术语；不提示的话会被听成发音相近的中文
    private static let vocabulary = ["rebuttal", "GPU", "baseline", "checkpoint", "diffusion", "PPT", "ICASSP"]

    private let format: AVAudioFormat
    private let analyzer: SpeechAnalyzer
    private let input: AsyncThrowingStream<AnalyzerInput, any Error>.Continuation
    private let analysis: Task<CMTime?, any Error>
    private let results: Task<Void, any Error>

    /// - Parameters:
    ///   - onText: 每次有新结果时调用，参数是这次听写到目前为止的全文
    ///   - onFailure: 听到一半出错时调用，之后不会再有文字；自己取消的不算
    init(onText: @escaping @MainActor @Sendable (String) -> Void, onFailure: @escaping @MainActor @Sendable () -> Void) async throws {
        guard let locale = await DictationTranscriber.supportedLocale(equivalentTo: Locale(identifier: "zh-CN")) else { throw Failure.noDictation }
        let transcriber = DictationTranscriber(locale: locale, preset: .progressiveLongDictation)
        // 这台 Mac 还没有中文听写模型时，由系统下载一次
        try await AssetInventory.assetInstallationRequest(supporting: [transcriber])?.downloadAndInstall()
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) else { throw Failure.noDictation }
        self.format = format
        let analyzer = SpeechAnalyzer(modules: [transcriber]), context = AnalysisContext()
        self.analyzer = analyzer
        context.contextualStrings = [.general: Self.vocabulary]
        try await analyzer.setContext(context)

        let report: @MainActor @Sendable () -> Void = { if !Task.isCancelled { onFailure() } }
        let (stream, input) = AsyncThrowingStream<AnalyzerInput, any Error>.makeStream()
        self.input = input
        results = Task {
            do {
                var settled = ""
                for try await result in transcriber.results {
                    // 没定稿的结果会被后面的覆盖，只有定稿的才累加
                    let latest = settled + String(result.text.characters)
                    if result.isFinal { settled = latest }
                    await MainActor.run { if !Task.isCancelled { onText(latest) } }
                }
            } catch {
                await report()
                throw error
            }
        }
        analysis = Task {
            do { return try await analyzer.analyzeSequence(stream) } catch {
                await report()
                throw error
            }
        }
    }

    /// 给音频线程用的回调：转成识别器要的格式再送进去。
    /// 必须在这个不属于主线程的类里创建，否则闭包会带上主线程隔离，在音频线程上一运行就崩溃
    func makeTap() -> AVAudioNodeTapBlock {
        let converter = SpeechAudioConverter(to: format)
        return { [input] buffer, _ in
            do {
                if let audio = try converter.convert(buffer) { input.yield(AnalyzerInput(buffer: audio)) }
            } catch {
                // 让识别带着这个错误结束，和识别器自己出错走同一条路
                input.finish(throwing: error)
            }
        }
    }

    /// 说完了：等最后几个字出来
    func finish() async throws {
        input.finish()
        do {
            // 一点音频都没收到时，识别器不会结束结果流，等下去会一直卡住
            guard let end = try await analysis.value else { return cancel() }
            try await analyzer.finalizeAndFinish(through: end)
            try await results.value
        } catch {
            cancel()
            throw error
        }
    }

    func cancel() {
        results.cancel()
        analysis.cancel()
        input.finish()
        Task { await analyzer.cancelAndFinishNow() }
    }
}
