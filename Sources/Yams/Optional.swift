extension Optional {
    internal var certain: Wrapped {
        guard let self else { preconditionFailure("unreachable") }
        return self
    }
}
