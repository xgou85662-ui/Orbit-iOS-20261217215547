import SwiftUI
import WebKit

struct Account: Codable, Identifiable {
    var id = UUID()
    var label: String
    var site: URL
    var service: String {
        switch site.host?.lowercased() {
        case "muse.ai", "www.muse.ai": return "Muse"
        case "cue.im", "www.cue.im": return "Cue"
        default: return site.host ?? "助手"
        }
    }
    var color: Color { service == "Cue" ? .teal : .indigo }
    func accepts(_ url: URL) -> Bool {
        guard url.scheme == "https", url.user == nil, url.password == nil,
              let h = url.host?.lowercased(), let base = site.host?.lowercased(),
              (url.port ?? 443) == (site.port ?? 443) else { return false }
        return h == base || (["muse.ai","cue.im"].contains(base) && h.hasSuffix("." + base))
    }
}

struct Conversation: Codable, Identifiable, Equatable {
    let url: String
    let title: String
    var id: String { url }
}

struct Line: Codable, Equatable {
    let role: String
    let text: String
}

struct Snapshot: Decodable {
    var state: String
    var route: String?
    var link: String?
    var messages: [Line]?
    var links: [Conversation]?
    var canStart: Bool?
}

struct Notebook: Codable {
    var recent: [Conversation] = []
    var drafts: [String:String] = [:]
    var last: String?
    var connected = false
    static func file(_ id: UUID) -> URL {
        URL.applicationSupportDirectory.appending(path: "orbit-\(id.uuidString).json")
    }
    static func read(_ id: UUID) -> Self {
        guard let contents = try? Data(contentsOf: file(id)),
              let value = try? JSONDecoder().decode(Self.self, from: contents) else { return Self() }
        return value
    }
    func save(_ id: UUID) throws {
        try FileManager.default.createDirectory(at: URL.applicationSupportDirectory, withIntermediateDirectories: true)
        try JSONEncoder().encode(self).write(to: Self.file(id), options: [.atomic,.completeFileProtection])
    }
}

@MainActor final class Library: ObservableObject {
    @Published var accounts: [Account] = []
    @Published var current: ChatSession?
    @Published var drawer = false
    @Published var creating = false
    @Published var deleting: Account?
    @Published var notice = ""
    private var sessions = [UUID:ChatSession]()
    private let defaults = UserDefaults.standard

    init() {
        if let data = defaults.data(forKey: "profiles") {
            do { accounts = try JSONDecoder().decode([Account].self, from: data) }
            catch { notice = "无法读取旧账号，请先保留原应用数据。" }
        }
        let id = defaults.string(forKey: "selectedAccount")
        if let a = accounts.first(where: { $0.id.uuidString == id }) ?? accounts.first { select(a) }
    }
    func select(_ account: Account, setup: Bool = false) {
        current?.save()
        let session = sessions[account.id] ?? ChatSession(account)
        sessions[account.id] = session
        current = session
        defaults.set(account.id.uuidString, forKey:"selectedAccount")
        drawer = false
        if setup { session.presentService() }
    }
    func add(_ service: String, label: String = "", custom: URL? = nil) {
        let site = custom ?? URL(string: service == "Cue" ? "https://cue.im/" : "https://muse.ai/")!
        var title = label.isEmpty ? service : label
        var index = 1
        while accounts.contains(where: { $0.label == title }) {
            index += 1
            title = "\(label.isEmpty ? service : label) \(index)"
        }
        let account = Account(label: title, site: site)
        accounts.append(account)
        store()
        creating = false
        select(account, setup: true)
    }
    func store() {
        do { defaults.set(try JSONEncoder().encode(accounts),forKey:"profiles") }
        catch { notice = error.localizedDescription }
    }
    func remove(_ account: Account) {
        let id = account.id
        if current?.account.id == id {
            current = nil
            if let next = accounts.first(where: { $0.id != id }) { select(next) }
        }
        let previous = sessions.removeValue(forKey:id)
        previous?.invalidate()
        drawer = false
        accounts.removeAll { $0.id == id }
        store()
        let file = Notebook.file(id)
        if FileManager.default.fileExists(atPath:file.path) {
            do { try FileManager.default.removeItem(at:file) }
            catch { notice = "未能清除本机草稿，请检查设备存储。" }
        }
        Task {
            try? await Task.sleep(for:.milliseconds(650))
            WKWebsiteDataStore.remove(forIdentifier:id) { [weak self] error in
                guard error != nil else { return }
                Task { @MainActor [weak self] in
                    self?.notice = "尚未清除该账号的登录数据。请重新打开应用后再删除。"
                    self?.accounts.append(account)
                    self?.store()
                    if self?.current == nil { self?.select(account) }
                }
            }
        }
    }
}

@main struct Orbit: App {
    @StateObject private var library = Library()
    var body: some Scene {
        WindowGroup { Home().environmentObject(library).tint(.indigo) }
    }
}
