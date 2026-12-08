import PhotosUI
import SwiftUI

/// Round baby photo, or a soft leaf placeholder.
struct BabyAvatar: View {
    let image: UIImage?
    var size: CGFloat = 64

    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Theme.panel.opacity(0.7)
                Image(systemName: "leaf.fill")
                    .font(.system(size: size * 0.36, weight: .medium))
                    .foregroundStyle(Theme.accent)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay { Circle().strokeBorder(Theme.cream, lineWidth: size > 80 ? 4 : 2) }
        .accessibilityHidden(true)
    }
}

/// Name, birthday and photo fields. Used by the welcome screens and the editor sheet.
struct BabyProfileForm: View {
    @Binding var name: String
    @Binding var birthday: Date
    @Binding var photo: UIImage?

    @State private var pickerItem: PhotosPickerItem?
    @FocusState private var nameFocused: Bool

    var body: some View {
        VStack(spacing: 22) {
            PhotosPicker(selection: $pickerItem, matching: .images) {
                BabyAvatar(image: photo, size: 116)
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: photo == nil ? "plus" : "pencil")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(Theme.onAccent)
                            .frame(width: 34, height: 34)
                            .background(Theme.accent, in: Circle())
                            .overlay { Circle().strokeBorder(Theme.background, lineWidth: 3) }
                    }
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel(photo == nil ? "Add a photo" : "Change photo")

            VStack(spacing: 12) {
                TextField("Baby's name", text: $name)
                    .font(.title3)
                    .textInputAutocapitalization(.words)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .focused($nameFocused)
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 16)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .onTapGesture { nameFocused = true }

                DatePicker("Birthday", selection: $birthday, in: ...Date.now, displayedComponents: .date)
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                if let age = BabyAge.fullText(birthday: birthday, at: .now) {
                    Label(age, systemImage: "leaf.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.accent)
                        .contentTransition(.numericText())
                        .animation(.snappy, value: age)
                }
            }
        }
        .onChange(of: pickerItem) {
            guard let item = pickerItem else { return }
            Task {
                guard let data = try? await item.loadTransferable(type: Data.self) else { return }
                let small = await Task.detached { ImageDecoder.downsample(data, maxPixel: 600) }.value
                if let small { photo = small }
            }
        }
    }
}

/// Sheet for changing the baby's details from Profile.
struct BabyProfileEditor: View {
    @Environment(BabyProfile.self) private var baby
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var birthday = Date.now
    @State private var photo: UIImage?

    var body: some View {
        NavigationStack {
            ScrollView {
                BabyProfileForm(name: $name, birthday: $birthday, photo: $photo)
                    .padding(20)
                    .padding(.top, 8)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("Your Baby")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        baby.update(name: name, birthday: birthday, photo: photo)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
        .onAppear {
            name = baby.name
            birthday = baby.birthday ?? .now
            photo = baby.photo
        }
    }
}

/// The baby card at the top of Profile.
struct BabyCard: View {
    @Environment(BabyProfile.self) private var baby
    @State private var editing = false

    var body: some View {
        Button { editing = true } label: {
            HStack(spacing: 14) {
                BabyAvatar(image: baby.photo, size: 62)
                VStack(alignment: .leading, spacing: 3) {
                    if baby.hasProfile {
                        Text(baby.name.isEmpty ? "Your baby" : baby.name)
                            .font(Theme.display(.title2, weight: .semibold))
                            .foregroundStyle(Theme.ink)
                        if let birthday = baby.birthday {
                            Text([baby.age(), "Born \(birthday.formatted(.dateTime.month(.abbreviated).day().year()))"]
                                .compactMap { $0 }.joined(separator: " · "))
                                .font(.subheadline)
                                .foregroundStyle(Theme.muted)
                        }
                    } else {
                        Text("Add your baby")
                            .font(Theme.display(.title3, weight: .semibold))
                            .foregroundStyle(Theme.ink)
                        Text("See their age on every photo.")
                            .font(.subheadline)
                            .foregroundStyle(Theme.muted)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: baby.hasProfile ? "pencil" : "plus")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 36, height: 36)
                    .background(Theme.background.opacity(0.7), in: Circle())
            }
            .padding(14)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(PressableStyle(scale: 0.98))
        .accessibilityLabel(baby.hasProfile ? "\(baby.name), \(baby.age() ?? ""). Edit" : "Add your baby")
        .sheet(isPresented: $editing) { BabyProfileEditor() }
    }
}
