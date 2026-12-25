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
        if !cloud.status.isEmpty {
          Label(cloud.status, systemImage: "info.circle")
            .font(.callout).fixedSize(horizontal: false, vertical: true)
        }
      } header: {
        HStack {
          Label("Mitra Cloud", systemImage:"cloud")
          Spacer()
          if cloud.busy { ProgressView().controlSize(.small).accessibilityLabel("Contacting Mitra Cloud") }
        }
      } footer: {
        if cloud.signedIn {
          Text("Your Supabase session lasts until you sign out or quit Mitra.")
        } else {
          Text("Sign in with Supabase to save your model and voice settings. Anyone can browse examples.")
        }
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
        if cloud.examples.isEmpty {
          example("Interactive 3D", "Draw a 3D water molecule.", icon: "cube")
          example("Hindi narration", "Show me how the Moon orbits Earth in Hindi.", icon: "moon.stars")
        } else {
          ForEach(cloud.examples) { item in
            example(item.title, item.prompt, icon: "text.bubble")
          }
        }
        Button { cloud.perform { try await cloud.loadExamples() } } label: {
          Label(cloud.examples.isEmpty ? "Load shared examples" : "Refresh examples",
                systemImage: cloud.examples.isEmpty ? "icloud.and.arrow.down" : "arrow.clockwise")
        }
      } header: { Text(cloud.examples.isEmpty ? "Built-in examples" : "Shared library") } footer: {
        Text("Choose a prompt to edit it in the launcher. Press Return to send.")
      }
    }
    .disabled(cloud.busy)
    .onDisappear { password = "" }
  }

  private func example(_ title: String, _ prompt: String, icon: String) -> some View {
    Button { cloud.compose(prompt) } label: {
      HStack(spacing: 12) {
        Image(systemName: icon).font(.title3).foregroundStyle(.tint)
          .frame(width: 34, height: 34)
          .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
        VStack(alignment: .leading, spacing: 3) {
          Text(verbatim: title).fontWeight(.medium)
          Text(verbatim: prompt).foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
        Spacer(minLength: 6)
        Image(systemName: "arrow.up.left").foregroundStyle(.secondary)
      }
      .padding(.vertical, 3)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityLabel("\(title). \(prompt)")
    .accessibilityHint("Opens this prompt as an editable draft")
    .help("Edit in the launcher before sending")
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
