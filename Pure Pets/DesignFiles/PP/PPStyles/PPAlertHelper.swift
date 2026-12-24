import UIKit

// Raw values also travel in the boxed actionStyles arrays from Objective-C.
@objc public enum PPAlertType: Int {
    case success, error, warning, info, confirmation, textInput
}

@objc public enum PPAlertActionStyle: Int {
    case primary, secondary, destructive, cancel
}

public typealias AlertCompletionBlock = (String?, Bool) -> Void
public typealias PPAlertSimpleActionBlock = () -> Void

struct PPAlertChoice {
    let title: String
    var style: PPAlertActionStyle
    let perform: ((String) -> Void)?

    init(_ title: String, _ style: PPAlertActionStyle, receive: ((String) -> Void)?) {
        self.title = title
        self.style = style
        self.perform = receive
    }

    init(_ title: String, _ style: PPAlertActionStyle, action: PPAlertSimpleActionBlock?) {
        self.init(title, style, receive: action.map { callback in { _ in callback() } })
    }
}

struct PPAlertInput {
    var placeholder: String?
    var initialText: String?
    var secure = false
    var keyboard: UIKeyboardType = .default
    var verification = false
}

struct PPAlertRequest {
    let type: PPAlertType
    let title: String
    let subtitle: String
    let icon: UIImage?
    let choices: [PPAlertChoice]
    let input: PPAlertInput?
    let isSheet: Bool
    let cancelIndex: Int?
    let defaultIndex: Int?
    let presentationFailed: PPAlertSimpleActionBlock?

    static var ok: String { Language.get("OK", alter: nil) ?? NSLocalizedString("OK", comment: "") }

    init(_ type: PPAlertType, _ title: String, _ subtitle: String?, icon: UIImage? = nil,
         choices: [PPAlertChoice], input: PPAlertInput? = nil,
         isSheet: Bool = false, allowsDismissal: Bool = false,
         presentationFailed: PPAlertSimpleActionBlock? = nil) {
        func message(_ text: String?, fallback: String) -> String {
            guard let text, !text.isEmpty else { return "" }
            return PPFirebaseSessionBridge.publicMessage(forText: text, fallbackKey: fallback)
        }
        self.type = type
        let key = type == .error ? "Error" : (type == .warning ? "alert_eyebrow_warning" : "Info")
        self.title = message(title, fallback: key)
        self.subtitle = message(subtitle, fallback: "SomethingWentWrong")
        self.icon = icon
        self.input = input
        self.isSheet = isSheet
        self.presentationFailed = presentationFailed
        let items = choices.isEmpty ? [PPAlertChoice(Self.ok, .cancel, action: nil)] : choices
        self.choices = items
        cancelIndex = allowsDismissal ? items.firstIndex { $0.style == .cancel } : nil
        let primary = items.indices.filter { items[$0].style == .primary }
        defaultIndex = primary.count == 1 ? primary.first : nil
    }

    static func prompt(_ type: PPAlertType, _ title: String, _ subtitle: String?, icon: UIImage? = nil,
                       confirm: String?, cancel: String?, confirmAction: AlertCompletionBlock?,
                       cancelAction: PPAlertSimpleActionBlock?) -> Self {
        var items = [PPAlertChoice]()
        if let cancel, !cancel.isEmpty {
            items.append(PPAlertChoice(cancel, .cancel, action: cancelAction))
        }
        let label = confirm.flatMap { $0.isEmpty ? nil : $0 } ?? ok
        items.append(PPAlertChoice(label, type == .error ? .destructive : .primary,
                                   receive: confirmAction.map { callback in { callback($0, true) } }))
        return Self(type, title, subtitle, icon: icon, choices: items,
                    input: type == .textInput ? PPAlertInput() : nil, allowsDismissal: items.count > 1)
    }

    var canCoalesce: Bool {
        !isSheet && type != .confirmation && input == nil && choices.count == 1 && choices[0].perform == nil
    }
}

/// Selector-compatible entry points. PPAlert owns all UIKit presentation and interaction.
@objc(PPAlertHelper)
public final class PPAlertHelper: NSObject {
    private static func present(_ presenter: UIViewController?, _ make: @escaping @MainActor () -> PPAlertRequest) {
        // Some Objective-C callers present straight from an asynchronous completion.
        let show: @MainActor () -> Void = {
            PPAlert(request: make()).show(in: presenter)
        }
        if Thread.isMainThread {
            MainActor.assumeIsolated { show() }
        } else {
            DispatchQueue.main.async { show() }
        }
    }

