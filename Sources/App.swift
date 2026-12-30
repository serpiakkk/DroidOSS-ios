// Port para iOS de droidOSS (https://github.com/kakashi812/droidOSS). Licencia GPL-3.0.
import SwiftUI
import Network
import Combine
import UIKit

@main
struct DroidOSSApp: App {
    var body: some Scene { WindowGroup { ContentView().preferredColorScheme(.dark) } }
}

final class Pad: ObservableObject {
    @Published var status = "Desconectado"
    @Published var active = false
    var buttons: UInt16 = 0
    var lt: UInt8 = 0, rt: UInt8 = 0
    var lx: Int16 = 0, ly: Int16 = 0, rx: Int16 = 0, ry: Int16 = 0
    private var conn: NWConnection?
    private var timer: Timer?
    private var slot: UInt8 = 0xFF
    private var seq: UInt32 = 0
    private var ticks = 0

    func connect(_ host: String) {
        disconnect()
        active = true; status = "Conectando…"
        ticks = 0
        openConnection(host)
        let t = Timer(timeInterval: 1.0 / 125, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        UIApplication.shared.isIdleTimerDisabled = true
    }

    private func openConnection(_ host: String) {
        let c = NWConnection(host: NWEndpoint.Host(host), port: 27500, using: .udp)
        conn = c
        c.stateUpdateHandler = { [weak self, weak c] state in
            guard let self, let c, self.conn === c else { return }
            switch state {
            case .failed, .waiting:
                self.slot = 0xFF
                self.status = "Reconectando…"
                self.conn = nil
                c.cancel()
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
                    guard let self, self.active, self.conn == nil else { return }
                    self.openConnection(host)
                }
            default: break
            }
        }
        c.start(queue: .main)
        receive(c)
    }

    func disconnect() {
        timer?.invalidate(); timer = nil
        if let c = conn, slot != 0xFF {
            reset()
            c.send(content: input(), completion: .idempotent)
            c.send(content: Data([0xDA, 1, 4, slot]), completion: .contentProcessed { _ in c.cancel() })
        } else { conn?.cancel() }
        conn = nil; slot = 0xFF; active = false; status = "Desconectado"
        reset()
        UIApplication.shared.isIdleTimerDisabled = false
    }

    private func reset() { buttons = 0; lt = 0; rt = 0; lx = 0; ly = 0; rx = 0; ry = 0 }

    private func tick() {
        guard let c = conn, case .ready = c.state else { return }
        // Repeat HELLO occasionally so a restarted server can assign a slot again.
        if ticks == 0 { c.send(content: Data([0xDA, 1, 2, 0xFF]), completion: .idempotent) }
        if slot != 0xFF { c.send(content: input(), completion: .idempotent) }
        ticks = (ticks + 1) % (slot == 0xFF ? 25 : 125)
    }

    private func input() -> Data {
        seq &+= 1
        var d = Data([0xDA, 1, 1, slot])
        func put<T: FixedWidthInteger>(_ v: T) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        put(seq); put(buttons); put(lt); put(rt); put(lx); put(ly); put(rx); put(ry)
        return d
    }

    private func receive(_ c: NWConnection) {
        c.receiveMessage { [weak self] data, _, _, error in
            guard let self, self.conn === c else { return }
            if let d = data, d.count == 4, d.prefix(3) == Data([0xDA, 1, 3]), let pad = d.last {
                if pad == 0xFF { self.disconnect(); self.status = "Servidor lleno"; return }
                guard pad < 4 else { return }
                self.slot = pad
                self.status = "Conectado: mando \(pad + 1)"
            }
            if error == nil { self.receive(c) }
            // A failed UDP connection is recreated by the state handler.
        }
    }
}

struct Key: View {
    let title: String
    var size: CGFloat = 46
    let action: (Bool) -> Void
    @State private var down = false
    var body: some View {
        Text(title).font(.headline)
            .frame(width: size, height: size)
            .background(Circle().fill(Color.white.opacity(down ? 0.45 : 0.15)))
            .contentShape(Circle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { _ in if !down { down = true; action(true) } }
                .onEnded { _ in down = false; action(false) })
    }
}

struct Stick: View {
    let move: (Int16, Int16) -> Void
    @State private var knob = CGSize.zero
    private let r: CGFloat = 55
    var body: some View {
        ZStack {
            Circle().fill(Color.white.opacity(0.1))
            Circle().fill(Color.white.opacity(0.35)).frame(width: 50, height: 50).offset(knob)
        }
        .frame(width: r * 2, height: r * 2)
        .contentShape(Circle())
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { g in
                var x = g.location.x - r, y = g.location.y - r
                let len = max(r, (x * x + y * y).squareRoot())
                x /= len; y /= len
                knob = CGSize(width: x * r, height: y * r)
                move(Int16(x * 32767), Int16(-y * 32767))
            }
            .onEnded { _ in knob = .zero; move(0, 0) })
    }
}

struct ContentView: View {
    @StateObject private var pad = Pad()
    @AppStorage("host") private var host = ""
    @Environment(\.scenePhase) private var phase

    private func key(_ t: String, _ mask: UInt16) -> Key {
        Key(title: t) { down in
            if down { pad.buttons |= mask } else { pad.buttons &= ~mask }
        }
    }

    private func cross(_ top: Key, _ left: Key, _ right: Key, _ bottom: Key) -> some View {
        VStack(spacing: 0) { top; HStack(spacing: 40) { left; right }; bottom }
    }

    var body: some View {
        Group {
            if pad.active { controller } else { connectScreen }
        }
        .onChange(of: phase) { p in if p == .background { pad.disconnect() } }
    }

    private var connectScreen: some View {
        VStack(spacing: 16) {
            Text("droidOSS").font(.largeTitle.bold())
            TextField("IP de la PC (ej. 192.168.1.10)", text: $host)
                .keyboardType(.numbersAndPunctuation)
                .textFieldStyle(.roundedBorder)
                .frame(maxWidth: 320)
            Button("Conectar") { pad.connect(host.trimmingCharacters(in: .whitespaces)) }
                .buttonStyle(.borderedProminent)
                .disabled(host.isEmpty)
            Text(pad.status).foregroundStyle(.secondary)
        }
    }

    private var controller: some View {
        HStack {
            VStack {
                HStack { Key(title: "LT") { pad.lt = $0 ? 255 : 0 }; key("LB", 0x0100) }
                Stick { pad.lx = $0; pad.ly = $1 }
                cross(key("▲", 0x0001), key("◀", 0x0004), key("▶", 0x0008), key("▼", 0x0002))
            }
            Spacer()
            VStack(spacing: 12) {
                Text(pad.status).font(.caption)
                HStack { key("⧉", 0x0020); key("◎", 0x0400); key("☰", 0x0010) }
                HStack { key("L3", 0x0040); key("R3", 0x0080) }
                Button("Salir") { pad.disconnect() }
            }
            Spacer()
            VStack {
                HStack { key("RB", 0x0200); Key(title: "RT") { pad.rt = $0 ? 255 : 0 } }
                cross(key("Y", 0x8000), key("X", 0x4000), key("B", 0x2000), key("A", 0x1000))
                Stick { pad.rx = $0; pad.ry = $1 }
            }
        }
        .padding(.horizontal)
    }
}
