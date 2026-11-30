import Foundation

// Owned by W3 (see docs/PLAN.md). Add commands here; they appear in the CLI and MCP automatically.
extension AgentCommands {
    public static var system: [AgentCommand] {
        [
            AgentCommand(name: "version", summary: "Sift's version.", mutates: false) { _ in ["version": Sift.version] },
            AgentCommand(
                name: "agent",
                summary: "Background sorting while Sift is closed: `sift agent install|uninstall|status [--app /path/to/Sift.app]`.",
                schema: ["type": "object", "properties": [
                    "action": ["type": "string", "enum": ["install", "uninstall", "status"], "description": "Default: status"],
                    "app": ["type": "string", "description": "Sift.app to run (default: the bundle this CLI ships in, else /Applications/Sift.app)"],
                ] as [String: Any]],
                mutates: true
            ) { a in
                let action = (a["action"] as? String) ?? (a["args"] as? [String])?.first ?? "status"
                switch action {
                case "install":
                    var s = Settings.load()
                    let status = try LaunchAgent.install(settings: s, app: a["app"] as? String)
                    if !s.system.backgroundSorting { s.system.backgroundSorting = true; s.save() }
                    return status
                case "uninstall":
                    var s = Settings.load()
                    if s.system.backgroundSorting { s.system.backgroundSorting = false; s.save() }
                    return LaunchAgent.uninstall()
                case "status":
                    return LaunchAgent.status()
                default:
                    throw AgentError("usage", "sift agent install|uninstall|status")
                }
            },
        ]
    }
}
