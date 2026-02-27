// SQCSwiftyJSON - Swift JSON Handling Library
// Architecture: @dynamicMemberLookup + Codable bridge pattern
// Key difference from SwiftyJSON: Uses @dynamicMemberLookup for dot-syntax
// access (json.user.name) instead of SwiftyJSON's subscript-based access
// (json["user"]["name"]). Also provides Codable bridging that SwiftyJSON lacks.

import Foundation

// MARK: - JSON Type Enum

/// JSON 值类型（使用关联值枚举而非 SwiftyJSON 的 type 属性 + rawValue 分离）
public enum SQCJSONType: String, Sendable {
    case string
    case number
    case bool
    case array
    case dictionary
    case null
    case unknown
}

// MARK: - Core JSON Wrapper

/// 核心 JSON 包装类型 - 使用 @dynamicMemberLookup 实现点语法访问
/// 区别于 SwiftyJSON 的下标访问模式，SQCSwiftyJSON 支持 json.user.name 这样的语法
@dynamicMemberLookup
public struct SQCJSON: Sendable {
    
    /// 内部存储 - 使用枚举而非 SwiftyJSON 的 Any + fileprivate type
    private enum Storage: Sendable {
        case dictionary([String: SQCJSON])
        case array([SQCJSON])
        case string(String)
        case number(NSNumber)
        case bool(Bool)
        case null
        
        var rawValue: Any {
            switch self {
            case .dictionary(let dict):
                return dict.mapValues { $0.rawValue }
            case .array(let arr):
                return arr.map { $0.rawValue }
            case .string(let str):
                return str
            case .number(let num):
                return num
            case .bool(let val):
                return val
            case .null:
                return NSNull()
            }
        }
    }
    
    private var storage: Storage
    
    /// 错误信息（访问路径中出现的错误）
    public private(set) var error: SQCJSONError?
    
    // MARK: - Initialization
    
    /// 从 Data 初始化
    public init(data: Data, options: JSONSerialization.ReadingOptions = []) throws {
        let jsonObject = try JSONSerialization.jsonObject(with: data, options: options)
        self.init(jsonObject: jsonObject)
    }
    
    /// 从 JSON 字符串初始化
    public init(parseJSON string: String) {
        guard let data = string.data(using: .utf8),
              let jsonObject = try? JSONSerialization.jsonObject(with: data) else {
            self.storage = .null
            self.error = .invalidJSON
            return
        }
        self.storage = Self._parseStorage(from: jsonObject)
        self.error = nil
    }
    
    /// 内部解析帮助方法
    private static func _parseStorage(from jsonObject: Any) -> Storage {
        switch jsonObject {
        case let dict as [String: Any]:
            var converted: [String: SQCJSON] = [:]
            for (key, value) in dict {
                converted[key] = SQCJSON(jsonObject: value)
            }
            return .dictionary(converted)
        case let arr as [Any]:
            return .array(arr.map { SQCJSON(jsonObject: $0) })
        case let str as String:
            return .string(str)
        case let num as NSNumber:
            if CFBooleanGetTypeID() == CFGetTypeID(num) {
                return .bool(num.boolValue)
            }
            return .number(num)
        case is NSNull:
            return .null
        default:
            return .null
        }
    }
    
    /// 从 Any 初始化 (内部递归解析)
    public init(jsonObject: Any) {
        self.error = nil
        
        switch jsonObject {
        case let dict as [String: Any]:
            var converted: [String: SQCJSON] = [:]
            for (key, value) in dict {
                converted[key] = SQCJSON(jsonObject: value)
            }
            self.storage = .dictionary(converted)
            
        case let arr as [Any]:
            self.storage = .array(arr.map { SQCJSON(jsonObject: $0) })
            
        case let str as String:
            self.storage = .string(str)
            
        case let bool as Bool:
            self.storage = .bool(bool)
            
        case let num as NSNumber:
            self.storage = .number(num)
            
        case is NSNull:
            self.storage = .null
            
        default:
            self.storage = .null
        }
    }
    
    /// 创建空 JSON
    public static let null = SQCJSON(storage: .null, error: nil)
    
    private init(storage: Storage, error: SQCJSONError?) {
        self.storage = storage
        self.error = error
    }
    
    private init(error: SQCJSONError) {
        self.storage = .null
        self.error = error
    }
    
    // MARK: - Type Checking
    
    public var type: SQCJSONType {
        switch storage {
        case .dictionary: return .dictionary
        case .array: return .array
        case .string: return .string
        case .number: return .number
        case .bool: return .bool
        case .null: return .null
        }
    }
    
    public var isNull: Bool { type == .null }
    public var exists: Bool { error == nil && type != .null }
    
    // MARK: - @dynamicMemberLookup (核心区别: 支持 json.key 点语法)
    
    public subscript(dynamicMember key: String) -> SQCJSON {
        return self[key]
    }
    
    // MARK: - Subscript Access (同时支持传统下标)
    
