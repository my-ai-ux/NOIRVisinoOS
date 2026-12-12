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
        case toggleCinema(Bool)
        case toggleHeadLock(Bool)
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
        let session = AVAudioSession.sharedInstance()
        // mixWithOthers يمنع يوتيوب من إيقاف المايك والعكس
        try? session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetooth, .mixWithOthers])
        try? session.setActive(true, options: .notifyOthersOnDeactivation)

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
                DispatchQueue.main.async {
                    self.processSpeech(text, isFinal: result.isFinal)
                }
            }
            if error != nil || (result?.isFinal ?? false) {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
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

    private func processSpeech(_ text: String, isFinal: Bool) {
        if !isWakeActive && (text.contains("noir شغل") || text.contains("نوير شغل")) {
            isWakeActive = true
            speak("هلا، معك نوير")
            assistantStatus = "NOIR مفعل - أمرك؟"
            restartBuffer()
            return
        }

        if isWakeActive && (text.contains("noir طف") || text.contains("نوير طف") || text.contains("نوير طفي")) {
            isWakeActive = false
            speak("تم الإيقاف")
            assistantStatus = "قل: NOIR شغل"
            restartBuffer()
            return
        }

        guard isWakeActive else { return }

        if text.contains("يوتيوب") || text.contains("youtube") {
            execute(.openApp("YouTube"), reply: "تم فتح يوتيوب")
        } else if text.contains("سفاري") || text.contains("متصفح") || text.contains("safari") {
            execute(.openApp("Safari"), reply: "تم فتح المتصفح")
        } else if text.contains("إكس") || text.contains("تويتر") {
            execute(.openApp("X"), reply: "تم فتح منصة إكس")
        } else if text.contains("سينما") {
            let enable = !text.contains("الغ") && !text.contains("اطف")
            execute(.toggleCinema(enable), reply: enable ? "وضع السينما مفعل" : "تم إلغاء وضع السينما")
        } else if text.contains("ثبت معي") || text.contains("اتبعني") {
            execute(.toggleHeadLock(true), reply: "الشاشة تتبع نظرك الآن")
        } else if text.contains("ثبت بالغرفة") || text.contains("فك التتبع") {
            execute(.toggleHeadLock(false), reply: "تم تثبيت الشاشة في الغرفة")
        } else if text.contains("سكر") || text.contains("اغلق") {
            execute(.closeAll, reply: "تم إغلاق جميع النوافذ")
        } else if text.contains("رتب") || text.contains("توسيط") {
            execute(.recenterWindows, reply: "تمت إعادة التوسيط")
        } else if text.contains("ابحث عن ") {
            let q = text.components(separatedBy: "ابحث عن ").last ?? ""
            if q.count > 2 { execute(.searchWeb(q), reply: "جاري البحث عن \(q)") }
        } else if isFinal && text.count > 4 {
            askNoirServer(prompt: text)
        }
    }

    private func askNoirServer(prompt: String) {
        assistantStatus = "جاري التفكير..."
        guard let url = URL(string: "https://Noir-agent.duckdns.org/chat") else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: ["message": prompt])

        URLSession.shared.dataTask(with: req) { [weak self] data, _, _ in
            guard let self = self, let data = data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let reply = json["reply"] as? String ?? json["response"] as? String else {
                DispatchQueue.main.async { self?.assistantStatus = "NOIR مفعل - أمرك؟" }
                return
            }
            DispatchQueue.main.async {
                self.assistantStatus = String(reply.prefix(35))
                self.speak(reply)
            }
        }.resume()
    }

    private func execute(_ action: VoiceAction, reply: String) {
        onCommandExecuted?(action)
        assistantStatus = reply
        speak(reply)
        restartBuffer()
    }

    private func restartBuffer() {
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
