//
//  InstructionSection.swift
//  CookingApp
//

import Foundation
import SwiftData

/// A group of steps within a recipe version, e.g. "Make the dough".
///
/// A recipe without step groups has a single section with no title.
@Model
final class InstructionSection {
    var id: UUID

    /// The section's position within its version (0, 1, 2…).
    /// SwiftData doesn't keep array order, so always sort by this.
    var sortIndex: Int

    /// An optional heading, e.g. "For the filling". `nil` for an untitled group.
    var title: String?

    /// The version this section belongs to.
    var version: RecipeVersion?

    /// The steps in this section. Deleted along with the section.
    @Relationship(deleteRule: .cascade, inverse: \InstructionStep.section)
    var steps: [InstructionStep] = []

    init(id: UUID = UUID(), sortIndex: Int, title: String? = nil) {
        self.id = id
        self.sortIndex = sortIndex
        self.title = title
    }

    /// The steps in display order.
    var sortedSteps: [InstructionStep] {
        steps.sorted { $0.sortIndex < $1.sortIndex }
    }
}

/// One instruction step.
///
/// `rawText` is the step exactly as written or imported (it may include a
/// leading number like "2."). `text` is the step without that number, since
/// `sortIndex` already provides the order.
@Model
final class InstructionStep {
    var id: UUID

    /// The step's position within its section (0, 1, 2…).
    var sortIndex: Int

    /// The original line, e.g. "2. Cream the butter and sugar."
    var rawText: String

    /// The step to show, e.g. "Cream the butter and sugar."
    var text: String

    /// The section this step belongs to.
    var section: InstructionSection?

    init(id: UUID = UUID(), sortIndex: Int, rawText: String, text: String? = nil) {
        self.id = id
        self.sortIndex = sortIndex
        self.rawText = rawText
        self.text = text ?? rawText
    }
}
