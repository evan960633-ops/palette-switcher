import AppKit
import ApplicationServices

struct Theme: Codable,Identifiable {
    let name, src, mode, code, note, id:String
    let c:[String]
    var dark:Bool { mode=="dark" }
    var variant:String { dark ? "深色" : "浅色" }
    var english:String { dark ? "dark" : "light" }
    var owner:String { String(src.split(separator:"/")[0]) }
    func copyCode() {
        let p=NSPasteboard.general
        p.clearContents()
        p.setString(code,forType:.string)
    }
}
struct Problem: Error { let message:String; init(_ s:String){message=s} }

private typealias AX = AXUIElement
private func attr(_ e:AX,_ key:String)->CFTypeRef? {
    var v:CFTypeRef?
    guard AXUIElementCopyAttributeValue(e,key as CFString,&v) == .success else {return nil}
    return v
}
private func str(_ e:AX,_ k:String)->String {attr(e,k) as? String ?? ""}
private func label(_ e:AX)->String {
    for k in ["AXDescription","AXTitle","AXHelp"] {
        let s=str(e,k).trimmingCharacters(in:.whitespacesAndNewlines)
        if !s.isEmpty {return s}
    }
    return ""
}
private func norm(_ s:String)->String {s.lowercased().filter{!$0.isWhitespace}}
private func find(_ root:AX, roles:Set<String>,names:[String])->AX? {
    let keys=Set(names.map(norm))
    var queue=[root],i=0
    while i<queue.count && i<950 {
        let e=queue[i]; i+=1
        let role=str(e,"AXRole")
        if roles.contains(role),keys.contains(norm(label(e))){return e}
        if ["AXStaticText","AXImage","AXTextField","AXTextArea","AXMenuBar"].contains(role){continue}
        if let children=attr(e,"AXChildren") as? [AX]{queue.append(contentsOf:children)}
    }
    return nil
}
private func press(_ e:AX)throws {
    guard AXUIElementPerformAction(e,kAXPressAction as CFString) == .success else {throw Problem("无法点击「"+label(e)+"」，请手动导入。")}
}
// Avoid Darwin.pause(), which waits indefinitely for a signal.
private func waitForUI(_ seconds:Double){Thread.sleep(forTimeInterval:seconds)}

struct Importer {
    static let bundle="com.openai.codex"
    static func run(_ t:Theme,app:NSRunningApplication)throws {
        let root=AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(root,1)
        AXUIElementSetAttributeValue(root,"AXManualAccessibility" as CFString,kCFBooleanTrue)
        let buttons:Set<String>=["AXButton","AXLink","AXRadioButton","AXTab","AXRow"]
        let modeNames=[t.variant,t.english,t.variant+"模式",t.english+" mode"]
        let importer=["导入"+t.variant+"主题","Import "+t.english+" theme"]
        let inputNames=[t.variant+"主题分享字符串",t.english+" theme share string"]
        func window()->AX? {
            guard app.isActive,!app.isTerminated,let w=attr(root,"AXFocusedWindow"),CFGetTypeID(w)==AXUIElementGetTypeID() else{return nil}
            return (w as! AX)
        }
        func wait(_ limit:Double=3.5,_ check:()->AX?)->AX? {
            let until=Date().addingTimeInterval(limit)
            repeat {if let e=check(){return e};waitForUI(0.13)}while Date()<until
            return nil
        }
        func item(_ roles:Set<String>,_ names:[String])->AX? {
            guard let w=window() else{return nil}
            return find(w,roles:roles,names:names)
        }
        func field()->AX? {item(["AXTextField","AXTextArea"],inputNames)}
        guard wait(5,{window()}) != nil else {throw Problem("未找到前台 Codex 窗口。请先打开 Codex。")}
        waitForUI(0.35)
        if item(["AXRadioButton"],modeNames)==nil {
            guard let appearance=wait(4,{item(buttons,["外观","Appearance"])}) else {throw Problem("未找到外观设置。请先打开 Codex 的「设置 → 外观」，再试一次。")}
            try press(appearance);waitForUI(0.18)
        }
        guard let radio=wait(3,{item(["AXRadioButton"],modeNames)}) else {throw Problem("没有找到"+t.variant+"模式开关。")}
        if (attr(radio,"AXValue") as? NSNumber)?.boolValue != true {
            try press(radio);waitForUI(0.35)
        }
        guard let button=wait(3,{item(buttons,importer)}) else{throw Problem("没有找到「导入"+t.variant+"主题」。")}
        try press(button)
        guard let text=wait(3,{field()}) else{throw Problem("未识别主题输入框，已停止。")}
        guard str(text,"AXValue").isEmpty else{throw Problem("导入框已有内容，已保留原文。")}
        AXUIElementSetAttributeValue(text,kAXFocusedAttribute as CFString,kCFBooleanTrue)
        let inserted=AXUIElementSetAttributeValue(text,kAXSelectedTextAttribute as CFString,t.code as CFString)
        waitForUI(0.12)
        if inserted != .success || str(text,"AXValue").isEmpty {
            guard AXUIElementSetAttributeValue(text,kAXValueAttribute as CFString,t.code as CFString) == .success else {throw Problem("系统未允许填写主题输入框。")}
        }
        guard let submit=wait(2,{
            guard let f=field(),str(f,"AXValue")==t.code,
                  let b=item(["AXButton"],["导入主题","Import theme"]),
                  (attr(b,"AXEnabled") as? NSNumber)?.boolValue==true else{return nil}
            return b
        }) else{throw Problem("未检测到可用的导入按钮。请检查输入框或使用复制功能。")}
        try press(submit)
        waitForUI(0.4)
        guard wait(3,{guard let w=window(),field()==nil,item(buttons,importer) != nil else{return nil};return w}) != nil else{throw Problem("未确认导入完成，请查看 Codex 的提示。")}
        if let back=item(buttons,["返回应用","Back to app"]){try? press(back)}
    }
    static func start(_ t:Theme,done:@escaping(String?)->Void) {
        guard let app=NSRunningApplication.runningApplications(withBundleIdentifier:bundle).first,let url=app.bundleURL else{done("请先启动 Codex，再点击主题。");return}
        let settings=URL(string:"codex://settings")!
        NSWorkspace.shared.open([settings],withApplicationAt:url,configuration:NSWorkspace.OpenConfiguration()){_,err in
            guard err==nil else {DispatchQueue.main.async{done("未能打开 Codex 设置。")};return}
            DispatchQueue.global(qos:.userInitiated).async {
                do { try run(t,app:app); DispatchQueue.main.async{done(nil)} }
                catch { let msg=(error as? Problem)?.message ?? "操作未完成。";DispatchQueue.main.async{done(msg)} }
            }
        }
    }
}
