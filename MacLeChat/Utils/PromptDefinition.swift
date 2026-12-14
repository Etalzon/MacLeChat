/// Utils/PromptDefinition.swift

import Foundation
import Defaults

struct PromptDefinition: Codable, Hashable, Identifiable, Defaults.Serializable {
    var id: UUID = UUID()
    var name: String        // Label affiché sur le chip
    var content: String     // Texte inséré dans le champ de saisie
    var icon: String        // Nom SF Symbol
    
    static let defaults: [PromptDefinition] = [
        PromptDefinition(
            name: "Résume",
            content: "Résume le texte suivant en quelques points clés :\n\n",
            icon: "doc.text"
        ),
        PromptDefinition(
            name: "Traduis",
            content: "Traduis le texte suivant en anglais :\n\n",
            icon: "character.bubble"
        ),
        PromptDefinition(
            name: "Explique",
            content: "Explique ce concept simplement :\n\n",
            icon: "lightbulb"
        ),
        PromptDefinition(
            name: "Corrige",
            content: "Corrige les fautes d'orthographe et de grammaire :\n\n",
            icon: "checkmark.seal"
        ),
        PromptDefinition(
            name: "Code",
            content: "Écris du code propre et commenté pour :\n\n",
            icon: "chevron.left.forwardslash.chevron.right"
        ),
        PromptDefinition(
            name: "Améliore",
            content: "Améliore ce texte en gardant le sens :\n\n",
            icon: "wand.and.stars"
        ),
        PromptDefinition(
            name: "Debug",
            content: "Trouve et corrige l'erreur dans ce code :\n\n",
            icon: "ladybug"
        ),
    ]
}
