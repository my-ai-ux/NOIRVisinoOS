import Foundation
import Speech
import AVFoundation

class VoiceAssistantManager: ObservableObject {
    @Published var isListening = false
    @Published var isWakeActive = false
    @Published var assistantStatus = "قل: NOIR شغل"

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
                        DispatchQueue.main.async { self.startContinuousListening() }
                    }
                }
            }
        }
    }

    func toggleListening() {
        if isListening { stopListening() } else { requestPermissionsAndStart() }
    }

    func startContinuousListening() {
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
        let format = inputNode.outputFormat(forBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            recognitionRequest.append(buffer)
        }

        audioEngine.prepare()
        try? audioEngine.start()

        DispatchQueue.main.async {
            self.isListening = true
            self.assistantStatus = self.isWakeActive ? "NOIR مفعل - أمرك؟" : "قل: NOIR شغل"
        }

        recognitionTask = speechRecognizer?.recognitionTask(with: recognitionRequest) { [weak self] result, error in
            guard let self = self else { return }
            if let result = result {
                let text = result.bestTranscription.formattedString.lowercased()
                DispatchQueue.main.async { self.processContinuousSpeech(text) }
            }
            if error != nil || (result?.isFinal ?? false) {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    if self.isListening { self.startContinuousListening() }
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
    }

    private func processContinuousSpeech(_ text: String) {
        // 1. أمر التفعيل: NOIR شغل
        if !isWakeActive && (text.contains("noir شغل") || text.contains("نوير شغل")) {
            isWakeActive = true
            speak("هلا، معك نوير")
            assistantStatus = "NOIR مفعل - أمرك؟"
            restartBuffer()
            return
        }

        // 2. أمر الإيقاف: NOIR طف
        if isWakeActive && (text.contains("noir طف") || text.contains("نوير طف") || text.contains("نوير طفي")) {
            isWakeActive = false
            speak("تم الإيقاف")
            assistantStatus = "قل: NOIR شغل"
            restartBuffer()
            return
        }

        // 3. تنفيذ الأوامر فقط إذا كان NOIR مفعل
        guard isWakeActive else { return }

        if text.contains("يوتيوب") || text.contains("youtube") {
            execute(.openApp("YouTube"), reply: "تم فتح يوتيوب")
        } else if text.contains("سفاري") || text.contains("متصفح") || text.contains("safari") {
            execute(.openApp("Safari"), reply: "تم فتح المتصفح")
        } else if text.contains("ذكاء") || text.contains("ai") {
            execute(.openApp("NOIR AI"), reply: "تم فتح نوير الذكي")
        } else if text.contains("سكر") || text.contains("اغلق") {
            execute(.closeAll, reply: "تم إغلاق النوافذ")
        } else if text.contains("رتب") || text.contains("توسيط") {
            execute(.recenterWindows, reply: "تم التوسيط")
        } else if text.contains("ابحث عن ") {
            let query = text.components(separatedBy: "ابحث عن ").last ?? ""
            if query.count > 2 {
                execute(.searchWeb(query), reply: "جاري البحث عن \(query)")
            }
        }
    }

    private func execute(_ action: VoiceAction, reply: String) {
        onCommandExecuted?(action)
        assistantStatus = reply
        speak(reply)
        restartBuffer()
    }

    private func restartBuffer() {
        // تفريغ النص القديم حتى لا يتكرر تنفيذ نفس الأمر
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            if self.isListening { self.startContinuousListening() }
        }
    }

    private func speak(_ text: String) {
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: "ar-SA")
        utterance.rate = 0.54
        synthesizer.speak(utterance)
    }
}
