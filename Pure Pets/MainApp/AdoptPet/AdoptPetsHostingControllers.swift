//
//  AdoptPetsHostingControllers.swift
//  Pure Pets
//
//  UIKit Hosting Controllers wrapping Adopt Pet SwiftUI List and Details screens.
//  Exposed to Objective-C with canonical `@objc(AdoptPetsViewController)` and
//  `@objc(AdoptPetDetailsViewController)` names to replace legacy view controllers.
//

import SwiftUI
import UIKit

// MARK: - AdoptPetsViewController (List)

@objc(AdoptPetsViewController)
final class AdoptPetsViewController: UIViewController {
    private var hostingController: UIHostingController<AnyView>?

    override init(nibName nibNameOrNil: String?, bundle nibBundleOrNil: Bundle?) {
        super.init(nibName: nibNameOrNil, bundle: nibBundleOrNil)
        self.hidesBottomBarWhenPushed = true
        self.modalPresentationStyle = .fullScreen
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        self.hidesBottomBarWhenPushed = true
        self.modalPresentationStyle = .fullScreen
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .ppBackground

        let attr = Language.semanticAttributeForCurrentLanguage()
        view.semanticContentAttribute = attr
        navigationController?.view.semanticContentAttribute = attr
        navigationController?.navigationBar.semanticContentAttribute = attr

        let isRTL = Language.isRTL()
        let adoptScreen = AdoptPetListScreen(
            onApplications: { [weak self] in
                guard let self else { return }
                PPAdoptionApplicationsController.open(from: self)
            },
            onSelectPet: { [weak self] pet in
                self?.openDetails(for: pet)
            },
            onAddPet: { [weak self] in
                self?.openAddPetForm()
            },
            onClose: { [weak self] in
                self?.handleClose()
            }
        )

        let directionalRoot = AnyView(
            adoptScreen
                .environment(\.layoutDirection, isRTL ? .rightToLeft : .leftToRight)
                .environment(\.locale, Locale(identifier: isRTL ? "ar" : "en"))
        )

        let hc = UIHostingController(rootView: directionalRoot)
        hc.view.semanticContentAttribute = attr
        self.hostingController = hc

        addChild(hc)
        hc.view.translatesAutoresizingMaskIntoConstraints = false
        hc.view.backgroundColor = .clear
        view.addSubview(hc.view)

        NSLayoutConstraint.activate([
            hc.view.topAnchor.constraint(equalTo: view.topAnchor),
            hc.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hc.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hc.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])

        hc.didMove(toParent: self)
    }

    private var previousNavigationBarHidden = false

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        let attr = Language.semanticAttributeForCurrentLanguage()
        view.semanticContentAttribute = attr
        navigationController?.view.semanticContentAttribute = attr
        navigationController?.navigationBar.semanticContentAttribute = attr
        hostingController?.view.semanticContentAttribute = attr
        previousNavigationBarHidden = navigationController?.isNavigationBarHidden ?? false
        navigationController?.setNavigationBarHidden(true, animated: animated)
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if !previousNavigationBarHidden {
            navigationController?.setNavigationBarHidden(false, animated: animated)
        }
    }

    private func openDetails(for pet: AdoptPetModel) {
        AdoptPetDetailsViewController(model: pet).openDetails(from: self)
    }

    private func openAddPetForm() {
        guard UserManager.shared().isUserLoggedIn() else {
            UserManager.showPromptOnTopController()
            return
        }

        let addVC = AddAdoptPetHostingController(pet: nil, onDismiss: nil, onSuccess: { [weak self] in
            self?.dismiss(animated: true)
        })
        addVC.modalPresentationStyle = .fullScreen
        present(addVC, animated: true)
    }

    private func handleClose() {
        if let nav = navigationController, nav.viewControllers.first != self {
            nav.popViewController(animated: true)
        } else {
            dismiss(animated: true)
        }
    }
}

// MARK: - AdoptPetDetailsViewController (Details)

@objc(AdoptPetDetailsViewController)
final class AdoptPetDetailsViewController: UIViewController {
    private var hostingController: UIHostingController<AnyView>?
    private let petModel: AdoptPetModel?
    private let isOwner: Bool
    private var previousNavigationBarHidden = false

