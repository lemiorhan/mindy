public enum EditRejection: Error, Equatable, Sendable {
    case selfLink
    case duplicateStructuralLink
    case wouldCreateCycle
    case centerTitleNeedsCenter
    case ownThemeNeedsCenterOrFreeNode
    case mapLayoutNeedsCenterOrFreeNode
    case textNeedsRelationshipLink

    public var message: String {
        switch self {
        case .selfLink:
            "A link needs two different nodes."
        case .duplicateStructuralLink:
            "These two nodes are already joined by a structural link in this direction."
        case .wouldCreateCycle:
            "This link can't join the structure, because the structure would loop back on itself."
        case .centerTitleNeedsCenter:
            "Only a central node can have a center title."
        case .ownThemeNeedsCenterOrFreeNode:
            "Only a central node or a free node can choose its own theme."
        case .mapLayoutNeedsCenterOrFreeNode:
            "Only a central node or a free node can lay out as a map."
        case .textNeedsRelationshipLink:
            "Only a relationship link can have text."
        }
    }
}
