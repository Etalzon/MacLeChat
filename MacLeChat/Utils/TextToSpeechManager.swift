/// Utils/TextToSpeechManager.swift

import Foundation
import AVFoundation
import Observation

@Observable
// Isole la classe sur le thread principal (requis par Swift 6)
@MainActor
final class TextToSpeechManager: NSObject, AVSpeechSynthesizerDelegate {
    static let shared = TextToSpeechManager()
    
    @ObservationIgnored private let synthesizer = AVSpeechSynthesizer()
    
    var isSpeaking: Bool = false
    var currentMessageId: UUID? = nil
    
    private override init() {
        super.init()
        synthesizer.delegate = self
    }
    
    func toggleSpeaking(text: String, id: UUID, language: String = "fr-FR") {
        if isSpeaking && currentMessageId == id {
            stop()
            return
        }
        
        stop() // Arrête toute lecture en cours
        
        let utterance = AVSpeechUtterance(string: text)
        // Utilise une voix française par défaut (si disponible sur le Mac)
        utterance.voice = AVSpeechSynthesisVoice(language: language)
        utterance.rate = 0.5 // Vitesse de lecture (0.0 à 1.0)
        utterance.pitchMultiplier = 1.0 // Tonalité
        
        currentMessageId = id
        isSpeaking = true
        
        synthesizer.speak(utterance)
    }
    
    func stop() {
        synthesizer.stopSpeaking(at: .immediate)
        isSpeaking = false
        currentMessageId = nil
    }
    
    // MARK: - AVSpeechSynthesizerDelegate
    // Fin de lecture : retour sur le thread principal pour mettre à jour l'état
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in
            self.isSpeaking = false
            self.currentMessageId = nil
        }
    }
    
    // Lecture annulée : même traitement
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in
            self.isSpeaking = false
            self.currentMessageId = nil
        }
    }
}
