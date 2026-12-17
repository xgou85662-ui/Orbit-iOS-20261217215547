from pathlib import Path
import sys
from playwright.sync_api import sync_playwright
bridge=(Path(__file__).parents[1]/"App"/"ChatBridge.js").read_text(encoding="utf-8-sig")
origin="https://example.test"
route=origin+"/chat/abc"
with sync_playwright() as p:
    b=p.webkit.launch() if "--webkit" in sys.argv else p.chromium.launch(channel="msedge")
    page=b.new_page(viewport={"width":393,"height":830})
    page.route("**/*",lambda r:r.fulfill(body="<main></main>",content_type="text/html"))
    page.goto(route)
    def call(action="sync",**kw):
        req=dict(origin=origin,route=route,action=action,message='中文 "hello"\n第二行 👋')
        req.update(kw)
        return page.evaluate("async (request)=>{"+bridge+"}",req)
    source="""<aside><a href="/chat/abc">项目讨论</a><a href="/c/xyz">日程</a>
      <a href="/chat/user?token=abc">Skip</a><a href="https://example.net/chat/a">Skip</a>
      <button onclick="window.started=true">新建对话</button></aside>
      <main><div id="log">
      <article data-message-author-role="user"><div data-message-id="123">早安</div></article>
      <div class="assistant-message"><p>你好</p><p>早上好</p><button>复制</button></div></div>
      <form onsubmit="return false"><textarea placeholder="Message Cue"></textarea>
      <button type="button" aria-label="Send message" onclick="window.sent=(window.sent||0)+1; window.payload=document.querySelector('textarea').value">↑</button></form></main>"""
    page.set_content(source)
    result=call()
    assert result["messages"]==[dict(role="user",text="早安"),dict(role="assistant",text="你好\n早上好")],result
    assert len(result["links"])==2
    assert call("new")['state']=="starting" and page.evaluate("window.started")
    assert call("send",route="wrong")['state']=="changed"
    assert call("send",origin="https://evil.test")['state']=="foreign"
    assert call("send")['state']=="submitted"
    assert page.evaluate("window.payload")=='中文 "hello"\n第二行 👋'
    assert call("send")['state']=="draft" and page.evaluate("window.sent")==1
    page.set_content(source+'<input type="password">')
    assert call("send")['state']=="login"
    page.set_content(source+'<dialog open role="dialog">Confirm</dialog>')
    assert call("send")['state']=="login"
    page.set_content('<textarea placeholder="Search"></textarea><button>Send</button>')
    assert call("send")['state']=="unavailable"
    page.set_content('<main><div role="textbox" contenteditable="true" aria-label="Message Muse"></div><button aria-label="发送" onclick="window.sent++">↑</button></main>')
    assert call("send",message="测试消息")["state"]=="submitted" and page.evaluate("window.sent")==2
    page.set_content('<textarea placeholder="Message Cue"></textarea><button onclick="window.sent++">Delete</button>')
    assert call("send")['state']=="manual" and page.evaluate("window.sent")==2
    page.set_content('<main><div role="log"><div role="row"><div dir="auto" style="width:120px;margin-left:auto">Question</div></div><div role="row"><div dir="auto" style="width:150px">Answer</div></div></div><div contenteditable="true" aria-placeholder="Message Muse"></div></main>')
    assert [m["role"] for m in call()["messages"]]==["user","assistant"]
    b.close()
    print("Chat bridge checks passed")
