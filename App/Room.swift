import SwiftUI
import WebKit

struct WebSurface: UIViewRepresentable {
    let web: WKWebView
    func makeUIView(context: Context) -> WKWebView { web }
    func updateUIView(_ uiView: WKWebView,context: Context) {}
}

struct Room: View {
    @ObservedObject var session: ChatSession
    @EnvironmentObject var library: Library
    @Environment(\.scenePhase) var phase
    @FocusState private var composing: Bool
    var body: some View {
        ZStack {
            VStack(spacing:0) {
                if session.serviceVisible { connectionHeader }
                WebSurface(web:session.web)
                    .allowsHitTesting(session.serviceVisible)
                    .accessibilityHidden(!session.serviceVisible)
            }.accessibilityHidden(!session.serviceVisible)
            if !session.serviceVisible {
                VStack(spacing:0) {
                    chatHeader
                    if !session.ready {
                        disconnected
                    } else {
                        if session.lines.isEmpty {
                            VStack(spacing:16) {
                                Spacer()
                                Orb()
                                Text("和 \(session.account.label) 聊聊").font(.title2.bold())
                                Text("只显示当前页面中能识别的文字消息。").font(.footnote).foregroundStyle(.secondary)
                                Button("查看原对话") { session.presentService() }.font(.subheadline)
                                Spacer()
                            }.frame(maxWidth:.infinity)
                        } else {
                            Transcript(session:session)
                        }
                        if !session.status.isEmpty {
                            Button { session.presentService() } label: {
                                Text(session.status).font(.footnote).multilineTextAlignment(.leading).padding(.horizontal,12)
                            }
                        }
                        composer
                    }
                }
                .frame(maxWidth:.infinity,maxHeight:.infinity)
                .background(Color(uiColor:.systemBackground).ignoresSafeArea())
                .simultaneousGesture(DragGesture(minimumDistance:24).onEnded { v in
                    if v.startLocation.x < 34 && v.translation.width > 60 && abs(v.translation.height) < 64 {
                        composing = false
                        library.drawer = true
                    }
                })
            }
        }
        .onChange(of:session.serviceVisible) { _,show in if show { composing = false } }
        .onChange(of:library.drawer) { _,show in if show { composing = false } }
        .onChange(of:phase) { _,new in if new != .active { session.save() } }
        .onDisappear { session.save() }
        .task(id:phase) {
            guard phase == .active else { return }
            while !Task.isCancelled {
                if !session.serviceVisible { await session.sync() }
                do { try await Task.sleep(for:.milliseconds(1350)) } catch { return }
            }
        }
    }
    var chatHeader: some View {
        HStack {
            Button { library.drawer = true } label: {
                Image(systemName:"sidebar.left").font(.title3).frame(width:44,height:44)
            }.accessibilityLabel("账号与会话")
            Spacer()
            Button { library.drawer = true } label: {
                VStack(spacing:2) {
                    Text(session.account.label).font(.headline).lineLimit(1)
                    Text(session.title).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }.buttonStyle(.plain)
            Spacer()
            Menu {
                Button("新对话",systemImage:"square.and.pencil") { Task { await session.newChat() } }
                Button("查看原对话",systemImage:"bubble.left.and.bubble.right") { session.presentService() }
                Button("重新连接",systemImage:"person.crop.circle") { session.reopen() }
            } label: {
                Image(systemName:"ellipsis.circle").font(.title3).frame(width:44,height:44)
            }.disabled(session.sending).accessibilityLabel("更多操作")
        }.padding(.horizontal,10).padding(.vertical,6)
    }
    var disconnected: some View {
        VStack(spacing:18) {
            Spacer()
            Orb()
            if session.checking {
                ProgressView("正在连接 \(session.account.service)…")
            } else {
                Text(session.failure.isEmpty ? "连接 \(session.account.service) 对话" : "暂时无法连接").font(.title2.bold())
                Text(!session.failure.isEmpty ? session.failure : session.connected ? "未识别到聊天输入框。请打开原对话，确认已登录并选中一个会话。" : "登录账号，选择要聊天的会话，再点「进入对话」。")
                    .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            Button(session.failure.isEmpty ? "打开 \(session.account.service)" : "重新连接") {
                if session.failure.isEmpty { session.presentService() } else { session.reopen() }
            }.buttonStyle(.borderedProminent).controlSize(.large).buttonBorderShape(.capsule)
            Spacer()
        }.frame(maxWidth:.infinity).padding(30)
    }
    var composer: some View {
        HStack(alignment:.bottom,spacing:10) {
            Button { composing = false; session.presentService() } label: {
                Image(systemName:"paperclip").font(.title3).frame(width:42,height:42).background(Color(uiColor:.secondarySystemBackground),in:Circle())
            }.accessibilityLabel("在原对话中添加附件")
            HStack(alignment:.bottom,spacing:6) {
                TextField("发消息给 \(session.account.label)",text:$session.draft,axis:.vertical)
                    .lineLimit(1...7).focused($composing).padding(.vertical,9).padding(.leading,12).disabled(session.sending)
                Button {
                    Task { await session.send() }
                } label: {
                    if session.sending { ProgressView().frame(width:36,height:36) }
                    else {
                        Image(systemName:"arrow.up.circle.fill").font(.system(size:34,weight:.semibold))
                            .frame(width:36,height:36)
                    }
                }
                .tint(session.account.color).accessibilityLabel("发送")
                .disabled(session.sending || session.draft.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
            }
            .padding(4).background(Color(uiColor:.secondarySystemBackground),in:.rect(cornerRadius:24))
        }.padding(.horizontal,14).padding(.vertical,10)
    }
    var connectionHeader: some View {
        VStack(spacing:8) {
            HStack {
                Button("关闭") { session.closeService(connect:false) }
                Spacer()
                VStack(spacing:2) {
                    Text(session.account.label).font(.headline).lineLimit(1)
                    Text(session.host).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                Button("进入对话") { session.closeService(connect:true) }.fontWeight(.semibold)
            }
            if !session.status.isEmpty { Text(session.status).font(.footnote).foregroundStyle(.secondary) }
            if !session.connected {
                Text("登录并选好会话后，点「进入对话」。星屿会在本机读取当前会话的文字和标题，并通过原输入框发送消息。").font(.caption).foregroundStyle(.secondary)
            }
            if !session.failure.isEmpty { Button("重试") { session.reopen() } }
        }.padding(12).background(.regularMaterial)
    }
}

struct Transcript: View {
    @ObservedObject var session: ChatSession
    @State private var nearEnd = true
    @State private var unseen = false
    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment:.leading,spacing:20) {
                    ForEach(Array(session.lines.enumerated()),id:\.offset) { _,line in
                        Bubble(line:line,account:session.account)
                    }
                    Color.clear.frame(height:1).id("tail")
                }.padding(.horizontal,16).padding(.top,12)
            }
            .scrollDismissesKeyboard(.interactively)
            .defaultScrollAnchor(.bottom,for:.initialOffset)
            .onScrollGeometryChange(for:Bool.self) { geo in
                geo.contentSize.height - geo.visibleRect.maxY < 96
            } action: { _,close in
                nearEnd = close
                if close { unseen = false }
            }
            .onChange(of:session.lines) { _,lines in
                if nearEnd || lines.last?.role == "user" { proxy.scrollTo("tail",anchor:.bottom) }
                else { unseen = true }
            }
            .overlay(alignment:.bottom) {
                if unseen {
                    Button("最新消息",systemImage:"arrow.down") {
                        withAnimation { proxy.scrollTo("tail",anchor:.bottom) }
                    }.buttonStyle(.borderedProminent).buttonBorderShape(.capsule).padding(8)
                }
            }
        }
    }
}
struct Bubble: View {
    let line: Line
    let account: Account
    var mine: Bool { line.role == "user" }
    var body: some View {
        HStack(alignment:.top,spacing:9) {
            if mine { Spacer(minLength:42) }
            else {
                Text(String(account.service.prefix(1))).font(.subheadline.bold()).foregroundStyle(.white)
                    .frame(width:30,height:30).background(account.color.gradient,in:Circle())
            }
            Text(verbatim:line.text).lineSpacing(4).textSelection(.enabled)
                .foregroundStyle(mine ? Color.white : Color.primary)
                .padding(.horizontal,15).padding(.vertical,11)
                .background(mine ? account.color : Color(uiColor:.secondarySystemBackground),
                            in:UnevenRoundedRectangle(topLeadingRadius:mine ? 19 : 6,bottomLeadingRadius:19,bottomTrailingRadius:19,topTrailingRadius:mine ? 6 : 19))
                .contextMenu { Button("复制",systemImage:"doc.on.doc") { UIPasteboard.general.string = line.text } }
            if !mine { Spacer(minLength:12) }
        }.frame(maxWidth:.infinity)
    }
}
