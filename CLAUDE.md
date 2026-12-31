# Piss In The Wind Filter

iOS app that applies Python-based (PIL/numpy) gradient-map photo filters.
A Swift UI (`Piss In The Wind Filter/*.swift`) calls into `app/ios_filters.py`
via an embedded CPython interpreter (`PythonBridge.m`, `Python.xcframework`).

Two filters: Pixelated Kisses (simple gradient map + noise) and Deluxe
(multi-stage: gradient map, desaturate, blur, halation, chromatic scatter,
grain). Each filter's adjustable params (intensity/luminance-stop sliders)
are defined in `FilterKind.swift` and forwarded as kwargs through
`PythonRuntime.swift` -> `PythonBridge.m` -> the matching `run_*` function
in `ios_filters.py`.

Story Background (`StoryBackground.swift`, Core Image, no Python) puts a
photo of any shape on a 1080x1920 Instagram story and fills the empty space
with the photo's own mirrored, blurred edges. It is optional and so is the
filter: `ContentView.render()` makes the story first, then runs the filter
over the whole canvas, so grain and colours are the same on photo and
background.

`app_packages.iphoneos` / `app_packages.iphonesimulator` are vendored,
iOS-cross-compiled numpy/Pillow wheels rsynced into the app bundle by the
build's Run Script phase — required for every build (device or simulator),
not generated artifacts. Don't delete or gitignore them.

## Working with the user

- Don't run the simulator or build the app — the user builds and runs
  everything through Xcode themselves.
- Don't run git commands (status, diff, add, commit, etc.) — the user
  handles all git operations directly.
