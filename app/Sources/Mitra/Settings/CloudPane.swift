import SwiftUI

struct CloudPane: View {
  let model: SettingsModel
  @Bindable var cloud: MitraCloud
  @State private var email = ""
  @State private var password = ""
  @State private var register = false

  var body: some View {
    Form {
      Section {
        if cloud.signedIn {
          LabeledContent("Signed in", value: cloud.email)
          Button("Sign out") { cloud.perform { await cloud.signOut() } }
        } else {
          TextField("Email", text: $email).textContentType(.emailAddress)
          SecureField("Password", text: $password).onSubmit { signIn() }
          HStack {
            Button(register ? "Create account" : "Sign in", action: signIn)
              .buttonStyle(.borderedProminent).disabled(email.isEmpty || password.isEmpty)
            Button(register ? "Back to sign in" : "Create an account") { register.toggle() }
          }
        }
        if !cloud.status.isEmpty { Text(cloud.status).font(.callout).foregroundStyle(.secondary) }
      } header: {
        HStack {
          Label("Mitra Cloud", systemImage:"cloud")
          Spacer()
          if cloud.busy { ProgressView().controlSize(.small) }
        }
      } footer: {
        Text("Sign in with Supabase for this session. You can browse the library without an account.")
      }
      if cloud.signedIn {
        Section {
          Toggle("Use hosted Sarvam for questions", isOn:$cloud.hosted)
        } footer: {
          Text("For approved accounts. Sends the current question as text to Render and Sarvam. No chat history or screen captures. Local commands and lessons stay on this Mac.")
        }
        Section {
          HStack {
            Button("Save to cloud") { cloud.perform { try await cloud.save(model.store) } }
            Button("Restore on this Mac") { cloud.perform { try await cloud.restore(model.store) } }
          }
        } header: { Text("Model and voice") } footer: {
          Text("Restore replaces these two preferences. Keys, personal details and permissions stay on this Mac.")
        }
      }
      Section {
        Button { cloud.perform { try await cloud.loadExamples() } } label: {
          Label(cloud.examples.isEmpty ? "Load examples" : "Refresh examples", systemImage:"arrow.clockwise")
        }
        ForEach(cloud.examples) { item in
          Button { cloud.compose(item.prompt) } label: {
            HStack {
              VStack(alignment:.leading, spacing:4) {
                Text(item.title).fontWeight(.medium)
                Text(item.prompt).font(.callout).foregroundStyle(.secondary)
              }
              Spacer()
              Image(systemName:"arrow.up.left").foregroundStyle(.secondary)
            }.contentShape(Rectangle())
          }.buttonStyle(.plain).help("Edit in the launcher before sending")
        }
      } header: { Text("Shared library") } footer: {
        Text("Choose an example to edit it in the launcher. Press Return to send.")
      }
    }
    .disabled(cloud.busy)
    .onDisappear { password = "" }
  }

  private func signIn() {
    guard !email.isEmpty, !password.isEmpty, !cloud.busy else { return }
    let secret = password
    password = ""
    cloud.perform {
      let result = try await cloud.signIn(email, password:secret, register:register)
      register = false
      return result
    }
  }
}
