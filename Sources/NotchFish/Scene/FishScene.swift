import SpriteKit

// STUB — owned by the Scene agent. Previous implementation: `git show HEAD:Sources/NotchFish/Scene/FishScene.swift`.
final class FishScene: SKScene {
    let game: Game
    var notchRange: ClosedRange<CGFloat>?
    init(size: CGSize, game: Game) {
        self.game = game
        super.init(size: size)
        backgroundColor = .black; scaleMode = .resizeFill; anchorPoint = .zero
    }
    required init?(coder: NSCoder) { fatalError() }
}
