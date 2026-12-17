import SwiftUI
import WebKit

struct Home: View {
    @EnvironmentObject var library: Library
    @Environment(\.scenePhase) var phase
    var body: some View {
        ZStack(alignment:.leading) {
            if let session = library.current {
                Room(session:session)
                    .id(session.account.id)
                    .accessibilityHidden(library.drawer)
                if library.drawer {
                    Color.black.opacity(0.28).ignoresSafeArea().onTapGesture { library.drawer = false }
                        .transition(.opacity)
                    Drawer(session:session)
                        .transition(.move(edge:.leading))
                }
            } else {
                Welcome()
            }
            if phase != .active {
                Color(uiColor:.systemBackground).ignoresSafeArea()
                Image(systemName:"sparkle").font(.largeTitle).foregroundStyle(.indigo)
                    .frame(maxWidth:.infinity)
            }
        }
        .animation(.snappy(duration:0.24),value:library.drawer)
        .sheet(isPresented:$library.creating) { AddAccount() }
        .alert("删除本机账号？", isPresented:Binding(get:{ library.deleting != nil },set:{ if !$0 { library.deleting = nil } })) {
            Button("取消",role:.cancel) {}
            Button("删除",role:.destructive) {
                if let a = library.deleting { library.remove(a) }
            }
        } message: {
            Text("将移除「\(library.deleting?.label ?? "")」的本机草稿、会话索引和登录数据。服务端账号不受影响。")
        }
        .alert("星屿",isPresented:Binding(get:{ !library.notice.isEmpty },set:{ if !$0 { library.notice = "" } })) {
            Button("好") {}
        } message: { Text(library.notice) }
    }
}

struct Orb: View {
    var size: CGFloat = 68
    var body: some View {
        Image("Star").resizable().scaledToFit().frame(width:size,height:size)
            .clipShape(RoundedRectangle(cornerRadius:size*0.25,style:.continuous))
            .shadow(color:.indigo.opacity(0.18),radius:size*0.13,y:size*0.07).accessibilityHidden(true)
    }
}

struct Welcome: View {
    @EnvironmentObject var library: Library
    var body: some View {
        VStack(spacing:20) {
            Spacer()
            Orb(size:90)
            Text("星屿").font(.largeTitle.bold())
            Text("选择一位助手，开始对话").foregroundStyle(.secondary)
            Spacer()
            ForEach(["Muse","Cue"],id:\.self) { name in
                Button { library.add(name) } label: {
                    HStack(spacing:14) {
                        Text(String(name.prefix(1))).font(.title3.bold()).foregroundStyle(.white)
                            .frame(width:44,height:44)
                            .background(name == "Cue" ? Color.teal.gradient : Color.indigo.gradient,in:Circle())
                        Text("连接 \(name)").font(.headline).foregroundStyle(.primary)
                        Spacer()
                        Image(systemName:"chevron.right").foregroundStyle(.tertiary)
                    }.padding(14).background(.regularMaterial,in:.rect(cornerRadius:22))
                }.buttonStyle(.plain)
            }
            Button("添加其他助手") { library.creating = true }.padding(.bottom,20)
        }.padding(26)
        .background(LinearGradient(colors:[.indigo.opacity(0.12),.clear,.teal.opacity(0.06)],startPoint:.topLeading,endPoint:.bottomTrailing).ignoresSafeArea())
    }
}

struct AddAccount: View {
    @EnvironmentObject var library: Library
    @Environment(\.dismiss) var dismiss
    @State private var name = ""
    @State private var service = "Muse"
    @State private var site = ""
    var url: URL? {
        guard let u = URL(string:site.trimmingCharacters(in:.whitespacesAndNewlines)),u.scheme == "https",
              u.host != nil,u.user == nil,u.password == nil else { return nil }
        return u
    }
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("助手",selection:$service) {
                        ForEach(["Muse","Cue","其他"],id:\.self) { Text($0) }
                    }.pickerStyle(.segmented)
                    if service == "其他" {
                        TextField("https://",text:$site).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    }
                    TextField("账号备注，如「工作」",text:$name)
                } header: { Text("选择助手") } footer: {
                    Text("每个账号独立登录。星屿在本机从当前聊天页面读取消息和会话标题。其他网站的聊天布局可能无法识别。")
                }
            }
            .navigationTitle("添加账号").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement:.confirmationAction) {
                    Button("下一步") {
                        library.add(service,label:name.trimmingCharacters(in:.whitespacesAndNewlines),custom:service == "其他" ? url : nil)
                    }.disabled(service == "其他" && url == nil)
                }
            }
        }.presentationDetents([.medium,.large])
    }
}

