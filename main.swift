import SwiftUI
import AppKit
import ApplicationServices
extension Color {
    init(_ hex:String, alpha:Double=1){
        let n=Int(hex.dropFirst(),radix:16) ?? 0
        self.init(.sRGB,red:Double(n>>16)/255,green:Double(n>>8&255)/255,blue:Double(n&255)/255,opacity:alpha)
    }
}
extension Theme {
    func ink(_ i:Int)->Color {Color(c[i],alpha:1)}
    var buttonText:Color {
        let n=Int(c[2].dropFirst(),radix:16)!
        let values:[Double] = [16,8,0].map { shift in Double((n >> shift) & 255) / 255.0 }
        let l:[Double] = values.map { x in x < 0.04045 ? x / 12.92 : pow((x+0.055)/1.055,2.4) }
        return l[0]*0.2126+l[1]*0.7152+l[2]*0.0722>0.179 ? .black : .white
    }
}
final class Library:ObservableObject {
    let all:[Theme]
    @Published var query=""
    @Published var group=0
    @Published var hover:Theme
    @Published var trusted=AXIsProcessTrusted()
    @Published var busy=false
    @Published var message=""
    @Published var stars=Set(UserDefaults.standard.stringArray(forKey:"stars") ?? [])
    @Published var last=UserDefaults.standard.string(forKey:"last") ?? ""
    init(_ items:[Theme]) {
        all=items
        let prior=UserDefaults.standard.string(forKey:"last")
        hover=items.first{$0.id==prior} ?? items.first{$0.name=="Claude Desktop Light"} ?? items[0]
    }
    var visible:[Theme] {
        let q=query.trimmingCharacters(in:.whitespacesAndNewlines)
        return all.filter{t in
            (group==0 || group==1 && t.dark || group==2 && !t.dark || group==3 && stars.contains(t.id)) &&
            (q.isEmpty || (t.name+" "+t.src).localizedCaseInsensitiveContains(q))
        }
    }
    var current:Theme? {let items=visible; return items.first{$0.id==hover.id} ?? items.first}
    // A preview never submits a theme or changes the import already in flight.
    func preview(_ t:Theme){
        if hover.id != t.id { hover=t }
    }
    func toggle(_ t:Theme){
        if stars.contains(t.id){stars.remove(t.id)}else{stars.insert(t.id)}
        UserDefaults.standard.set(Array(stars),forKey:"stars")
    }
    func copy(_ t:Theme){t.copyCode();message="已复制 "+t.name+"，请在"+t.variant+"模式下导入。"}
    private var checkTimer:Timer?
    func checkAccess(){
        let current=AXIsProcessTrusted()
        if current != trusted {
            trusted=current
            message=current ? "辅助功能已开启，可以点击主题切换。" : "未获得辅助功能权限，仍可预览和复制。"
        }
        if current {checkTimer?.invalidate();checkTimer=nil}
    }
    func permissions(){
        checkAccess()
        guard !trusted else{return}
        message="请把访达中选中的 Palette Switcher 拖入辅助功能列表并开启。"
        NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
        DispatchQueue.main.asyncAfter(deadline:.now()+0.35) {
            NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
        }
        checkTimer?.invalidate()
        let until=Date().addingTimeInterval(120)
        checkTimer=Timer.scheduledTimer(withTimeInterval:2.0,repeats:true){ [weak self] timer in
            if Date()>until || self==nil {timer.invalidate();return}
            self?.checkAccess()
        }
    }
    func apply(_ t:Theme){
        guard !busy else{return}
        hover=t;checkAccess()
        guard trusted else{
            message="请先在辅助功能中开启 Palette Switcher，或点「复制」手动导入。"
            return
        }
        busy=true;message="正在导入 "+t.name+"，仍可悬停预览其他主题。"
        delegate.window.orderOut(nil)
        Importer.start(t){ error in
            self.busy=false
            if let error {
                self.message=error;delegate.show()
            }else{
                self.last=t.id; UserDefaults.standard.set(t.id,forKey:"last")
                self.message="上次导入  ·  "+t.name
            }
        }
    }
}
struct Demo:View {
    let t:Theme
    func diff(_ text:String,_ i:Int)->some View{
        Text(text).font(.system(size:12,design:.monospaced)).foregroundStyle(t.ink(i)).padding(.vertical,5).padding(.leading,7).frame(maxWidth:.infinity,alignment:.leading).background(t.ink(i).opacity(0.1))
    }
    var body:some View{
        VStack(alignment:.leading,spacing:0){
            HStack(spacing:6){
                ForEach([0,1,2],id:\.self){n in Circle().fill(t.ink(1).opacity(0.18+Double(n)*0.1)).frame(width:7,height:7)}
                Spacer()
                Text("Codex").font(.system(size:11,weight:.semibold))
                Spacer()
                Image(systemName:"sidebar.right").font(.caption)
            }.padding(.horizontal,14).frame(height:32).background(t.ink(1).opacity(0.05))
            VStack(alignment:.leading,spacing:12){
                Text("更新界面配色").font(.system(size:18,weight:.semibold))
                HStack(spacing:5){
                    Image(systemName:"sparkles").foregroundStyle(t.ink(5))
                    Text("已编辑").opacity(0.78)
                    Text("theme.ts").font(.system(size:12,design:.monospaced)).foregroundStyle(t.ink(2))
                }
                VStack(spacing:0){
                    diff("−  accent: 'auto',",4)
                    diff("+  accent: '"+t.c[2]+"',",3)
                }.clipShape(RoundedRectangle(cornerRadius:6))
                HStack{
                    Text("继续修改…").opacity(0.6)
                    Spacer()
                    Image(systemName:"arrow.up").font(.system(size:12,weight:.bold)).foregroundStyle(t.buttonText).frame(width:25,height:25).background(t.ink(2),in:Circle())
                }.padding(.leading,10).padding(.trailing,6).frame(height:39).overlay(RoundedRectangle(cornerRadius:12).stroke(t.ink(1).opacity(0.2)))
            }.padding(15)
        }.foregroundStyle(t.ink(1)).background(t.ink(0)).clipShape(RoundedRectangle(cornerRadius:14)).overlay(RoundedRectangle(cornerRadius:14).stroke(.primary.opacity(0.1)))
    }
}
struct Preview:View {
    @ObservedObject var lib:Library
    let t:Theme
    var body:some View{
        VStack(alignment:.leading,spacing:10){
            HStack {
                Text(t.name).font(.system(size:17,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                Spacer()
                Text(t.variant).font(.caption).padding(.horizontal,7).padding(.vertical,3).background(.quaternary,in:Capsule())
            }
            Text(t.src).font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.75)
            Demo(t:t).drawingGroup()
            LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:6,alignment:.leading),count:3),spacing:9){
                ForEach(0..<6,id:\.self){i in
                    HStack(spacing:6){
                        RoundedRectangle(cornerRadius:5).fill(t.ink(i)).frame(width:20,height:27).overlay(RoundedRectangle(cornerRadius:5).stroke(.primary.opacity(0.12)))
                        VStack(alignment:.leading,spacing:1){
                            Text(["背景","文字","强调","新增","删除","技能"][i]).foregroundStyle(.secondary).font(.system(size:10))
                            Text(t.c[i].uppercased()).font(.system(size:10.5,design:.monospaced))
                        }
                    }
                }
            }
            Text(t.note.isEmpty ? "预览使用主题原始色值":t.note).font(.caption).foregroundStyle(.secondary)
            Spacer(minLength:0)
            HStack{
                Button{lib.copy(t)}label:{Label("复制",systemImage:"doc.on.doc")}.help("复制完整导入串")
                Spacer()
                if lib.trusted{
                    Button("应用主题"){lib.apply(t)}.buttonStyle(.borderedProminent).disabled(lib.busy)
                }else{
                    Button("设置辅助功能…"){lib.permissions()}.buttonStyle(.borderedProminent)
                }
            }.controlSize(.large)
        }.padding(16)
    }
}
// Keep the actual row bounds available even when scrolling moves the content
// without sending a fresh SwiftUI hover event. Never intercept clicks.
final class RowBounds:NSView {
    static let live=NSHashTable<RowBounds>.weakObjects()
    var theme:Theme?
    override func hitTest(_ point:NSPoint)->NSView? {nil}
    override func viewDidMoveToWindow(){
        super.viewDidMoveToWindow()
        if window != nil {Self.live.add(self)} else {Self.live.remove(self)}
    }
    static func row(in window:NSWindow,at point:NSPoint)->Theme? {
        for view in live.allObjects where view.window === window && !view.isHiddenOrHasHiddenAncestor {
            if view.bounds.intersection(view.visibleRect).contains(view.convert(point,from:nil)){return view.theme}
        }
        return nil
    }
}
struct RowMarker:NSViewRepresentable {
    let theme:Theme
    func makeNSView(context:Context)->RowBounds {let v=RowBounds();v.theme=theme;return v}
    func updateNSView(_ v:RowBounds,context:Context){v.theme=theme}
}
struct Row:View {
    @ObservedObject var lib:Library
    let t:Theme
    var body:some View{
        HStack(spacing:4){
            Button{lib.apply(t)}label:{
                HStack(spacing:9){
                    HStack(spacing:3){
                        Circle().fill(t.ink(1)).frame(width:7,height:7)
                        Circle().fill(t.ink(2)).frame(width:7,height:7)
                    }.frame(width:34,height:30).background(t.ink(0),in:RoundedRectangle(cornerRadius:7)).overlay(RoundedRectangle(cornerRadius:7).stroke(.primary.opacity(0.1)))
                    VStack(alignment:.leading,spacing:2){
                        Text(t.name).lineLimit(1).font(.system(size:12.5,weight:.medium)).minimumScaleFactor(0.8)
                        Text(t.variant+"  ·  "+t.owner).lineLimit(1).font(.system(size:10.5)).foregroundStyle(.secondary)
                    }
                    Spacer(minLength:0)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain)
            Button{lib.toggle(t)}label:{
                Image(systemName:lib.stars.contains(t.id) ? "star.fill":"star").foregroundStyle(lib.stars.contains(t.id) ? Color.orange:Color.secondary.opacity(0.65)).frame(width:22,height:30).contentShape(Rectangle())
            }.buttonStyle(.plain).help("收藏或取消收藏")
        }.padding(.horizontal,8).frame(height:46).background(lib.current?.id==t.id ? Color.accentColor.opacity(0.14) : Color.clear,in:RoundedRectangle(cornerRadius:9)).background(RowMarker(theme:t).allowsHitTesting(false)).contentShape(Rectangle()).onContinuousHover { phase in
            if case .active = phase { lib.preview(t) }
        }
    }
}
struct Palette:View{
    @ObservedObject var lib:Library
    var body:some View{
        VStack(spacing:0){
            HStack(spacing:10){
                Image(systemName:"paintpalette.fill").font(.title2).foregroundStyle(Color.accentColor)
                Text("Palette Switcher").font(.system(size:17,weight:.semibold))
                Text("\(lib.visible.count) 款").foregroundStyle(.secondary).font(.caption)
                Spacer()
                HStack(spacing:4){
                    Image(systemName:"magnifyingglass").foregroundStyle(.secondary)
                    TextField("搜索主题或来源",text:$lib.query).textFieldStyle(.plain)
                    if !lib.query.isEmpty {Button{lib.query=""}label:{Image(systemName:"xmark.circle.fill")}.buttonStyle(.plain)}
                }.padding(.horizontal,9).frame(width:190,height:29).background(.quaternary,in:RoundedRectangle(cornerRadius:8))
            }.padding(.horizontal,16).frame(height:54)
            Divider()
            HStack(spacing:0){
                VStack(spacing:7){
                    Picker("",selection:$lib.group){
                        Text("全部").tag(0);Text("深色").tag(1);Text("浅色").tag(2);Text("收藏").tag(3)
                    }.labelsHidden().pickerStyle(.segmented).padding(.horizontal,4)
                    ScrollView{
                        LazyVStack(spacing:2){ ForEach(lib.visible){ t in Row(lib:lib,t:t) } }
                    }.id(String(lib.group)+lib.query)
                }.padding(.vertical,12).padding(.horizontal,9).frame(width:258)
                Divider()
                if let t=lib.current {Preview(lib:lib,t:t).id(t.id).frame(maxWidth:.infinity,maxHeight:.infinity)}
                else {Text(lib.group==3 && lib.stars.isEmpty ? "点击主题旁的星标即可收藏":"没有匹配的主题").foregroundStyle(.secondary).frame(maxWidth:.infinity,maxHeight:.infinity)}
            }
            Divider()
            HStack(spacing:8){
                Image(systemName:lib.trusted ? "cursorarrow":"info.circle").foregroundStyle(.secondary)
                Text(lib.message.isEmpty ? (lib.trusted ? "悬停预览，点击主题切换。":"可直接预览和复制，自动导入需开启辅助功能。") : lib.message).font(.system(size:11.5)).foregroundStyle(.secondary).lineLimit(2).minimumScaleFactor(0.85)
                Spacer()
                Button("退出"){NSApp.terminate(nil)}.buttonStyle(.plain).font(.caption)
            }.frame(height:41).padding(.horizontal,15)
        }.frame(width:610,height:558).background(Color(nsColor:.windowBackgroundColor))
    }
}
final class AppDelegate:NSObject,NSApplicationDelegate {
    var window:NSWindow!
    var item:NSStatusItem!
    let lib:Library
    override init(){
        let url=Bundle.main.url(forResource:"Themes",withExtension:"json")!
        lib=Library(try! JSONDecoder().decode([Theme].self,from:Data(contentsOf:url)))
        super.init()
    }
    func applicationDidFinishLaunching(_ notification:Notification){
        item=NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
        if let b=item.button{
            b.image=NSImage(systemSymbolName:"paintpalette",accessibilityDescription:"Palette Switcher")
            b.toolTip="Palette Switcher · 主题切换器"
            b.target=self;b.action=#selector(toggle)
        }
        window=NSWindow(contentRect:NSRect(x:0,y:0,width:610,height:558),styleMask:[.titled,.closable,.miniaturizable],backing:.buffered,defer:false)
        window.title="Palette Switcher · 主题切换器  "+(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")
        window.isReleasedWhenClosed=false
        window.acceptsMouseMovedEvents=true
        window.collectionBehavior=[.moveToActiveSpace,.fullScreenAuxiliary]
        window.contentViewController=NSHostingController(rootView:Palette(lib:lib))
        window.setContentSize(NSSize(width:610,height:558))
        window.center()
        let menu=NSMenu()
        let appMenu=NSMenu()
        menu.addItem(withTitle:"Palette Switcher",action:nil,keyEquivalent:"").submenu=appMenu
        appMenu.addItem(withTitle:"显示主题切换器",action:#selector(displayWindow),keyEquivalent:"1").target=self
        appMenu.addItem(withTitle:"关闭窗口",action:#selector(NSWindow.performClose(_:)),keyEquivalent:"w")
        appMenu.addItem(withTitle:"退出 Palette Switcher",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        let edit=NSMenu(title:"编辑")
        menu.addItem(withTitle:"编辑",action:nil,keyEquivalent:"").submenu=edit
        for (name,key,action) in [("剪切","x","cut:"),("复制","c","copy:"),("粘贴","v","paste:"),("全选","a","selectAll:")]{
            edit.addItem(withTitle:name,action:NSSelectorFromString(action),keyEquivalent:key)
        }
        NSApp.mainMenu=menu
        let timer=Timer(timeInterval:0.10,repeats:true){[weak self] _ in
            guard let self,let w=self.window,w.isVisible,w.occlusionState.contains(.visible),!w.isMiniaturized else{return}
            let point=w.mouseLocationOutsideOfEventStream
            guard w.contentView?.frame.contains(point)==true,point.x<260,
                  NSWindow.windowNumber(at:w.convertPoint(toScreen:point),belowWindowWithWindowNumber:0)==w.windowNumber else{return}
            self.previewPoint(point)
        }
        timer.tolerance=0.015
        RunLoop.main.add(timer,forMode:.common)
        if !CommandLine.arguments.contains("--quiet"){DispatchQueue.main.async{self.show()}}
    }
    func previewPoint(_ point:NSPoint){
        guard let t=RowBounds.row(in:window,at:point),t.id != lib.hover.id,lib.visible.contains(where:{$0.id==t.id}) else{return}
        lib.preview(t)
    }
    @objc func toggle(){
        if window.isKeyWindow && window.isVisible {window.orderOut(nil)}else{show()}
    }
    @objc func displayWindow(){show()}
    func show(){
        guard let window=window else{return}
        lib.checkAccess()
        if lib.trusted && lib.message.hasPrefix("请先在辅助功能"){lib.message=""}
        if window.isMiniaturized{window.deminiaturize(nil)}
        if !window.isVisible || window.screen==nil{window.center()}
        NSApp.unhide(nil)
        NSApp.activate(ignoringOtherApps:true)
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool)->Bool {
        DispatchQueue.main.async{self.show()}
        return true
    }
    func applicationDidBecomeActive(_ notification:Notification){lib.checkAccess()}
}
let application=NSApplication.shared
let delegate=AppDelegate()
application.setActivationPolicy(.regular)
application.delegate=delegate
application.run()
