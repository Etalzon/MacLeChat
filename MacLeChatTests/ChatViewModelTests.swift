import SwiftData
import XCTest
@testable import MacLeChat

final class ChatViewModelTests: XCTestCase {
    @MainActor
    private static var containers: [ModelContainer] = []

    func testCreateChatSelectsAndPersistsIt() async throws {
        let results = try await MainActor.run { try Self.createChatAssertions() }
        XCTAssertTrue(results.allSatisfy { $0 })
    }

    func testDuplicateChatKeepsHistoryHiddenAndCopiesSettings() async throws {
        let results = try await MainActor.run { try Self.duplicateChatAssertions() }
        XCTAssertTrue(results.allSatisfy { $0 })
    }

    func testStartFreshChatCopiesSettingsWithoutMessages() async throws {
        let results = try await MainActor.run { try Self.freshChatAssertions() }
        XCTAssertTrue(results.allSatisfy { $0 })
    }

    func testSummaryMessagesExcludeHiddenHistory() async throws {
        let contents = try await MainActor.run { try Self.summaryMessageContents() }

        XCTAssertEqual(contents, [
            "Prompt visible",
            "Réponse visible",
            """
            Resume cette conversation en 5 lignes maximum.
            Inclus : decisions prises, code final, derniere etape faite, prochaine etape.
            """
        ])
    }

    func testAccessibleFileValidationDoesNotRequireSeparateSecurityScope() throws {
        let (directory, fileURL) = try makeTemporaryAttachment(named: "document.txt", contents: Data("Texte de test".utf8))
        defer { try? FileManager.default.removeItem(at: directory) }

        XCTAssertNil(AttachmentValidator.validateAccessibleURL(fileURL))
    }

    func testAttachmentValidatorRejectsUnsupportedType() throws {
        let (directory, fileURL) = try makeTemporaryAttachment(named: "archive.bin", contents: Data([0x00, 0x01]))
        defer { try? FileManager.default.removeItem(at: directory) }

        guard case .unsupportedType(let name)? = AttachmentValidator.validateAccessibleURL(fileURL) else {
            return XCTFail("Un fichier binaire non pris en charge doit être refusé.")
        }
        XCTAssertEqual(name, "archive.bin")
    }

    func testAttachmentValidatorRejectsFilesOverSizeLimit() throws {
        let (directory, fileURL) = try makeTemporaryAttachment(named: "large.txt")
        defer { try? FileManager.default.removeItem(at: directory) }

        let handle = try FileHandle(forWritingTo: fileURL)
        try handle.truncate(atOffset: UInt64(AttachmentLimits.maxFileSizeBytes + 1))
        try handle.close()

        guard case .tooLarge(let name, let sizeBytes)? = AttachmentValidator.validateAccessibleURL(fileURL) else {
            return XCTFail("Un fichier dépassant la limite doit être refusé.")
        }
        XCTAssertEqual(name, "large.txt")
        XCTAssertEqual(sizeBytes, AttachmentLimits.maxFileSizeBytes + 1)
    }

    func testDirectoryLoaderReadsNestedSupportedFilesAndSkipsUnsupportedFiles() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let nestedDirectory = directory.appendingPathComponent("nested")
        try FileManager.default.createDirectory(at: nestedDirectory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        try Data("Texte imbriqué".utf8).write(to: nestedDirectory.appendingPathComponent("notes.txt"))
        try Data([0x00, 0x01]).write(to: directory.appendingPathComponent("archive.bin"))

        let attachments = try await AttachmentLoader.loadDirectoryContents(url: directory) { _ in }

        XCTAssertEqual(attachments.count, 1)
        guard let attachment = attachments.first, case .text = attachment.kind else {
            return XCTFail("Le fichier texte imbriqué doit être chargé.")
        }
        XCTAssertEqual(String(data: attachment.data, encoding: .utf8), "Texte imbriqué")
    }

