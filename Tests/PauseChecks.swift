import Foundation
import MapKit

@main struct PauseChecks {
    @MainActor static func main() async throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent("Bifrost-Pause-"+UUID().uuidString)
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        defer {try? FileManager.default.removeItem(at:root)}
        let track=try Route(name:"合成路线",points:[Point(latitude:0,longitude:179.99),Point(latitude:0,longitude:-179.99),Point(latitude:0.01,longitude:-179.98)])
        let remainder=try track.remaining(after:0.4)
        precondition(abs(remainder.distance-track.distance*0.6)<0.1)
        precondition(remainder.points.first == track.point(at:0.4))
        let old=Data("{\"deviceID\":\"fixture\",\"deviceName\":\"fixture\",\"kind\":\"route\",\"title\":\"old\",\"started\":0}".utf8)
        let legacy=try JSONDecoder().decode(Simulation.self,from:old)
        precondition(!legacy.isPaused)
        let model=AppModel(testDirectory:root)
        let path=root.appendingPathComponent("remaining.json")
        var session=Simulation(deviceID:"fixture",deviceName:"fixture",kind:"route",title:track.name,started:Date().addingTimeInterval(-40),duration:200,routePath:path.path)
        session.playbackRoute=track
        model.simulation=session;model.uncertain=false
        var commands=[[String]]()
        model.setSimulationCommandForTesting {args,_,_ in
            let disk=try JSONDecoder().decode(Simulation.self,from:Data(contentsOf:root.appendingPathComponent("session.json")))
            precondition(model.isChangingRoutePlayback && model.busy)
            precondition(disk.isPaused,"Recovery marker must precede device command")
            commands.append(args)
            return CommandResult(data:nil,output:"fixture acknowledged")
        }
        await model.toggleRoutePause()
        precondition(model.simulation!.isPaused && !model.uncertain && !model.isChangingRoutePlayback)
        let frozen=model.simulation!.elapsed()
        precondition(abs(model.simulation!.elapsed(at:Date().addingTimeInterval(300))-frozen)<0.001)
        precondition(commands.last!.contains("coordinate"))
        await model.toggleRoutePause()
        precondition(!model.simulation!.isPaused && !model.uncertain && !model.isChangingRoutePlayback)
        precondition(abs(model.simulation!.elapsed()-frozen)<1)
        let payload=try JSONSerialization.jsonObject(with:Data(contentsOf:path)) as! [String:Any]
        let waypoints=payload["waypoints"] as! [[String:Double]]
        precondition(abs(waypoints[0]["longitude"]!-track.point(at:frozen/200).longitude)<0.000001)
        precondition(commands.last!.contains("route"))
        model.setSimulationCommandForTesting {_,_,_ in throw ConsoleError("fixture disconnected")}
        await model.toggleRoutePause()
        precondition(model.uncertain && model.simulation != nil && !model.isChangingRoutePlayback)
        let count=commands.count
        await model.toggleRoutePause()
        precondition(commands.count == count)
        model.setSimulationCommandForTesting {args,_,_ in precondition(args.contains("clear"));return CommandResult(data:nil,output:"fixture cleared")}
        let cleared=await model.clear()
        precondition(cleared && model.simulation == nil && !FileManager.default.fileExists(atPath:root.appendingPathComponent("session.json").path))
        var picked:Point?
        let map=CoordinateMap(selectedPoint:nil,seed:nil,isEnabled:true) {picked=$0}
        let coordinator=CoordinateMap.Coordinator(map)
        coordinator.select(CLLocationCoordinate2D(latitude:31.23,longitude:121.47))
        precondition(picked == Point(latitude:31.23,longitude:121.47))
        coordinator.select(CLLocationCoordinate2D(latitude:91,longitude:121))
        precondition(picked?.latitude == 31.23)
        coordinator.parent.isEnabled=false
        coordinator.select(CLLocationCoordinate2D(latitude:20,longitude:20))
        precondition(picked?.latitude == 31.23)
        print("PASS: remaining geometry, legacy recovery, frozen clock, resume route, pre-dispatch marker, failure guard, stop/clear. No device commands sent.")
    }
}
