// Checks for what the AI asks to run on the Mac: AppleScripts it wrote, and terminal commands.
//
// Where it fits: the app compiles a script and reads it back in its plain form before showing it
// (ScriptRunner in the app), so a disguised command looks like what it really is. scriptProblem then
// refuses anything the user couldn't judge from a card: shell commands, other scripts, typed keys,
// clicks. A command is a program and its arguments, never a shell line, so ; | and > mean nothing.
//
//   script                      refused if it hides anything; otherwise a card, every time
//   git status, df -h, …        runs at once: these only read
//   sudo, rm, a shell           refused
//   any other command           a card with the exact command and folder

import Foundation

/// Why a script may not even be shown, or nil if it may go on a card. Checks the read-back form.
public func scriptProblem(_ readBack: String) -> String? {
  // Line continuations (¬) and runs of spaces are joined first, so "do shell ¬ script" is caught too.
  let flatText = readBack.replacingOccurrences(of: "¬\n", with: " ").replacingOccurrences(of: "¬\r", with: " ")
  let words = flatText.lowercased().split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
  let banned: [(String, String)] = [
    ("do shell script", "it runs shell commands"),
    ("run script", "it runs another script"),
    ("load script", "it loads another script"),
    ("store script", "it saves a script"),
    ("use framework", "it uses system frameworks"),
    ("use scripting additions", "it uses scripting additions"),
    ("keystroke", "it types keys"),
    ("key code", "it presses keys"),
    ("key down", "it presses keys"),
    ("click", "it clicks"),
    ("perform action", "it presses buttons"),
    ("do script", "it runs commands in Terminal"),
    ("write text", "it types commands into a terminal"),
    ("javascript", "it runs JavaScript in a web page"),
    ("run shortcut", "it runs a Shortcut, which can do anything"),
    ("«event", "it sends raw events"),
    ("«class", "it uses raw codes"),
    ("administrator privileges", "it asks for an administrator password"),
    ("password", "it handles a password"),
  ]
  if let hit = banned.first(where: { words.contains($0.0) }) { return "Mitra won't run this script, because \(hit.1)." }
  return nil
}

/// Why the AI's script may not even be compiled, or nil. AppleScript works out a `property`'s
/// starting value while it compiles, so `property p : do shell script "…"` would run before any card
/// shows. So the source is checked before osacompile too, and properties and raw «codes» are refused;
/// the read-back form is still checked after, because the source can hide words that compiling shows.
public func sourceProblem(_ source: String) -> String? {
  if let problem = scriptProblem(source) { return problem }
  let words = source.lowercased().split(whereSeparator: { !($0.isLetter || $0.isNumber || $0 == "_") })
  if words.contains("property") || words.contains("prop") {
    return "Mitra won't run this script, because it sets a property, which runs while the script compiles."
  }
  if source.contains("«") || source.contains("»") { return "Mitra won't run this script, because it uses raw codes." }
  return nil
}

/// The apps a script controls, for the card's "Controls:" line. Made by code, not by the AI.
public func scriptControls(_ readBack: String) -> [String] {
  var names: [String] = []
  let pattern = /application\s+(?:id\s+)?"([^"]{1,80})"/
  for match in readBack.matches(of: pattern) {
    let name = String(match.1)
    if !names.contains(name) { names.append(name) }
  }
  return names
}

/// A script that deletes, empties or erases something gets a red line on its card.
public func scriptDeletes(_ readBack: String) -> Bool {
  readBack.lowercased().split(whereSeparator: { !$0.isLetter }).contains { ["delete", "empty", "erase", "remove", "trash"].contains($0) }
}

// ---- commands ----

/// Commands that only read, in exactly these forms. Anything else waits for a click.
private let readOnly: [[String]] = [
  ["git", "status"], ["git", "diff", "--stat"], ["git", "branch", "--list"], ["git", "log", "--oneline"],
  ["gh", "run", "list"], ["gh", "pr", "list"], ["gh", "issue", "list"],
  ["df", "-h"], ["uptime"], ["sw_vers"],
]
private let neverRun: Set<String> = [
  "sudo", "su", "rm", "rmdir", "dd", "mkfs", "diskutil", "sh", "bash", "zsh", "fish", "dash", "ksh", "csh", "tcsh",
  "osascript", "osacompile", "launchctl", "chmod", "chown", "security", "eval", "exec", "env", "xargs", "nohup",
  // They delete as rm does.
  "unlink", "srm", "shred", "rimraf",
]
/// Programs that only start another program. "caffeinate rm -rf x" is rm, so the program they start
/// is checked too.
private let wrappers: Set<String> = ["caffeinate", "nice", "time", "arch", "timeout", "gtimeout", "command", "doas", "watch", "sandbox-exec", "npx", "bunx"]

