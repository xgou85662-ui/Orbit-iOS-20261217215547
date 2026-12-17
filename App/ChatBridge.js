/* Executed in WebKit's isolated content world, in the selected account's main frame.
   The only argument is "request". Never read cookies, passwords or storage. */
if (location.protocol !== "https:" || location.origin !== request.origin) return {state:"foreign"};
const q = (s, root = document) => Array.from(root.querySelectorAll(s));
const visible = el => !!el && el.getClientRects().length > 0 &&
    !el.closest('[hidden],[inert],[aria-hidden="true"]') && getComputedStyle(el).visibility !== "hidden";
const text = el => (el?.innerText || "").trim();
const attr = (el,k) => el?.getAttribute(k) || "";
const name = el => (attr(el,"aria-label") || attr(el,"title") || text(el)).trim();
const blocked = '[role=dialog],[aria-modal=true],input[type=password],input[autocomplete=one-time-code],input[type=email],input[autocomplete=username]';
if (q(blocked).some(visible) || /\/(login|auth|signup|signin|verify|oauth|register|settings|sign-in)(\/|$)/i.test(location.pathname))
    return {state:"login"};
const outside = 'nav,aside,[role=navigation],header,[role=menu],[role=dialog]';
const msgSelector = '[data-message-author-role],[data-message-role],[data-role="user"],[data-role="assistant"],[data-author="user"],[data-author="assistant"],[data-sender],[data-is-user],[data-is-own],[data-message-id],[data-testid*="message" i],.user-message,.assistant-message,.message-user,.message-assistant,.bot-message,.message-row,.chat-message,.incoming,.outgoing,[class*="MessageRow"],[class*="messageBubble"],[class*="message-bubble"],[role=log] > [role=listitem],[role=log] [role=row],[role=grid] [role=row],[data-sender-type],[data-author-role],[data-testid*="conversation-turn"],[class*="message-item" i],[class*="messageItem"],[class*="userMessage" i],[class*="assistantMessage" i],[class*="chat-bubble" i],[class*="chatMessage" i],[class*="msg-item" i],[data-message-type],[data-from="me"],[data-from="bot"]';
const editors = q('textarea,[contenteditable=true],[contenteditable=plaintext-only],input[role=textbox]:not([type]),input[type=text]').filter(e =>
    visible(e) && !e.closest(outside+', [role=search], [contenteditable=true] [contenteditable=true]') &&
    !/search|code|email|password|phone|username|搜索|查找|验证码|手机号|邮箱|密码/i.test([e.placeholder,e.name,attr(e,"aria-label"),attr(e,"aria-placeholder"),attr(e,"data-placeholder")].join(" ")));
const chatHint = e => /messag|chat|reply|prompt|ask|write to|muse|cue|消息|说点|聊天|对话|提问|询问|发送|回复|输入内容/i.test([e.placeholder,e.id,e.className,attr(e,"data-placeholder"),attr(e,"aria-placeholder"),attr(e,"aria-label"),attr(e,"data-testid"),e.querySelector("[data-placeholder]")?.dataset.placeholder].join(" "));
const editor = editors.length === 1 ? editors[0] : editors.filter(chatHint).length === 1 ? editors.find(chatHint) : null;

