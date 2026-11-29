import AppKit

enum FileIconError: Error {
    case invalidArguments
    case cannotSetIcon
}

guard CommandLine.arguments.count == 3 else { throw FileIconError.invalidArguments }
guard let image = NSImage(contentsOfFile: CommandLine.arguments[1]),
      NSWorkspace.shared.setIcon(image, forFile: CommandLine.arguments[2], options: []) else {
    throw FileIconError.cannotSetIcon
}