    public subscript(key: String) -> SQCJSON {
        switch storage {
        case .dictionary(let dict):
            if let value = dict[key] {
                return value
            }
            return SQCJSON(error: .keyNotFound(key))
        default:
            return SQCJSON(error: .wrongType(expected: "Dictionary", actual: "\(type)"))
        }
    }
    
    public subscript(index: Int) -> SQCJSON {
        switch storage {
        case .array(let arr):
            guard index >= 0 && index < arr.count else {
                return SQCJSON(error: .indexOutOfBounds(index))
            }
            return arr[index]
        default:
            return SQCJSON(error: .wrongType(expected: "Array", actual: "\(type)"))
        }
    }
    
    /// 路径访问 (区别于 SwiftyJSON 的 variadic subscript)
    public func path(_ keys: Any...) -> SQCJSON {
        var current = self
        for key in keys {
            if let strKey = key as? String {
                current = current[strKey]
            } else if let intKey = key as? Int {
                current = current[intKey]
            }
            if current.error != nil { break }
        }
        return current
    }
    
    // MARK: - Value Accessors (Optional - 返回 nil 如果类型不匹配)
    
    /// 字符串值 (可选)
    public var string: String? {
        switch storage {
        case .string(let val): return val
        default: return nil
        }
    }
    
    /// 整数值 (可选)
    public var int: Int? {
        switch storage {
        case .number(let num): return num.intValue
        case .string(let str): return Int(str)
        case .bool(let val): return val ? 1 : 0
        default: return nil
        }
    }
    
    /// 浮点值 (可选)
    public var double: Double? {
        switch storage {
        case .number(let num): return num.doubleValue
        case .string(let str): return Double(str)
        default: return nil
        }
    }
    
    public var float: Float? {
        switch storage {
        case .number(let num): return num.floatValue
        case .string(let str): return Float(str)
        default: return nil
        }
    }
    
    /// 布尔值 (可选)
    public var bool: Bool? {
        switch storage {
        case .bool(let val): return val
        case .number(let num): return num.boolValue
        case .string(let str):
            switch str.lowercased() {
            case "true", "yes", "1": return true
            case "false", "no", "0": return false
            default: return nil
            }
        default: return nil
        }
    }
    
    /// 数组值 (可选)
    public var array: [SQCJSON]? {
        switch storage {
        case .array(let arr): return arr
        default: return nil
        }
    }
    
    /// 字典值 (可选)
    public var dictionary: [String: SQCJSON]? {
        switch storage {
        case .dictionary(let dict): return dict
        default: return nil
        }
    }
    
    /// URL 值 (可选)
    public var url: URL? {
        guard let str = string else { return nil }
        return URL(string: str)
    }
    
    // MARK: - Non-Optional Value Accessors (带默认值, 区别于 SwiftyJSON 的 xxxValue 模式)
    
    public var stringValue: String { string ?? "" }
    public var intValue: Int { int ?? 0 }
    public var doubleValue: Double { double ?? 0 }
    public var floatValue: Float { float ?? 0 }
    public var boolValue: Bool { bool ?? false }
    public var arrayValue: [SQCJSON] { array ?? [] }
    public var dictionaryValue: [String: SQCJSON] { dictionary ?? [:] }
    
    // MARK: - Raw Value (获取原始值)
    
    public var rawValue: Any { storage.rawValue }
    
    /// 转为 Data
    public func rawData(options: JSONSerialization.WritingOptions = []) throws -> Data {
        return try JSONSerialization.data(withJSONObject: rawValue, options: options)
    }
    
    /// 转为格式化 JSON 字符串
    public func rawString(options: JSONSerialization.WritingOptions = .prettyPrinted) -> String? {
        guard let data = try? rawData(options: options) else { return nil }
        return String(data: data, encoding: .utf8)
    }
    
    // MARK: - Codable Bridge (区别: SwiftyJSON 不支持 Codable 桥接)
    
    /// 将 JSON 解码为 Decodable 类型
    public func decode<T: Decodable>(as type: T.Type, decoder: JSONDecoder = JSONDecoder()) throws -> T {
        let data = try rawData()
        return try decoder.decode(T.self, from: data)
    }
    
    /// 从 Encodable 创建 SQCJSON
    public static func encode<T: Encodable>(_ value: T, encoder: JSONEncoder = JSONEncoder()) throws -> SQCJSON {
        let data = try encoder.encode(value)
        return try SQCJSON(data: data)
    }
    
    // MARK: - Merge（合并两个 JSON）
    
    /// 合并另一个 JSON (区别于 SwiftyJSON 的 merged(with:), 这里使用深度合并策略)
    public func deepMerged(with other: SQCJSON) -> SQCJSON {
        switch (storage, other.storage) {
        case (.dictionary(let lhs), .dictionary(let rhs)):
            var merged = lhs
            for (key, value) in rhs {
                if let existing = merged[key] {
                    merged[key] = existing.deepMerged(with: value)
                } else {
                    merged[key] = value
                }
            }
            return SQCJSON(storage: .dictionary(merged), error: nil)
            
        case (.array(let lhs), .array(let rhs)):
            return SQCJSON(storage: .array(lhs + rhs), error: nil)
            
        default:
            return other
        }
    }
    
