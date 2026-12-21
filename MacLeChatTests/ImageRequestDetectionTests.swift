/// MacLeChatTests/ImageRequestDetectionTests.swift

import XCTest
@testable import MacLeChat

@MainActor
final class ImageRequestDetectionTests: XCTestCase {
    // Raccourci vers la règle de routage image / texte de ChatView
    private func isImage(_ prompt: String) -> Bool {
        ChatView.isImageGenerationRequest(prompt)
    }

    // Règle 1 : les verbes de dessin envoient vers Mirage
    func testDrawingVerbsRouteToImage() {
        XCTAssertTrue(isImage("Dessine un chat roux"))
        XCTAssertTrue(isImage("Draw a cat on a roof"))
        XCTAssertTrue(isImage("Illustre cette idée"))
        XCTAssertTrue(isImage("DESSINE un chien"))
    }

    // Règle 1 : un message très long reste du texte
    func testVeryLongDrawingRequestStaysText() {
        let longPrompt = "Dessine " + String(repeating: "mot ", count: 100)
        XCTAssertFalse(isImage(longPrompt))
    }

    // Règle 2 : verbe de création + mot visuel dans les 6 premiers mots
    func testCreationVerbWithVisualWordRoutesToImage() {
        XCTAssertTrue(isImage("Génère une image d'un chien sur la plage"))
        XCTAssertTrue(isImage("Crée un portrait d'un astronaute"))
        XCTAssertTrue(isImage("Crée des images de chats"))
        XCTAssertTrue(isImage("Generate a picture of a dog"))
        XCTAssertTrue(isImage("Génère une illustration"))
    }

    // Règle 2 : verbe de création sans mot visuel = texte
    func testCreationVerbWithoutVisualWordStaysText() {
        XCTAssertFalse(isImage("Crée un plan de développement"))
        XCTAssertFalse(isImage("Génère un résumé de ce texte"))
    }

    // Règle 2 : le mot visuel arrive après le 6e mot = texte
    func testVisualWordBeyondSixthWordStaysText() {
        XCTAssertFalse(isImage("Crée un plan de développement pour une application de photos"))
    }

    // Règle 3 : un mot visuel dans un message court envoie vers Mirage
    func testShortVisualWordRoutesToImage() {
        XCTAssertTrue(isImage("Une photo d'une petite peluche sur le sable"))
        XCTAssertTrue(isImage("Une image d'un chien"))
    }

    // Règle 3 : un long message qui parle de photo reste du texte
    func testLongMessageMentioningPhotoStaysText() {
        XCTAssertFalse(isImage("photo " + String(repeating: "mot ", count: 40)))
    }

    // Les mots sont comparés en entier ("imagerie" n'est pas "image")
    func testWholeWordMatchingIgnoresSimilarWords() {
        XCTAssertFalse(isImage("Explique l'imagerie médicale"))
    }

    // Les messages de pilotage restent du texte
    func testProgressionMessagesStayText() {
        XCTAssertFalse(isImage("La suite"))
        XCTAssertFalse(isImage("OK"))
        XCTAssertFalse(isImage("Suivant"))
        XCTAssertFalse(isImage(""))
        XCTAssertFalse(isImage("   "))
    }
}
