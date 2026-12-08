# MacLeChat

MacLeChat est une application macOS native pour échanger avec des modèles servis par [Ollama](https://ollama.com/). L’interface est construite avec SwiftUI et l’historique des conversations est stocké avec SwiftData.

## Fonctionnalités

- Conversations avec les modèles disponibles sur un hôte Ollama configurable.
- Historique persistant, dossiers et recherche dans les conversations.
- Personas et paramètres de génération configurables par conversation.
- Importation d’images, de fichiers texte et PDF, ainsi que de dossiers.
- Recherche Web DuckDuckGo facultative.
- Dictée vocale, rendu Markdown et coloration syntaxique.
- Création d’un résumé pour poursuivre une conversation dans un nouveau chat.

## Prérequis

- macOS 14 ou ultérieur.
- Ollama installé et accessible sur l’hôte configuré.
- Au moins un modèle Ollama disponible.

## Développement

Ouvrir `MacLeChat.xcodeproj` dans Xcode, sélectionner le schéma `MacLeChat`, puis lancer l’application ou ses tests.

## Dépendances et remerciements

Le projet utilise notamment OllamaKit, Defaults, Highlightr, swift-markdown-ui, ChatField et SwiftUI Introspect. Voir `MacLeChat.xcodeproj` et `Vendors/` pour les détails.

## Captures d’écran

![MacLeChat en mode clair](./assets/screenshot.png)

![MacLeChat en mode sombre](./assets/screenshot-dark.png)
