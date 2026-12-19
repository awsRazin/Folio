import Foundation

public struct FolioNote: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var title: String
    public var body: String
    public var rtf: Data?
    public var drawingPages: [InkPage]?
    public var folderID: UUID?
    public var isPinned: Bool
    public var isFavorite: Bool
    public var createdAt: Date
    public var modifiedAt: Date
    public var trashedAt: Date?

    public init(
        id: UUID = UUID(), title: String = "", body: String = "", rtf: Data? = nil,
        folderID: UUID? = nil, isPinned: Bool = false, isFavorite: Bool = false,
        createdAt: Date = Date(), modifiedAt: Date? = nil, trashedAt: Date? = nil
    ) {
        self.id = id
        self.title = title
        self.body = body
        self.rtf = rtf
        self.folderID = folderID
        self.isPinned = isPinned
        self.isFavorite = isFavorite
        self.createdAt = createdAt
        self.modifiedAt = modifiedAt ?? createdAt
        self.trashedAt = trashedAt
    }
}

public struct FolioFolder: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var name: String

    public init(id: UUID = UUID(), name: String = "") {
        self.id = id
        self.name = name
    }
}

public struct FolioLibrary: Codable, Equatable, Sendable {
    public var notes: [FolioNote]
    public var folders: [FolioFolder]

    public init(notes: [FolioNote] = [], folders: [FolioFolder] = []) {
        self.notes = notes
        self.folders = folders
    }
}