    private static func status(_ type: PPAlertType, in vc: UIViewController?, title: String,
                               subtitle: String?, completion: PPAlertSimpleActionBlock?) {
        present(vc) {
            PPAlertRequest(type, title, subtitle,
                           choices: [PPAlertChoice(PPAlertRequest.ok, .primary, action: completion)])
        }
    }

    @objc(showSuccessIn:title:subtitle:)
    public static func showSuccess(in vc: UIViewController?, title: String, subtitle: String?) {
        showSuccess(in: vc, title: title, subtitle: subtitle, OKAction: nil)
    }

    @objc(showSuccessIn:title:subtitle:OKAction:)
    public static func showSuccess(in vc: UIViewController?, title: String, subtitle: String?,
                                   OKAction: AlertCompletionBlock?) {
        present(vc) {
            .prompt(.success, title, subtitle, confirm: nil, cancel: nil, confirmAction: OKAction, cancelAction: nil)
        }
    }

    @objc(showSuccessIn:title:subtitle:confirmAction:cancelAction:)
    public static func showSuccess(in vc: UIViewController?, title: String, subtitle: String?,
                                   confirmAction: AlertCompletionBlock?, cancelAction: PPAlertSimpleActionBlock?) {
        present(vc) {
            .prompt(.success, title, subtitle, confirm: nil,
                    cancel: Language.get("Cancel", alter: nil) ?? NSLocalizedString("Cancel", comment: ""),
                    confirmAction: confirmAction, cancelAction: cancelAction)
        }
    }

    @objc(showFailIn:title:subtitle:completion:)
    public static func showFail(in vc: UIViewController?, title: String, subtitle: String?,
                                completion: PPAlertSimpleActionBlock?) {
        status(.error, in: vc, title: title, subtitle: subtitle, completion: completion)
    }

    @objc(showErrorIn:title:subtitle:)
    public static func showError(in vc: UIViewController?, title: String, subtitle: String?) {
        showError(in: vc, title: title, subtitle: subtitle, completion: nil)
    }

    @objc(showErrorIn:title:subtitle:completion:)
    public static func showError(in vc: UIViewController?, title: String, subtitle: String?,
                                 completion: PPAlertSimpleActionBlock?) {
        showFail(in: vc, title: title, subtitle: subtitle, completion: completion)
    }

    @objc(showWarningIn:title:subtitle:)
    public static func showWarning(in vc: UIViewController?, title: String, subtitle: String?) {
        showWarning(in: vc, title: title, subtitle: subtitle, completion: nil)
    }

    @objc(showWarningIn:title:subtitle:completion:)
    public static func showWarning(in vc: UIViewController?, title: String, subtitle: String?,
                                   completion: PPAlertSimpleActionBlock?) {
        status(.warning, in: vc, title: title, subtitle: subtitle, completion: completion)
    }

    @objc(showInfoIn:title:subtitle:)
    public static func showInfo(in vc: UIViewController?, title: String, subtitle: String?) {
        showInfo(in: vc, title: title, subtitle: subtitle, completion: nil)
    }

    @objc(showInfoIn:title:subtitle:completion:)
    public static func showInfo(in vc: UIViewController?, title: String, subtitle: String?,
                                completion: PPAlertSimpleActionBlock?) {
        status(.info, in: vc, title: title, subtitle: subtitle, completion: completion)
    }

    @objc(showInfoIn:title:subtitle:primaryButton:secondaryButton:primaryBlock:secondaryBlock:)
    public static func showInfo(in vc: UIViewController?, title: String, subtitle: String?,
                                primaryButton: String, secondaryButton: String,
                                primaryBlock: PPAlertSimpleActionBlock?, secondaryBlock: PPAlertSimpleActionBlock?) {
        present(vc) {
            PPAlertRequest(.info, title, subtitle, choices: [
                PPAlertChoice(primaryButton, .primary, action: primaryBlock),
                PPAlertChoice(secondaryButton, .secondary, action: secondaryBlock)
            ])
        }
    }

    @objc(showConfirmationIn:title:subtitle:confirmButton:cancelButton:icon:confirmBlock:cancelBlock:)
    public static func showConfirmation(in vc: UIViewController?, title: String, subtitle: String?,
                                         confirmButton: String?, cancelButton: String?, icon: UIImage?,
                                         confirmBlock: AlertCompletionBlock?, cancelBlock: PPAlertSimpleActionBlock?) {
        present(vc) {
            .prompt(.confirmation, title, subtitle, icon: icon, confirm: confirmButton, cancel: cancelButton,
                    confirmAction: confirmBlock, cancelAction: cancelBlock)
        }
    }

