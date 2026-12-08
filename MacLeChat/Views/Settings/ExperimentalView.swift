// Views/Settings/Subviews/ExperimentalView.swift

import Defaults
import SwiftUI

struct ExperimentalView: View {
    @Default(.codeHighlightingEnabled) private var codeHighlightingEnabled
    
    var body: some View {
        Form {
            Section {
                Box {
                    HStack(alignment: .center) {
                        Text("Code en couleur")
                            .fontWeight(.semibold)
                        
                        Spacer()
                        
                        Toggle("", isOn: $codeHighlightingEnabled)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }
                }
            } footer: {
                SectionFooter("Cela pourrait affecter la génération et le défilement des performances.")
            }
        }
    }
}
