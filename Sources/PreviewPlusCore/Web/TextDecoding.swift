import Foundation

/// Turns file bytes into a Swift string. Handles BOMs and falls back to Windows-1252 for files
/// that are not valid UTF-8, so a viewer never refuses a file over its encoding.
public enum TextDecoding {
    public static func decode(_ data: Data) -> String {
        if data.starts(with: [0xEF, 0xBB, 0xBF]) {
            return String(decoding: data.dropFirst(3), as: UTF8.self)
        }
        if data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF]) {
            if let text = String(data: data, encoding: .utf16) { return text }
        }
        if let text = String(data: data, encoding: .utf8) { return text }
        if let text = String(data: data, encoding: .windowsCP1252) { return text }
        return String(decoding: data, as: UTF8.self)
    }

    /// The file as UTF-8 bytes. Valid UTF-8 without a BOM, the common case, passes through
    /// without a copy.
    public static func utf8Data(_ data: Data) -> Data {
        if !data.starts(with: [0xEF, 0xBB, 0xBF]), !data.starts(with: [0xFF, 0xFE]),
           !data.starts(with: [0xFE, 0xFF]), isValidUTF8(data) {
            return data
        }
        return Data(decode(data).utf8)
    }

    static func isValidUTF8(_ data: Data) -> Bool {
        data.withUnsafeBytes { buffer in
            var iterator = buffer.makeIterator()
            var decoder = UTF8()
            while true {
                switch decoder.decode(&iterator) {
                case .scalarValue: continue
                case .emptyInput: return true
                case .error: return false
                }
            }
        }
    }
}