    @objc(showConfirmationIn:title:subtitle:placeholder:confirmButton:cancelButton:confirmBlock:cancelBlock:)
    public static func showConfirmation(in vc: UIViewController?, title: String, subtitle: String?,
                                         placeholder: String?, confirmButton: String?, cancelButton: String?,
                                         confirmBlock: PPAlertSimpleActionBlock?, cancelBlock: PPAlertSimpleActionBlock?) {
        showConfirmation(in: vc, title: title, subtitle: subtitle, placeholder: placeholder,
                         confirmButton: confirmButton, cancelButton: cancelButton, icon: nil,
                         confirmBlock: confirmBlock, cancelBlock: cancelBlock)
    }

    // These two selectors have always been confirmations, even with a nonempty placeholder.
    @objc(showConfirmationIn:title:subtitle:placeholder:confirmButton:cancelButton:icon:confirmBlock:cancelBlock:)
    public static func showConfirmation(in vc: UIViewController?, title: String, subtitle: String?,
                                         placeholder: String?, confirmButton: String?, cancelButton: String?, icon: UIImage?,
                                         confirmBlock: PPAlertSimpleActionBlock?, cancelBlock: PPAlertSimpleActionBlock?) {
        showConfirmation(in: vc, title: title, subtitle: subtitle, confirmButton: confirmButton,
                         cancelButton: cancelButton, icon: icon,
                         confirmBlock: { _, _ in confirmBlock?() }, cancelBlock: cancelBlock)
    }

    @objc(showThreeActionConfirmationIn:title:subtitle:primaryButton:primaryStyle:secondaryButton:secondaryStyle:tertiaryButton:tertiaryStyle:primaryBlock:secondaryBlock:tertiaryBlock:)
    public static func showThreeActionConfirmation(in vc: UIViewController?, title: String, subtitle: String?,
                                                   primaryButton: String?, primaryStyle: UIAlertAction.Style,
                                                   secondaryButton: String?, secondaryStyle: UIAlertAction.Style,
                                                   tertiaryButton: String?, tertiaryStyle: UIAlertAction.Style,
                                                   primaryBlock: PPAlertSimpleActionBlock?,
                                                   secondaryBlock: PPAlertSimpleActionBlock?,
                                                   tertiaryBlock: PPAlertSimpleActionBlock?) {
        present(vc) {
            var items = [PPAlertChoice]()
            func append(_ name: String?, _ style: UIAlertAction.Style, _ role: PPAlertActionStyle,
                        _ action: PPAlertSimpleActionBlock?) {
                guard let name, !name.isEmpty else { return }
                let actual: PPAlertActionStyle = style == .cancel ? .cancel : (style == .destructive ? .destructive : role)
                items.append(PPAlertChoice(name, actual, action: action))
            }
            append(primaryButton, primaryStyle, .primary, primaryBlock)
            append(secondaryButton, secondaryStyle, .secondary, secondaryBlock)
            append(tertiaryButton, tertiaryStyle, .secondary, tertiaryBlock)
            return PPAlertRequest(.confirmation, title, subtitle, choices: items, allowsDismissal: tertiaryStyle == .cancel)
        }
    }

    @objc(showActionSheetIn:title:subtitle:actions:actionStyles:cancelTitle:completion:)
    public static func showActionSheet(in vc: UIViewController?, title: String, subtitle: String?,
                                        actions: [String], actionStyles: [NSNumber]?, cancelTitle: String?,
                                        completion: ((Int) -> Void)?) {
        present(vc) {
            var items = [PPAlertChoice]()
            for (index, label) in actions.enumerated() where !label.isEmpty {
                let raw = actionStyles.flatMap { $0.indices.contains(index) ? $0[index].intValue : nil }
                let role = raw.flatMap { PPAlertActionStyle(rawValue: $0) } ?? .primary
                items.append(PPAlertChoice(label, role, action: { completion?(index) }))
            }
            let options = items.indices.filter { items[$0].style != .cancel }
            if options.count > 1 && options.allSatisfy({ items[$0].style == .primary }) {
                for index in options { items[index].style = .secondary }
            }
            let canCancel = !(cancelTitle?.isEmpty ?? true)
            let cancel: PPAlertSimpleActionBlock = { completion?(-1) }
            if let cancelTitle, canCancel {
                items.append(PPAlertChoice(cancelTitle, .cancel, action: cancel))
            }
            return PPAlertRequest(.confirmation, title, subtitle, choices: items, isSheet: true,
                                  allowsDismissal: canCancel, presentationFailed: canCancel ? cancel : nil)
        }
    }