if (!editor) return {state:"unavailable"};
function sendButton(){
    let root = editor.parentElement;
    for(let level=0;root && level<8 && root!==document.body;level++,root=root.parentElement){
        const buttons=q("button,[role=button],input[type=submit]",root).filter(b=>visible(b) && !b.closest(outside));
        const matches=buttons.filter(b=>/^(send( message| prompt| now| chat)?|press enter to send|按回车键发送|按回車鍵傳送|submit message|发送(消息|信息)?|傳送(訊息)?|送出)(\s*[(（].*)?$/i.test(name(b)) ||
            /(^|[-_ ])send([_-]?(message|button|btn|icon|prompt))*$/i.test([attr(b,'data-testid'),attr(b,'id'),...b.classList].join(" ").trim().split(" ").find(s=>/^(?:chat-)?send(?:[-_]?(?:message|button|btn|icon|prompt))*$/i.test(s)) || "") ||
            !!b.querySelector('svg.lucide-send,svg.lucide-arrow-up,[data-icon="send"],[data-icon="arrow-up"],[data-lucide="send"]'));
        if(matches.length) return matches.length===1 ? matches[0] : null;
        if(root.tagName==="FORM" && chatHint(editor)){
            const sub=buttons.filter(b=>attr(b,'type')==='submit'&&!name(b));
            if(sub.length===1) return sub[0];
        }
        if (root.tagName==="MAIN") break;
    }
    return null;
}
function role(el){
    for(const k of ["data-message-author-role","data-role","data-sender","data-author-role","data-message-role"]){
        const field=attr(el,k).toLowerCase();
        if(["user","me","self","human"].includes(field)) return "user";
        if(["assistant","bot","ai","agent"].includes(field)) return "assistant";
    }
    const who=["data-message-author-role","data-message-role","data-role","data-author","data-sender","data-message-type","data-author-role","data-from","data-sender-type","data-is-user","data-is-own","data-testid","aria-label","class"].map(k=>attr(el,k)).join(" ").replace(/([a-z])([A-Z])/g,"$1 $2").toLowerCase();
    if(/(^|[^a-z])(assistant|bot|agent|ai|incoming|received|model|muse|cue)([^a-z]|$)|助手回复/.test(who) || ["isUser","isOwn"].some(k=>el.dataset[k]==="false")) return "assistant";
    if(/(^|[^a-z])(user|human|you|self|outgoing|me|sent|own)([^a-z]|$)|我发送的/.test(who) || ["isUser","isOwn"].some(k=>el.dataset[k]==="true")) return "user";
    return "";
}
const rows = q(msgSelector).filter(e=>!e.contains(editor) && !e.closest(outside+',button,[role=button],form,code,pre') && visible(e));
if(!chatHint(editor) && !rows.some(e=>role(e)) && !(sendButton() && (editor.closest("main,[role=main]") || rows.length)) && !editor.closest('[class*=composer i],[data-testid*=composer i],[class*="chat-input" i]')) return {state:"unavailable"};
const route = location.href;
const newTitle=/^(new chat|new conversation|new thread|start new chat|新建对话|新对话|新聊天|开启新对话|发起新对话|新建会话|新会话|开始新对话)(\s*[(（].*)?$/i;
const start=q('button,a,[role=button]').find(b=>visible(b) && newTitle.test(name(b)) && !b.closest(msgSelector));
const safePath = url => url.origin===location.origin && !url.username && !url.password && !url.search && !url.hash &&
    !/\/(login|auth|token|invite|join|share|reset|logout|delete|signout|oauth|callback|verify)(\/|$)/i.test(url.pathname) &&
    /\/(c|chat|chats|t|thread|threads|session|sessions|conversation|conversations|rooms?|messages?|talk|tasks?|channels?|agents?|chats?\/threads?|chat\/s)\/[\w-]+\/?$/i.test(url.pathname);
const links=[];
for(const a of q("a[href]")){
    let url; try{url=new URL(a.href)}catch{continue}
    if(!safePath(url) || a.closest(msgSelector) || !text(a) || newTitle.test(name(a)) || links.some(l=>l.url===a.href)) continue;
    links.push({url:a.href,title:text(a).split("\n")[0].slice(0,80)});
    if(links.length>=100) break;
}
if(request.action==="new" || request.action==="send"){
    if(request.route!==route) return {state:"changed"};
    if(request.action==="new"){
        if(!start) return {state:"manual"};
        start.click();
        return {state:"starting"};
    }
    const draft = () => (editor.isContentEditable ? text(editor) : editor.value || "").trim();
    if(!request.message?.trim() || editor.disabled || editor.readOnly || draft()) return {state:"draft"};
    if(editor.isContentEditable){
        editor.focus({preventScroll:true});
        const range=document.createRange();
        range.selectNodeContents(editor);
        const selection=window.getSelection();
        selection.removeAllRanges();
        selection.addRange(range);
        if(!document.execCommand("insertText",false,request.message)) return {state:"manual"};
    }else{
        const proto=editor instanceof HTMLTextAreaElement ? HTMLTextAreaElement.prototype : HTMLInputElement.prototype;
        Object.getOwnPropertyDescriptor(proto,"value").set.call(editor,request.message);
        editor.dispatchEvent(new InputEvent("input",{bubbles:true,inputType:"insertText",data:request.message}));
    }
    const clean = s=>s.trim().replace(/\s+/g," ");
    for(let i=0;i<10;i++){
        await new Promise(r=>setTimeout(r,70));
        if(location.href!==route || !editor.isConnected || q(blocked).some(visible)) return {state:"changed"};
        const button=sendButton();
        if(!button || button.disabled || attr(button,"aria-disabled")==="true") continue;
        if(clean(draft())!==clean(request.message)) return {state:"manual"};
        button.click();
        return {state:"submitted"};
    }
    return {state:"manual"};
}
const messages=[];
const seen=new Set();
for(const row of rows.slice(-240)){
    let node=row, speaker=role(row);
    for(let i=0;node && !speaker && i<3;i++){node=node.parentElement; if(node && !node.contains(editor)) speaker=role(node)}
    if(!speaker) {
        const meta = row.querySelector("[data-message-author-role],[data-author-role],[data-sender-type],[data-role=assistant],[data-role=user]");
        if(meta) speaker=role(meta);
    }
    if(!speaker) {
        const child = row.querySelector('[dir=auto],.bubble,[class*="message-content" i],[class*="chat-bubble" i]') || row;
        const box = child.getBoundingClientRect();
        const parent = row.closest('[role=log],[role=grid],main,[role=main]') || document.body;
        const bounds = parent.getBoundingClientRect();
        const left=box.left-bounds.left, right=bounds.right-box.right;
        if(row.matches('[data-message-id],[role=row],.message-row,.chat-message,[class*="message-item" i],[class*="messageItem"],[class*="MessageRow"],[class*="message-bubble"]')){
            if(left-right>42) speaker="user";
            else if(right-left>42 || row.querySelector('[class*=markdown i]')) speaker="assistant";
        }
    }
    if(!speaker || !text(row)) continue;
    if(seen.has(row) || Array.from(seen).some(parent=>parent.contains(row))) continue;
    const body=row.querySelector('[data-message-content],.message-content,[class*=markdown i],[data-testid=message-text]') || row;
    const clone=body.cloneNode(true);
    clone.querySelectorAll('button,svg,script,style,time,[role=button],[aria-hidden=true],[hidden]').forEach(n=>n.remove());
    clone.querySelectorAll('br').forEach(n=>n.replaceWith("\n"));
    clone.querySelectorAll('p,li,pre,div,h1,h2,h3,tr').forEach(n=>n.append("\n"));
    const value=(clone.textContent || "").replace(/\n{3,}/g,"\n\n").trim();
    if(value) { messages.push({role:speaker,text:value.slice(0,48000)}); seen.add(row) }
}
return {state:"ready",route,link:safePath(location)?route:"",links,messages:messages.slice(-100),canStart:!!start};
