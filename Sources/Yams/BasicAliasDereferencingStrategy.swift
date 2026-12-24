public class BasicAliasDereferencingStrategy: AliasDereferencingStrategy {
    public init() {}

    private var map: [Anchor: Value] = .init()
}

extension BasicAliasDereferencingStrategy {

    public subscript(_ key: Anchor) -> Value? {
        get { map[key] }
        set { map[key] = newValue }
    }
}
