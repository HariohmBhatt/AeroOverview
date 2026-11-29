import Foundation

enum OverviewDesign: String, CaseIterable {
    case classic, spatial, keyboard, filmstrip, glass, blueprint, canvas

    init?(name: String) {
        self.init(rawValue: name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
    }

    var position: Int { Self.allCases.firstIndex(of: self)! + 1 }

    var hudLabel: String {
        "\(rawValue.capitalized) (\(position)/\(Self.allCases.count))"
    }

    func cycled(backward: Bool) -> Self {
        let cases = Self.allCases
        let offset = backward ? -1 : 1
        return cases[(position - 1 + offset + cases.count) % cases.count]
    }
}

extension OverviewDesign {
    static let notificationOption = "design"

    @MainActor var skin: any OverviewSkin.Type {
        switch self {
        case .classic: return ClassicDesign.self
        case .spatial: return SpatialDesign.self
        case .keyboard: return KeyboardDesign.self
        case .filmstrip: return FilmstripDesign.self
        case .glass: return GlassDesign.self
        case .blueprint: return BlueprintDesign.self
        case .canvas: return CanvasDesign.self
        }
    }
}
