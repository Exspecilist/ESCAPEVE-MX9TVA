// VinxaRecordingWidgetBundle.swift
// Entry point for the VinxaRecordingWidget extension.
// Provides the Live Activity + Dynamic Island for the recording timer.

import SwiftUI
import WidgetKit

@main
struct VinxaRecordingWidgetBundle: WidgetBundle {
    var body: some Widget {
        VinxaRecordingLiveActivity()
    }
}
