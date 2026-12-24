internal final class DocumentAliasDereferencingStrategy: AliasDereferencingStrategy {
    private let base: any AliasDereferencingStrategy
    private var recordedAnchors: Set<Anchor> = []

    init(_ base: any AliasDereferencingStrategy) {
        self.base = base
    }
}

extension DocumentAliasDereferencingStrategy {

    subscript(_ key: Anchor) -> Value? {
        get { recordedAnchors.contains(key) ? base[key] : nil }
        set {
            recordedAnchors.insert(key)
            base[key] = newValue
        }
    }
}
