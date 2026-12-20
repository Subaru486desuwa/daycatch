import AVFoundation

/// 把麦克风的音频转成识别器要的格式（单声道、低采样率）。每次接上麦克风用一个，只在音频线程上用
final class SpeechAudioConverter {
    private let format: AVAudioFormat
    private var converter: AVAudioConverter?

    init(to format: AVAudioFormat) { self.format = format }

    /// 返回 nil：这一小段转换后还不够一帧
    func convert(_ input: AVAudioPCMBuffer) throws -> AVAudioPCMBuffer? {
        // convert 在返回之前就会调完输入回调，不会真的并发
        nonisolated(unsafe) let buffer = Self.mono(input)
        nonisolated(unsafe) var isConsumed = false
        if converter?.inputFormat != buffer.format {
            converter = AVAudioConverter(from: buffer.format, to: format)
            // 从第一帧就开始输出，不为了采样率转换的精度丢掉开头
            converter?.primeMethod = .none
        }
        let capacity = (Double(buffer.frameLength) * format.sampleRate / buffer.format.sampleRate).rounded(.up) + 16
        guard let converter, let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(capacity)) else { throw Failure("AVAudioConverter") }
        let result = converter.convert(to: output, error: nil) { _, status in
            status.pointee = isConsumed ? .noDataNow : .haveData
            defer { isConsumed = true }
            return isConsumed ? nil : buffer
        }
        guard result != .error else { throw Failure("AVAudioConverter") }
        return output.frameLength > 0 ? output : nil
    }

    /// 系统的转换器遇到双声道只取左边，遇到四声道干脆没有声音，都不报错。
    /// 所以先把各路平均成一路，话筒接在声卡的哪个口都听得到
    private static func mono(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer {
        let channels = Int(buffer.format.channelCount), stride = buffer.stride
        guard channels > 1, let source = buffer.floatChannelData,
              let format = AVAudioFormat(standardFormatWithSampleRate: buffer.format.sampleRate, channels: 1),
              let mixed = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: buffer.frameCapacity), let target = mixed.floatChannelData?[0]
        else { return buffer }
        mixed.frameLength = buffer.frameLength
        for frame in 0..<Int(buffer.frameLength) {
            target[frame] = (0..<channels).reduce(0) { $0 + source[$1][frame * stride] } / Float(channels)
        }
        return mixed
    }
}
