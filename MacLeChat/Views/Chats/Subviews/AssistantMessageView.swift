import Defaults
import MarkdownUI
import SwiftUI

struct AssistantMessageView: View {
    let content: String
    let imageBase64: String?
    let isImageGeneration: Bool
    let isGenerating: Bool
    let isLastMessage: Bool
    let searchText: String
    let copyAction: (String) -> Void
    let regenerateAction: () -> Void

    @Default(.fontSize) private var fontSize
    @Environment(CodeHighlighter.self) private var codeHighlighter
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let imageBase64,
               let data = Data(base64Encoded: imageBase64),
               let image = NSImage(data: data) {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: 512, maxHeight: 512)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            } else if isGenerating && isImageGeneration {
                HStack(spacing: 10) {
                    ProgressView()
                        .controlSize(.small)
                    Text(content)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            } else if isGenerating && content.isEmpty {
                ProgressView().controlSize(.small)
            } else if content.isEmpty {
                EmptyView()
            } else if !searchText.isEmpty,
                      content.range(of: searchText, options: .caseInsensitive) != nil {
                Text(highlightedText(content, query: searchText))
                    .font(.system(size: fontSize))
                    .textSelection(.enabled)
            } else {
                Markdown(content)
                    .markdownTheme(
                        Theme.macLeChat.text {
                            FontProperties(size: CGFloat(fontSize))
                        }
                    )
                    .markdownCodeSyntaxHighlighter(codeHighlighter)
                    .textSelection(.enabled)
            }
            
            if !isGenerating {
                HStack {
                    Button(action: { copyAction(content) }) {
                        Image(systemName: "doc.on.doc")
                    }.buttonStyle(.plain)
                    
                    if isLastMessage {
                        Button(action: regenerateAction) {
                            Image(systemName: "arrow.clockwise")
                        }.buttonStyle(.plain)
                    }
                }.foregroundStyle(.secondary).padding(.top, 4)
            }
        }
    }

    private func highlightedText(_ text: String, query: String) -> AttributedString {
        var attributedString = AttributedString(text)
        var searchRange = text.startIndex..<text.endIndex

        while let range = text.range(of: query, options: .caseInsensitive, range: searchRange) {
            if let attributedRange = Range(range, in: attributedString) {
                attributedString[attributedRange].backgroundColor = .yellow
                attributedString[attributedRange].foregroundColor = .black
            }
            searchRange = range.upperBound..<text.endIndex
        }

        return attributedString
    }
}
