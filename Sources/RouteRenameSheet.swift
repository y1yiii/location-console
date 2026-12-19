import SwiftUI

struct RouteRenameSheet:View {
    let entry:SavedRoute
    @EnvironmentObject private var model:AppModel
    @Environment(\.dismiss) private var dismiss
    @FocusState private var nameFocused:Bool
    @State private var name:String
    @State private var saveError:String?

    init(entry:SavedRoute) {
        self.entry=entry
        _name=State(initialValue:entry.name)
    }
    private var validationError:String? {
        do {_=try RouteLibraryStore.validatedName(name);return nil}
        catch {return error.localizedDescription}
    }
    var body:some View {
        VStack(alignment:.leading,spacing:18) {
            TypeText("重命名路线",size:ConsoleType.section)
            VStack(alignment:.leading,spacing:8) {
                TypeText("路线名称",size:ConsoleType.body).foregroundStyle(dim)
                TextField("输入路线名称",text:$name)
                    .font(ConsoleFonts.latin(ConsoleType.item))
                    .textFieldStyle(.roundedBorder)
                    .focused($nameFocused)
                    .accessibilityLabel("新路线名称")
                    .onChange(of:name) {_,_ in saveError=nil}
                    .onSubmit(save)
                TypeText(saveError ?? validationError ?? "最多 80 个字符",size:ConsoleType.small)
                    .foregroundStyle(saveError != nil || validationError != nil ? .orange:dim)
                    .fixedSize(horizontal:false,vertical:true)
            }
            HStack(spacing:12) {
                Spacer()
                Button {dismiss()} label:{TypeText("取消")}
                    .keyboardShortcut(.cancelAction)
                Button(action:save) {TypeText("保存")}
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(validationError != nil || model.busy || model.simulation != nil)
            }
        }.padding(24).frame(width:360).background(graphite).foregroundStyle(paper).tint(gold)
            .preferredColorScheme(.dark)
            .onAppear {nameFocused=true}
    }
    private func save() {
        guard validationError == nil else {return}
        do {try model.renameRoute(entry.id,to:name);dismiss()}
        catch {saveError=error.localizedDescription}
    }
}
