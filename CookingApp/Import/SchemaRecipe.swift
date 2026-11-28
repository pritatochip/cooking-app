//
//  SchemaRecipe.swift
//  CookingApp
//

import Foundation

/// A schema.org Recipe from a web page, decoded into plain values.
///
/// Every field is optional or may be empty: only what the page actually
/// states is filled in. Text is decoded (entities, tags, whitespace) but
/// never reworded.
nonisolated struct SchemaRecipe: Equatable, Sendable {
    /// `name`, e.g. "Chewy Chocolate Chip Cookies".
    var name: String?
    var description: String?

    /// `recipeIngredient` lines, in order. One untitled group unless the data
    /// itself groups them (e.g. a section object named "Dough").
    var ingredientGroups: [RecipeTextStructurer.Group] = []
    /// `recipeInstructions` steps, in order, grouped by HowToSection name.
    var instructionGroups: [RecipeTextStructurer.Group] = []

    /// `recipeYield` as written, e.g. "Makes 12 cookies" or "4".
    var yieldText: String?

    var prepTimeMinutes: Int?
    var cookTimeMinutes: Int?
    /// Only when the page states it — never calculated.
    var totalTimeMinutes: Int?

    var authorName: String?
    var publisherName: String?
    var imageURL: URL?

    // Identity, used to tell the page's own recipe from related ones.
    var id: String?
    var url: URL?
    var mainEntityOfPage: URL?

    var ingredientCount: Int { ingredientGroups.reduce(0) { $0 + $1.lines.count } }
    var stepCount: Int { instructionGroups.reduce(0) { $0 + $1.lines.count } }
    var hasAnyTime: Bool { prepTimeMinutes != nil || cookTimeMinutes != nil || totalTimeMinutes != nil }
}

// MARK: - Decoding

