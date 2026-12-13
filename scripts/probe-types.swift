import Foundation
import UniformTypeIdentifiers

// Works out which uniform type identifier this Mac gives every extension in
// Config/languages.txt and Config/archives.txt, and writes Config/types.tsv.
// Quick Look only hands a file to an extension that lists the file's exact type,
// so each one must be named.
//
//   system  declared by macOS itself; just claim it
//   import  declared by some other app; claim it and re-declare it, so the type
//           survives that app being removed
//   own     no type at all (macOS makes up a "dyn." one, which cannot be
//           claimed); declare one
//   other   a second type some app declares for an extension already covered;
//           claimed in case a file is given that one
//
// usage: probe-types <type id prefix> <types.tsv> <languages.txt> <archives.txt>

let args = CommandLine.arguments
guard args.count == 5 else {
    FileHandle.standardError.write(Data("usage: probe-types <type id prefix> <types.tsv> <languages.txt> <archives.txt>\n".utf8))
    exit(2)
}
let prefix = args[1]

/// Types we never take over: macOS or another extension already previews them properly.
let refused: Set<String> = [
    "public.data", "public.item", "public.content", "public.text", "public.plain-text",
    "public.html", "public.xhtml", "public.svg-image", "net.daringfireball.markdown",
    "com.apple.property-list",
]

func systemTypes() throws -> Set<String> {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister")
    process.arguments = ["-dump"]
    let pipe = Pipe()
    process.standardOutput = pipe
    process.standardError = FileHandle.nullDevice
    try process.run()
    let dump = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
    process.waitUntilExit()

    var result = Set<String>()
    var fromSystem = false
    for line in dump.split(separator: "\n") {
        if line.hasPrefix("-----") {
            fromSystem = false
        } else if line.hasPrefix("bundle:") {
            // CoreTypes is the system's own catalogue; DiskImageMounter is the system service behind disk images.
            let bundle = line.dropFirst("bundle:".count).drop(while: { $0 == " " })
            fromSystem = bundle.hasPrefix("CoreTypes") || bundle.hasPrefix("DiskImageMounter")
        } else if fromSystem, line.hasPrefix("uti:") {
            result.insert(String(line.dropFirst("uti:".count).drop(while: { $0 == " " })))
        }
    }
    return result
}

/// Non-comment lines of a config file, split into words.
func lines(_ path: String) throws -> [[String]] {
    try String(contentsOfFile: path, encoding: .utf8).split(separator: "\n")
        .map { $0.prefix { $0 != "#" }.split(separator: " ").map(String.init) }
        .filter { !$0.isEmpty }
}

struct Wanted {
    let ext: String
    /// What a type we have to declare for this extension conforms to.
    let conformsTo: String
    /// Identifier to declare when macOS has none, instead of one under our prefix.
    var conventional: String?
}

var wanted: [Wanted] = []
for line in try lines(args[3]) {
    wanted += line.dropFirst().map { Wanted(ext: $0.lowercased(), conformsTo: "public.source-code") }
}
for line in try lines(args[4]) {
    wanted.append(Wanted(ext: line[0], conformsTo: "public.data,public.archive", conventional: line.count > 1 ? line[1] : nil))
}

let system = try systemTypes()
guard system.contains("public.plain-text") else {
    FileHandle.standardError.write(Data("could not read the system type list from lsregister\n".utf8))
    exit(1)
}

var order: [String] = []
var rows: [String: (kind: String, extensions: [String], conformsTo: String)] = [:]
for item in wanted {
    let type = UTType(filenameExtension: item.ext)
    let (identifier, kind): (String, String)
    if let type, !type.identifier.hasPrefix("dyn.") {
        if refused.contains(type.identifier) {
            FileHandle.standardError.write(Data("skipped .\(item.ext): it is \(type.identifier), which is left alone\n".utf8))
            continue
        }
        identifier = type.identifier
        // Our own declarations from an earlier install show up here too; keep them "own".
        let isOurs = identifier.hasPrefix(prefix + ".") || identifier == item.conventional
        // Apple's own apps (Xcode, Terminal) declare a few com.apple types; those are safe to lean on.
        let isSystem = system.contains(identifier) || identifier.hasPrefix("com.apple.")
        kind = isOurs ? "own" : isSystem ? "system" : "import"
    } else {
        identifier = item.conventional ?? "\(prefix).\(item.ext.lowercased())"
        kind = "own"
    }
    if rows[identifier] == nil { order.append(identifier) }
    rows[identifier, default: (kind, [], item.conformsTo)].extensions.append(item.ext)
}

// Several apps can declare different types for one extension, and which of them a
// file ends up with is not ours to choose (nor stable: it shifts as apps come and
// go). Claim every one of them.
for item in wanted {
    for type in UTType.types(tag: item.ext, tagClass: .filenameExtension, conformingTo: nil) {
        let identifier = type.identifier
        // Regular files only: an extension can also be tagged on a bundle type.
        guard !identifier.hasPrefix("dyn."), !refused.contains(identifier), rows[identifier] == nil,
              type.conforms(to: .data), !type.conforms(to: .directory) else { continue }
        order.append(identifier)
        rows[identifier] = ("other", [item.ext], "")
    }
}

// Files with no extension have no type beyond these two. Claiming them only catches
// files whose type is exactly this; anything with a more specific type is unaffected.
for generic in ["public.data", "public.unix-executable"] {
    order.append(generic)
    rows[generic] = ("system", [], "")
}

var output = "# Generated by scripts/probe-types.swift from Config/languages.txt and Config/archives.txt.\n# Regenerate with ./build.sh types\n"
for identifier in order.sorted() {
    let row = rows[identifier]!
    output += "\(identifier)\t\(row.kind)\t\(row.extensions.joined(separator: ","))\t\(row.conformsTo)\n"
}
try output.write(toFile: args[2], atomically: true, encoding: .utf8)
let counts = Dictionary(grouping: rows.values, by: \.kind).mapValues(\.count)
print("\(wanted.count) extensions -> \(rows.count) types (\(counts["system"] ?? 0) system, \(counts["import"] ?? 0) import, \(counts["own"] ?? 0) own, \(counts["other"] ?? 0) other)")
