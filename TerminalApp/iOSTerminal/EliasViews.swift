import SwiftUI
import SwiftTerm
import UIKit

struct OpenSession: Identifiable {
    let id = UUID()
    let host: HostRow
    let info: SSHConnectionInfo
}

@MainActor
final class SessionStore: ObservableObject {
    @Published var sessions: [OpenSession] = []
    @Published var activeID: UUID?
    @Published var broadcast = false {
        didSet { BroadcastHub.shared.enabled = broadcast }
    }

    func open(host: HostRow, creds: CredRow) {
        let info = SSHConnectionInfo(host: host.host, port: host.port, username: host.user, password: creds.password ?? "")
        let s = OpenSession(host: host, info: info)
        sessions.append(s)
        activeID = s.id
    }

    func close(_ id: UUID) {
        sessions.removeAll { $0.id == id }
        if activeID == id { activeID = sessions.last?.id }
    }
}

// MARK: - Root

struct EliasRootView: View {
    @ObservedObject var api = EliasAPI.shared

    var body: some View {
        Group {
            if api.loggedIn { SessionScreen() } else { LoginScreen() }
        }
        .preferredColorScheme(.dark)
        .environment(\.layoutDirection, .rightToLeft)
        .task {
            if !api.loggedIn { await api.bootCheck() }
        }
    }
}

// MARK: - Login

struct LoginScreen: View {
    @ObservedObject var api = EliasAPI.shared
    @State private var password = ""
    @State private var busy = false

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.04, green: 0.05, blue: 0.08), Color(red: 0.02, green: 0.02, blue: 0.03)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            VStack(alignment: .leading, spacing: 16) {
                Text("EliasSSH")
                    .font(.system(size: 32, weight: .bold))
                    .foregroundStyle(LinearGradient(colors: [Color(red: 0.49, green: 0.36, blue: 1), Color(red: 0.13, green: 0.83, blue: 0.93)], startPoint: .leading, endPoint: .trailing))
                Text("ترمینال ابری شما")
                    .font(.subheadline)
                    .foregroundColor(.gray)

                VStack(alignment: .leading, spacing: 6) {
                    Text("آدرس سرور").font(.caption).foregroundColor(.gray)
                    TextField("https://ssh.uploadiranelias.site", text: $api.server)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .environment(\.layoutDirection, .leftToRight)
                        .padding(12)
                        .background(Color.white.opacity(0.06))
                        .cornerRadius(12)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("رمز").font(.caption).foregroundColor(.gray)
                    SecureField("رمز", text: $password)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .environment(\.layoutDirection, .leftToRight)
                        .padding(12)
                        .background(Color.white.opacity(0.06))
                        .cornerRadius(12)
                        .onSubmit { submit() }
                }

                if !api.errorText.isEmpty {
                    Text(api.errorText).font(.footnote).foregroundColor(.red)
                }

                Button(action: submit) {
                    HStack {
                        if busy { ProgressView().tint(.white) }
                        Text(busy ? "در حال ورود…" : "ورود")
                            .fontWeight(.bold)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(
                        LinearGradient(colors: [Color(red: 0.49, green: 0.36, blue: 1), Color(red: 0.13, green: 0.83, blue: 0.93)], startPoint: .leading, endPoint: .trailing)
                    )
                    .foregroundColor(.white)
                    .cornerRadius(13)
                }
                .disabled(busy || password.isEmpty)

                Text("سرورها، کلیدها و تنظیمات روی سرور ذخیره می‌شوند؛ با هر نصب مجدد فقط وارد شو.")
                    .font(.caption2)
                    .foregroundColor(.gray)
                    .padding(.top, 4)
            }
            .padding(24)
        }
    }

    private func submit() {
        guard !busy, !password.isEmpty else { return }
        busy = true
        Task {
            await api.login(password: password)
            busy = false
        }
    }
}

// MARK: - Sessions

struct SessionScreen: View {
    @ObservedObject var api = EliasAPI.shared
    @StateObject private var store = SessionStore()
    @State private var showHosts = false
    @State private var confirmBroadcast = false

