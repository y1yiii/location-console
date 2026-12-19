import Foundation

enum PaceInputError:LocalizedError {
    case format, durationRange
    var errorDescription:String? {
        switch self {
        case .format: return "配速请输入 分:秒，例如 5:30 /km；秒数需小于 60"
        case .durationRange: return "按此配速，路线时长需在 1 秒至 24 小时内"
        }
    }
}

func parsePaceInput(_ text:String)throws->Double {
    let parts=text.trimmingCharacters(in:.whitespacesAndNewlines)
        .split(separator:":",omittingEmptySubsequences:false)
    guard parts.count == 2, !parts[0].isEmpty, (1...2).contains(parts[1].count),
          parts.allSatisfy({ $0.utf8.allSatisfy { (48...57).contains($0) } }),
          let minutes=Double(parts[0]),let seconds=Double(parts[1]), seconds < 60 else {
        throw PaceInputError.format
    }
    let result=minutes*60+seconds
    guard result.isFinite,result > 0 else {throw PaceInputError.format}
    return result
}

@MainActor extension AppModel {
    var paceInputText:String {
        paceDraft ?? paceSecondsPerKM.map(durationInput) ?? ""
    }
    private func durationForPace(_ text:String)throws->Double {
        let pace=try parsePaceInput(text)
        guard let route,route.distance.isFinite,route.distance > 0 else {
            throw PaceInputError.durationRange
        }
        let total=pace*route.distance/1000
        guard total.isFinite,(1...86400).contains(total) else {throw PaceInputError.durationRange}
        return total
    }
    var paceInputInvalid:Bool {
        guard route != nil,let paceDraft else {return false}
        return (try? durationForPace(paceDraft)) == nil
    }
    var timingInputError:String? {
        guard route != nil else {return nil}
        if let paceDraft {
            do { _=try durationForPace(paceDraft) }
            catch {return error.localizedDescription}
        } else if duration == nil {
            return "请输入有效时长，例如 22:19 或 1339"
        }
        return nil
    }
    func setPaceInput(_ text:String) {
        guard !busy,simulation == nil,route != nil else {return}
        // durationText's observer clears the draft for edits from every other source.
        // Store this draft last so a partial input remains editable without feeding back.
        if let total=try? durationForPace(text) {durationText=durationInput(total)}
        else {durationText=""}
        paceDraft=text
    }
}
