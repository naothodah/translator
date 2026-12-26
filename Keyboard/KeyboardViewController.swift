import SwiftUI
import UIKit

@MainActor
final class KeyboardViewController: UIInputViewController {
    private let model = KeyboardInputModel()
    private let globeButton = UIButton(type: .system)
    private var heightConstraint: NSLayoutConstraint?

    override func viewDidLoad() {
        super.viewDidLoad()

        // iOS supplies its input-mode menu via this standard selector.
        // iOS предоставляет меню переключения через стандартный селектор.
        globeButton.setImage(UIImage(systemName: "globe"), for: .normal)
        globeButton.accessibilityLabel = "Сменить клавиатуру / Switch keyboard"
        globeButton.addTarget(
            self,
            action: #selector(handleInputModeList(from:with:)),
            for: .allTouchEvents
        )

        let host = UIHostingController(rootView: KeyboardView(
            model: model,
            hostInsert: { [weak self] in self?.textDocumentProxy.insertText($0) },
            hostDelete: { [weak self] in self?.textDocumentProxy.deleteBackward() }
        ))
        addChild(host)
        let stack = UIStackView(arrangedSubviews: [globeButton, host.view])
        stack.axis = .vertical
        stack.spacing = 0
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.topAnchor),
            stack.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])
        host.didMove(toParent: self)
        let height = view.heightAnchor.constraint(equalToConstant: 360)
        height.priority = .defaultHigh
        height.isActive = true
        heightConstraint = height
        refreshAccess()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        refreshAccess()
    }

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        // No documentContextBeforeInput/documentContextAfterInput reads.
        // Не читаем текст до и после курсора в чужом приложении.
        refreshAccess()
    }

    override func viewWillDisappear(_ animated: Bool) {
        model.endSession()
        super.viewWillDisappear(animated)
    }

    private func refreshAccess() {
        model.updateFullAccess(hasFullAccess)
        globeButton.isHidden = !needsInputModeSwitchKey
    }
}
