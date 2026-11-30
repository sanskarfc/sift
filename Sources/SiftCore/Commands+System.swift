import Foundation

// Owned by W3 (see docs/PLAN.md). Add commands here; they appear in the CLI and MCP automatically.
extension AgentCommands {
    public static var system: [AgentCommand] {
        [AgentCommand(name: "version", summary: "Sift's version.", mutates: false) { _ in ["version": Sift.version] }]
    }
}
