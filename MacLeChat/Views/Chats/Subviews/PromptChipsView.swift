/// Views/Chats/Subviews/PromptChipsView.swift

import Defaults
import SwiftUI

// MARK: - Bibliothèque de prompts
struct PromptChipsView: View {
    @Default(.promptDefinitions) private var promptDefinitions

    // Action déclenchée au clic sur un prompt
    let onSelect: (PromptDefinition) -> Void

    var body: some View {
        if !promptDefinitions.isEmpty {
            // Centrés s'ils tiennent, sinon défilement horizontal
            ViewThatFits(in: .horizontal) {
                chips
                ScrollView(.horizontal, showsIndicators: false) {
                    chips
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: - Boutons des prompts
    private var chips: some View {
        HStack(spacing: 6) {
            ForEach(promptDefinitions) { prompt in
                Button(action: { onSelect(prompt) }) {
                    HStack(spacing: 4) {
                        Image(systemName: prompt.icon)
                            .font(.system(size: 11))
                        Text(prompt.name)
                            .font(.system(size: 12, weight: .medium))
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.accentColor.opacity(0.18))
                    .foregroundStyle(Color.accentColor)
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .help("Insérer le prompt « \(prompt.name) »")
            }
        }
        .padding(.horizontal, 5)
    }
}

// MARK: - Prévisualisation
#Preview {
    PromptChipsView { _ in }
        .padding()
}