    var body: some View {
        VStack(spacing: 0) {
            topBar
            ZStack {
                Color.black
                if store.sessions.isEmpty {
                    VStack(spacing: 12) {
                        Text("سروری انتخاب نشده").foregroundColor(.gray)
                        Button("انتخاب سرور") { showHosts = true }
                            .padding(.horizontal, 18).padding(.vertical, 10)
                            .background(Color(red: 0.49, green: 0.36, blue: 1))
                            .foregroundColor(.white)
                            .cornerRadius(12)
                    }
                } else {
                    TerminalGrid(store: store)
                }
            }
            KeyBar(store: store)
        }
        .background(Color.black.ignoresSafeArea())
        .sheet(isPresented: $showHosts) {
            HostListSheet(api: api, store: store)
        }
        .alert("ارسال به همه", isPresented: $confirmBroadcast) {
            Button("فعال کن", role: .destructive) { store.broadcast = true }
            Button("انصراف", role: .cancel) {}
        } message: {
            Text("هر دستوری که تایپ کنی در همه پنجره‌های باز اجرا می‌شود.")
        }
    }

    private var topBar: some View {
        HStack(spacing: 8) {
            Button { showHosts = true } label: {
                Image(systemName: "server.rack").font(.system(size: 15, weight: .semibold))
            }
            .padding(8)
            .background(Color.white.opacity(0.08))
            .cornerRadius(9)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(store.sessions) { s in
                        HStack(spacing: 6) {
                            Text(s.host.name).font(.caption).lineLimit(1)
                            Button { store.close(s.id) } label: {
                                Image(systemName: "xmark").font(.system(size: 9, weight: .bold))
                            }
                        }
                        .padding(.horizontal, 10).padding(.vertical, 7)
                        .background(s.id == store.activeID ? Color(red: 0.49, green: 0.36, blue: 1).opacity(0.35) : Color.white.opacity(0.07))
                        .cornerRadius(10)
                        .onTapGesture { store.activeID = s.id }
                        .environment(\.layoutDirection, .leftToRight)
                    }
                }
            }

            Button {
                if store.broadcast { store.broadcast = false }
                else if store.sessions.count < 2 { api.errorText = "" }
                else { confirmBroadcast = true }
            } label: {
                Image(systemName: "antenna.radiowaves.left.and.right")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(store.broadcast ? .orange : .white)
            }
            .padding(8)
            .background(store.broadcast ? Color.orange.opacity(0.2) : Color.white.opacity(0.08))
            .cornerRadius(9)

            Button { api.logout() } label: {
                Image(systemName: "rectangle.portrait.and.arrow.right").font(.system(size: 14, weight: .semibold))
            }
            .padding(8)
            .background(Color.white.opacity(0.08))
            .cornerRadius(9)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .background(Color(red: 0.045, green: 0.05, blue: 0.075))
    }
}

// MARK: - Host sheet

struct HostListSheet: View {
    @ObservedObject var api: EliasAPI
    @ObservedObject var store: SessionStore
    @Environment(\.dismiss) private var dismiss
    @State private var errorText = ""
    @State private var busyID: Int?

    var body: some View {
        NavigationView {
            List {
                ForEach(grouped, id: \.0) { group in
                    Section(header: Text(group.0)) {
                        ForEach(group.1) { h in
                            Button { open(h) } label: {
                                HStack(spacing: 10) {
                                    Text(h.flag ?? "🖥").font(.title3)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(h.name).foregroundColor(.white)
                                        Text("\(h.host):\(String(h.port))").font(.caption).foregroundColor(.gray)
                                            .environment(\.layoutDirection, .leftToRight)
                                    }
                                    Spacer()
                                    if busyID == h.id { ProgressView() }
                                }
                            }
                        }
                    }
                }
                if !errorText.isEmpty {
                    Text(errorText).foregroundColor(.red).font(.footnote)
                }
            }
            .navigationTitle("سرورها")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("بستن") { dismiss() }
                }
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        Task { try? await api.refreshHosts() }
                    } label: { Image(systemName: "arrow.clockwise") }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private var grouped: [(String, [HostRow])] {
        var order: [String] = []
        var map: [String: [HostRow]] = [:]
        for h in api.hosts {
            let g = (h.grp?.isEmpty == false) ? h.grp! : "بدون گروه"
            if map[g] == nil { order.append(g) }
            map[g, default: []].append(h)
        }
        return order.map { ($0, map[$0] ?? []) }
    }

    private func open(_ h: HostRow) {
        guard busyID == nil else { return }
        busyID = h.id
        errorText = ""
        Task {
            do {
                let c = try await api.creds(h.id)
                store.open(host: h, creds: c)
                busyID = nil
                dismiss()
            } catch {
                busyID = nil
                errorText = error.localizedDescription
            }
        }
    }
}

