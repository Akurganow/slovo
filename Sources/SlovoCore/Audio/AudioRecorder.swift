/// Captures microphone audio and streams it as live `AudioChunk`s.
///
/// `start()` must consult the `MicrophoneAuthorizer` FIRST and throw
/// `AudioCaptureError.microphoneDenied` without touching the engine when the mic is
/// not authorized. On success it delivers every callback from the first captured
/// frame, so speech spoken while a cue plays still reaches
/// recognition. Both ways to stop finish the stream: `stop()` at once, dropping the
/// buffer being filled, and `stopAfterLastBuffer()` once that buffer is delivered
/// whole or a short deadline passes, so the end of the last word reaches recognition.
public protocol AudioRecorder: Sendable {
    func start() async throws -> AsyncStream<AudioChunk>
    func stop() async
    func stopAfterLastBuffer() async
}
