import WebKit
import SwiftUI

@MainActor final class ChatSession: NSObject, ObservableObject, WKNavigationDelegate, WKUIDelegate {
    let account: Account
    let web: WKWebView
    @Published var serviceVisible = false
    @Published var ready = false
    @Published var checking = true
    @Published var sending = false
    @Published var host = ""
    @Published var lines: [Line] = []
    @Published var conversations: [Conversation] = []
    @Published var selected = ""
    @Published var status = ""
    @Published var failure = ""
    @Published var draft = "" {
        didSet {
            guard !restoring else { return }
            notes.drafts[key] = draft.isEmpty ? nil : draft
            writer?.cancel()
            writer = Task { [weak self] in
                do { try await Task.sleep(for:.milliseconds(350)) } catch { return }
                self?.save()
            }
        }
    }
    var connected: Bool { notes.connected }
    var title: String { conversations.first(where: { $0.url == selected })?.title ?? account.service }
    private var notes: Notebook
    private var key: String
    private var restoring = false
    private var writer: Task<Void,Never>?
    private var route = ""
    private var canStart = false
    private var syncing = false
    private var stopped = false
    private var generation = 0
    private static let script = Bundle.main.url(forResource:"ChatBridge",withExtension:"js")
        .flatMap { try? String(contentsOf:$0,encoding:.utf8) }

