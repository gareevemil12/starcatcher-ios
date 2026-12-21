import UIKit

final class GameViewController: UIViewController {

    override func loadView() {
        view = GameView(frame: UIScreen.main.bounds)
    }

    override var prefersStatusBarHidden: Bool { true }

    override var prefersHomeIndicatorAutoHidden: Bool { true }

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .portrait }
}
