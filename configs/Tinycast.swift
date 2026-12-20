import AppKit

// With Tinycast closed, run from the repository root:
// GOBIN="$HOME/Library/Application Support/com.abueammar.tinycast/bin" mise exec go@1.25.5 -- go install go.1password.io/spg/cmd/opgen@v0.1.0
// swift configs/Tinycast.swift

let domain = "com.abueammar.tinycast"
guard NSRunningApplication.runningApplications(withBundleIdentifier: domain).isEmpty else {
    fatalError("Quit Tinycast before installing commands.")
}
let generator = "Library/Application Support/\(domain)/bin/opgen"
guard FileManager.default.isExecutableFile(atPath: NSHomeDirectory() + "/" + generator) else {
    fatalError("Install opgen first.")
}

func password() -> String {
    #"""
    set -eo pipefail
    domain=local.tinycast.password
    length=${1:-$(/usr/bin/defaults read "$domain" length 2>/dev/null || echo 16)}
    if [[ ! $length =~ ^[1-9][0-9]{0,3}$ ]] || (( length < 5 || length > 1024 )); then
      echo "Enter a length from 5 to 1024." >&2
      exit 1
    fi
    count=$("$HOME/\#(generator)" characters -length "$length" -require uppercase,lowercase,digits,symbols | /usr/bin/osascript -l JavaScript -e '
      ObjC.import("AppKit")
      const data = $.NSFileHandle.fileHandleWithStandardInput.readDataToEndOfFile
      const value = $.NSString.alloc.initWithDataEncoding(data, $.NSUTF8StringEncoding).js.trim()
      if (!value) throw Error("Password generation failed")
      const item = $.NSPasteboardItem.alloc.init
      if (!item.setStringForType("", "org.nspasteboard.ConcealedType") ||
          !item.setStringForType(value, $.NSPasteboardTypeString)) throw Error("Cannot prepare clipboard")
      const board = $.NSPasteboard.generalPasteboard
      board.prepareForNewContentsWithOptions($.NSPasteboardContentsCurrentHostOnly)
      if (!board.writeObjects($.NSArray.arrayWithObject(item))) throw Error("Cannot copy password")
      board.changeCount
    ')
    [[ $count == <-> ]] || exit 1
    ( /bin/sleep 90
      /usr/bin/osascript -l JavaScript -e "ObjC.import('AppKit'); const b = $.NSPasteboard.generalPasteboard; if (Number(b.changeCount) === $count) b.clearContents"
    ) </dev/null >/dev/null 2>&1 &!
    /usr/bin/defaults write "$domain" length -int "$length"
    """#
}

let defaults = UserDefaults(suiteName: domain)!
var aliases = defaults.dictionary(forKey: "launcherAliases") as? [String: String] ?? [:]
let data = defaults.data(forKey: "customCommands") ?? Data("[]".utf8)
var commands = try JSONSerialization.jsonObject(with: data) as! [[String: Any]]

func add(_ alias: String, _ name: String, _ command: String, output: Bool = false) {
    let existing = commands.first { $0["name"] as? String == name }
    let id = existing?["id"] as? String ?? UUID().uuidString
    let key = "custom-command:" + id.lowercased()
    if let owner = aliases.first(where: { $0.value == alias })?.key, owner != key {
        guard (alias == "sp" && owner == "extension:spotify-player/togglePlayPause") ||
              (alias == "spn" && owner == "extension:spotify-player/next") else {
            fatalError("Alias already in use: \(alias)")
        }
        aliases.removeValue(forKey: owner)
    }
    guard existing == nil || existing?["command"] as? String == command else {
        fatalError("Command already exists: \(name)")
    }
    if existing == nil {
        commands.append(["id": id, "name": name, "command": command, "showsOutput": output])
    }
    aliases[key] = alias
}

func spotify(_ alias: String, _ name: String, _ action: String, output: Bool = false) {
    add(alias, "Spotify · " + name, "/usr/bin/osascript -e 'tell application \"Spotify\" to " + action + "'", output: output)
}

spotify("sp", "Play or pause", "playpause")
spotify("spn", "Next track", "next track")
spotify("spp", "Previous track", "previous track")
spotify("spu", "Raise volume", "set sound volume to (sound volume + 10)")
spotify("spd", "Lower volume", "set sound volume to (sound volume - 10)")
spotify("spnow", "Now playing", "get (artist of current track) & \" — \" & (name of current track)", output: true)
let previousCommand = password()
let passwordCommand = previousCommand + "\n" + #"echo "Copied $length-character password""#
if let index = commands.firstIndex(where: { $0["name"] as? String == "Generate password" }),
   commands[index]["command"] as? String == previousCommand {
    commands[index]["command"] = passwordCommand
}
add("pw", "Generate password", passwordCommand)
if let index = commands.firstIndex(where: { $0["name"] as? String == "Generate password" }) {
    commands[index]["showsConfirmation"] = true
    commands[index]["arguments"] = [["name": "Length (blank uses last)", "isOptional": true]]
}

defaults.set(try JSONSerialization.data(withJSONObject: commands), forKey: "customCommands")
defaults.set(aliases, forKey: "launcherAliases")
defaults.set(true, forKey: "customCommandsEnabled")
defaults.set(true, forKey: "customCommandsShowInLauncher")
