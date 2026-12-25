import AppKit
import GusKit
import SwiftUI

@MainActor
final class StartModel: ObservableObject {
    @Published var autoLogin = AutoLoginStatus.off
    @Published var ownerAuth = OwnerAuthAvailability.available
    @Published var isReading = false
    @Published var isAwake = false
    var onStart: () -> Void = {}

    /// Asks macOS again every time the window comes up, because the owner may have changed a setting.
    func refresh() {
        autoLogin = AutoLogin.read()
        ownerAuth = OwnerAuth.checkNow()
    }

    var warning: String? {
        if case .unavailable(let why) = ownerAuth { return why }
        if case .on(let user) = autoLogin {
            return "Automatic login is on for \(user), so anyone who restarts this Mac lands on your desktop. Turn it off in System Settings, Users & Groups, before you lend it."
        }
        return nil
    }
}

/// The window Gus opens with. "Hand it over" makes it grow until it covers everything.
struct StartScreen: View {
    static let size = CGSize(width: 920, height: 580)

    @ObservedObject var model: StartModel
    let gus: Gus
    let stage: StageView
    #if DEBUG
    // Written without "@State" because the newest SDK makes that a macro only Xcode can build.
    private let askingLevel = State(initialValue: AskingLevel(rawValue: CoverController.askingLevel.rawValue) ?? .today)
    #endif

    init(model: StartModel, gus: Gus, stage: StageView) {
        self.model = model
        self.gus = gus
        self.stage = stage
    }

    static func scene(awake: Bool, reading: Bool) -> (CGSize) -> StageScene {
        { size in
            // He steps aside while there's something to read.
            StageScene(shot: Shot(x: size.width * (reading ? 0.79 : 0.725), floor: reading ? 110 : 78, scale: reading ? 112 : 152,
                                  turn: 0.04, yaw: -0.3, pitch: 0.15, background: Brand.thistle),
                       pose: awake || reading ? .awake : .asleep, refusals: ["Mm?", "He’s comfy.", "Still comfy."])
        }
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Stage(view: stage, scene: Self.scene(awake: model.isAwake, reading: model.isReading))
            Group {
                if model.isReading { reading } else { welcome }
            }
            .padding(.leading, 56)
            .frame(maxHeight: .infinity)
            .transition(.opacity.animation(.easeOut(duration: 0.18)))
            QuipBubble(gus: gus, width: Self.size.width)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .foregroundStyle(Color.gusMocha)
        .tint(.gusMocha)
        .ignoresSafeArea()
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 0) {
            Headline(lines: ["Someone", "borrowing", "your Mac?"], size: 68, delay: 0.1).thud(gus, 0)
            Group {
                if let warning = model.warning {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Image(systemName: "exclamationmark.triangle.fill").accessibilityLabel("Warning")
                        Text(warning).fixedSize(horizontal: false, vertical: true)
                    }
                    .font(Brand.font(15, .semibold))
                    .padding(16)
                    .background(Color.gusPink, in: .rect(cornerRadius: 20))
                    .frame(width: 400, alignment: .leading)
                } else {
                    Text("They get a clean browser. Gus sits on everything else until you’re back.")
                        .font(Brand.font(20))
                        .lineSpacing(4)
                        .frame(width: 360, alignment: .leading)
                }
            }
            .padding(.top, 24)
            .arrives(0.35).thud(gus, 1)
            HStack(spacing: 12) {
                Button("Hand it over", action: model.onStart)
                    .buttonStyle(PillButton())
                    .keyboardShortcut(.defaultAction)
                    .disabled(model.ownerAuth != .available)
                    .onHover { model.isAwake = $0 }
                Button("Good to know") { withAnimation { model.isReading = true } }
                    .buttonStyle(PillButton(kind: .quiet))
            }
            .padding(.top, 28)
            .arrives(0.43).thud(gus, 2)
            Text(footnote)
                .font(Brand.font(14))
                .lineSpacing(3)
                .frame(width: 340, alignment: .leading)
                .padding(.top, 20)
                .arrives(0.51).thud(gus, 3)
        }
    }

    private var footnote: String {
        #if DEBUG
        "This is a test build: every visit ends by itself after 2 minutes. For people you trust. For a stranger, use a Mac guest account."
        #else
        "For people you trust. Lending to a stranger? Use a Mac guest account."
        #endif
    }

    private var reading: some View {
        VStack(alignment: .leading, spacing: 20) {
            Headline(lines: ["Good to know"], size: 40)
            VStack(alignment: .leading, spacing: 16) {
                fact("Your clipboard", "Gus clears it for the visit and puts it back afterwards. If macOS asks and you don’t let him read it, he can’t put it back.")
                fact("If Gus stops", "He turns the display off and reopens. That only locks your Mac if it asks for a password immediately after the display turns off. Check this in System Settings, Lock Screen.")
                fact("What he saw", "Gus keeps a log of anything that tried to get past him, but never the pages your guest visits: \(EscapeLog.url.path)")
                #if DEBUG
                fact("Test build", "Every visit ends by itself after 2 minutes.")
                Picker("Cover level behind the password box", selection: askingLevel.projectedValue) {
                    ForEach(AskingLevel.allCases, id: \.self) { Text($0.label) }
                }
                .font(Brand.font(13))
                .onChange(of: askingLevel.wrappedValue) { _, new in CoverController.askingLevel = NSWindow.Level(rawValue: new.rawValue) }
                #endif
            }
            .arrives(0.12)
            Button("Got it") { withAnimation { model.isReading = false } }
                .buttonStyle(PillButton(height: 46))
                .keyboardShortcut(.defaultAction)
                .arrives(0.2)
        }
        .frame(width: 430, alignment: .leading)
    }

    private func fact(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(Brand.font(15, .bold))
            Text(text).font(Brand.font(14)).lineSpacing(2).textSelection(.enabled)
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}
