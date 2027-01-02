# 🐱 MacLeChat

![Platform](https://img.shields.io/badge/platform-macOS%2014%2B-blue)
![Swift](https://img.shields.io/badge/Swift-6-orange)
![License](https://img.shields.io/badge/license-MIT-green)

**MacLeChat** est une application macOS native, open-source et 100 % locale pour interagir avec vos modèles d'IA (LLMs) et générer des images. Basée sur le projet **Ollamac** de Kevin Hermawan, cette version a été entièrement repensée et enrichie de nombreuses fonctionnalités pour devenir une suite créative et conversationnelle complète.

Par défaut, tout fonctionne sur votre Mac. La recherche Web, si elle est activée, envoie votre question à DuckDuckGo.

---

## ✨ Fonctionnalités

### 🧠 Intelligence Artificielle
- **Chat avec Ollama** : Dialoguez avec vos modèles locaux (`llama3`, `qwen`, `gemma`, etc.) sans aucune connexion internet.
- **Réglages du modèle** : température, Top P, Top K, contexte et pénalité de répétition sont transmis à Ollama. La température et le Top P sont aussi transmis à `llama-server`.
- **Réglages automatiques** : chaque rôle applique ses valeurs ; sans rôle, le modèle garde les siennes et seul le contexte est envoyé.
- **Qwen4 via llama.cpp** : MacLeChat lance `llama-server` à la demande pour les modèles en deux fichiers (GGUF + engram).
- **Libérer la mémoire** : le bouton « Arrêter le serveur » arrête `llama-server` (arrêt automatique avec ⌘Q) et « Chargement du modèle… » s’affiche au démarrage.
- **Modèles d’aide au prompt** : l’assistant texte propose automatiquement les modèles Ollama de 6 Go maximum.
- **Base de données** : rangée dans `~/Library/Application Support/MacLeChat/Database`.
- **Génération d'images (Mirage)** : Générez des images en local via des modèles de diffusion au format `.gguf` (Z-Image-Turbo, Flux, SDXL, etc.).
- **Personas (Rôles)** : Utilisez des rôles pré-définis (Développeur, Écrivain, Plan de développement) avec leurs propres prompts système, modifiables dans les réglages.
- **Assistants de prompt (Optionnel)** : Un petit modèle Ollama peut réécrire vos demandes pour les images, et le bouton ✨ améliore votre message avant envoi.
- **Recherche Web** : Enrichissez les réponses de l'IA avec une recherche DuckDuckGo (activable/désactivable par conversation) et des citations de sources cliquables.
- **Dictée vocale** : Utilisez le microphone pour dicter vos messages.
- **Synthèse vocale (TTS)** : Écoutez les réponses de l'IA à voix haute grâce au bouton haut-parleur.

### 📂 Gestion et Organisation
- **Dossiers et Tags** : Organisez vos conversations dans des dossiers pour garder une barre latérale propre.
- **Recherche dans l'historique** : Retrouvez vos messages avec surbrillance des résultats.
- **Continuer avec Résumé** : Créez un nouveau chat à partir d'un résumé de la conversation pour économiser des tokens.
- **Pièces jointes** : Glissez-déposez des images, des fichiers texte, des PDF ou des dossiers entiers pour les analyser.
- **Support OCR** : Les PDF scannés (images) sont automatiquement lus via le framework Vision d'Apple.

### 🎨 Interface et Confort
- **Thème personnalisé** : Choisissez votre couleur d'accentuation et forcez le mode sombre, clair ou automatique.
- **Export Multi-format** : Exportez vos conversations en **Markdown (`.md`)**, **Texte brut (`.txt`)** ou **PDF (`.pdf`)**.
- **Formatage riche** : Coloration syntaxique du code (Markdown + Highlightr) et bouton "Copier" intégré sur les blocs de code.
- **Raccourcis clavier globaux** : Ouvrez MacLeChat depuis n'importe où sur votre Mac.

---

## 📸 Captures d'écran

| 💬 Écran de chat | 🎨 Génération d'images |
| :---: | :---: |
| ![Chat](assets/screenshots/chat.png) | ![Génération d'images](assets/screenshots/generation-image.png) |

| ⚙️ Préférences | 🖼️ Galerie d'images |
| :---: | :---: |
| ![Préférences](assets/screenshots/preferences.png) | ![Galerie](assets/screenshots/galerie.png) |

| ✨ Bibliothèque de prompts | 📤 Export multi-format |
| :---: | :---: |
| ![Prompts](assets/screenshots/prompts-chips.png) | ![Export](assets/screenshots/export.png) | |
---

## 🚀 Prérequis

- **macOS** : 14.0 (Sonoma) ou ultérieur.
- **Ollama** : Installé et en cours d'exécution sur votre machine.
- *(Optionnel)* **llama.cpp** (`brew install llama.cpp`) et les deux fichiers Qwen4 dans `/Volumes/Samsung 1T/OllaModel/HuggingFace` (journal : `/tmp/llama-server.log`).
- **Xcode** : 16+ pour compiler le projet.
- *(Optionnel)* Un modèle de diffusion `.gguf` (ex: Z-Image-Turbo) et un encodeur de texte dans un dossier local pour la génération d'images.

---

## 🛠️ Installation

1. Clonez le dépôt :
   ```bash
   git clone https://github.com/Etalzon/MacLeChat.git
   cd MacLeChat
   ```

2. Ouvrez le projet dans Xcode :
   ```bash
   open MacLeChat.xcodeproj
   ```

3. Compilez et lancez l'application avec `Cmd + R`.

---

## ⚙️ Configuration

### Génération d'images (Mirage)
Pour que la génération d'images fonctionne, vous devez fournir les modèles de diffusion à l'application.
Par défaut, l'application cherche les fichiers dans le dossier :
```text
/Volumes/Samsung 1T/OllaModel
```
*(Ce chemin se modifie dans les préférences, panneau Mirage : champ « Dossier des modèles » ou bouton « Choisir… »)*.

Le moteur de génération est libéré 60 secondes après la dernière image : le SSD peut alors être éjecté.

Les fichiers attendus sont :
- Un **modèle de diffusion** (ex: `z-image-turbo-Q3_K_M.gguf`)
- Un **VAE** (ex: `ae.safetensors`)
- Un **encodeur de texte** (ex: `Qwen3-4B-Instruct-2507-Q4_K_M.gguf`)

### Assistant de prompt (Optionnel)

Deux assistants optionnels utilisent un petit modèle Ollama sans phase de réflexion (par exemple `gemma3:4b`). Ils se choisissent dans le panneau de droite, et le réglage vaut « Aucun » par défaut :

- **Images** : dans le panneau Mirage, le modèle `z-image` d’Ollama choisi réécrit votre demande en prompt visuel détaillé avant la génération. Le prompt utilisé est affiché sous chaque image générée.
- **Texte** : dans « Gestion du modèle texte », un bouton ✨ apparaît dans la zone de saisie. Il réécrit votre message, que vous pouvez relire et modifier avant envoi.

Le modèle assistant est déchargé de la mémoire dès sa réponse. Si le modèle assistant est indisponible, votre texte est utilisé tel quel.

### Serveur Ollama distant (Optionnel)
Par défaut, MacLeChat se connecte à `http://localhost:11434`. Si vous souhaitez utiliser un serveur Ollama distant (par exemple, un Mac Mini sur votre réseau local), vous pouvez changer l'adresse de l'hôte dans les préférences de chaque conversation.

---

## 🎮 Utilisation

1. **Chat** : Tapez votre message dans la barre de saisie et cliquez sur la flèche blanche.
2. **Génération d'image** : Tapez une description (ex: *"Crée une image d'un crayon"*). L'application détectera l'intention et générera l'image.
3. **Pièces jointes** : Glissez un fichier depuis le Finder directement dans la fenêtre de chat.
4. **Préférences** : Cliquez sur l'icône de panneau latéral en haut à droite pour ajuster les modèles, les paramètres de génération et l'apparence.

---

## Agent Xcode (ACP)

`MacLeChatAgent` relie `qwen3.5:9b` à l’assistant de code de Xcode : il lit le projet et propose des modifications, que vous acceptez ou refusez. Ollama doit être lancé.

- Compiler : `swift build -c release --package-path Agent`
- Dans Xcode : Settings › Intelligence › Add an Agent, avec pour commande le chemin complet de `Agent/.build/release/MacLeChatAgent`, sans argument.
- Après une nouvelle compilation, relancez Xcode.
- Outils autorisés : lecture du projet et `XcodeUpdate` (avec confirmation). La suppression et l’exécution sont bloquées.

## 📁 Structure du projet

```text
MacLeChat/
├── App/                # Point d’entrée et emplacement de la base
├── Extensions/         # Extensions (Color, Defaults, etc.)
├── Models/             # Modèles de données (Chat, Message, Persona)
├── Services/           # Services (Mirage, DuckDuckGo, llama-server, préparation des messages)
├── Utils/              # Utilitaires (Export PDF, Speech, OCR, etc.)
├── ViewModels/         # Logique métier (ChatViewModel, MessageViewModel)
└── Views/              # Interface utilisateur (SwiftUI)
    ├── Chats/          # Vues de chat et préférences
    │   └── Subviews/   # Composants du chat et des réglages
    └── Sidebar/        # Barre latérale et réglages
```

---

## 💻 Technologies utilisées

| Bibliothèque | Rôle |
| :--- | :--- |
| **SwiftUI** | Interface utilisateur déclarative |
| **SwiftData** | Persistance locale des données |
| **OllamaKit** | Client pour l'API Ollama |
| **Mirage** | Moteur de génération d'images (Stable Diffusion) |
| **MarkdownUI** | Rendu Markdown riche |
| **Highlightr** | Coloration syntaxique du code |
| **KeyboardShortcuts** | Gestion des raccourcis globaux |
| **Defaults** | Gestion des préférences |
| **Vision** | OCR pour les PDF scannés |

---

## ❓ FAQ

**Q : L'application me dit "The request timed out". Pourquoi ?**
R : Cela arrive si le contexte de la conversation est trop lourd pour votre Mac. Utilisez le bouton "Continuer avec Résumé" ou réduisez la taille du contexte dans les préférences.

**Q : La génération d'images ne fonctionne pas.**
R : Vérifiez que votre disque contenant les modèles est bien monté à l'emplacement `/Volumes/Samsung 1T/OllaModel` ou modifiez le chemin dans les préférences (panneau Mirage).

**Q : Puis-je utiliser MacLeChat sans internet ?**
R : Oui, à 100%. Seule la fonction "Recherche Web" (si activée) nécessite une connexion internet.

---

## 🗺️ Roadmap

- [x] Chat avec Ollama
- [x] Génération d'images locale (Mirage)
- [x] Export multi-format (MD, TXT, PDF)
- [x] Synthèse vocale et dictée
- [x] OCR pour les PDF scannés
- [x] Bibliothèque de prompts pré-enregistrés
- [x] Galerie d'images générées
- [x] Support des Tags colorés dans la sidebar
- [x] Migration Swift 6 (concurrence stricte)
- [x] Chemin des modèles de diffusion configurable
- [x] Assistant de prompt pour les images (modèle Ollama, panneau Mirage)
- [x] Bouton ✨ Améliorer : assistant de prompt pour le texte saisi
- [x] Prise en charge de Qwen4 avec `llama-server`
- [x] Bouton « Libérer la mémoire » et indicateur de chargement
- [x] Découpage des grandes vues en composants
- [x] Réglages de génération automatiques selon le rôle
- [x] Agent Xcode avec lecture et modification confirmée

---

## 🤝 Contribution

Les contributions sont les bienvenues ! 
1. Forkez le projet.
2. Créez une branche pour votre fonctionnalité (`git checkout -b feature/AmazingFeature`).
3. Commitez vos changements (`git commit -m 'Add some AmazingFeature'`).
4. Pushez sur la branche (`git push origin feature/AmazingFeature`).
5. Ouvrez une Pull Request.

---

## 📄 Licence

Ce projet est sous licence **MIT** (héritée du projet original Ollamac).

---

## 👤 Auteur

- **Etalzon** - [GitHub](https://github.com/Etalzon)

---

## 🙏 Remerciements

- **Kevin Hermawan** pour le projet original [Ollamac](https://github.com/kevinhermawan/Ollamac).
- **Haplo** pour le moteur de génération d'images [Mirage](https://github.com/haplollc/Mirage).
