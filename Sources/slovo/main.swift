import AppKit
import SlovoCore
import os

// First, before any code here reads the environment or starts a thread: it changes the environment.
WhisperKitEngine.removeHubTokensFromEnvironment()

let logger = Logger(subsystem: "com.slovo.app", category: "lifecycle")
let app = NSApplication.shared
let delegate = AppDelegate(logger: logger)

app.mainMenu = AppMainMenu.make()
app.delegate = delegate
app.setActivationPolicy(.accessory)
logger.info("slovo starting up")
app.run()
