import AppKit

let domain = "com.abueammar.tinycast"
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

func add(_ alias: String, _ name: String, _ command: String, previous: String) {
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
    if let existing, let current = existing["command"] as? String,
       current != previous && current != command {
        fatalError("Command already exists: \(name)")
    }
    var entry = existing ?? ["id": id, "name": name]
    entry["command"] = command
    entry["showsConfirmation"] = true
    entry["showsOutput"] = false
    if let index = commands.firstIndex(where: { $0["id"] as? String == id }) {
        commands[index] = entry
    } else {
        commands.append(entry)
    }
    aliases[key] = alias
}

let trackInfo = """
    if player state is stopped then return "Spotify stopped"
    set titleText to (artist of current track) & " — " & (name of current track)
    if player state is paused then return "Paused · " & titleText
    return "Playing · " & titleText
    """
let volumeInfo = #"return "Spotify volume: " & (sound volume as text) & "%""#

func spotify(_ alias: String, _ name: String, _ action: String, report: String = trackInfo) {
    let previous = "/usr/bin/osascript -e 'tell application \"Spotify\" to " + action + "'"
    let command = """
        /usr/bin/osascript -e 'tell application "Spotify"
            \(action)
            delay 0.25
            try
                with timeout of 2 seconds
                    \(report)
                end timeout
            on error
                return "Spotify · \(name)"
            end try
        end tell'
        """
    add(alias, "Spotify · " + name, command, previous: previous)
}

spotify("sp", "Play or pause", "playpause")
spotify("spn", "Next track", "next track")
spotify("spp", "Previous track", "previous track")
spotify("spu", "Raise volume", "set sound volume to (sound volume + 10)", report: volumeInfo)
spotify("spd", "Lower volume", "set sound volume to (sound volume - 10)", report: volumeInfo)
let nowPlaying = #"/usr/bin/osascript -e 'tell application "Spotify" to get (artist of current track) & " — " & (name of current track)'"#
add("spnow", "Spotify · Now playing", nowPlaying, previous: nowPlaying)

let previousCommand = password()
let passwordCommand = previousCommand + "\n" + #"echo "Copied $length-character password""#
add("pw", "Generate password", passwordCommand, previous: previousCommand)
if let index = commands.firstIndex(where: { $0["name"] as? String == "Generate password" }) {
    commands[index]["arguments"] = [["name": "Length (blank uses last)", "isOptional": true]]
}

let updated = try JSONSerialization.data(withJSONObject: commands, options: .sortedKeys)
let original = try JSONSerialization.data(withJSONObject: JSONSerialization.jsonObject(with: data), options: .sortedKeys)
if updated == original && defaults.dictionary(forKey: "launcherAliases") as? [String: String] == aliases
    && defaults.bool(forKey: "settingsFileEnabled") {
    exit(0)
}
guard NSRunningApplication.runningApplications(withBundleIdentifier: domain).isEmpty else {
    FileHandle.standardError.write(Data("Quit Tinycast and retry to install the updated commands.\n".utf8))
    exit(1)
}
defaults.set(updated, forKey: "customCommands")
defaults.set(aliases, forKey: "launcherAliases")
defaults.set(true, forKey: "settingsFileEnabled")