    init(_ account: Account) {
        self.account = account
        let book = Notebook.read(account.id)
        notes = book
        key = book.last ?? ""
        let config = WKWebViewConfiguration()
        config.websiteDataStore = WKWebsiteDataStore(forIdentifier:account.id)
        web = WKWebView(frame:.zero,configuration:config)
        super.init()
        conversations = book.recent
        selected = key
        restore()
        web.navigationDelegate = self
        web.uiDelegate = self
        web.scrollView.keyboardDismissMode = .interactive
        web.allowsBackForwardNavigationGestures = true
        let page = book.last.flatMap { URL(string:$0) }.flatMap { account.accepts($0) ? $0 : nil }
        web.load(URLRequest(url:page ?? account.site))
    }
    func save() {
        if stopped { return }
        do { try notes.save(account.id) }
        catch { status = "草稿未保存，请检查设备空间。" }
    }
    func invalidate() {
        stopped = true
        writer?.cancel()
        web.stopLoading()
        web.navigationDelegate = nil
        web.uiDelegate = nil
    }
    private func restore() {
        restoring = true
        draft = notes.drafts[key] ?? ""
        restoring = false
    }
    private func switchKey(_ next: String) {
        if key != next {
            save()
            key = next
            restore()
        }
        if selected != next { selected = next }
    }
    private func reset() {
        generation += 1
        ready = false
        checking = true
        failure = ""
        lines = []
        route = ""
        status = ""
    }
    func presentService() {
        serviceVisible = true
        web.isUserInteractionEnabled = true
    }
    func closeService(connect: Bool) {
        web.endEditing(true)
        web.isUserInteractionEnabled = false
        serviceVisible = false
        if connect {
            notes.connected = true
            checking = true
            save()
        }
        if !notes.connected { checking = false }
        if connect { status = "" }
        Task { await sync() }
    }
    func reopen() {
        reset()
        web.load(URLRequest(url:account.site))
        presentService()
    }
    func open(_ item: Conversation) {
        guard !sending, let url = URL(string:item.url),account.accepts(url) else { return }
        reset()
        switchKey(item.url)
        web.load(URLRequest(url:url))
    }
    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) { reset() }
    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        host = webView.url?.host ?? ""
    }
    func webView(_ webView: WKWebView,didFinish navigation: WKNavigation!) {
        host = webView.url?.host ?? ""
        if !connected { checking = false }
        Task { await sync() }
    }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { failed(error) }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { failed(error) }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        reset()
        webView.reload()
    }
    private func failed(_ error: Error) {
        if (error as NSError).code == NSURLErrorCancelled { return }
        checking = false
        ready = false
        failure = "连接中断，请检查网络后重试。"
    }
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if navigationAction.targetFrame == nil, navigationAction.request.url?.scheme == "https" {
            presentService()
            webView.load(navigationAction.request)
        }
        return nil
    }
    private func request(_ action: String, message: String = "") async -> Snapshot? {
        guard !stopped, let url = web.url, account.accepts(url), let host = url.host,
              let script = Self.script else { return nil }
        let port = url.port.map { $0 == 443 ? "" : ":\($0)" } ?? ""
        let origin = "https://" + host.lowercased() + port
        let input = ["action":action,"message":message,"route":route,"origin":origin]
        do {
            let value = try await web.callAsyncJavaScript(script,arguments:["request":input],in:nil,contentWorld:.defaultClient)
            guard let value, JSONSerialization.isValidJSONObject(value) else { return nil }
            return try JSONDecoder().decode(Snapshot.self,from:JSONSerialization.data(withJSONObject:value))
        } catch { return nil }
    }
    func sync() async {
        guard !syncing, !sending, !stopped, !web.isLoading, notes.connected, failure.isEmpty else { return }
        syncing = true
        defer { syncing = false }
        let token = generation
        let result = await request("sync")
        guard token == generation, !stopped, !sending else { return }
        if checking { checking = false }
        guard let result, result.state == "ready", let next = result.route else {
            ready = false
            return
        }
        if !route.isEmpty && route != next { status = "" }
        route = next
        let link = result.link ?? ""
        let remote = (result.links ?? []).filter { item in
            guard let u = URL(string:item.url) else { return false }
            return account.accepts(u)
        }
        let messages = result.messages ?? []
        if messages != lines { lines = messages }
        switchKey(link)
        let before = notes.recent
        let previous = notes.last
        if !link.isEmpty {
            let label = remote.first { $0.url == link }?.title ??
                messages.first { $0.role == "user" }.map { String($0.text.prefix(26)) } ??
                before.first { $0.url == link }?.title ?? "对话"
            notes.recent.removeAll { $0.url == link }
            notes.recent.insert(Conversation(url:link,title:label),at:0)
            notes.recent = Array(notes.recent.prefix(40))
        }
        notes.last = link.isEmpty ? nil : link
        if before != notes.recent || previous != notes.last { save() }
        let merged = notes.recent + remote.filter { item in !notes.recent.contains { $0.url == item.url } }
        if merged != conversations { conversations = merged }
        canStart = result.canStart == true
        if !ready { ready = true }
    }
    func newChat() async {
        guard !sending else { return }
        guard ready && canStart else {
            presentService()
            status = "请在这里新建对话，然后点「进入对话」。"
            return
        }
        sending = true
        let result = await request("new")
        sending = false
        if result?.state != "starting" {
            presentService()
            status = "请在这里新建对话。"
        } else {
            ready = false
            checking = true
            try? await Task.sleep(for:.milliseconds(500))
            await sync()
        }
    }
    func send() async {
        let value = draft.trimmingCharacters(in:.whitespacesAndNewlines)
        guard ready, !sending, !value.isEmpty, !serviceVisible else { return }
        sending = true
        generation += 1
        status = ""
        let oldCount = lines.filter { $0.role == "user" && $0.text == value }.count
        let original = key
        let result = await request("send", message:value)
        sending = false
        guard !stopped else { return }
        if result?.state == "submitted" {
            if original == key { draft = "" }
            save()
            status = "正在确认发送结果…"
            let marker = generation
            for _ in 0..<6 {
                try? await Task.sleep(for:.milliseconds(700))
                if marker != generation || stopped || sending { return }
                await sync()
                if lines.filter({ $0.role == "user" && $0.text == value }).count > oldCount {
                    status = ""
                    return
                }
            }
            if marker == generation { status = "未能确认发送结果，请在原对话中核对后再发送。" }
        } else {
            presentService()
            status = result?.state == "draft" ? "这里已有草稿，请先处理，星屿已保留你的输入。" : "未确认发送，请核对原对话。星屿已保留草稿。"
        }
    }
}
