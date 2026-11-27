import SwiftUI

struct LockView: View {
    @EnvironmentObject private var appState: AppState
    @AppStorage(Prefs.Key.biometrics) private var biometrics = true

    @State private var entered = ""
    @State private var shakes: CGFloat = 0
    @State private var failedAttempts = 0

    private var biometricSymbol: String? {
        biometrics ? PasscodeManager.biometricSymbol : nil
    }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            VStack(spacing: 26) {
                Spacer()
                AppLogo(size: 72)
                Text("Enter Passcode")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.white)
                PasscodeDots(filled: entered.count)
                    .modifier(ShakeEffect(animatableData: shakes))
                Text(failedAttempts > 0 ? "Wrong passcode. Try again." : " ")
                    .font(.footnote)
                    .foregroundStyle(Theme.recordRed)
                Spacer()
                PasscodePad(biometricSymbol: biometricSymbol,
                            onDigit: append,
                            onDelete: { if !entered.isEmpty { entered.removeLast() } },
                            onBiometric: { Task { await tryBiometrics() } })
                Spacer()
            }
        }
        .task {
            if biometrics { await tryBiometrics() }
        }
    }

    private func append(_ digit: Int) {
        guard entered.count < PasscodeManager.length else { return }
        entered.append(String(digit))
        guard entered.count == PasscodeManager.length else { return }

        if PasscodeManager.verify(entered) {
            Haptics.tick()
            appState.unlock()
        } else {
            failedAttempts += 1
            Haptics.error()
            withAnimation(.linear(duration: 0.4)) { shakes += 1 }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { entered = "" }
        }
    }

    @MainActor
    private func tryBiometrics() async {
        if await PasscodeManager.authenticateWithBiometrics() {
            appState.unlock()
        }
    }
}

struct PasscodeSetupView: View {
    var onComplete: (Bool) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var firstEntry: String?
    @State private var entered = ""
    @State private var shakes: CGFloat = 0
    @State private var mismatch = false

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.background.ignoresSafeArea()
                VStack(spacing: 26) {
                    Spacer()
                    Image(systemName: "lock.fill")
                        .font(.system(size: 36))
                        .foregroundStyle(Theme.gold)
                    Text(firstEntry == nil ? "Create a \(PasscodeManager.length)-digit passcode" : "Enter it again to confirm")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.white)
                    PasscodeDots(filled: entered.count)
                        .modifier(ShakeEffect(animatableData: shakes))
                    Text(mismatch ? "Passcodes didn't match. Start again." : " ")
                        .font(.footnote)
                        .foregroundStyle(Theme.recordRed)
                    Spacer()
                    PasscodePad(biometricSymbol: nil,
                                onDigit: append,
                                onDelete: { if !entered.isEmpty { entered.removeLast() } })
                    Spacer()
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        onComplete(false)
                        dismiss()
                    }
                }
            }
        }
        .interactiveDismissDisabled()
    }

    private func append(_ digit: Int) {
        guard entered.count < PasscodeManager.length else { return }
        entered.append(String(digit))
        guard entered.count == PasscodeManager.length else { return }

        let code = entered
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            if let first = firstEntry {
                if first == code {
                    PasscodeManager.set(code)
                    Haptics.stop()
                    onComplete(true)
                    dismiss()
                } else {
                    mismatch = true
                    firstEntry = nil
                    entered = ""
                    Haptics.error()
                    withAnimation(.linear(duration: 0.4)) { shakes += 1 }
                }
            } else {
                mismatch = false
                firstEntry = code
                entered = ""
            }
        }
    }
}

struct PasscodeDots: View {
    let filled: Int
    var length = PasscodeManager.length

    var body: some View {
        HStack(spacing: 20) {
            ForEach(0..<length, id: \.self) { index in
                Circle()
                    .fill(index < filled ? Theme.gold : Color.clear)
                    .overlay(Circle().stroke(Theme.gold, lineWidth: 1.5))
                    .frame(width: 14, height: 14)
            }
        }
    }
}

struct PasscodePad: View {
    var biometricSymbol: String?
    var onDigit: (Int) -> Void
    var onDelete: () -> Void
    var onBiometric: () -> Void = {}

    private let rows = [[1, 2, 3], [4, 5, 6], [7, 8, 9]]
    private let keySize: CGFloat = 76

    var body: some View {
        VStack(spacing: 16) {
            ForEach(rows, id: \.self) { row in
                HStack(spacing: 24) {
                    ForEach(row, id: \.self) { digitKey($0) }
                }
            }
            HStack(spacing: 24) {
                if let symbol = biometricSymbol {
                    Button(action: onBiometric) {
                        Image(systemName: symbol)
                            .font(.system(size: 30))
                            .foregroundStyle(Theme.gold)
                            .frame(width: keySize, height: keySize)
                    }
                } else {
                    Color.clear.frame(width: keySize, height: keySize)
                }
                digitKey(0)
                Button(action: onDelete) {
                    Image(systemName: "delete.left")
                        .font(.system(size: 24))
                        .foregroundStyle(.white)
                        .frame(width: keySize, height: keySize)
                }
            }
        }
    }

    private func digitKey(_ digit: Int) -> some View {
        Button {
            onDigit(digit)
        } label: {
            Text("\(digit)")
                .font(.system(size: 32, weight: .medium, design: .rounded))
                .foregroundStyle(.white)
                .frame(width: keySize, height: keySize)
                .background(Circle().fill(Color.white.opacity(0.08)))
                .overlay(Circle().stroke(Theme.gold.opacity(0.3), lineWidth: 1))
        }
    }
}

struct ShakeEffect: GeometryEffect {
    var travel: CGFloat = 10
    var animatableData: CGFloat

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: travel * sin(animatableData * .pi * 4), y: 0))
    }
}