    @objc(showVerificationCodeIn:title:subtitle:placeholder:confirm:cancel:completion:)
    public static func showVerificationCode(in vc: UIViewController?, title: String, subtitle: String?,
                                            placeholder: String, confirm: String, cancel: String,
                                            completion: @escaping (String?) -> Void) {
        present(vc) {
            PPAlertRequest(.textInput, title, subtitle, icon: UIImage(systemName: "shield.checkered"),
                           choices: [
                            PPAlertChoice(confirm, .primary, receive: { completion($0) }),
                            PPAlertChoice(cancel, .cancel, action: { completion(nil) })
                           ], input: PPAlertInput(placeholder: placeholder, keyboard: .numberPad, verification: true),
                           presentationFailed: { completion(nil) })
        }
    }

    @objc(showTextFieldAlertIn:title:subtitle:placeholder:initialText:confirmText:cancelText:completion:)
    public static func showTextField(in vc: UIViewController?, title: String, subtitle: String?,
                                     placeholder: String?, initialText: String?, confirmText: String?,
                                     cancelText: String?, completion: @escaping AlertCompletionBlock) {
        showTextField(in: vc, title: title, subtitle: subtitle, placeholder: placeholder, initialText: initialText,
                      confirmText: confirmText, cancelText: cancelText, destructive: false, completion: completion)
    }

    @objc(showTextFieldAlertIn:title:subtitle:placeholder:initialText:confirmText:cancelText:destructive:completion:)
    public static func showTextField(in vc: UIViewController?, title: String, subtitle: String?,
                                     placeholder: String?, initialText: String?, confirmText: String?,
                                     cancelText: String?, destructive: Bool, completion: @escaping AlertCompletionBlock) {
        input(in: vc, title: title, subtitle: subtitle,
              field: PPAlertInput(placeholder: placeholder, initialText: initialText),
              confirm: confirmText, cancel: cancelText, destructive: destructive, icon: nil, completion: completion)
    }

    @objc(showDestructiveTextFieldAlertIn:title:subtitle:placeholder:initialText:confirmText:cancelText:icon:completion:)
    public static func showDestructiveTextField(in vc: UIViewController?, title: String, subtitle: String?,
                                                placeholder: String?, initialText: String?, confirmText: String?,
                                                cancelText: String?, icon: UIImage?,
                                                completion: @escaping AlertCompletionBlock) {
        input(in: vc, title: title, subtitle: subtitle,
              field: PPAlertInput(placeholder: placeholder, initialText: initialText),
              confirm: confirmText, cancel: cancelText, destructive: true, icon: icon, completion: completion)
    }

    @objc(showTextPromptIn:title:subtitle:placeholder:initialText:confirmText:cancelText:completion:)
    public static func showTextPrompt(in vc: UIViewController?, title: String, subtitle: String?,
                                      placeholder: String?, initialText: String?, confirmText: String?,
                                      cancelText: String?, completion: @escaping (String?) -> Void) {
        showTextPrompt(in: vc, title: title, subtitle: subtitle, placeholder: placeholder, initialText: initialText,
                       confirmText: confirmText, cancelText: cancelText, secureEntry: false,
                       keyboardType: .default, completion: completion)
    }

    @objc(showTextPromptIn:title:subtitle:placeholder:initialText:confirmText:cancelText:secureEntry:keyboardType:completion:)
    public static func showTextPrompt(in vc: UIViewController?, title: String, subtitle: String?,
                                      placeholder: String?, initialText: String?, confirmText: String?,
                                      cancelText: String?, secureEntry: Bool, keyboardType: UIKeyboardType,
                                      completion: @escaping (String?) -> Void) {
        input(in: vc, title: title, subtitle: subtitle,
              field: PPAlertInput(placeholder: placeholder, initialText: initialText,
                                  secure: secureEntry, keyboard: keyboardType),
              confirm: confirmText, cancel: cancelText, destructive: false, icon: nil) { text, confirmed in
            completion(confirmed ? text : nil)
        }
    }

    private static func input(in vc: UIViewController?, title: String, subtitle: String?, field: PPAlertInput,
                              confirm: String?, cancel: String?, destructive: Bool, icon: UIImage?,
                              completion: @escaping AlertCompletionBlock) {
        present(vc) {
            var items = [PPAlertChoice]()
            if let cancel, !cancel.isEmpty {
                items.append(PPAlertChoice(cancel, .cancel, action: { completion(nil, false) }))
            }
            let label = confirm.flatMap { $0.isEmpty ? nil : $0 } ?? PPAlertRequest.ok
            items.append(PPAlertChoice(label, destructive ? .destructive : .primary,
                                       receive: { completion($0, true) }))
            return PPAlertRequest(.textInput, title, subtitle, icon: icon,
                                  choices: items, input: field, allowsDismissal: items.count > 1,
                                  presentationFailed: { completion(nil, false) })
        }
    }
}