    // MARK: - Collection Support
    
    public var count: Int {
        switch storage {
        case .array(let arr): return arr.count
        case .dictionary(let dict): return dict.count
        default: return 0
        }
    }
    
    public var isEmpty: Bool {
        switch storage {
        case .array(let arr): return arr.isEmpty
        case .dictionary(let dict): return dict.isEmpty
        case .null: return true
        case .string(let str): return str.isEmpty
        default: return false
        }
    }
}

// MARK: - SQCJSON + Sequence (遍历支持)

extension SQCJSON: Sequence {
    public struct Iterator: IteratorProtocol {
        public typealias Element = (key: String, value: SQCJSON)
        
        private var dictionaryIterator: Dictionary<String, SQCJSON>.Iterator?
        private var arrayIterator: IndexingIterator<[SQCJSON]>?
        private var currentIndex: Int = 0
        
        init(json: SQCJSON) {
            switch json.storage {
            case .dictionary(let dict):
                self.dictionaryIterator = dict.makeIterator()
            case .array(let arr):
                self.arrayIterator = arr.makeIterator()
            default:
                break
            }
        }
        
        public mutating func next() -> (key: String, value: SQCJSON)? {
            if var dictIter = dictionaryIterator {
                guard let (key, value) = dictIter.next() else { return nil }
                dictionaryIterator = dictIter
                return (key, value)
            }
            if var arrIter = arrayIterator {
                guard let value = arrIter.next() else { return nil }
                let index = currentIndex
                currentIndex += 1
                arrayIterator = arrIter
                return ("\(index)", value)
            }
            return nil
        }
    }
    
    public func makeIterator() -> Iterator {
        Iterator(json: self)
    }
}

// MARK: - SQCJSON + CustomStringConvertible

extension SQCJSON: CustomStringConvertible {
    public var description: String {
        rawString() ?? "null"
    }
}

// MARK: - SQCJSON + Equatable

extension SQCJSON: Equatable {
    public static func == (lhs: SQCJSON, rhs: SQCJSON) -> Bool {
        switch (lhs.storage, rhs.storage) {
        case (.null, .null): return true
        case (.bool(let a), .bool(let b)): return a == b
        case (.number(let a), .number(let b)): return a == b
        case (.string(let a), .string(let b)): return a == b
        case (.array(let a), .array(let b)): return a == b
        case (.dictionary(let a), .dictionary(let b)): return a == b
        default: return false
        }
    }
}

// MARK: - JSON Error (分层错误设计)

public enum SQCJSONError: Error, Sendable, LocalizedError {
    case invalidJSON
    case keyNotFound(String)
    case indexOutOfBounds(Int)
    case wrongType(expected: String, actual: String)
    case encodingFailed
    
    public var errorDescription: String? {
        switch self {
        case .invalidJSON: return "无效的 JSON 数据"
        case .keyNotFound(let key): return "JSON 键 '\(key)' 不存在"
        case .indexOutOfBounds(let idx): return "JSON 数组索引 \(idx) 越界"
        case .wrongType(let expected, let actual): return "JSON 类型不匹配: 期望 \(expected), 实际 \(actual)"
        case .encodingFailed: return "JSON 编码失败"
        }
    }
}

// MARK: - Literal Expression Support (区别: 支持直接用字面量构造)

extension SQCJSON: ExpressibleByStringLiteral {
    public init(stringLiteral value: String) {
        self.storage = .string(value)
        self.error = nil
    }
}

extension SQCJSON: ExpressibleByIntegerLiteral {
    public init(integerLiteral value: Int) {
        self.storage = .number(NSNumber(value: value))
        self.error = nil
    }
}

extension SQCJSON: ExpressibleByFloatLiteral {
    public init(floatLiteral value: Double) {
        self.storage = .number(NSNumber(value: value))
        self.error = nil
    }
}

extension SQCJSON: ExpressibleByBooleanLiteral {
    public init(booleanLiteral value: Bool) {
        self.storage = .bool(value)
        self.error = nil
    }
}

extension SQCJSON: ExpressibleByArrayLiteral {
    public init(arrayLiteral elements: SQCJSON...) {
        self.storage = .array(elements)
        self.error = nil
    }
}

extension SQCJSON: ExpressibleByDictionaryLiteral {
    public init(dictionaryLiteral elements: (String, SQCJSON)...) {
        var dict: [String: SQCJSON] = [:]
        for (key, value) in elements {
            dict[key] = value
        }
        self.storage = .dictionary(dict)
        self.error = nil
    }
}

extension SQCJSON: ExpressibleByNilLiteral {
    public init(nilLiteral: ()) {
        self.storage = .null
        self.error = nil
    }
}
