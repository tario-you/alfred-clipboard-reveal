// alfred_clip_reveal: Cmd+Return in Alfred's Clipboard History viewer reveals the
// selected item in Finder. Karabiner-Elements runs it (see karabiner-rule.json).
//
//   alfred_clip_reveal --watch   run by the viewer hotkey. Notes the pasteboard count,
//                                waits for Alfred's window, and clears the Karabiner
//                                variable alfred_clipboard_viewer once the window is gone.
//                                Respawns in its own session so Karabiner cannot end it.
//   alfred_clip_reveal           run by Cmd+Return while the viewer is up. Karabiner then
//                                sends a plain Return, so Alfred (auto-paste off) puts the
//                                item on the pasteboard and closes. This reads what landed:
//     files  -> the files themselves
//     image  -> Alfred's stored copy, clipboard.alfdb.data/<sha1 of the TIFF>.tiff
//     text   -> the file it names when it is an existing path (~/x, /x, file://x);
//               otherwise a .txt holding it, written once to the text folder
//
// Everything on the keypress runs in-process: no osascript, no subprocesses.
// Environment, for tests: ALFRED_CLIP_PASTEBOARD=<name> reads a private pasteboard,
// ALFRED_CLIP_DRY_RUN=1 prints paths instead of revealing, ALFRED_CLIP_TEXT_DIR sets
// the text folder, ALFRED_CLIP_WAIT_MS caps the wait for Alfred's copy (default 150),
// ALFRED_CLIP_TIMING=1 prints ms to stderr. Each real run adds a line to
// alfred_clip.log next to the binary.
import AppKit
import CryptoKit

let started = Date()
let env = ProcessInfo.processInfo.environment
let fm = FileManager.default
let home = URL(fileURLWithPath: env["HOME"] ?? NSHomeDirectory())
let dryRun = env["ALFRED_CLIP_DRY_RUN"] != nil

func ms() -> String { String(format: "%.1f", Date().timeIntervalSince(started) * 1000) }
func mark(_ what: String) {
  if env["ALFRED_CLIP_TIMING"] != nil { FileHandle.standardError.write("\(what) \(ms()) ms\n".data(using: .utf8)!) }
}
let here = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent()
let logURL = here.appendingPathComponent("alfred_clip.log")
let countURL = here.appendingPathComponent("alfred_clip.count")
func log(_ what: String) {
  guard !dryRun else { return }
  let line = "\(ISO8601DateFormatter().string(from: Date())) \(what) \(ms()) ms\n"
  if let h = try? FileHandle(forWritingTo: logURL) { h.seekToEndOfFile(); h.write(line.data(using: .utf8)!); try? h.close() }
  else { try? line.write(to: logURL, atomically: false, encoding: .utf8) }
}

// MARK: watch

func alfredWindowUp() -> Bool {
  guard let pid = NSRunningApplication.runningApplications(withBundleIdentifier: "com.runningwithcrayons.Alfred").first?.processIdentifier,
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
  else { return false }
  return list.contains { ($0[kCGWindowOwnerPID as String] as? pid_t) == pid }
}

switch CommandLine.arguments.dropFirst().first {
case "--watch":
  var attr: posix_spawnattr_t? = nil
  posix_spawnattr_init(&attr)
  posix_spawnattr_setflags(&attr, Int16(POSIX_SPAWN_SETSID))
  let me = CommandLine.arguments[0]
  var argv: [UnsafeMutablePointer<CChar>?] = [strdup(me), strdup("--watch-session"), nil]
  var pid: pid_t = 0
  let rc = posix_spawn(&pid, me, nil, &attr, &argv, environ)
  if rc != 0 { log("watch: spawn failed \(rc)") }
  exit(0)
case "--watch-session":
  try? String(NSPasteboard.general.changeCount).write(to: countURL, atomically: true, encoding: .utf8)
  var seen = false
  while Date().timeIntervalSince(started) < 1 {  // the window shows within a second or not at all
    if alfredWindowUp() { seen = true; break }
    usleep(10_000)
  }
  log(seen ? "watch: window up" : "watch: no window")
  while seen && alfredWindowUp() { usleep(30_000) }
  let cli = Process()
  cli.executableURL = URL(fileURLWithPath: "/Library/Application Support/org.pqrs/Karabiner-Elements/bin/karabiner_cli")
  cli.arguments = ["--set-variables", "{\"alfred_clipboard_viewer\":0}"]
  try? cli.run()
  cli.waitUntilExit()
  log("watch: cleared")
  exit(0)
default:
  break
}

