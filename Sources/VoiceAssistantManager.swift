import Foundation
import Speech
import AVFoundation

enum VoiceCommand {
    case openApp(String)
    case closeAll
    case recenter
    case setEnvironment(VirtualEnvironment)
    case hideHUD
    case showHUD
}

class VoiceAssistantManager: NSObject, ObservableObject, SFSpeechRecognizerDelegate {
    @Published var isWakeActive: Bool = false
    @Published var assistantStatus: String = "قل: NOIR شغل"

    var onCommandDetected: ((VoiceCommand) -> Void)?

    private let speechRecognizer = SFSpeechRecognizer(locale: Locale(identifier: "ar-SA"))
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private let audioEngine = AVAudioEngine()

    override init() {
        super.init()
        speechRecognizer?.delegate = self
    }

    func toggleListening() {
        if audioEngine.isRunning {
            stopListening()
        } else {
            startListening()
        }
    }

    func startListening() {
        SFSpeechRecognizer.requestAuthorization { [weak self] authStatus in
            DispatchQueue.main.async {
                guard let self = self, authStatus == .authorized else {
                    self?.assistantStatus = "الصوت غير مفعل"
                    return
                }
                self.beginAudioSession()
            }
        }
    }

    private func beginAudioSession() {
        recognitionTask?.cancel()
        recognitionTask = nil

        let audioSession = AVAudioSession.sharedInstance()
        try? audioSession.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker, .allowBluetooth])
        try? audioSession.setActive(true, options: .notifyOthersOnDeactivation)

        recognitionRequest = SFSpeechAudioBufferRecognitionRequest()
        guard let recognitionRequest = recognitionRequest else { return }
        recognitionRequest.shouldReportPartialResults = true

        let inputNode = audioEngine.inputNode
        recognitionTask = speechRecognizer?.recognitionTask(with: recognitionRequest) { [weak self] result, error in
            guard let self = self else { return }
            if let result = result {
                let text = result.bestTranscription.formattedString.lowercased()
                self.assistantStatus = text
                self.parseCommand(from: text)
            }
            if error != nil || (result?.isFinal ?? false) {
                self.stopListening()
            }
        }

        let recordingFormat = inputNode.outputFormat(forBus: 0)
        inputNode.removeTap(onBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: recordingFormat) { buffer, _ in
            self.recognitionRequest?.append(buffer)
        }

        audioEngine.prepare()
        do {
            try audioEngine.start()
            isWakeActive = true
            assistantStatus = "أسمعك..."
        } catch {
            assistantStatus = "قل: NOIR شغل"
        }
    }

    func stopListening() {
        audioEngine.stop()
        audioEngine.inputNode.removeTap(onBus: 0)
        recognitionRequest?.endAudio()
        isWakeActive = false
        assistantStatus = "قل: NOIR شغل"
    }

    private func parseCommand(from text: String) {
        if text.contains("اغلق") || text.contains("قفل") || text.contains("close") {
            onCommandDetected?(.closeAll)
        } else if text.contains("توسيط") || text.contains("وسط") || text.contains("recenter") {
            onCommandDetected?(.recenter)
        } else if text.contains("اخف") || text.contains("إخفاء") {
            onCommandDetected?(.hideHUD)
        } else if text.contains("اظهر") || text.contains("إظهار") {
            onCommandDetected?(.showHUD)
        } else if text.contains("مطر") {
            onCommandDetected?(.setEnvironment(.rainNight))
        } else if text.contains("فضاء") {
            onCommandDetected?(.setEnvironment(.spaceNebula))
        } else if text.contains("غرفة") || text.contains("كاميرا") {
            onCommandDetected?(.setEnvironment(.passthrough))
        } else if text.contains("يوتيوب") || text.contains("youtube") {
            onCommandDetected?(.openApp("YouTube"))
        } else if text.contains("سفاري") || text.contains("قوقل") || text.contains("safari") {
            onCommandDetected?(.openApp("Safari"))
        } else if text.contains("تيك توك") || text.contains("tiktok") {
            onCommandDetected?(.openApp("TikTok"))
        } else if text.contains("نوير") || text.contains("noir") {
            onCommandDetected?(.openApp("NOIR AI"))
        } else if text.contains("اعدادات") || text.contains("إعدادات") || text.contains("settings") {
            onCommandDetected?(.openApp("الإعدادات"))
        }
    }
}
