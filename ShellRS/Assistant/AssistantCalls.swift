import Foundation
import ShellRSCore

extension AssistantCall {
    var isCommand: Bool {
        if case .runCommand = self { return true }
        return false
    }

    var isFile: Bool {
        if case .readFile = self { return true }
        return false
    }

    var icon: Lucide {
        switch self {
        case .readTerminal: .squareTerminal
        case .runCommand: .terminal
        case .readFile: .fileText
        }
    }

    /// What it does, in a line.
    var summary: String {
        switch self {
        case .readTerminal(let lines):
            String(localized: "读取终端最后 \(Int(lines)) 行")
        case .runCommand(let command, _, _):
            command.split(separator: "\n", omittingEmptySubsequences: false).first.map(String.init) ?? ""
        case .readFile(let path):
            String(localized: "读取文件 \(path)")
        }
    }

    /// The command it runs or the file it reads, whole.
    var subject: String {
        switch self {
        case .readTerminal: ""
        case .runCommand(let command, _, _): command
        case .readFile(let path): path
        }
    }
}

/// A call as the conversation saved it: its input is the model's JSON.
func callOf(_ tool: AssistantToolCall) -> AssistantCall? {
    guard let data = tool.input.data(using: .utf8),
        let input = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    else {
        return nil
    }
    func number(_ key: String) -> Int? {
        (input[key] as? NSNumber)?.intValue
    }
    switch tool.name {
    case "read_terminal":
        return .readTerminal(lines: UInt32(clamping: number("lines") ?? 200))
    case "run_command":
        guard let command = input["command"] as? String else { return nil }
        return .runCommand(
            command: command, cwd: input["cwd"] as? String,
            timeoutSeconds: UInt64(clamping: number("timeout") ?? 60))
    case "read_file":
        guard let path = input["path"] as? String else { return nil }
        return .readFile(path: path)
    default:
        return nil
    }
}