// MARK: reveal

let store = home.appendingPathComponent("Library/Application Support/Alfred/Databases")
let pb = env["ALFRED_CLIP_PASTEBOARD"].map { NSPasteboard(name: NSPasteboard.Name($0)) } ?? NSPasteboard.general
let before = pb.changeCount
// Alfred usually copies before this even starts; the count noted when the viewer opened
// tells us so, and then there is nothing to wait for.
let atOpen = env["ALFRED_CLIP_PASTEBOARD"] == nil ? (try? String(contentsOf: countURL, encoding: .utf8)).flatMap { Int($0) } : nil
let movedAlready = atOpen.map { $0 != before } ?? false
let waitLimit = Double(env["ALFRED_CLIP_WAIT_MS"] ?? "") ?? 150
while !movedAlready && pb.changeCount == before && Date().timeIntervalSince(started) * 1000 < waitLimit {
  usleep(5_000)
}
let copied = movedAlready || pb.changeCount != before
mark(copied ? "copy seen" : "no change seen")

func reveal(_ urls: [URL], _ kind: String) {
  if dryRun { print(urls.map(\.path).joined(separator: "\n")); return }
  NSWorkspace.shared.activateFileViewerSelecting(urls)
  mark("revealed \(urls.count)")
  log("reveal: \(kind)\(copied ? "" : ", no copy seen")")
}

func sha1(_ data: Data) -> String { Insecure.SHA1.hash(data: data).map { String(format: "%02x", $0) }.joined() }

if let files = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !files.isEmpty {
  let live = files.filter { fm.fileExists(atPath: $0.path) }
  reveal(live.isEmpty ? [store.appendingPathComponent("clipboard.alfdb.data")] : live, "files")
} else if let tiff = pb.data(forType: .tiff) {
  let stored = store.appendingPathComponent("clipboard.alfdb.data/\(sha1(tiff)).tiff")
  let found = fm.fileExists(atPath: stored.path)
  reveal([found ? stored : store.appendingPathComponent("clipboard.alfdb.data")], found ? "image" : "image, not in store")
} else if let text = pb.string(forType: .string) {
  let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
  var path = trimmed.hasPrefix("file://") ? (URL(string: trimmed)?.path ?? trimmed) : trimmed
  path = (path as NSString).expandingTildeInPath
  if !path.contains("\n"), path.hasPrefix("/"), fm.fileExists(atPath: path) {
    reveal([URL(fileURLWithPath: path)], "text path")
  } else {
    let dir = env["ALFRED_CLIP_TEXT_DIR"].map { URL(fileURLWithPath: $0) }
      ?? home.appendingPathComponent("Library/Application Support/Alfred/Workflow Data/clipboard-text")
    let words = trimmed.prefix(40).map { $0.isLetter || $0.isNumber ? String($0) : " " }.joined()
      .split(separator: " ").joined(separator: " ")
    let file = dir.appendingPathComponent("\(words.isEmpty ? "clip" : words) \(sha1(Data(text.utf8)).prefix(8)).txt")
    if !fm.fileExists(atPath: file.path) {
      try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
      try? text.write(to: file, atomically: true, encoding: .utf8)
    }
    reveal([file], "text file")
  }
} else {
  reveal([store.appendingPathComponent("clipboard.alfdb")], "other")
}