    func testConversationPDFTextIncludesVisibleMessagesAndExcludesHiddenOnes() {
        let chat = Chat(model: "gemma4:12b-mlx")
        chat.name = "Conversation de test"

        let hiddenMessage = Message(prompt: "Contexte caché")
        hiddenMessage.response = "Réponse cachée"
        hiddenMessage.isHidden = true
        let visibleMessage = Message(prompt: "Question visible")
        visibleMessage.response = "Réponse visible"
        visibleMessage.attachmentNames = ["notes.txt"]
        visibleMessage.usedWebSearch = true
        chat.messages = [hiddenMessage, visibleMessage]

        let text = ConversationExporter.text(for: chat)

        XCTAssertTrue(text.contains("Conversation de test"))
        XCTAssertTrue(text.contains("Question visible"))
        XCTAssertTrue(text.contains("Réponse visible"))
        XCTAssertTrue(text.contains("notes.txt"))
        XCTAssertTrue(text.contains("DuckDuckGo"))
        XCTAssertFalse(text.contains("Contexte caché"))
        XCTAssertFalse(text.contains("Réponse cachée"))
    }

    func testVerboseModeStaysInSyncWithSystemPrompt() {
        let chat = Chat(model: "gemma4:12b-mlx")
        let directive = "Développe toujours tes réponses en plusieurs paragraphes, ne t'arrête pas avant d'avoir tout expliqué."

        chat.systemPrompt = "Prompt personnalisé\n\(directive)"
        chat.synchronizeVerboseMode()
        XCTAssertTrue(chat.isVerboseModeEnabled)

        chat.setVerboseModeEnabled(false)
        XCTAssertFalse(chat.isVerboseModeEnabled)
        XCTAssertEqual(chat.systemPrompt, "Prompt personnalisé")

        chat.setVerboseModeEnabled(true)
        XCTAssertTrue(chat.isVerboseModeEnabled)
        XCTAssertEqual(chat.systemPrompt?.components(separatedBy: directive).count, 2)

        chat.systemPrompt = "Prompt remplacé manuellement"
        chat.synchronizeVerboseMode()
        XCTAssertFalse(chat.isVerboseModeEnabled)
    }

    func testCancelGenerationRemovesOnlyUnfinishedMessageAndResetsState() async throws {
        let results = try await MainActor.run { try Self.cancelGenerationAssertions() }

        XCTAssertTrue(results.allSatisfy { $0 })
    }

    func testNetworkErrorMessageExplainsOfflineState() {
        let message = NetworkErrorMessage.describe(URLError(.notConnectedToInternet), service: "Ollama")

        XCTAssertTrue(message.contains("Aucune connexion Internet"))
        XCTAssertTrue(message.contains("réessayez"))
    }

    @MainActor
    private static func createChatAssertions() throws -> [Bool] {
        let (viewModel, context) = try makeViewModel()

        viewModel.create(model: "gemma4:12b-mlx")

        return [
            viewModel.chats.count == 1,
            viewModel.activeChat?.model == "gemma4:12b-mlx",
            viewModel.selectedChats.first?.id == viewModel.activeChat?.id,
            viewModel.shouldFocusPrompt,
            try context.fetch(FetchDescriptor<Chat>()).count == 1
        ]
    }

    @MainActor
    private static func duplicateChatAssertions() throws -> [Bool] {
        let (viewModel, context) = try makeViewModel()
        let source = Chat(model: "gemma4:12b-mlx")
        source.name = "Conversation source"
        source.temperature = 0.4
        let sourceMessage = Message(prompt: "Question initiale")
        sourceMessage.response = "Réponse initiale"
        source.messages.append(sourceMessage)
        context.insert(source)
        try context.save()
        viewModel.load()

        viewModel.duplicateChat(chat: source)

        let duplicate = try XCTUnwrap(viewModel.activeChat)
        return [
            viewModel.chats.first?.id == duplicate.id,
            duplicate.name == "Conversation source (Avec historique)",
            duplicate.temperature == 0.4,
            duplicate.messages.count == 1,
            duplicate.messages[0].prompt == "Question initiale",
            duplicate.messages[0].response == "Réponse initiale",
            duplicate.messages[0].isHidden,
            viewModel.selectedChats.first?.id == duplicate.id
        ]
    }

