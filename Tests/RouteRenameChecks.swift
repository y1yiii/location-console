import Foundation

@MainActor func checkRouteRenaming() throws {
    let fm=FileManager.default
    let root=fm.temporaryDirectory.appendingPathComponent("LocationConsole-Rename-"+UUID().uuidString)
    defer {try? fm.removeItem(at:root)}
    let store=RouteLibraryStore(root:root)
    var library=try store.load()
    let first=try Route(name:"原路线",points:[Point(latitude:30,longitude:120),Point(latitude:30.01,longitude:120.01)])
    let second=try Route(name:"第二条",points:[Point(latitude:31,longitude:121),Point(latitude:31.01,longitude:121.01)])
    library=try store.adding(first,to:library)
    library=try store.adding(second,to:library)
    let model=AppModel(testDirectory:root)
    let entries=model.savedRoutes,selected=model.selectedRouteID!
    let original=model.route!
    let catalog=root.appendingPathComponent("route-library.json")
    func coordinateCopies() throws -> [String:Data] {
        let urls=try fm.contentsOfDirectory(at:root.appendingPathComponent("SavedRoutes"),includingPropertiesForKeys:nil)
        return try Dictionary(uniqueKeysWithValues:urls.map {($0.lastPathComponent,try Data(contentsOf:$0))})
    }
    let copies=try coordinateCopies()
    model.setPaceInput("5:30")
    let duration=model.durationText,pace=model.paceDraft,speed=model.speed
    try model.renameRoute(selected,to:"  湖畔 Morning 02 🌿  ")
    precondition(model.route!.name == "湖畔 Morning 02 🌿")
    precondition(model.route!.points == original.points && model.route!.cumulative == original.cumulative)
    precondition(model.selectedRouteID == selected && model.savedRoutes.map(\.id) == entries.map(\.id))
    precondition(model.durationText == duration && model.paceDraft == pace && model.speed == speed)
    precondition(try! coordinateCopies() == copies)
    let changed=try store.load()
    let renamed=changed.routes.first {$0.id == selected}!,old=entries.first {$0.id == selected}!
    precondition(renamed.distance == old.distance && renamed.pointCount == old.pointCount && renamed.importedAt == old.importedAt && renamed.fingerprint == old.fingerprint)
    let restored=AppModel(testDirectory:root)
    precondition(restored.route!.name == renamed.name && restored.selectedRouteID == selected)
    let unselected=entries.first {$0.id != selected}!.id
    try model.renameRoute(unselected,to:renamed.name)
    precondition(model.savedRoutes.count == 2 && model.savedRoutes.allSatisfy {$0.name == renamed.name})
    precondition(model.selectedRouteID == selected && model.durationText == duration && model.paceDraft == pace)
    let stable=try Data(contentsOf:catalog)
    try model.renameRoute(selected,to:renamed.name)
    precondition(try! Data(contentsOf:catalog) == stable)
    for invalid in ["", " \n\t ", "内部\n换行", "内部\t制表", "控制\u{0001}", String(repeating:"中",count:81)] {
        do {try model.renameRoute(selected,to:invalid);preconditionFailure("Invalid name accepted")}
        catch {precondition(try! Data(contentsOf:catalog) == stable)}
    }
    precondition(try! RouteLibraryStore.validatedName(String(repeating:"中",count:80)).count == 80)
    do {try model.renameRoute(UUID(),to:"不存在");preconditionFailure("Missing route accepted")} catch {}
    model.busy=true
    do {try model.renameRoute(selected,to:"忙碌");preconditionFailure("Busy rename accepted")} catch {}
    model.busy=false
    model.simulation=Simulation(deviceID:"fixture",deviceName:"测试",kind:"route",title:renamed.name,started:Date(),duration:600,routePath:nil)
    do {try model.renameRoute(selected,to:"回放中");preconditionFailure("Session rename accepted")} catch {}
    model.simulation=nil
    precondition(try! Data(contentsOf:catalog) == stable)
    // Force a real atomic-write failure in isolated storage. Memory and track
    // copies must remain intact; restoring the catalog must recover the alias.
    try fm.removeItem(at:catalog)
    try fm.createDirectory(at:catalog,withIntermediateDirectories:false)
    do {try model.renameRoute(selected,to:"不能保存");preconditionFailure("I/O failure ignored")} catch {}
    precondition(model.route!.name == renamed.name && model.durationText == duration && model.paceDraft == pace)
    precondition(try! coordinateCopies() == copies)
    try fm.removeItem(at:catalog)
    try stable.write(to:catalog,options:.atomic)
    // Re-importing the original GPX identity selects the same entry and keeps
    // its edited display name, including after another model restoration.
    let reimported=try store.adding(second,to:store.load())
    precondition(reimported.routes.count == 2 && reimported.selectedID == selected)
    precondition(try! store.read(reimported.routes.first {$0.id == selected}!).name == renamed.name)
    precondition(AppModel(testDirectory:root).route!.name == renamed.name)
    precondition(try! coordinateCopies() == copies)
    print("PASS: route rename persistence, Unicode validation, timing and coordinate preservation, independent IDs, busy/session guards, atomic-write failure, original import deduplication.")
}
