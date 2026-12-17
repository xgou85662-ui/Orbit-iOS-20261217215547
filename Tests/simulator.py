# Apply to a disposable simulator checkout only. No server, credentials or real messages.
from pathlib import Path
p = Path("App/Orbit.swift")
swift = p.read_text()
hook = """
        #if targetEnvironment(simulator)
        if CommandLine.arguments.contains("OrbitFixture") {
            let muse = Account(label:"Muse · 个人",site:URL(string:"https://example.test/chat/design")!)
            accounts = [muse,Account(label:"Cue · 工作",site:URL(string:"https://example.test/chat/planning")!)]
            select(muse)
            Task { @MainActor in
                guard let s = current else { return }
                for _ in 0..<100 {
                    if s.ready { break }
                    try? await Task.sleep(for:.milliseconds(250))
                }
                guard s.ready, s.lines.count == 2, s.conversations.count == 2 else {
                    notice = "未能识别模拟消息"
                    return
                }
                s.draft = "留一点时间看日落。"
                await s.send()
                if s.lines.count != 4 { notice = "未能验证收发" }
                if CommandLine.arguments.contains("ShowDrawer") { drawer = true }
            }
            return
        }
        #endif
"""
assert "    init() {" in swift
p.write_text(swift.replace("    init() {","    init() {"+hook))
p = Path("App/ChatSession.swift")
swift = p.read_text()
hook = '''
        #if targetEnvironment(simulator)
        if CommandLine.arguments.contains("OrbitFixture") {
            notes.connected = true
            web.loadHTMLString("""
            <meta name="viewport" content="width=device-width">
            <aside><a href="/chat/design">周末海边计划</a><a href="/chat/planning">读书清单</a></aside>
            <div id="chat">
            <div data-message-author-role="user">周六想去海边走走，有什么好安排？</div>
            <div data-message-author-role="assistant">先去灯塔旁的咖啡店吃早午餐吧。下午沿海边的木栈道慢慢往西走，路上有一小片松林，可以带本书坐一会儿。</div>
            </div>
            <form><textarea aria-label="Message Muse"></textarea>
            <button type="button" aria-label="Send" onclick="send()">↑</button></form>
            <script>
            function send(){
                const e=document.querySelector("textarea");
                for (const [role,body] of [["user",e.value],["assistant","那就把最后一站留给西边的观景台。提前半小时到，正好能看到海面的颜色慢慢变化。"]]) {
                    const row=document.createElement("div");
                    row.dataset.messageAuthorRole=role;
                    row.textContent=body;
                    document.getElementById("chat").append(row);
                }
                e.value="";
            }
            </script>
            """,baseURL:account.site)
            return
        }
        #endif
'''
assert "        web.load(URLRequest(url:page" in swift
p.write_text(swift.replace("        web.load(URLRequest(url:page",hook+"        web.load(URLRequest(url:page"))
