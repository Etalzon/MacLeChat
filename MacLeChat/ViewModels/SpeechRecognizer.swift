// ViewModels/SpeechRecognizer.swift

import Foundation
import Speech
import AVFoundation
import Observation

@Observable
@MainActor
final class SpeechRecognizer: NSObject, SFSpeechRecognizerDelegate {
    var transcription: String = ""
    var isRecording: Bool = false
    var errorMessage: String?
    
    private var speechRecognizer: SFSpeechRecognizer?
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private let audioEngine = AVAudioEngine()
    
    override init() {
        super.init()
        speechRecognizer = SFSpeechRecognizer(locale: Locale(identifier: "fr-FR"))
        speechRecognizer?.delegate = self
    }
    
    func startTranscribing() {
        SFSpeechRecognizer.requestAuthorization { [weak self] authStatus in
            Task { @MainActor in
                switch authStatus {
                case .authorized:
                    self?.startRecording()
                case .denied, .restricted, .notDetermined:
                    self?.errorMessage = "L'accès à la reconnaissance vocale a été refusé. Vérifiez vos réglages."
                    self?.isRecording = false
                @unknown default:
                    break
                }
            }
        }
    }
    
    func stopTranscribing() {
        audioEngine.stop()
        audioEngine.inputNode.removeTap(onBus: 0)
        recognitionRequest?.endAudio()
        recognitionTask?.cancel()
        
        recognitionRequest = nil
        recognitionTask = nil
        isRecording = false
    }
    
    private func startRecording() {
        if isRecording { stopTranscribing(); return }
        
        recognitionTask?.cancel()
        recognitionTask = nil
        
        recognitionRequest = SFSpeechAudioBufferRecognitionRequest()
        guard let recognitionRequest = recognitionRequest else { return }
        recognitionRequest.shouldReportPartialResults = true
        
        let inputNode = audioEngine.inputNode
        let recordingFormat = inputNode.outputFormat(forBus: 0)
        
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: recordingFormat) { [weak self] (buffer, _) in
            Task { @MainActor in
                self?.recognitionRequest?.append(buffer)
            }
        }
        
        audioEngine.prepare()
        
        do {
            try audioEngine.start()
            isRecording = true
            errorMessage = nil
            
            recognitionTask = speechRecognizer?.recognitionTask(with: recognitionRequest) { [weak self] result, error in
                Task { @MainActor in
                    guard let self else { return }

                    if let result {
                        self.transcription = result.bestTranscription.formattedString
                    }

                    if error != nil || result?.isFinal == true {
                        self.stopTranscribing()
                    }
                }
            }
        } catch {
            errorMessage = "Le moteur audio n'a pas pu démarrer. Vérifiez les autorisations."
            stopTranscribing()
        }
    }
}
