import Foundation
import Speech
import AVFoundation

class VoiceAssistantManager: ObservableObject {
    @Published var isListening = false
    @Published var lastTranscript = ""
    @Published var assistantStatus = "قل \"نوير\" أو اضغط المايك"

    private let speechRecognizer = SFSpeechRecognizer(locale: Locale(identifier: "ar-SA"))
    private let audioEngine = AVAudioEngine()
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private let synthesizer = AVSpeechSynthesizer()

    var onCommandExecuted: ((VoiceAction) -> Void)?

    enum VoiceAction {
        case openApp(String)
        case searchWeb(String)
        case closeAll
        case recenterWindows
    }

    func requestPermissionsAndStart() {
        SFSpeechRecognizer.requestAuthorization { status in
            if status == .authorized {
                AVAudioApplication.requestRecordPermission { granted in
                    if granted {
                        DispatchQueue.main.async { self.startListening() }
                    }
                }
            }
        }
    }

    func toggleListening() {
        if isListening {
            stopListening()
        } else {
            requestPermissionsAndStart()
        }
    }

    func startListening() {
        stopListening()

        let audioSession = AVAudioSession.sharedInstance()
        try? audioSession.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker, .allowBluetooth])
        try? audioSession.setActive(true, options: .notifyOthersOnDeactivation)

        recognitionRequest = SFSpeechAudioBufferRecognitionRequest()
        guard let recognitionRequest = recognitionRequest else { return }
        recognitionRequest.shouldReportPartialResults = true
        if speechRecognizer?.supportsOnDeviceRecognition == true {
            recognitionRequest.requiresOnDeviceRecognition = true
        }

        let inputNode = audioEngine.inputNode
        let recordingFormat = inputNode.outputFormat(forBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: recordingFormat) { buffer, _ in
            recognitionRequest.append(buffer)
        }

        audioEngine.prepare()
        try? audioEngine.start()

        DispatchQueue.main.async {
            self.isListening = true
            self.assistantStatus = "أسمعك..."
        }

        recognitionTask = speechRecognizer?.recognitionTask(with: recognitionRequest) { [weak self] result, error in
            guard let self = self else { return }
            if let result = result {
                let text = result.bestTranscription.formattedString
                DispatchQueue.main.async {
                    self.lastTranscript = text
                    self.parseCommand(text.lowercased())
                }
            }
            if error != nil || (result?.isFinal ?? false) {
                DispatchQueue.main.async {
                    self.stopListening()
                }
            }
        }
    }

    func stopListening() {
        audioEngine.stop()
        audioEngine.inputNode.removeTap(onBus: 0)
        recognitionRequest?.endAudio()
        recognitionTask?.cancel()
        recognitionRequest = nil
        recognitionTask = nil
        isListening = false
        assistantStatus = "جاهز"
    }

    private func parseCommand(_ text: String) {
        if text.contains("يوتيوب") || text.contains("youtube") {
            executeAndRespond(.openApp("YouTube"), reply: "تم فتح يوتيوب")
        } else if text.contains("سفاري") || text.contains("متصفح") || text.contains("safari") {
            executeAndRespond(.openApp("Safari"), reply: "تم فتح المتصفح")
        } else if text.contains("ذكاء") || text.contains("نوير") || text.contains("ai") {
            executeAndRespond(.openApp("NOIR AI"), reply: "تفضل، مساعد نوير معك")
        } else if text.contains("سكر") || text.contains("اغلق") || text.contains("close") {
            executeAndRespond(.closeAll, reply: "تم إغلاق جميع النوافذ")
        } else if text.contains("رتب") || text.contains("نصف") || text.contains("recenter") {
            executeAndRespond(.recenterWindows, reply: "تمت إعادة توسيط النوافذ أمامك")
        } else if text.contains("ابحث عن ") {
            let query = text.components(separatedBy: "ابحث عن ").last ?? ""
            if !query.isEmpty {
                executeAndRespond(.searchWeb(query), reply: "جاري البحث عن \(query)")
            }
        }
    }

    private func executeAndRespond(_ action: VoiceAction, reply: String) {
        stopListening()
        onCommandExecuted?(action)
        assistantStatus = reply
        let utterance = AVSpeechUtterance(string: reply)
        utterance.voice = AVSpeechSynthesisVoice(language: "ar-SA")
        utterance.rate = 0.52
        synthesizer.speak(utterance)
    }
}