struct Avatar: View {
    let account: Account
    var body: some View {
        Text(String(account.label.prefix(1))).font(.headline).foregroundStyle(.white)
            .frame(width:38,height:38).background(account.color.gradient,in:Circle())
            .accessibilityHidden(true)
    }
}

struct Drawer: View {
    @EnvironmentObject var library: Library
    @ObservedObject var session: ChatSession
    @State private var query = ""
    var results: [Conversation] {
        session.conversations.filter { query.isEmpty || $0.title.localizedCaseInsensitiveContains(query) }
    }
    var body: some View {
        GeometryReader { geo in
            VStack(alignment:.leading,spacing:14) {
                HStack {
                    Orb(size:34)
                    Text("星屿").font(.title2.bold())
                    Spacer()
                    Button { library.drawer = false } label: { Image(systemName:"xmark").frame(width:40,height:40) }
                        .accessibilityLabel("收起侧边栏")
                }.padding(.horizontal,18)
                ScrollView {
                    VStack(alignment:.leading,spacing:6) {
                        HStack {
                            Text("账号").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                            Spacer()
                            Button { library.creating = true } label: {
                                Label("添加",systemImage:"plus").font(.subheadline).padding(.vertical,8)
                            }
                        }.padding(.horizontal,12)
                        ForEach(library.accounts) { a in
                            HStack(spacing:8) {
                                Button { library.select(a) } label: {
                                    HStack(spacing:12) {
                                        Avatar(account:a)
                                        VStack(alignment:.leading,spacing:2) {
                                            Text(a.label).font(.body.weight(.medium)).lineLimit(1)
                                            if a.label != a.service { Text(a.service).font(.caption).foregroundStyle(.secondary) }
                                        }
                                        Spacer()
                                        if a.id == session.account.id { Image(systemName:"checkmark").foregroundStyle(a.color) }
                                    }.contentShape(Rectangle())
                                }.buttonStyle(.plain)
                                Menu {
                                    Button("从本机删除",systemImage:"trash",role:.destructive) { library.deleting = a }
                                } label: { Image(systemName:"ellipsis").frame(width:34,height:40).foregroundStyle(.secondary) }
                                .accessibilityLabel("管理 \(a.label)")
                            }.padding(.vertical,6).padding(.horizontal,12)
                            .background(a.id == session.account.id ? a.color.opacity(0.10) : .clear,in:.rect(cornerRadius:16))
                        }
                        Divider().padding(.vertical,10)
                        Button {
                            library.drawer = false
                            Task { await session.newChat() }
                        } label: {
                            Label("新对话",systemImage:"square.and.pencil").frame(maxWidth:.infinity,alignment:.leading).padding(12)
                        }.buttonStyle(.bordered).disabled(session.sending)
                        HStack {
                            Image(systemName:"magnifyingglass").foregroundStyle(.secondary)
                            TextField("搜索会话",text:$query)
                        }.padding(12).background(Color(uiColor:.secondarySystemBackground),in:.rect(cornerRadius:14)).padding(.vertical,6)
                        Text("最近会话").font(.subheadline.weight(.medium)).foregroundStyle(.secondary).padding(10)
                        ForEach(results) { item in
                            Button {
                                session.open(item)
                                library.drawer = false
                            } label: {
                                HStack {
                                    Image(systemName:"bubble.left").foregroundStyle(.secondary)
                                    Text(item.title).lineLimit(1)
                                    Spacer()
                                }.padding(12)
                                    .background(session.selected == item.url ? session.account.color.opacity(0.09) : .clear,in:.rect(cornerRadius:12))
                            }.buttonStyle(.plain).disabled(session.sending)
                        }
                        if results.isEmpty {
                            Text(query.isEmpty ? "暂无可识别的会话链接，可在原对话中切换。" : "没有找到会话")
                                .font(.subheadline).foregroundStyle(.secondary).padding(.horizontal,10)
                        }
                    }.padding(.horizontal,12)
                }.scrollDismissesKeyboard(.interactively)
                Button {
                    library.drawer = false
                    session.presentService()
                } label: { Label("打开 \(session.account.service) 原对话",systemImage:"bubble.left.and.bubble.right").lineLimit(1) }
                    .padding(.horizontal,20).padding(.bottom,12)
            }.padding(.top,10).frame(width:min(360,geo.size.width*0.86))
            .background(Color(uiColor:.systemBackground).ignoresSafeArea())
            .simultaneousGesture(DragGesture(minimumDistance:30).onEnded { value in
                if value.translation.width < -65 && abs(value.translation.height)<60 { library.drawer = false }
            })
        }
    }
}