    @MainActor
    private static func freshChatAssertions() throws -> [Bool] {
        let (viewModel, context) = try makeViewModel()
        let source = Chat(model: "gemma4:12b-mlx")
        source.name = "Conversation source"
        source.temperature = 0.3
        source.numCtx = 8192
        source.folderName = "Projets"
        source.messages.append(Message(prompt: "Ancien message"))
        context.insert(source)
        try context.save()
        viewModel.load()

        viewModel.startFreshChat(chat: source)

        let freshChat = try XCTUnwrap(viewModel.activeChat)
        return [
            viewModel.chats.first?.id == freshChat.id,
            freshChat.name == "Conversation source (Sans historique)",
            freshChat.model == source.model,
            freshChat.temperature == 0.3,
            freshChat.numCtx == 8192,
            freshChat.folderName == "Projets",
            freshChat.messages.isEmpty,
            viewModel.selectedChats.first?.id == freshChat.id
        ]
    }

    @MainActor
    private static func summaryMessageContents() throws -> [String] {
        let (viewModel, _) = try makeViewModel()
        let chat = Chat(model: "gemma4:12b-mlx")

        let hiddenMessage = Message(prompt: "Ancien contexte")
        hiddenMessage.response = "Réponse cachée"
        hiddenMessage.isHidden = true
        hiddenMessage.createdAt = Date(timeIntervalSince1970: 1)

        let visibleMessage = Message(prompt: "Question visible")
        visibleMessage.fullPrompt = "Prompt visible"
        visibleMessage.response = "Réponse visible"
        visibleMessage.createdAt = Date(timeIntervalSince1970: 2)

        chat.messages = [hiddenMessage, visibleMessage]

        return viewModel.summaryMessages(for: chat).map(\.content)
    }

    @MainActor
    private static func cancelGenerationAssertions() throws -> [Bool] {
        let (_, context) = try makeViewModel()
        let messageViewModel = MessageViewModel(modelContext: context)
        let chat = Chat(model: "gemma4:12b-mlx")
        let completedMessage = Message(prompt: "Question terminée")
        completedMessage.response = "Réponse terminée"
        let unfinishedMessage = Message(prompt: "Question interrompue")
        unfinishedMessage.chat = chat
        chat.messages = [completedMessage, unfinishedMessage]
        context.insert(chat)
        context.insert(completedMessage)
        context.insert(unfinishedMessage)
        messageViewModel.messages = [completedMessage, unfinishedMessage]
        messageViewModel.loading = .generate
        messageViewModel.tempResponse = "Réponse partielle"

        messageViewModel.cancelGeneration()

        let savedMessages = try context.fetch(FetchDescriptor<Message>())
        return [
            messageViewModel.messages.count == 1,
            messageViewModel.messages.first?.id == completedMessage.id,
            savedMessages.count == 1,
            savedMessages.first?.id == completedMessage.id,
            messageViewModel.tempResponse.isEmpty,
            messageViewModel.loading == nil
        ]
    }

    @MainActor
    private static func makeViewModel() throws -> (ChatViewModel, ModelContext) {
        let schema = Schema([Chat.self, Message.self])
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: schema, configurations: [configuration])
        containers.append(container)
        let context = container.mainContext
        return (ChatViewModel(modelContext: context), context)
    }

    private func makeTemporaryAttachment(named name: String, contents: Data = Data()) throws -> (URL, URL) {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let fileURL = directory.appendingPathComponent(name)
        try contents.write(to: fileURL)
        return (directory, fileURL)
    }
}
