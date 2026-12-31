//
//  ContentView.swift
//  Piss In The Wind Filter
//
//  Created by Dhafindra Razaqa Stefano on 15/07/26.
//

import SwiftUI
import PhotosUI
import Photos

struct ContentView: View {
    @State private var filterOn = true
    @State private var selectedFilter: FilterKind = .pixelatedKisses
    @State private var paramValues: [String: Double] = FilterKind.pixelatedKisses.defaultParamValues()

    @State private var storyBackground = false

    @State private var pickerItem: PhotosPickerItem?
    @State private var sourceImage: UIImage?
    @State private var sourceRGB: Data?
    @State private var sourceWidth = 0
    @State private var sourceHeight = 0

    @State private var previewImage: UIImage?
    @State private var isProcessing = false

    @State private var errorMessage: String?
    @State private var showError = false
    @State private var didSave = false

    @State private var editingParam: FilterParam?
    @State private var editingText = ""
    @State private var showRevertConfirm = false

    @State private var currentRequestID = 0

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    preview

                    PhotosPicker(selection: $pickerItem, matching: .images) {
                        Label("Choose Photo", systemImage: "photo.badge.plus")
                    }
                    .buttonStyle(.borderedProminent)

                    if sourceImage != nil {
                        controls
                    }
                }
                .padding(.vertical)
            }
            .navigationTitle("Piss In The Wind")
            .onChange(of: pickerItem) { _, newItem in
                Task { await loadPicked(newItem) }
            }
            .onChange(of: selectedFilter) { _, newFilter in
                // Merged, so the background's own slider stays where it is.
                paramValues.merge(newFilter.defaultParamValues()) { $1 }
                Task { await render() }
            }
            .onChange(of: filterOn) {
                Task { await render() }
            }
            .onChange(of: storyBackground) {
                Task { await render() }
            }
            .alert("Something went wrong", isPresented: $showError, presenting: errorMessage) { _ in
                Button("OK", role: .cancel) {}
            } message: { message in
                Text(message)
            }
            .alert(
                editingParam?.label ?? "",
                isPresented: Binding(
                    get: { editingParam != nil },
                    set: { if !$0 { editingParam = nil } }
                )
            ) {
                TextField("Value", text: $editingText)
                    .keyboardType(.numberPad)
                Button("Cancel", role: .cancel) { editingParam = nil }
                Button("Set") {
                    if let param = editingParam, let typed = Double(editingText) {
                        let clamped = min(max(typed, param.displayRange.lowerBound), param.displayRange.upperBound)
                        paramValues[param.key] = param.modelValue(fromDisplay: clamped)
                        Task { await render() }
                    }
                    editingParam = nil
                }
            }
            .alert("Revert to original values?", isPresented: $showRevertConfirm) {
                Button("Cancel", role: .cancel) {}
                Button("Revert", role: .destructive) {
                    paramValues = selectedFilter.defaultParamValues()
                    Task { await render() }
                }
            } message: {
                Text("This resets every slider back to its default value.")
            }
            .overlay(alignment: .bottom) {
                if didSave {
                    Text("Saved to Photos")
                        .font(.callout)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(.thinMaterial, in: Capsule())
                        .padding(.bottom, 24)
                        .transition(.opacity)
                }
            }
        }
    }

    private var preview: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(.secondarySystemBackground))

            if let previewImage {
                Image(uiImage: previewImage)
                    .resizable()
                    .scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    // A story at full width would push the sliders off screen.
                    .frame(height: storyBackground ? 480 : nil)
            } else if let sourceImage {
                Image(uiImage: sourceImage)
                    .resizable()
                    .scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .opacity(0.5)
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "photo.on.rectangle")
                        .font(.system(size: 40))
                    Text("Pick a photo to get started")
                        .font(.subheadline)
                }
                .foregroundStyle(.secondary)
            }

            if isProcessing {
                ProgressView()
                    .controlSize(.large)
                    .padding(20)
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .frame(maxWidth: .infinity, minHeight: 320)
        .padding(.horizontal)
    }

    private var controls: some View {
        VStack(spacing: 16) {
            VStack(spacing: 12) {
                Toggle("Story Background", isOn: $storyBackground)
                if storyBackground {
                    paramRow(StoryBackground.edgeBlur)
                }
            }
            .padding(.horizontal)

            VStack(spacing: 12) {
                Toggle("Filter", isOn: $filterOn)
                if filterOn {
                    Picker("Filter", selection: $selectedFilter) {
                        ForEach(FilterKind.allCases) { filter in
                            Text(filter.rawValue).tag(filter)
                        }
                    }
                    .pickerStyle(.segmented)

                    ForEach(selectedFilter.params) { param in
                        paramRow(param)
                    }
                }
            }
            .padding(.horizontal)

            Button {
                showRevertConfirm = true
            } label: {
                Label("Revert to Original Values", systemImage: "arrow.counterclockwise")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .disabled(isProcessing || (!filterOn && !storyBackground))
            .padding(.horizontal)

            Button {
                Task { await save() }
            } label: {
                Label("Save", systemImage: "square.and.arrow.down")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(previewImage == nil || isProcessing)
            .padding(.horizontal)
        }
    }

    private func paramRow(_ param: FilterParam) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(param.label)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    let display = param.displayValue(value(of: param))
                    editingText = String(Int(display))
                    editingParam = param
                } label: {
                    Text(String(Int(param.displayValue(value(of: param)))))
                        .font(.caption.monospacedDigit())
                        .underline()
                }
                .buttonStyle(.plain)

                Button {
                    paramValues[param.key] = param.defaultValue
                    Task { await render() }
                } label: {
                    Image(systemName: "arrow.uturn.backward.circle")
                        .font(.caption)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .disabled(value(of: param) == param.defaultValue)
            }
            Slider(
                value: Binding(
                    get: { param.displayValue(value(of: param)) },
                    set: { paramValues[param.key] = param.modelValue(fromDisplay: $0) }
                ),
                in: param.displayRange,
                step: 1,
                onEditingChanged: { editing in
                    if !editing { Task { await render() } }
                }
            )
        }
    }

    private func value(of param: FilterParam) -> Double {
        paramValues[param.key] ?? param.defaultValue
    }

    private func loadPicked(_ item: PhotosPickerItem?) async {
        guard let item else { return }
        do {
            guard let data = try await item.loadTransferable(type: Data.self),
                  let uiImage = UIImage(data: data),
                  let normalized = uiImage.normalizedRGBBytes() else {
                errorMessage = "Could not load that photo."
                showError = true
                return
            }
            sourceImage = uiImage
            sourceRGB = normalized.data
            sourceWidth = normalized.width
            sourceHeight = normalized.height
            previewImage = nil
            paramValues = selectedFilter.defaultParamValues()
            await render()
        } catch {
            errorMessage = error.localizedDescription
            showError = true
        }
    }

    /// Updates the preview: first the story background, if it's on, then the
    /// filter over all of it, so grain and colours run across the photo and
    /// its background alike.
    private func render() async {
        guard let sourceImage, let sourceRGB, sourceWidth > 0, sourceHeight > 0 else { return }
        currentRequestID += 1
        let requestID = currentRequestID
        let filter = filterOn ? selectedFilter : nil

        isProcessing = true
        defer { if requestID == currentRequestID { isProcessing = false } }

        let params = (filter?.params ?? []).reduce(into: [String: Double]()) { acc, p in
            acc[p.key] = value(of: p)
        }

        var picture = (image: sourceImage, rgb: sourceRGB, width: sourceWidth, height: sourceHeight)
        if storyBackground {
            let edgeBlur = value(of: StoryBackground.edgeBlur)
            let story = await storyPicture(rgb: sourceRGB, width: sourceWidth, height: sourceHeight, edgeBlur: edgeBlur)
            guard requestID == currentRequestID else { return }
            guard let story else {
                errorMessage = "Could not make a background for that photo."
                showError = true
                return
            }
            picture = story
        }

        guard let filter else {
            previewImage = picture.image
            return
        }

        do {
            let resultData = try await PythonRuntime.apply(
                function: filter.functionName,
                rgb: picture.rgb,
                width: picture.width,
                height: picture.height,
                params: params
            )
            // A newer request may have started (filter switch, revert, slider
            // change) while this one was running in Python; only the latest
            // request is allowed to update the preview.
            guard requestID == currentRequestID else { return }
            if let image = UIImage.fromRGBBytes(resultData, width: picture.width, height: picture.height) {
                previewImage = image
            } else {
                errorMessage = "The filter produced an unreadable image."
                showError = true
            }
        } catch {
            guard requestID == currentRequestID else { return }
            errorMessage = error.localizedDescription
            showError = true
        }
    }

    /// The photo on its story background, both to show and as bytes for a
    /// filter. Made off the main thread.
    private func storyPicture(
        rgb: Data, width: Int, height: Int, edgeBlur: Double
    ) async -> (image: UIImage, rgb: Data, width: Int, height: Int)? {
        await Task.detached(priority: .userInitiated) {
            guard let photo = UIImage.fromRGBBytes(rgb, width: width, height: height)?.cgImage,
                  let story = StoryBackground.compose(photo, edgeBlur: edgeBlur) else { return nil }
            let image = UIImage(cgImage: story)
            guard let bytes = image.normalizedRGBBytes() else { return nil }
            return (image, bytes.data, bytes.width, bytes.height)
        }.value
    }

    private func save() async {
        guard let previewImage else { return }
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            errorMessage = "Photo library access was denied. Enable it in Settings to save photos."
            showError = true
            return
        }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.creationRequestForAsset(from: previewImage)
            }
            withAnimation { didSave = true }
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            withAnimation { didSave = false }
        } catch {
            errorMessage = error.localizedDescription
            showError = true
        }
    }
}

#Preview {
    ContentView()
}
