import SwiftUI
import WebKit

struct Account: Codable, Identifiable {
    var id = UUID()
    var label: String
    var site: URL
}

@main struct Orbit: App {
    var body: some Scene { WindowGroup { Dashboard() } }
}

struct Dashboard: View {
    @AppStorage("profiles") private var data = Data()
    @State private var adding = false
    @State private var active: Account?
    @State private var removing: Account?
    @State private var error = ""
    var accounts: [Account] { (try? JSONDecoder().decode([Account].self, from: data)) ?? [] }
    func save(_ list: [Account]) {
        do { data = try JSONEncoder().encode(list) }
        catch { self.error = error.localizedDescription }
    }
    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(accounts) { a in
                        Button { active = a } label: {
                            HStack(spacing: 14) {
                                Text(String(a.label.prefix(1))).bold().foregroundStyle(.white)
                                    .frame(width: 44,height: 44)
                                    .background(a.site.host == "cue.im" ? Color.teal : Color.indigo, in: Circle())
                                VStack(alignment: .leading) {
                                    Text(a.label).font(.headline).foregroundStyle(.primary)
                                    Text(a.site.host ?? "").font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right").foregroundStyle(.secondary)
                            }.padding(.vertical, 6)
                        }.buttonStyle(.plain)
                        .swipeActions { Button("删除", role: .destructive) { removing = a } }
                    }
                    Button { adding = true } label: { Label("添加账号", systemImage: "plus.circle.fill") }
                } header: { Text("独立登录空间 · \(accounts.count)") }
                footer: { Text("每个空间单独登录。可为同一助手添加多个账号。左滑删除本机空间。") }
            }
            .navigationTitle("我的助手")
            .sheet(isPresented: $adding) {
                Editor { a in save(accounts + [a]); adding = false }
            }
            .fullScreenCover(item: $active) { a in Browser(accounts: accounts, current: a) }
            .alert("清除这个空间的本机登录数据？", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } })) {
                Button("取消", role: .cancel) {}
                Button("删除", role: .destructive) {
                    guard let id = removing?.id else { return }
                    WKWebsiteDataStore.remove(forIdentifier: id) { issue in
                        if let issue { error = issue.localizedDescription }
                        else { save(accounts.filter { $0.id != id }) }
                    }
                }
            } message: { Text(removing?.label ?? "") }
            .alert(error, isPresented: Binding(get: { !error.isEmpty }, set: { _ in error = "" })) { Button("好") {} }
        }
    }
}

struct Editor: View {
    let add: (Account) -> Void
    @Environment(\.dismiss) var dismiss
    @State private var service = "Muse"
    @State private var name = ""
    @State private var address = ""
    var site: URL? {
        let raw = service == "Muse" ? "https://muse.ai/" : service == "Cue" ? "https://cue.im/" : address
        guard let u = URL(string: raw), u.scheme == "https", u.host != nil, u.user == nil, u.password == nil else { return nil }
        return u
    }
    var body: some View {
        NavigationStack {
            Form {
                Picker("助手", selection: $service) {
                    ForEach(["Muse","Cue","其他"], id: \.self) { Text($0) }
                }.pickerStyle(.segmented)
                TextField("账号备注，如 Muse 工作", text: $name)
                if service == "其他" {
                    TextField("https://", text: $address).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                }
                Text(site?.absoluteString ?? "请输入有效的 HTTPS 网址").foregroundStyle(.secondary)
                Text("请只在可信官网登录。部分服务可能要求使用官方 App。").font(.footnote)
            }.navigationTitle("添加账号")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { if let site { add(Account(label: name, site: site)) } }
                        .disabled(site == nil || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}
@MainActor final class Session: NSObject, ObservableObject, WKNavigationDelegate, WKUIDelegate {
    let web: WKWebView
    @Published var host = ""
    @Published var failure = ""
    init(_ a: Account) {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = WKWebsiteDataStore(forIdentifier: a.id)
        web = WKWebView(frame: .zero, configuration: config)
        super.init()
        web.navigationDelegate = self
        web.uiDelegate = self
        web.allowsBackForwardNavigationGestures = true
        web.load(URLRequest(url: a.site))
    }
    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        host = webView.url?.host ?? ""
        failure = ""
    }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        if (error as NSError).code != NSURLErrorCancelled { failure = error.localizedDescription }
    }
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if navigationAction.targetFrame == nil { webView.load(navigationAction.request) }
        return nil
    }
}

struct Page: UIViewRepresentable {
    let web: WKWebView
    func makeUIView(context: Context) -> WKWebView { web }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

struct Browser: View {
    let accounts: [Account]
    @State var current: Account
    @Environment(\.dismiss) var dismiss
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button("完成") { dismiss() }
                Spacer()
                Menu {
                    ForEach(accounts) { a in Button(a.label) { current = a } }
                } label: { Label(current.label, systemImage: "arrow.left.arrow.right") }
            }.padding()
            TabView(selection: Binding(get: { current.id }, set: { id in
                if let a = accounts.first(where: { $0.id == id }) { current = a }
            })) {
                ForEach(accounts) { a in
                    BrowserTab(account: a).tag(a.id).toolbar(.hidden, for: .tabBar)
                }
            }
        }
    }
}

struct BrowserTab: View {
    let account: Account
    @StateObject var session: Session
    @MainActor init(account: Account) {
        self.account = account
        _session = StateObject(wrappedValue: Session(account))
    }
    var body: some View {
        VStack(spacing: 0) {
            Text(session.host).font(.caption).foregroundStyle(.secondary).padding(.bottom, 6)
            if !session.failure.isEmpty { Text(session.failure).foregroundStyle(.red).padding() }
            Page(web: session.web)
            HStack {
                Button("返回") { session.web.goBack() }
                Spacer()
                Button("官网") { session.web.load(URLRequest(url: account.site)) }
                Spacer()
                Button("刷新") {
                    if session.web.reload() == nil { session.web.load(URLRequest(url: account.site)) }
                }
            }.padding()
        }
    }
}
