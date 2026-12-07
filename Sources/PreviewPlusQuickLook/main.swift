// The extension's entry point is _NSExtensionMain (a linker flag in Package.swift), so this file's
// top-level code never runs. SwiftPM needs it to build an executable target. Naming the class
// here keeps it in the binary for NSExtensionPrincipalClass.
_ = PreviewProvider.self
