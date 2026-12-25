import GusKit
import SwiftUI

struct StartView: View {
    let autoLogin: AutoLoginStatus
    let ownerAuth: OwnerAuthAvailability
    let onStart: () -> Void
    #if DEBUG
    // Written without "@State" because the newest SDK makes that a macro only Xcode can build.
    private let askingLevel = State(initialValue: AskingLevel(rawValue: CoverController.askingLevel.rawValue) ?? .today)
    #endif

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Gus lock test").font(.largeTitle.bold())
            Text("Start covers every display and opens a plain browser. Give it back, then Touch ID or your Mac password, ends the visit.")
            #if DEBUG
            Text("This is a test build. Every visit ends by itself after 2 minutes.").bold()
            Picker("Cover level behind the password box", selection: askingLevel.projectedValue) {
                ForEach(AskingLevel.allCases, id: \.self) { Text($0.label) }
            }
            .onChange(of: askingLevel.wrappedValue) { _, new in CoverController.askingLevel = NSWindow.Level(rawValue: new.rawValue) }
            #endif
            Text("Gus clears your clipboard for the visit and puts it back afterwards. If macOS asks and you don't let Gus read it, Gus can't put it back.")
            Text("If Gus stops during a visit, it turns the display off and reopens. That only locks your Mac if it asks for a password immediately after the display turns off. Check this in System Settings, Lock Screen.")
            if case .on(let user) = autoLogin {
                Text("Automatic login is on for \(user). Anyone who restarts this Mac skips the password and lands on your desktop. Turn it off in System Settings, Users & Groups, before lending your Mac.")
                    .foregroundStyle(.red)
            }
            if case .unavailable(let why) = ownerAuth {
                Text(why).foregroundStyle(.red)
            }
            Button("Start a visit", action: onStart)
                .keyboardShortcut(.defaultAction)
                .disabled(ownerAuth != .available)
            Text("Escape log: \(EscapeLog.url.path)").font(.footnote).textSelection(.enabled)
        }
        .padding(28)
        .frame(width: 520, alignment: .leading)
    }
}

struct UnlockView: View {
    let onUnlock: () -> Void
    let onNotDoneYet: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            Text("Is that you?").font(.system(size: 48, weight: .bold))
            Text("Gus only moves for the owner. Use Touch ID or your Mac password.").font(.title3)
            Button("Use Touch ID or password", action: onUnlock)
                .keyboardShortcut(.defaultAction)
                .controlSize(.large)
            Button("Not done yet", action: onNotDoneYet)
        }
        .foregroundStyle(Color.gusMocha)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.gusThistle)
    }
}
