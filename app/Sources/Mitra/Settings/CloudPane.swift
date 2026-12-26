import SwiftUI
import MitraCore

struct CloudPane: View {
  let model: SettingsModel
  @Bindable var cloud: MitraCloud
  @State private var email = ""
  @State private var password = ""
  @State var register = false

  private var address: String { email.trimmingCharacters(in: .whitespacesAndNewlines) }
  private var valid: Bool { EmailConfirmation.validAddress(address) }
  @State private var requested = ""
  @State private var sentAt: Date?

  var body: some View {
    Form {
      Section {
        if cloud.signedIn {
          LabeledContent(cloud.email) {
            Button("Sign out") { cloud.perform { await cloud.signOut() } }
          }.help("Mitra signs out when you quit.")
        } else {
          TextField("Email", text: $email).textContentType(.emailAddress)
            .onChange(of: email) { cloud.clearStatus() }
          SecureField("Password", text: $password)
            .textContentType(register ? .newPassword : .password)
            .onSubmit { signIn() }
          HStack(spacing: 12) {
            Button(register ? "Create account" : "Sign in", action: signIn)
              .buttonStyle(.borderedProminent).disabled(address.isEmpty || password.isEmpty)
            Button(register ? "Back to sign in" : "Create an account") {
              password = ""
              cloud.clearStatus()
              register.toggle()
            }.buttonStyle(.link)
            Spacer()
            if cloud.busy { ProgressView().controlSize(.small).accessibilityLabel("Signing in") }
          }
          if !register && valid {
            let waiting = requested == address && sentAt != nil
            Button("Resend confirmation email") {
              let destination = address
              cloud.perform {
                let result = try await cloud.resendConfirmation(destination)
                requested = destination
                sentAt = .now
                return result
              }
            }
            .disabled(waiting)
            .help(waiting ? "Wait a minute before requesting another link." : "Open the newest email to confirm this address.")
          }
        }
        if !cloud.status.isEmpty {
          Text(cloud.status).font(.callout).fixedSize(horizontal: false, vertical: true)
            .onAppear { AccessibilityNotification.Announcement(cloud.status).post() }
        }
      }
      if cloud.signedIn {
        Section {
          Toggle("Use hosted Sarvam for questions", isOn:$cloud.hosted)
        } footer: {
          Text("Approved accounts only. Sends your question to Render and Sarvam.")
        }
        Section {
          HStack {
            Button("Save to cloud") { cloud.perform { try await cloud.save(model.store) } }
            Button("Restore on this Mac") { cloud.perform { try await cloud.restore(model.store) } }
          }
        } header: { Text("Model and voice") } footer: {
          Text("Restoring replaces your model and voice on this Mac.")
        }
      }
      Section {
        if cloud.examples.isEmpty {
          example("Show me Saturn in 3D.")
          example("Show me how the Moon orbits Earth in Hindi.")
        } else {
          ForEach(cloud.examples) { item in
            example(item.prompt)
          }
        }
        Button { cloud.perform { try await cloud.loadExamples() } } label: {
          Text(cloud.examples.isEmpty ? "Load shared examples" : "Refresh examples")
        }
      } header: { Text(cloud.examples.isEmpty ? "Built-in examples" : "Shared library") }
    }
    .disabled(cloud.busy)
    .task(id: sentAt) {
      guard let sentAt else { return }
      do {
        try await Task.sleep(for: .seconds(max(0, 60 + sentAt.timeIntervalSinceNow)))
        if !Task.isCancelled { self.sentAt = nil }
      } catch {}
    }
    .onDisappear { password = "" }
  }

  private func example(_ prompt: String) -> some View {
    Button { cloud.compose(prompt) } label: {
      HStack(spacing: 12) {
        Text(verbatim: prompt).fixedSize(horizontal: false, vertical: true)
        Spacer(minLength: 6)
        Image(systemName: "arrow.up.right").foregroundStyle(.secondary)
      }
      .padding(.vertical, 3)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityLabel(prompt)
    .accessibilityHint("Opens this prompt as an editable draft")
    .help("Edit in the launcher before sending")
  }

  private func signIn() {
    guard !email.isEmpty, !password.isEmpty, !cloud.busy else { return }
    let destination = address
    let creating = register
    let secret = password
    if valid { password = "" }
    cloud.perform {
      let result = try await cloud.signIn(destination, password:secret, register:creating)
      if creating && !cloud.signedIn {
        requested = destination
        sentAt = .now
      }
      register = false
      return result
    }
  }
}
