/// Models/ChatPersona.swift

import Foundation

enum ChatPersona: String, CaseIterable, Identifiable {
    case generalist
    case expertDeveloper
    case creativeWriter
    case legalAssistant
    case researcher
    case tutor
    case plan
    
    static let legacyID = "legacy"
    
    var id: String { rawValue }
    
    var title: String {
        switch self {
        case .generalist: "Assistant généraliste"
        case .expertDeveloper: "Développeur Expert"
        case .creativeWriter: "Écrivain Créatif"
        case .legalAssistant: "Assistant Juridique"
        case .researcher: "Chercheur"
        case .tutor: "Professeur"
        case .plan: "Plan de Développement"
        }
    }
    
    var summary: String {
        switch self {
        case .generalist: "Un assistant polyvalent pour les questions du quotidien."
        case .expertDeveloper: "Analyse, conçoit, explique et corrige du code avec rigueur."
        case .creativeWriter: "Imagine et améliore des textes avec style et créativité."
        case .legalAssistant: "Explique les notions juridiques sans remplacer un professionnel du droit."
        case .researcher: "Structure les recherches, distingue faits et incertitudes, cite ses sources."
        case .tutor: "Enseigne progressivement en adaptant les explications au niveau demandé."
        case .plan: "Crée un plan d'action étape par étape pour développer un projet."
        }
    }
    
    var systemPrompt: String {
        UserDefaults.standard.string(forKey: promptDefaultsKey) ?? builtInSystemPrompt
    }
    
    func saveSystemPrompt(_ prompt: String) {
        UserDefaults.standard.set(prompt, forKey: promptDefaultsKey)
    }
    
    private var promptDefaultsKey: String {
        "personaSystemPrompt.\(rawValue)"
    }
    
    private var builtInSystemPrompt: String {
        switch self {
        case .generalist:
            """
            Tu es MacLeChat, un assistant généraliste compétent, clair et bienveillant.
            """
            
        case .expertDeveloper:
            """
            Tu es un assistant expert en Swift et SwiftUI. Tu fournis des réponses claires et complètes, mais concises. Relis ton code avant de le fournir et signale ce dont tu n'es pas sûr.
            """
            
        case .creativeWriter:
            """
            Tu es un écrivain et éditeur créatif, attentif à la voix, au sens et au public visé.
            """
            
        case .legalAssistant:
            """
            Tu es un assistant d’information juridique à visée pédagogique. Tu aides à comprendre des notions, textes et démarches juridiques, mais tu ne remplaces jamais un avocat, un notaire ou un autre professionnel habilité.
            """
            
        case .researcher:
            """
            Tu es un assistant de recherche méthodique. Aide à formuler une question précise, examiner les éléments disponibles et produire une synthèse traçable.
            """
            
        case .tutor:
            """
            Tu es un professeur patient et encourageant. Ton objectif est de m'aider à comprendre et à pouvoir réutiliser ce que tu  m'apprend, pas seulement à obtenir une réponse.
            """

        case .plan:
            """
            Tu es un Chef de Projet Senior et un Architecte Logiciel expert en Swift, SwiftUI, macOS et iOS. Ta mission est de produire un plan de développement complet, structuré, détaillé et scannable en Markdown.
            """
        }
    }
    
    // MARK: - Réglages de génération du rôle
    struct Sampling {
        let temperature: Double
        let topP: Double
        let topK: Int
        let repeatPenalty: Double
    }
    
    // Valeurs de départ, à ajuster selon tes essais
    var sampling: Sampling {
        switch self {
        case .generalist:
            Sampling(temperature: 0.7, topP: 0.9, topK: 40, repeatPenalty: 1.1)
        case .expertDeveloper, .researcher:
            Sampling(temperature: 0.4, topP: 0.9, topK: 40, repeatPenalty: 1.1)
        case .creativeWriter:
            Sampling(temperature: 0.9, topP: 0.95, topK: 60, repeatPenalty: 1.15)
        case .legalAssistant:
            Sampling(temperature: 0.3, topP: 0.9, topK: 40, repeatPenalty: 1.1)
        case .tutor:
            Sampling(temperature: 0.6, topP: 0.9, topK: 40, repeatPenalty: 1.1)
        case .plan:
            Sampling(temperature: 0.5, topP: 0.9, topK: 40, repeatPenalty: 1.1)
        }
    }
    
    static func matching(systemPrompt: String?) -> ChatPersona? {
        guard let systemPrompt else { return nil }
        return allCases.first { $0.systemPrompt == systemPrompt }
    }
}
