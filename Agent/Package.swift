// swift-tools-version: 6.0
// MARK: - Agent ACP de MacLeChat
import PackageDescription

let package = Package(
    name: "MacLeChatAgent",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "MacLeChatAgent")
    ]
)
