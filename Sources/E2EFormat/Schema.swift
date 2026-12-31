// Copyright (c) 2026 Modaal.dev
// SPDX-License-Identifier: GPL-3.0-only

/// The JSON schema of the three kinds of files, made from the forms and the verbs. It holds what a schema can say; `e2e check`
/// also finds what needs the other files, such as a value without a name or a product the app does not have.
public enum Schema {
  public static var json: JSON {
    [
      "$schema": "https://json-schema.org/draft/2020-12/schema",
      "title": .string("\(Form.versionName): end-to-end tests of an app"),
      "description": "A test, a file of shared steps, or the settings of a folder of tests.",
      "anyOf": [["$ref": "#/$defs/test"], ["$ref": "#/$defs/shared"], ["$ref": "#/$defs/settings"]],
      "$defs": [
        "test": form(.test), "shared": form(.shared), "settings": form(.settings), "launch": form(.launch), "store": form(.store),
        "defaults": form(.defaults), "package": form(Check.package),
        "step": ["anyOf": .array(Verb.all.map(step))],
        "place": place(orPoint: true), "element": place(orPoint: false),
      ],
    ]
  }

  private static func form(_ form: Form) -> JSON { object(form.fields, form.oneOf, about: form.about) }

  private static func step(_ verb: Verb) -> JSON {
    let common = verb.driver == .file ? [] : Form.everyStep.fields
    var schema = object(verb.fields + common, verb.oneOf, about: verb.about).object ?? [:]
    var properties = schema["properties"]?.object ?? [:]
    properties["do"] = ["const": .string(verb.name)]
    schema["properties"] = .object(properties)
    schema["required"] = .array([.string("do")] + (schema["required"]?.array ?? []))
    return .object(schema)
  }

  private static func object(_ fields: [Field], _ oneOf: [[String]], about: String) -> JSON {
    var schema: [String: JSON] = [
      "type": "object", "description": .string(about), "additionalProperties": false,
      "properties": .object(Dictionary(uniqueKeysWithValues: fields.map { ($0.name, described(value($0.kind), $0.about)) })),
    ]
    let required = fields.filter(\.isRequired).map { JSON.string($0.name) }
    if !required.isEmpty { schema["required"] = .array(required) }
    if let group = oneOf.first { schema["oneOf"] = .array(group.map { ["required": [.string($0)]] }) }
    return .object(schema)
  }

  private static func described(_ schema: JSON, _ about: String) -> JSON {
    var schema = schema.object ?? [:]
    schema["description"] = .string(about)
    return .object(schema)
  }

  private static func value(_ kind: Field.Kind) -> JSON {
    switch kind {
    case .text, .product, .pattern, .url: ["type": "string"]
    case .texts, .products: ["type": "array", "items": ["type": "string"]]
    case .values: ["type": "object", "additionalProperties": ["type": "string"]]
    case .flag: ["type": "boolean"]
    case .seconds: ["type": "number", "exclusiveMinimum": 0]
    case .days: ["type": "number", "minimum": 0]
    case .degrees: ["type": "number", "minimum": 0, "maximum": 180]
    // A value can take the place of a word.
    case .choice(let choices): ["anyOf": [["enum": .array(choices.map(JSON.string))], ["type": "string", "pattern": #"\$\{[^}]+\}"#]]]
    case .number(let choices): ["enum": .array(choices.map { .number(Double($0)) })]
    case .place: ["$ref": "#/$defs/place"]
    case .element: ["$ref": "#/$defs/element"]
    case .permissions:
      [
        "type": "object", "propertyNames": ["enum": .array(Permission.services.map(JSON.string))],
        "additionalProperties": ["enum": .array(Permission.answers.map(JSON.string))],
      ]
    case .includes: ["type": "array", "items": ["anyOf": [["type": "string"], ["$ref": "#/$defs/package"]]]]
    case .version: ["type": "string", "pattern": #"^e2e/\d+\.\d+$"#]
    case .steps: ["type": "array", "minItems": 1, "items": ["$ref": "#/$defs/step"]]
    case .form(let form): ["$ref": .string("#/$defs/\(form.name)")]
    }
  }

  private static func place(orPoint: Bool) -> JSON {
    let ways: [JSON] = [["required": ["id"]], ["required": ["label"]]] + (orPoint ? [["required": ["at"], "not": ["required": ["in"]]]] : [])
    return [
      "type": "object", "additionalProperties": false, "anyOf": .array(ways), "not": ["required": ["id", "label"]],
      "properties": .object(Dictionary(uniqueKeysWithValues: Reference.place.filter { orPoint || $0.0 != "at" }.map { name, about in
        let at: JSON = ["type": "array", "items": ["type": "number"], "minItems": 2, "maxItems": 2]
        return (name, described(name == "at" ? at : ["type": "string"], about))
      })),
    ]
  }
}