// MARK: - Key bar

private struct TermKey: Identifiable {
    let label: String
    let seq: String
    var id: String { label }
}

struct KeyBar: View {
    @ObservedObject var store: SessionStore
    private let keys: [TermKey] = [
        TermKey(label: "Esc", seq: "\u{1b}"),
        TermKey(label: "Ctrl-C", seq: "\u{03}"),
        TermKey(label: "Tab", seq: "\t"),
        TermKey(label: "↑", seq: "\u{1b}[A"),
        TermKey(label: "↓", seq: "\u{1b}[B"),
        TermKey(label: "←", seq: "\u{1b}[D"),
        TermKey(label: "→", seq: "\u{1b}[C"),
        TermKey(label: "Ctrl-D", seq: "\u{04}"),
        TermKey(label: "Ctrl-L", seq: "\u{0c}"),
    ]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(keys) { k in
                    Button(k.label) {
                        guard let id = store.activeID else { return }
                        BroadcastHub.shared.sendTo(id, text: k.seq)
                    }
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .foregroundColor(.white)
                    .padding(.horizontal, 10).padding(.vertical, 7)
                    .background(Color.white.opacity(0.08))
                    .cornerRadius(8)
                    .environment(\.layoutDirection, .leftToRight)
                }
            }
            .padding(.horizontal, 8).padding(.vertical, 6)
        }
        .background(Color(red: 0.045, green: 0.05, blue: 0.075))
    }
}

// MARK: - Terminal grid (UIKit managed for stable sessions)

final class EliasTerminalController: UIViewController {
    let terminalView = SshTerminalView(frame: .zero)
    var paneID = UUID()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        terminalView.backgroundColor = .black
        terminalView.nativeBackgroundColor = .black
        terminalView.contentInsetAdjustmentBehavior = .never
        terminalView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(terminalView)
        NSLayoutConstraint.activate([
            terminalView.topAnchor.constraint(equalTo: view.topAnchor),
            terminalView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            terminalView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            terminalView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }

    func open(_ info: SSHConnectionInfo) {
        loadViewIfNeeded()
        terminalView.paneID = paneID
        terminalView.configure(connectionInfo: info)
    }

    func close() {
        terminalView.disconnectSSH()
    }
}

final class TerminalGridController: UIViewController {
    private var panes: [UUID: EliasTerminalController] = [:]
    private var order: [UUID] = []
    private var activeID: UUID?

    func sync(_ store: SessionStore) {
        let ids = Set(store.sessions.map { $0.id })
        for id in Array(panes.keys) where !ids.contains(id) {
            if let c = panes.removeValue(forKey: id) {
                c.willMove(toParent: nil)
                c.view.removeFromSuperview()
                c.removeFromParent()
                BroadcastHub.shared.unregister(id: id)
            }
        }
        for s in store.sessions where panes[s.id] == nil {
            let c = EliasTerminalController()
            c.paneID = s.id
            addChild(c)
            view.addSubview(c.view)
            c.didMove(toParent: self)
            c.open(s.info)
            panes[s.id] = c
            BroadcastHub.shared.register(id: s.id, view: c.terminalView)
        }
        order = store.sessions.map { $0.id }
        activeID = store.activeID
        view.setNeedsLayout()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let b = view.bounds
        let landscape = b.width > b.height
        var visible: [UUID] = []
        if landscape, order.count > 1 {
            var first = Array(order.prefix(2))
            if let a = activeID, !first.contains(a) { first[1] = a }
            visible = first
        } else if let a = activeID {
            visible = [a]
        }
        for (id, c) in panes { c.view.isHidden = !visible.contains(id) }
        if visible.count == 1, let id = visible.first, let c = panes[id] {
            c.view.frame = b
        } else if visible.count >= 2, let a = panes[visible[0]], let c2 = panes[visible[1]] {
            let w = (b.width - 2) / 2
            a.view.frame = CGRect(x: 0, y: 0, width: w, height: b.height)
            c2.view.frame = CGRect(x: w + 2, y: 0, width: b.width - w - 2, height: b.height)
        }
    }
}

struct TerminalGrid: UIViewControllerRepresentable {
    @ObservedObject var store: SessionStore

    func makeUIViewController(context: Context) -> TerminalGridController {
        let c = TerminalGridController()
        c.sync(store)
        return c
    }

    func updateUIViewController(_ c: TerminalGridController, context: Context) {
        c.sync(store)
    }
}
