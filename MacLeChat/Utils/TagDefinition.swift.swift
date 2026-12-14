/// Utils/TagDefinition.swift

import Foundation
import Defaults

struct TagDefinition: Codable, Hashable, Identifiable, Defaults.Serializable {
    var id: String { name }
    var name: String
    var colorHex: String
    
    // Palette de couleurs proposées par défaut pour les nouveaux tags
    static let defaultColors: [String] = [
        "#FF3B30", // Rouge
        "#FF9500", // Orange
        "#FFCC00", // Jaune
        "#34C759", // Vert
        "#00C7BE", // Turquoise
        "#30B0C7", // Cyan
        "#007AFF", // Bleu
        "#5856D6", // Indigo
        "#AF52DE", // Violet
        "#FF2D55"  // Rose
    ]
}
