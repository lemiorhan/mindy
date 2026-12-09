import AppKit

let app = NSApplication.shared
// The first document controller made becomes the shared one, so this must come before anything asks for it.
_ = DocumentController()
app.mainMenu = MainMenu.make()
_ = ShortcutSettings.shared
// UI tests choose the appearance with `MindyAppearance`, so their colors do not follow the Mac's.
switch UserDefaults.standard.string(forKey: "MindyAppearance") {
case "Dark": app.appearance = NSAppearance(named: .darkAqua)
case "Light": app.appearance = NSAppearance(named: .aqua)
default: break
}
app.run()
