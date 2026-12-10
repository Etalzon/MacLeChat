
---
# 🐱 MacLeChat

![Platform](https://img.shields.io/badge/platform-macOS%2014%2B-blue)
![Swift](https://img.shields.io/badge/Swift-5.9%2B-orange)
![License](https://img.shields.io/badge/license-MIT-green)

**MacLeChat** est une application macOS native, open-source et 100 % locale pour interagir avec vos modèles d'IA (LLMs) et générer des images. Basée sur le projet **Ollamac** de Kevin Hermawan, cette version a été entièrement repensée et enrichie de nombreuses fonctionnalités pour devenir une suite créative et conversationnelle complète.

Aucune donnée n'est envoyée sur internet. Tout fonctionne sur votre Mac.

---

## ✨ Fonctionnalités

### 🧠 Intelligence Artificielle
- **Chat avec Ollama** : Dialoguez avec vos modèles locaux (`llama3`, `qwen`, `gemma`, etc.) sans aucune connexion internet.
- **Génération d'images (Mirage)** : Générez des images en local via des modèles de diffusion au format `.gguf` (Z-Image-Turbo, Flux, SDXL, etc.).
- **Personas (Rôles)** : Utilisez des rôles pré-définis (Développeur, Écrivain, Plan de développement) avec leurs propres prompts système.
- **Recherche Web** : Enrichissez les réponses de l'IA avec une recherche DuckDuckGo (activable/désactivable par conversation).
- **Dictée vocale** : Utilisez le microphone pour dicter vos messages.

### 📂 Gestion et Organisation
- **Dossiers et Tags** : Organisez vos conversations dans des dossiers pour garder une barre latérale propre.
- **Recherche dans l'historique** : Retrouvez vos messages avec surbrillance des résultats.
- **Continuer avec Résumé** : Créez un nouveau chat à partir d'un résumé de la conversation pour économiser des tokens.
- **Pièces jointes** : Glissez-déposez des images, des fichiers texte, des PDF ou des dossiers entiers pour les analyser.

### 🎨 Interface et Confort
- **Thème personnalisé** : Choisissez votre couleur d'accentuation et forcez le mode sombre, clair ou automatique.
- **Export Multi-format** : Exportez vos conversations en **Markdown (`.md`)**, **Texte brut (`.txt`)** ou **PDF (`.pdf`)**.
- **Formatage riche** : Coloration syntaxique du code (Markdown + Highlightr) et bouton "Copier" intégré sur les blocs de code.
- **Raccourcis clavier globaux** : Ouvrez MacLeChat depuis n'importe où sur votre Mac.

---

## 📸 Captures d'écran

> **À compléter** : Ajoutez ici des captures d'écran de l'application pour illustrer l'interface de chat, le panneau de génération d'images et le panneau de préférences.

---

## 🚀 Prérequis

- **macOS** : 14.0 (Sonoma) ou ultérieur.
- **Ollama** : Installé et en cours d'exécution sur votre machine.
- **Xcode** : 15+ pour compiler le projet.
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
```
/Volumes/Samsung 1T/OllaModel
```
*(Vous pouvez modifier ce chemin dans `Services/ImageGenerator.swift`)*.

Les fichiers attendus sont :
- Un **modèle de diffusion** (ex: `z-image-turbo-Q3_K_M.gguf`)
- Un **VAE** (ex: `ae.safetensors`)
- Un **encodeur de texte** (ex: `Qwen3-4B-Instruct-2507-Q4_K_M.gguf`)

---

## 🎮 Utilisation

1. **Chat** : Tapez votre message dans la barre de saisie et cliquez sur la flèche blanche.
2. **Génération d'image** : Tapez une description (ex: *"Crée une image d'un crayon"*). L'application détectera l'intention et générera l'image.
3. **Pièces jointes** : Glissez un fichier depuis le Finder directement dans la fenêtre de chat.
4. **Préférences** : Cliquez sur l'icône de panneau latéral en haut à droite pour ajuster les modèles, les paramètres de génération et l'apparence.

---

## 📁 Structure du projet

```text
MacLeChat/
├── App/                # Point d'entrée de l'application
├── Extensions/         # Extensions (Color, Defaults, etc.)
├── Models/             # Modèles de données (Chat, Message, Persona)
├── Services/           # Services externes (Mirage, DuckDuckGo)
├── Utils/              # Utilitaires (Export PDF, Speech, etc.)
├── ViewModels/         # Logique métier (ChatViewModel, MessageViewModel)
└── Views/              # Interface utilisateur (SwiftUI)
    ├── Chats/          # Vues de chat et préférences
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

---

## ❓ FAQ

**Q : L'application me dit "The request timed out". Pourquoi ?**
R : Cela arrive si le contexte de la conversation est trop lourd pour votre Mac. Utilisez le bouton "Continuer avec Résumé" ou réduisez la taille du contexte dans les préférences.

**Q : La génération d'images ne fonctionne pas.**
R : Vérifiez que votre disque contenant les modèles est bien monté à l'emplacement `/Volumes/Samsung 1T/OllaModel` ou modifiez le chemin dans le code.

**Q : Puis-je utiliser MacLeChat sans internet ?**
R : Oui, à 100%. Seule la fonction "Recherche Web" (si activée) nécessite une connexion internet.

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

---

## 📝 À compléter

Voici les éléments qui pourraient être ajoutés au README pour le rendre encore plus complet :
- [ ] **Captures d'écran** : Ajouter des images de l'interface (Chat, Génération d'images, Préférences).
- [ ] **Démonstration Vidéo** : Un lien vers une courte vidéo ou un GIF animé montrant l'application en action.
- [ ] **Configuration avancée** : Détail sur la façon de configurer un serveur Ollama distant (si supporté).
- [ ] **Roadmap** : Lister les fonctionnalités prévues pour les prochaines versions.

---

### 📊 Résumé des principales améliorations apportées

1. **Structure professionnelle** : Ajout de badges (Shields.io), d'une table des matières implicite via les titres (`##`), et des sections standards GitHub (Prérequis, Installation, Utilisation, Contribution, Licence, Remerciements).
2. **Mise en page Markdown** : Utilisation de tableaux pour les technologies, de listes à puces pour les fonctionnalités, et de blocs de code avec coloration syntaxique (`bash`, `text`).
3. **Ton et clarté** : Réécriture des phrases pour un ton plus direct et professionnel. Les fonctionnalités ont été regroupées par thèmes (IA, Gestion, Interface) pour une meilleure lisibilité.
4. **Section "À compléter"** : Ajout d'une section dédiée pour signaler les éléments manquants (captures d'écran, roadmap) sans inventer d'informations.
5. **Corrections** : Uniformisation des termes techniques (ex: "Mirage" pour la génération d'images, "Ollama" pour le chat) et correction de la structure du projet pour refléter l'architecture actuelle.
