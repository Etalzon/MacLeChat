// Views/Sidebar/SidebarListItemView.swift

import SwiftUI

struct SidebarListItemView: View {
    let chatViewModel: ChatViewModel
    let chat: Chat
    let name: String
    let message: String?
    let searchText: String
    
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(highlightedText(name, query: searchText)).font(.headline).lineLimit(1)
            if let message = message {
                Text(highlightedText(message, query: searchText))
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        }
    }
    
    private func highlightedText(_ text: String, query: String) -> AttributedString {
        var attributedString = AttributedString(text)
        guard !query.isEmpty else { return attributedString }
        let lowercasedText = text.lowercased()
        let lowercasedQuery = query.lowercased()
        var searchRange = lowercasedText.startIndex..<lowercasedText.endIndex
        while let range = lowercasedText.range(of: lowercasedQuery, range: searchRange) {
            if let attrRange = Range(range, in: attributedString) {
                attributedString[attrRange].backgroundColor = .yellow
                attributedString[attrRange].foregroundColor = .black
            }
            searchRange = range.upperBound..<lowercasedText.endIndex
        }
        return attributedString
    }
}
