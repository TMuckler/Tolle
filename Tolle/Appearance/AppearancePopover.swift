import SwiftUI

struct AppearancePopover: View {
  let dark: Bool
  @Bindable var appearance = Appearance.shared

  private var palette: Palette { appearance.palette(dark: dark) }

  var body: some View {
    VStack(alignment: .leading, spacing: 20) {
      HStack {
        Text("Theme").foregroundStyle(secondary)
        Spacer()
        Menu {
          Picker("Theme", selection: $appearance.theme) {
            ForEach(ReaderTheme.allCases, id: \.self) { theme in
              Text(theme.rawValue).tag(theme)
            }
          }.pickerStyle(.inline)
        } label: {
          Text(appearance.theme.rawValue)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .accessibilityLabel("Theme")
        .accessibilityValue(appearance.theme.rawValue)
      }
      .frame(height: 24)

      HStack {
        Text("Font").foregroundStyle(secondary)
        Spacer()
        Menu {
          Picker("Font", selection: $appearance.font) {
            ForEach(ReaderFont.allCases, id: \.self) { font in
              Text(font.rawValue).tag(font)
            }
          }.pickerStyle(.inline)
        } label: {
          Text(appearance.font.rawValue)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .accessibilityLabel("Font")
        .accessibilityValue(appearance.font.rawValue)
      }
      .frame(height: 24)

      HStack {
        Text("Text size").foregroundStyle(secondary)
        Spacer()
        HStack(spacing: 10) {
          Button {
            appearance.changeSize(-1)
          } label: {
            Image(systemName: "textformat.size.smaller")
              .font(.system(size: 17))
              .frame(width: 32, height: 30)
              .contentShape(Rectangle())
          }
          .buttonStyle(.borderless)
          .disabled(appearance.size <= 12)
          .accessibilityLabel("Smaller text")
          .help("Smaller text (⌘−)")

          Text("\(Int(appearance.size))")
            .font(.system(size: 12))
            .monospacedDigit()
            .foregroundStyle(secondary)
            .frame(width: 22)
            .accessibilityLabel("Text size, \(Int(appearance.size)) points")

          Button {
            appearance.changeSize(1)
          } label: {
            Image(systemName: "textformat.size.larger")
              .font(.system(size: 22))
              .frame(width: 32, height: 30)
              .contentShape(Rectangle())
          }
          .buttonStyle(.borderless)
          .disabled(appearance.size >= 36)
          .accessibilityLabel("Larger text")
          .help("Larger text (⌘+)")
        }
      }

      VStack(alignment: .leading, spacing: 10) {
        Text("Layout").foregroundStyle(secondary)
        Picker("Layout", selection: $appearance.layout) {
          ForEach(PageLayout.allCases, id: \.self) { layout in
            Text(layout.rawValue).tag(layout)
          }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .controlSize(.regular)
      }
    }
    .font(.system(size: 13))
    .foregroundStyle(Color(hex: palette.text))
    .padding(22)
    .frame(width: 320)
    .background(Color(hex: palette.popover))
    .preferredColorScheme(palette.dark ? .dark : .light)
  }

  private var secondary: Color { Color(hex: palette.secondary) }
}
