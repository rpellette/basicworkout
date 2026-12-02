import Foundation

struct PoseProps: Codable, Hashable, Sendable {
    var bar: Double?
    var bench: [Double]?
    var box: [Double]?
    var wall: Double?
}

struct Pose: Codable, Hashable, Sendable {
    var head: [Double]
    var neck: [Double]
    var hip: [Double]
    var eA: [Double]
    var hA: [Double]
    var eB: [Double]
    var hB: [Double]
    var kA: [Double]
    var fA: [Double]
    var kB: [Double]
    var fB: [Double]
    var arch: Double?
    var props: PoseProps?

    static func lerp(_ a: Pose, _ b: Pose, t: Double) -> Pose {
        func mix(_ p: [Double], _ q: [Double]) -> [Double] {
            guard p.count >= 2, q.count >= 2 else { return p }
            return [
                p[0] + (q[0] - p[0]) * t,
                p[1] + (q[1] - p[1]) * t
            ]
        }
        let archA = a.arch ?? 0
        let archB = b.arch ?? 0
        let blendedArch: Double? = (a.arch != nil || b.arch != nil)
            ? archA + (archB - archA) * t
            : nil
        return Pose(
            head: mix(a.head, b.head),
            neck: mix(a.neck, b.neck),
            hip: mix(a.hip, b.hip),
            eA: mix(a.eA, b.eA),
            hA: mix(a.hA, b.hA),
            eB: mix(a.eB, b.eB),
            hB: mix(a.hB, b.hB),
            kA: mix(a.kA, b.kA),
            fA: mix(a.fA, b.fA),
            kB: mix(a.kB, b.kB),
            fB: mix(a.fB, b.fB),
            arch: blendedArch,
            props: a.props ?? b.props
        )
    }
}

struct Video: Codable, Hashable, Identifiable, Sendable {
    var youtubeId: String
    var title: String
    var channel: String

    var id: String { youtubeId }
}

struct Exercise: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var name: String
    var category: String
    var muscles: [String]
    var equipment: [String]
    var difficulty: String
    var kind: String
    var defaultReps: Int?
    var defaultSeconds: Int?
    var perSide: Bool?
    var summary: String
    var steps: [String]
    var tips: [String]
    var mistakes: [String]
    var frames: [String]
    var videos: [Video]

    var defaultBlockMode: BlockMode {
        kind == "time" ? .time : .reps
    }

    var isPerSide: Bool {
        perSide ?? false
    }
}

struct Library: Codable, Sendable {
    let exercises: [Exercise]
    let groups: [ExerciseGroup]
    let routines: [Routine]
    let poses: [String: Pose]
    let categoryLabels: [String: String]
    let groupColors: [String]
    let groupIcons: [String]

    static let shared: Library = {
        guard let url = Bundle.main.url(forResource: "library", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let lib = try? JSONDecoder().decode(Library.self, from: data) else {
            fatalError("library.json missing or invalid")
        }
        return lib
    }()

    static let categoryOrder = ["legs", "core", "upper", "cardio", "mobility"]

    var orderedCategories: [String] {
        let known = Self.categoryOrder.filter { categoryLabels[$0] != nil }
        let extra = categoryLabels.keys.filter { !Self.categoryOrder.contains($0) }.sorted()
        return known + extra
    }

    func exercise(id: String) -> Exercise? {
        exercises.first { $0.id == id }
    }

    func pose(named name: String) -> Pose {
        poses[name] ?? poses["stand"]!
    }

    func categoryLabel(for key: String) -> String {
        categoryLabels[key] ?? key.capitalized
    }
}