public func commandRule(_ program: String, _ arguments: [String]) -> Permission {
  let name = program.trimmingCharacters(in: .whitespaces)
  guard !name.isEmpty, !name.contains("/"), !name.hasPrefix("-"), name.allSatisfy({ $0.isLetter || $0.isNumber || "-_.".contains($0) })
  else { return .refused("Mitra runs programs by their name only, such as git or npm.") }
  if neverRun.contains(name.lowercased()) { return .refused("Mitra never runs \(name), because it could delete or change anything.") }
  if wrappers.contains(name.lowercased()), let inner = arguments.first(where: { neverRun.contains(lastPart($0).lowercased()) }) {
    return .refused("Mitra never runs \(lastPart(inner)), even started by \(name).")
  }
  if isReadOnly(name, arguments) { return .free }
  return .click(Ask(title: "Run this command?", button: "Run", code: shellLine(name, arguments), warning: commandWarning(name, arguments)))
}

private func lastPart(_ word: String) -> String {
  String(word.split(separator: "/").last ?? Substring(word))
}

/// A red line for a command that can delete, overwrite or run code the card can't show plainly.
/// The click is still the user's: this only makes sure they see the risk.
public func commandWarning(_ program: String, _ arguments: [String]) -> String? {
  let name = program.lowercased()
  let args = arguments.map { $0.lowercased() }
  let interpreters: Set<String> = ["python", "python3", "perl", "ruby", "node", "deno", "bun", "php", "awk", "gawk", "lua", "tclsh"]
  if interpreters.contains(name), args.contains(where: { ["-c", "-e", "--eval", "-r", "begin"].contains($0) || $0.hasPrefix("begin{") || $0.hasPrefix("begin {") })
    || (name == "awk" || name == "gawk")
  {
    return "This runs code that can do anything on your Mac."
  }
  if name == "find", args.contains(where: { ["-delete", "-exec", "-execdir", "-ok", "-okdir"].contains($0) }) {
    return "This can delete or change every file it finds."
  }
  if name == "git" {
    if args.first == "-c" || args.contains(where: { $0.hasPrefix("alias.") }) { return "This changes git's settings for one run, which can start other programs." }
    if args.first == "clean" || (args.first == "reset" && args.contains("--hard")) || ["checkout", "restore"].contains(args.first ?? "") && args.contains(where: { $0 == "--" || $0 == "." })
      || (args.first == "push" && args.contains(where: { $0.hasPrefix("-f") || $0.hasPrefix("--force") }))
    {
      return "This throws away work that may not be saved anywhere else."
    }
  }
  if ["mv", "cp", "truncate", "trash", "ditto", "rsync"].contains(name) { return "This can overwrite or delete files." }
  if wrappers.contains(name), !["npx", "bunx"].contains(name) { return "This starts another program: check what it is." }
  return nil
}

private func isReadOnly(_ program: String, _ arguments: [String]) -> Bool {
  let all = [program] + arguments
  // git log --oneline may add -n and a number, and nothing else.
  if all.count == 5, Array(all.prefix(3)) == ["git", "log", "--oneline"], all[3] == "-n", Int(all[4]).map({ (1...200).contains($0) }) == true {
    return true
  }
  return readOnly.contains(all)
}

/// The arguments that really run. git gets settings that stop a project's own config from starting
/// other programs: a pager, a file monitor, or external diff tools.
public func safeArguments(_ program: String, _ arguments: [String]) -> [String] {
  guard program == "git" else { return arguments }
  var safe = ["--no-pager", "-c", "core.fsmonitor=false", "-c", "core.pager=cat"]
  if arguments.first == "diff" { safe += ["diff", "--no-ext-diff", "--no-textconv"] + arguments.dropFirst() } else { safe += arguments }
  return safe
}

/// How the card shows a command: arguments with spaces or quotes are put in quotes, so the user sees
/// exactly which words are separate.
public func shellLine(_ program: String, _ arguments: [String]) -> String {
  ([program] + arguments.map { arg in
    arg.isEmpty || arg.contains(where: { $0.isWhitespace || "\"'$`\\;|&<>*?".contains($0) })
      ? "'" + arg.replacingOccurrences(of: "'", with: "'\\''") + "'" : arg
  }).joined(separator: " ")
}