    @objc(initWithModel:)
    init(model: AdoptPetModel?) {
        self.petModel = model
        let currentUID = UserManager.shared().currentUser?.id ?? ""
        self.isOwner = {
            guard let model else { return false }
            return !model.ownerID.isEmpty && model.ownerID == currentUID
        }()
        super.init(nibName: nil, bundle: nil)
        self.hidesBottomBarWhenPushed = true
        self.modalPresentationStyle = .fullScreen
    }

    @objc(initWithModel:isOwner:)
    init(model: AdoptPetModel?, isOwner: Bool) {
        self.petModel = model
        self.isOwner = isOwner
        super.init(nibName: nil, bundle: nil)
        self.hidesBottomBarWhenPushed = true
        self.modalPresentationStyle = .fullScreen
    }

    required init?(coder: NSCoder) {
        self.petModel = nil
        self.isOwner = false
        super.init(coder: coder)
        self.hidesBottomBarWhenPushed = true
        self.modalPresentationStyle = .fullScreen
    }

    // Keep the listing underneath the application even for standalone entry points.
    @objc(openDetailsFrom:)
    func openDetails(from source: UIViewController) {
        guard source.presentedViewController == nil, !source.isBeingDismissed else { return }
        let animated = !UIAccessibility.isReduceMotionEnabled
        if let navigation = source.navigationController {
            guard navigation.topViewController === source, navigation.transitionCoordinator == nil,
                  !navigation.isBeingDismissed else { return }
            navigation.pushViewController(self, animated: animated)
        } else {
            let navigation = PPNavigationController(rootViewController: self)
            navigation.modalPresentationStyle = .fullScreen
            source.present(navigation, animated: animated)
        }
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemGroupedBackground

        let attr = Language.semanticAttributeForCurrentLanguage()
        view.semanticContentAttribute = attr
        navigationController?.view.semanticContentAttribute = attr
        navigationController?.navigationBar.semanticContentAttribute = attr

        guard let model = petModel else {
            showEmptyFallback()
            return
        }

        weak var weakSelf = self
        let detailsScreen = AdoptPetDetailsScreen(
            pet: model,
            isOwner: isOwner,
            hostViewControllerProvider: {
                return weakSelf
            }
        )

        let isRTL = Language.isRTL()
        let directionalRoot = AnyView(
            detailsScreen
                .environment(\.layoutDirection, isRTL ? .rightToLeft : .leftToRight)
                .environment(\.locale, Locale(identifier: isRTL ? "ar" : "en"))
        )

        let hc = UIHostingController(rootView: directionalRoot)
        hc.view.semanticContentAttribute = attr
        self.hostingController = hc

        addChild(hc)
        hc.view.translatesAutoresizingMaskIntoConstraints = false
        hc.view.backgroundColor = .clear
        view.addSubview(hc.view)

        NSLayoutConstraint.activate([
            hc.view.topAnchor.constraint(equalTo: view.topAnchor),
            hc.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hc.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hc.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])

        hc.didMove(toParent: self)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        let attr = Language.semanticAttributeForCurrentLanguage()
        view.semanticContentAttribute = attr
        navigationController?.view.semanticContentAttribute = attr
        navigationController?.navigationBar.semanticContentAttribute = attr
        hostingController?.view.semanticContentAttribute = attr
        previousNavigationBarHidden = navigationController?.isNavigationBarHidden ?? false
        navigationController?.setNavigationBarHidden(true, animated: animated)
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if !previousNavigationBarHidden {
            navigationController?.setNavigationBarHidden(false, animated: animated)
        }
    }

    private func showEmptyFallback() {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 16
        stack.alignment = .center
        stack.translatesAutoresizingMaskIntoConstraints = false

        let label = UILabel()
        label.text = PPAdoptLang("adopt_list_error_title")
        label.textColor = .secondaryLabel
        label.textAlignment = .center

        let closeBtn = UIButton(type: .system)
        closeBtn.setTitle(PPAdoptLang("Close"), for: .normal)
        closeBtn.addTarget(self, action: #selector(handleCloseFallback), for: .touchUpInside)

        stack.addArrangedSubview(label)
        stack.addArrangedSubview(closeBtn)

        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
    }

    @objc private func handleCloseFallback() {
        if let nav = navigationController, nav.viewControllers.first != self {
            nav.popViewController(animated: true)
        } else {
            dismiss(animated: true)
        }
    }
}
