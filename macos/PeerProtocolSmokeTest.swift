import Foundation

func runPeerProtocolSmokeTest(at path: String) throws {
    let own = String(repeating: "a", count: 32)
    let remote = String(repeating: "b", count: 32)
    let custom = PetSkin.registerCustom(id: "wheek-parity-test", name: "本机皮肤", baseCoat: "pixel-longhair-cream",
                                        author: nil, furColor: nil, inkColor: nil, eyeColor: nil, body: nil, paw: nil, mouth: nil)
    defer { PetSkin.unregisterCustom(id: custom.id) }

    let local = LocalPeers()
    precondition(LocalPeers.roomAppearance(custom.id).name == "长毛奶油")
    local.payload = { (custom.id, 0, 0, []) }
    let state = local.statePackets()
    precondition(state.contains { $0.hasPrefix("WS1|") && $0.hasSuffix("|pixel-longhair-cream|1") })
    precondition(state.allSatisfy { !$0.contains(custom.id) })
    precondition(!local.trySendInteraction(to: remote, kind: "poke"))

    var sender = LocalPeers.InteractionSender()
    var sent: [String] = []
    func publish(_ message: String) -> Bool { sent.append(message); return true }
    precondition(!sender.send(from: own, to: remote, kind: "poke", now: 1) { _ in false })
    precondition(sender.send(from: own, to: remote, kind: "poke", now: 1, publish: publish))
    precondition(!sender.send(from: own, to: remote, kind: "feed", now: 1.1, publish: publish))
    precondition(sender.send(from: own, to: "*", kind: "feed", now: 1.1, publish: publish))
    precondition(!sender.send(from: own, to: remote, kind: "other", now: 3, publish: publish))
    precondition(sender.send(from: own, to: remote, kind: "feed", now: 3, publish: publish))
    precondition(sent == ["WI1|\(own)|\(remote)|1|poke", "WI1|\(own)|*|2|feed", "WI1|\(own)|\(remote)|3|feed"])

    var peers: [String: LocalPeers.Peer] = [:]
    let input = try String(contentsOfFile: path, encoding: .utf8)
    var rows = 0
    for line in input.split(whereSeparator: \.isNewline) where !line.hasPrefix("#") {
        let fields = line.split(separator: " ")
        guard fields.count == 3 else { fatalError("Invalid peer fixture row: \(line)") }
        let message = String(fields[0])
        var interaction = "-"
        if RoomTransport.validPlaintext(message) {
            LocalPeers.apply(bytes: Array(message.utf8), ownID: own, now: 1, peers: &peers) { name, kind in
                precondition(name == "小猪")
                interaction = kind
            }
        }
        guard peers[remote]?.skin == String(fields[1]), interaction == String(fields[2]) else {
            fatalError("Unexpected peer state for \(line)")
        }
        rows += 1
    }
    precondition(rows > 0)
    print("Passed \(rows) shared peer cases and outgoing room messages")
}
