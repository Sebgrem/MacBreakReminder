import AppKit

enum WalkVersion {
  static let current = "1.11"
}

struct MacBreakConfig {
  private let values: [String: String]

  init(path: String) {
    guard let contents = try? String(contentsOfFile: path, encoding: .utf8) else {
      values = [:]
      return
    }
    var parsed: [String: String] = [:]
    for line in contents.components(separatedBy: .newlines) {
      let trimmed = line.trimmingCharacters(in: .whitespaces)
      guard !trimmed.isEmpty, !trimmed.hasPrefix("#"), let separator = trimmed.firstIndex(of: "=") else { continue }
      let key = String(trimmed[..<separator]).trimmingCharacters(in: .whitespaces)
      let rawValue = String(trimmed[trimmed.index(after: separator)...]).trimmingCharacters(in: .whitespaces)
      guard !key.isEmpty else { continue }
      parsed[key] = Self.decode(rawValue)
    }
    values = parsed
  }

  func text(_ key: String) -> String {
    values[key] ?? ""
  }

  func contains(_ key: String) -> Bool {
    values[key] != nil
  }

  var encodedTextValues: [String: String] {
    let suffixes = ["_TEXT", "_TITLE", "_DESCRIPTION", "_LABEL", "_ICON", "_PREFIX"]
    return values.filter { key, _ in
      key == "ALERT_ACTIVITY_CHOICES" || suffixes.contains { key.hasSuffix($0) }
    }.mapValues(Self.encodeText)
  }

  func integer(_ key: String) -> Int? {
    Int(text(key))
  }

  func color(_ key: String, fallback: NSColor) -> NSColor {
    let value = text(key).trimmingCharacters(in: .whitespacesAndNewlines)
    switch value.lowercased() {
    case "windowbackground": return .windowBackgroundColor
    case "label": return .labelColor
    case "systemblue": return .systemBlue
    case "systemred": return .systemRed
    case "systemgreen": return .systemGreen
    case "white": return .white
    case "black": return .black
    default: break
    }
    let hex = value.hasPrefix("#") ? String(value.dropFirst()) : value
    guard hex.count == 6 || hex.count == 8, let number = UInt64(hex, radix: 16) else { return fallback }
    let red = CGFloat((number >> (hex.count == 8 ? 24 : 16)) & 0xff) / 255
    let green = CGFloat((number >> (hex.count == 8 ? 16 : 8)) & 0xff) / 255
    let blue = CGFloat((number >> (hex.count == 8 ? 8 : 0)) & 0xff) / 255
    let alpha = hex.count == 8 ? CGFloat(number & 0xff) / 255 : 1
    return NSColor(red: red, green: green, blue: blue, alpha: alpha)
  }

  // timing.conf is read by both the Swift UI and zsh.
  static func encodeText(_ value: String) -> String {
    var encoded = "\""
    for character in value {
      switch character {
      case "\\", "\"", "$", "`": encoded.append("\\")
      default: break
      }
      switch character {
      case "\n", "\r", "\r\n": encoded += "\\n"
      case "\t": encoded += "\\t"
      default: encoded.append(character)
      }
    }
    return encoded + "\""
  }

  static func replaceValues(at path: String, with replacements: [String: String]) throws {
    let contents = try String(contentsOfFile: path, encoding: .utf8)
    var replaced = Set<String>()
    var lines = contents.components(separatedBy: .newlines).map { line -> String in
      let trimmed = line.trimmingCharacters(in: .whitespaces)
      guard !trimmed.hasPrefix("#"), let separator = trimmed.firstIndex(of: "=") else { return line }
      let key = String(trimmed[..<separator]).trimmingCharacters(in: .whitespaces)
      guard let value = replacements[key] else { return line }
      replaced.insert(key)
      let rawValue = String(trimmed[trimmed.index(after: separator)...])
      let comment = inlineComment(in: rawValue).map { " " + rawValue[$0...].trimmingCharacters(in: .whitespaces) } ?? ""
      return "\(key)=\(value)\(comment)"
    }
    for key in replacements.keys.sorted() where !replaced.contains(key) {
      lines.append("\(key)=\(replacements[key]!)")
    }
    try lines.joined(separator: "\n").write(toFile: path, atomically: true, encoding: .utf8)
  }

  private static func decode(_ rawValue: String) -> String {
    guard let first = rawValue.first else { return "" }
    guard first == "\"" || first == "'" else {
      let end = inlineComment(in: rawValue) ?? rawValue.endIndex
      return rawValue[..<end].trimmingCharacters(in: .whitespaces)
    }
    var result = ""
    var escaped = false
    for character in rawValue.dropFirst() {
      if escaped {
        switch character {
        case "n": result.append("\n")
        case "t": result.append("\t")
        default: result.append(character)
        }
        escaped = false
      } else if character == "\\" {
        escaped = true
      } else if character == first {
        break
      } else {
        result.append(character)
      }
    }
    return result
  }

  private static func inlineComment(in value: String) -> String.Index? {
    var quote: Character?
    var escaped = false
    for index in value.indices {
      let character = value[index]
      if escaped {
        escaped = false
      } else if character == "\\" {
        escaped = true
      } else if character == "\"" || character == "'" {
        quote = quote == nil ? character : (quote == character ? nil : quote)
      } else if character == "#", quote == nil {
        return index
      }
    }
    return nil
  }
}

extension String {
  func replacingTokens(_ replacements: [String: String]) -> String {
    replacements.reduce(self) { text, replacement in text.replacingOccurrences(of: "{\(replacement.key)}", with: replacement.value) }
  }
}
