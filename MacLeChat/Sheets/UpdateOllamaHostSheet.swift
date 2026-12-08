// Sheets/UpdateOllamaHostSheet.swift

import OllamaKit
import SwiftUI
import ViewState

struct UpdateOllamaHostSheet: View {
    @Environment(\.dismiss) private var dismiss
    
    @State private var viewState: ViewState?
    @State private var host: String
    
    private let action: (_ host: String) -> Void
    
    init(host: String, action: @escaping (_ host: String) -> Void) {
        self.host = host
        self.action = action
    }
    
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Adresse de l’hôte Ollama", text: $host)
                        .labelsHidden()
                } footer: {
                    Text("Saisissez l’adresse de l’hôte Ollama (ex. : http://localhost:11434)")
                        .foregroundStyle(.secondary)
                        .whenError(viewState) { message in
                            Text(message)
                                .foregroundStyle(.red)
                        }
                        .padding(.top, 4)
                }
            }
            .padding(.vertical, 16)
            .padding(.horizontal, 10)
            .navigationTitle("Modifier l’hôte Ollama")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler", role: .cancel, action: { dismiss() })
                }
                
                ToolbarItem(placement: .confirmationAction) {
                    Button("Enregistrer", action: saveAction)
                        .disabled(viewState == .loading)
                }
            }
        }
    }
    
    @MainActor
    func saveAction() {
        viewState = .loading
        
        Task {
            let sanitizedHost = host
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .removeTrailingSlash()
            
            guard sanitizedHost.isValidURL(), let baseURL = URL(string: sanitizedHost) else {
                viewState = .error(message: "L’adresse URL est invalide.")
                return
            }
            
            let ollamaKit = OllamaKit(baseURL: baseURL)
            
            guard await ollamaKit.reachable() else {
                viewState = .error(message: "L’hôte Ollama est inaccessible.")
                return
            }
            
            action(sanitizedHost)
            dismiss()
        }
    }
}