/// Turns one JSON-LD Recipe node into a `SchemaRecipe`. Each field has its
/// own small reader, so unusual shapes in one field never affect the others.
nonisolated enum SchemaRecipeDecoder {

    static func decode(_ node: [String: Any], in graph: JSONLDGraph) -> SchemaRecipe {
        var recipe = SchemaRecipe()
        recipe.name = text(node["name"])
        recipe.description = text(node["description"])
        recipe.ingredientGroups = ingredientGroups(node["recipeIngredient"] ?? node["ingredients"], in: graph)
        recipe.instructionGroups = instructionGroups(node["recipeInstructions"], in: graph)
        recipe.yieldText = yieldText(node["recipeYield"] ?? node["yield"])
        recipe.prepTimeMinutes = minutes(node["prepTime"])
        recipe.cookTimeMinutes = minutes(node["cookTime"])
        recipe.totalTimeMinutes = minutes(node["totalTime"])
        recipe.authorName = names(node["author"], in: graph, depth: 0)
        recipe.publisherName = names(node["publisher"], in: graph, depth: 0)
        recipe.imageURL = imageURL(node["image"], in: graph, depth: 0)
        recipe.id = node["@id"] as? String
        recipe.url = HTMLPageMetadata.webURL(node["url"] as? String)
        recipe.mainEntityOfPage = pageURL(node["mainEntityOfPage"])
        return recipe
    }

    // MARK: Text

    /// A single clean line from a string (or a number), or `nil`.
    static func text(_ value: Any?) -> String? {
        if let string = value as? String {
            return HTMLText.line(string)
        }
        if let number = value as? NSNumber, !isBoolean(number) {
            return number.stringValue
        }
        return nil
    }

    private static func isBoolean(_ number: NSNumber) -> Bool {
        CFGetTypeID(number) == CFBooleanGetTypeID()
    }

    // MARK: Ingredients

    /// Ingredient lines from a list of strings, a single string, or objects.
    /// Objects that name a group and hold their own list (a section) become a
    /// titled group; other objects contribute their text. Nothing is merged or dropped.
    static func ingredientGroups(_ value: Any?, in graph: JSONLDGraph) -> [RecipeTextStructurer.Group] {
        var groups: [RecipeTextStructurer.Group] = [RecipeTextStructurer.Group(title: nil, lines: [])]

        /// - Parameter path: The names of the groups this value sits inside.
        func add(_ value: Any, path: [String], depth: Int) {
            guard depth < 6 else { return }
            let value = graph.resolve(value)
            if let string = value as? String {
                groups[groups.count - 1].lines.append(contentsOf: HTMLText.lines(string))
            } else if let array = value as? [Any] {
                array.forEach { add($0, path: path, depth: depth + 1) }
            } else if let object = value as? [String: Any] {
                if let items = object["itemListElement"] ?? object["recipeIngredient"] {
                    // A named group, e.g. {"name": "Dough", "itemListElement": [...]}.
                    // Nested groups keep their full path: "Cake – Chocolate Frosting".
                    let innerPath = path + [text(object["name"])].compactMap { $0 }
                    groups.append(RecipeTextStructurer.Group(title: sectionTitle(innerPath), lines: []))
                    add(items, path: innerPath, depth: depth + 1)
                    groups.append(RecipeTextStructurer.Group(title: sectionTitle(path), lines: []))
                } else if let line = ingredientLine(from: object) {
                    groups[groups.count - 1].lines.append(line)
                }
            } else if let line = text(value) {
                groups[groups.count - 1].lines.append(line)
            }
        }

        if let value { add(value, path: [], depth: 0) }
        return groups.filter { !$0.lines.isEmpty }
    }

    /// One readable title for a group path, e.g. ["Cake", "Frosting"] → "Cake – Frosting".
    private static func sectionTitle(_ path: [String]) -> String? {
        let names = path.map { $0.trimmingCharacters(in: CharacterSet(charactersIn: ": ").union(.whitespaces)) }
            .filter { !$0.isEmpty }
        return names.isEmpty ? nil : names.joined(separator: " – ")
    }

    /// Text for an ingredient object (e.g. a PropertyValue): its "text", or its
    /// amount, unit, and name joined as written.
    private static func ingredientLine(from object: [String: Any]) -> String? {
        if let line = text(object["text"]) {
            return line
        }
        let parts = [object["value"], object["unitText"], object["name"]].compactMap(text)
        return parts.isEmpty ? nil : parts.joined(separator: " ")
    }

    // MARK: Instructions

    /// Steps from a string, a list of strings, HowToStep objects, or HowToSection
    /// objects (any nesting), in page order. A section's name becomes its group
    /// title (nested sections join their names: "Cake – Frosting"). Each HowToStep
    /// stays one step even if its text has line breaks.
    ///
    /// Some sites name each step with a short phase label separate from its text
    /// ({"name": "For the sauce", "text": "Whisk your sauce."}). When at least two
    /// steps carry such labels, each label starts a titled group, so the phase is
    /// kept as a section rather than lost. Names that just repeat the step's text,
    /// or say "Step 2", are ignored.
    static func instructionGroups(_ value: Any?, in graph: JSONLDGraph) -> [RecipeTextStructurer.Group] {
        struct Step { var text: String; var label: String? }
        struct Section { var path: [String]; var steps: [Step] }
        var sections: [Section] = [Section(path: [], steps: [])]

        func addStep(_ text: String, label: String? = nil) {
            sections[sections.count - 1].steps.append(Step(text: text, label: label))
        }

        func add(_ value: Any, path: [String], depth: Int) {
            guard depth < 8 else { return }
            let value = graph.resolve(value)
            if let string = value as? String {
                // A plain string may hold several steps on separate lines.
                HTMLText.lines(string).forEach { addStep($0) }
            } else if let array = value as? [Any] {
                array.forEach { add($0, path: path, depth: depth + 1) }
            } else if let object = value as? [String: Any] {
                let isSection = JSONLDGraph.isType(object, "HowToSection")
                if let items = object["itemListElement"] ?? object["steps"] {
                    if isSection {
                        let innerPath = path + [text(object["name"])].compactMap { $0 }
                        sections.append(Section(path: innerPath, steps: []))
                        add(items, path: innerPath, depth: depth + 1)
                        sections.append(Section(path: path, steps: []))
                    } else if let text = object["text"] as? String, let step = stepText(["text": text]) {
                        // A HowToStep whose text lives on the step itself. (A list's
                        // "name", like "Instructions", is a label — not a step.)
                        addStep(step, label: stepLabel(object["name"], text: step))
                    } else {
                        // A step or list made of directions/tips: read them in order.
                        add(items, path: path, depth: depth + 1)
                    }
                } else if let step = stepText(object) {
                    addStep(step, label: stepLabel(object["name"], text: step))
                }
            }
        }

        if let value { add(value, path: [], depth: 0) }

        // Step labels count only when the recipe consistently uses them.
        let labelCount = sections.flatMap(\.steps).filter { $0.label != nil }.count
        let usesLabels = labelCount >= 2

        var groups: [RecipeTextStructurer.Group] = []
        for section in sections where !section.steps.isEmpty {
            groups.append(RecipeTextStructurer.Group(title: sectionTitle(section.path), lines: []))
            for step in section.steps {
                if usesLabels, let label = step.label {
                    let title = sectionTitle(section.path + [label])
                    // Consecutive steps with the same label share one section.
                    if groups[groups.count - 1].title != title || groups[groups.count - 1].lines.isEmpty {
                        groups.append(RecipeTextStructurer.Group(title: title, lines: []))
                    }
                }
                groups[groups.count - 1].lines.append(step.text)
            }
        }
        return groups.filter { !$0.lines.isEmpty }
    }

    /// A step's `name` when it's a short phase label ("For the sauce", "Assemble"),
    /// not a copy or truncation of the step's text and not "Step 3".
    static func stepLabel(_ value: Any?, text: String) -> String? {
        guard let name = self.text(value)?.trimmingCharacters(in: CharacterSet(charactersIn: ":").union(.whitespaces)),
              !name.isEmpty, name.count <= 60, name.split(separator: " ").count <= 8,
              name.contains(where: \.isLetter),
              !".!?…".contains(name.last ?? " "),
              name.wholeMatch(of: #/(?i)(step\s*)?\d+\.?/#) == nil
        else { return nil }

        func letters(_ string: String) -> String { string.lowercased().filter { $0.isLetter || $0.isNumber } }
        // Sites often fill "name" with the start of the step itself.
        guard !letters(text).hasPrefix(letters(name)) else { return nil }
        return name
    }

    /// The instruction text of a step: its "text", falling back to "name"
    /// (some sites only fill one). Internal line breaks are joined so one
    /// step stays one step.
    private static func stepText(_ object: [String: Any]) -> String? {
        let raw = (object["text"] as? String) ?? (object["name"] as? String) ?? (object["description"] as? String)
        guard let raw else { return nil }
        let lines = HTMLText.lines(raw)
        return lines.isEmpty ? nil : lines.joined(separator: " ")
    }

    // MARK: Yield

    /// `recipeYield` as one string, preserving the source wording.
    ///
    /// Handles a string, a number, a QuantitativeValue-style object, and lists.
    /// Lists often repeat the same yield ("4" and "4 servings"); the most
    /// descriptive entry is kept. Genuinely different entries ("4 servings" and
    /// "1 loaf") keep the first descriptive one.
    static func yieldText(_ value: Any?) -> String? {
        guard let value else { return nil }

        if let array = value as? [Any] {
            let entries = array.compactMap(yieldText)
            let descriptive = entries.filter { $0.contains(where: \.isLetter) }
            return descriptive.first ?? entries.first
        }
        if let object = value as? [String: Any] {
            // e.g. {"@type": "QuantitativeValue", "value": 4, "unitText": "servings"}
            let unit = text(object["unitText"])
            let amount: String?
            if let low = text(object["minValue"]), let high = text(object["maxValue"]) {
                amount = "\(low) to \(high)"
            } else {
                amount = text(object["value"])
            }
            let parts = [amount, unit].compactMap { $0 }
            return parts.isEmpty ? text(object["name"]) : parts.joined(separator: " ")
        }
        return text(value)
    }

    // MARK: Times

    /// Minutes from an ISO-8601 duration (or plain "15 minutes"). Zero and
    /// unreadable values are left out rather than shown as "0 min".
    static func minutes(_ value: Any?) -> Int? {
        guard let string = text(value), let minutes = RecipeDuration.minutes(from: string), minutes > 0 else {
            return nil
        }
        return minutes
    }

    // MARK: People and images

    /// Names from an author/publisher value: a string, a Person/Organization
    /// object, an `@id` reference, or a list of those. Joined with ", ".
    static func names(_ value: Any?, in graph: JSONLDGraph, depth: Int) -> String? {
        guard let value, depth < 4 else { return nil }
        let node = graph.resolve(value)

        if let string = node as? String {
            return HTMLText.line(string)
        }
        if let object = node as? [String: Any] {
            return text(object["name"])
        }
        if let array = node as? [Any] {
            var seen: [String] = []
            for item in array {
                if let name = names(item, in: graph, depth: depth + 1), !seen.contains(name) {
                    seen.append(name)
                }
            }
            return seen.isEmpty ? nil : seen.joined(separator: ", ")
        }
        return nil
    }

    /// The first image URL from a string, ImageObject, reference, or list.
    static func imageURL(_ value: Any?, in graph: JSONLDGraph, depth: Int) -> URL? {
        guard let value, depth < 4 else { return nil }
        let node = graph.resolve(value)

        if let string = node as? String {
            return HTMLPageMetadata.webURL(string)
        }
        if let object = node as? [String: Any] {
            return HTMLPageMetadata.webURL((object["url"] ?? object["contentUrl"]) as? String)
        }
        if let array = node as? [Any] {
            return array.lazy.compactMap { imageURL($0, in: graph, depth: depth + 1) }.first
        }
        return nil
    }

    /// `mainEntityOfPage`: a URL string or a WebPage object with "@id" / "url".
    private static func pageURL(_ value: Any?) -> URL? {
        if let string = value as? String {
            return HTMLPageMetadata.webURL(string)
        }
        if let object = value as? [String: Any] {
            return HTMLPageMetadata.webURL((object["@id"] ?? object["url"]) as? String)
        }
        return nil
    }
}
