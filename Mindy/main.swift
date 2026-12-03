import AppKit

let app = NSApplication.shared
// The first document controller made becomes the shared one, so this must come before anything asks for it.
_ = DocumentController()
app.mainMenu = MainMenu.make()
app.run()
