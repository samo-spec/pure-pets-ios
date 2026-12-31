import SwiftUI
import UIKit

// AddNewAd owns the durable draft, media selection, validation and submission.
// Visible controls and navigation are all hosted by this one SwiftUI tree.
@MainActor
@objc public protocol PPAdSaleGuideActions: AnyObject {
    func saleClose()
    func saleDraft()
    func saleAdd()
    func saleUndo()
    @objc(saleMove:to:) func saleMove(_ index: Int, to: Int)
    @objc(saleOpen:) func saleOpen(_ index: Int)
    @objc(saleRemove:) func saleRemove(_ index: Int)
    @objc(saleReplace:) func saleReplace(_ index: Int)
    func saleSpecies()
    func saleBreed()
    func saleLocation()
    @objc(saleGender:) func saleGender(_ value: String)
    @objc(saleTitle:) func saleTitle(_ text: String)
    @objc(saleAge:) func saleAge(_ months: Int)
    @objc(salePrice:) func salePrice(_ raw: String)
    @objc(saleDescription:) func saleDescription(_ text: String)
    @objc(saleIssueForStep:) func saleIssue(for step: Int) -> String?
    func saleSubmit()
}

@MainActor
@objc(PPAdSaleGuide)
public final class PPAdSaleGuide: NSObject, ObservableObject {
    fileprivate weak var actions: PPAdSaleGuideActions?
    fileprivate let editing: Bool
    fileprivate let allowsVideo: Bool
    fileprivate let limit: Int
    fileprivate let fixedSpecies: Bool
    @Published fileprivate var step = 0
    @objc public var draftStep: Int {
        get { min(step, 3) }
        set { step = min(3, max(0, newValue)) }
    }
    @Published fileprivate var isRTL = false
    @Published fileprivate var title = ""
    @Published fileprivate var age = ""
    @Published fileprivate var price = ""
    @Published fileprivate var details = ""
    @Published fileprivate var species = ""
    @Published fileprivate var breed = ""
    @Published fileprivate var hasBreeds = false
    @Published fileprivate var gender = ""
    @Published fileprivate var location = ""
    @Published fileprivate var thumbnails: [UIImage] = []
    @Published fileprivate var videos: IndexSet = []
    @Published fileprivate var canUndo = false
    @Published fileprivate var loading = false
    @Published fileprivate var uploading = false
    @Published fileprivate var progress: Double = 0
    @Published fileprivate var error: String?

    @objc(initWithActions:editing:allowsVideo:limit:fixedSpecies:)
    public init(actions: PPAdSaleGuideActions, editing: Bool, allowsVideo: Bool, limit: Int, fixedSpecies: Bool) {
        self.actions = actions
        self.editing = editing
        self.allowsVideo = allowsVideo
        self.limit = limit
        self.fixedSpecies = fixedSpecies
        super.init()
    }

    @objc public func makeController() -> UIViewController {
        let host = UIHostingController(rootView: SaleGuideScreen(model: self))
        host.view.backgroundColor = .systemBackground
        return host
    }

    @objc(loadTitle:age:price:details:)
    public func load(title: String, age: String, price: String, details: String) {
        self.title = title
        self.age = age
        self.price = price
        self.details = details
    }

    @objc(updateSpecies:breed:hasBreeds:gender:location:rtl:)
    public func update(species: String, breed: String, hasBreeds: Bool, gender: String, location: String, rtl: Bool) {
        self.isRTL = rtl
        self.species = species
        self.breed = breed
        self.hasBreeds = hasBreeds
        self.gender = gender
        self.location = location
        self.error = nil
    }

    @objc(updateImages:videos:canUndo:)
    public func update(images: [UIImage], videos: IndexSet, canUndo: Bool) {
        thumbnails = images
        self.videos = videos
        self.canUndo = canUndo
        error = nil
    }

    @objc(setLoading:uploading:)
    public func set(loading: Bool, uploading: Bool) {
        self.loading = loading
        self.uploading = uploading
        if !uploading { progress = 0 }
    }

    @objc(setTransferProgress:)
    public func setTransferProgress(_ value: Double) {
        if uploading { progress = max(0, min(1, value)) }
    }
}

private func saleString(_ key: String) -> String {
    Language.get(key, alter: key) ?? key
}

private struct SaleGuideScreen: View {
    @ObservedObject var model: PPAdSaleGuide
    private var step: Int { model.step }
    @State private var returningToReview = false
    @FocusState private var focused: Field?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    private enum Field: Hashable { case title, age, price, details }

    private var heading: String {
        ["opening", "identity", "offer", "place", "review"][step]
    }

    private var nextLabel: String {
        if step == 4 { return saleString(model.editing ? "ad_save_changes" : "ad_publish") }
        return saleString(step == 3 || returningToReview ? "pp.guide.sale.check" : "pp.guide.sale.next")
    }

    var body: some View {
        VStack(spacing: 0) {
            PPPetGuideNavigation(
                title: saleString(model.editing ? "pp.guide.sale.edit" : "pp.guide.sale.create"),
                close: { focused = nil; model.actions?.saleClose() },
                draftTitle: saleString("pp.guide.sale.draft"),
                draft: { focused = nil; model.actions?.saleDraft() }
            )
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    PPPetGuideHeader(
                        step: step,
                        title: saleString("pp.guide.sale." + heading),
                        subtitle: saleString("pp.guide.sale." + heading + ".hint")
                    )
                    page
                }
                .padding(.horizontal, 20)
                .padding(.top, 10)
                .padding(.bottom, 24)
                .frame(maxWidth: 660, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .id(step)
            .accessibilityIdentifier("addNewAd.formScroll")
            if let error = model.error {
                Text(error)
                    .foregroundStyle(Color.red)
                    .font(.custom("Beiruti-Bold", size: 17, relativeTo: .callout))
                    .multilineTextAlignment(.leading)
                    .padding(.horizontal, 20)
                    .padding(.top, 6)
            }
            PPPetGuideFooter(
                step: step, nextTitle: nextLabel, enabled: !model.loading && !model.uploading,
                back: { go(to: max(0, step - 1), fromReview: false) },
                next: advance
            )
        }
        .frame(maxWidth: 700)
        .frame(maxWidth: .infinity)
        .background(Color(uiColor: .systemBackground).ignoresSafeArea())
        .foregroundStyle(.primary)
        .tint(PPPetGuideStyle.action)
        .disabled(model.uploading || model.loading)
        .accessibilityHidden(model.uploading || model.loading)
        .overlay {
            if model.loading || model.uploading { transfer }
        }
        .environment(\.layoutDirection, model.isRTL ? .rightToLeft : .leftToRight)
        .environment(\.locale, Locale(identifier: model.isRTL ? "ar" : "en"))
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button(saleString("pp.guide.sale.done")) { focused = nil }
            }
        }
    }

    private var transfer: some View {
        ZStack {
            Color.black.opacity(0.18).ignoresSafeArea()
            VStack(spacing: 12) {
                if model.uploading && model.progress > 0 {
                    ProgressView(value: model.progress).frame(maxWidth: 200)
                } else {
                    ProgressView()
                }
                Text(saleString(model.uploading ? "uploading_images" : "pp.guide.sale.loading"))
                    .font(.custom("Beiruti-Bold", size: 18))
                    .multilineTextAlignment(.center)
            }
            .padding(24)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20))
            .padding(20)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var page: some View {
        switch step {
        case 0:
            gallery
            entry("ad_title_field", "ad_title_placeholder", .title, .default,
                  text: binding(\.title) { model.actions?.saleTitle($0) })
        case 1:
            picker("ad_species_field_title", "ad_select_species", model.species,
                   disabled: model.fixedSpecies, id: "addNewAd.speciesPicker") { model.actions?.saleSpecies() }
            picker("Breed", "ad_select_breed", model.breed,
                   disabled: model.species.isEmpty, id: "addNewAd.breedPicker") { model.actions?.saleBreed() }
            if !model.species.isEmpty && !model.hasBreeds {
                Text(saleString("pp.guide.sale.loadBreed")).foregroundStyle(.secondary)
            }
            entry("age_months", "enter_pet_age_in_months", .age, .numberPad,
                  text: binding(\.age) { raw in
                      let digits = raw.map { digit in digit.wholeNumberValue.map { String($0) } ?? "?" }.joined()
                      let months = Int(digits) ?? 0
                      model.actions?.saleAge(max(0, months))
                  })
            genderSelector
        case 2:
            entry("ad_price_qar_title", "ad_price_placeholder", .price, .decimalPad,
                  text: binding(\.price) { model.actions?.salePrice($0) })
            VStack(alignment: .leading, spacing: 8) {
                label("ad_description_title")
                Text(saleString("ad_description_placeholder"))
                    .font(.custom("Beiruti-Regular", size: 17))
                    .foregroundStyle(.secondary)
                TextEditor(text: binding(\.details) { model.actions?.saleDescription($0) })
                    .font(.custom("Beiruti-Medium", size: 19))
                    .focused($focused, equals: .details)
                    .accessibilityLabel(Text(saleString("ad_description_title")))
                    .frame(minHeight: 150)
                    .padding(10)
                    .overlay(inputOutline(.details))
            }
        case 3:
            picker("adLocation", "select_location", model.location,
                   disabled: false, id: "addNewAd.location") { model.actions?.saleLocation() }
        default:
            review
        }
    }

    private var gallery: some View {
        PPPetGuideGallery(
            count: model.thumbnails.count, limit: model.limit, allowsVideo: model.allowsVideo,
            add: { focused = nil; model.actions?.saleAdd() },
            move: { source, target in model.actions?.saleMove(source, to: target) },
            remove: { model.actions?.saleRemove($0) },
            replace: { model.actions?.saleReplace($0) },
            undo: model.canUndo ? { () -> Void in model.actions?.saleUndo() } : nil,
            open: { model.actions?.saleOpen($0) },
            itemDescription: { index in
                guard model.thumbnails.indices.contains(index) else { return nil }
                if model.videos.contains(index) { return saleString("pp.guide.sale.video") }
                return model.thumbnails[index].size == .zero ? saleString("pp.guide.sale.unavailable") : nil
            }
        ) { index in
            if model.thumbnails.indices.contains(index) {
                thumbnail(index)
            }
        }
    }

    @ViewBuilder private func thumbnail(_ index: Int) -> some View {
        let image = model.thumbnails[index]
        if image.size.width > 0 && image.size.height > 0 {
            Image(uiImage: image).resizable().scaledToFill()
                .overlay {
                    if model.videos.contains(index) {
                        Image(systemName: "play.circle.fill")
                            .font(.title2)
                            .foregroundStyle(Color.white, Color.black.opacity(0.62))
                            .accessibilityLabel(Text(saleString("pp.guide.sale.video")))
                    }
                }
        } else {
            Color(uiColor: .secondarySystemBackground)
                .overlay {
                    Image(systemName: "photo")
                        .accessibilityLabel(Text(saleString("pp.guide.sale.unavailable")))
                }
        }
    }

    private func label(_ key: String) -> some View {
        Text(saleString(key))
            .font(.custom("Beiruti-Bold", size: 18, relativeTo: .headline))
    }

    private func binding(_ path: ReferenceWritableKeyPath<PPAdSaleGuide, String>, change: @escaping (String) -> Void) -> Binding<String> {
        Binding(get: { model[keyPath: path] }, set: { value in
            guard model[keyPath: path] != value else { return }
            model[keyPath: path] = value
            model.error = nil
            change(value)
        })
    }

    private func inputOutline(_ field: Field) -> some View {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .strokeBorder(focused == field ? PPPetGuideStyle.action : Color(uiColor: .separator),
                          lineWidth: focused == field ? 1.5 : 0.75)
    }

    private func entry(_ key: String, _ prompt: String, _ field: Field, _ keyboard: UIKeyboardType,
                       text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            label(key)
            TextField(saleString(prompt), text: text)
                .keyboardType(keyboard)
                .font(.custom("Beiruti-Medium", size: 19))
                .focused($focused, equals: field)
                .padding(15)
                .frame(minHeight: 56)
                .overlay(inputOutline(field))
                .submitLabel(.done)
                .onSubmit { focused = nil }
                .accessibilityLabel(Text(saleString(key)))
        }
    }

    private func picker(_ key: String, _ prompt: String, _ value: String, disabled: Bool,
                        id: String, action: @escaping () -> Void) -> some View {
        Button {
            focused = nil
            action()
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 5) {
                    Text(saleString(key)).foregroundStyle(.secondary)
                        .font(.custom("Beiruti-Medium", size: 16, relativeTo: .subheadline))
                    Text(value.isEmpty ? saleString(prompt) : value)
                        .font(.custom("Beiruti-Bold", size: 20))
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                if !disabled { Image(systemName: "chevron.forward").foregroundStyle(.secondary) }
            }
            .padding(15)
            .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .accessibilityIdentifier(id)
    }

    private var genderChoices: some View {
        ForEach(["male", "female", "undefined"], id: \.self) { value in
            let selected = model.gender == value
            Button {
                focused = nil
                model.actions?.saleGender(value)
            } label: {
                Text(saleString(genderKey(value)))
                    .font(.custom("Beiruti-Bold", size: 18))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .foregroundStyle(selected ? PPPetGuideStyle.ink : Color.primary)
                    .background(selected ? PPPetGuideStyle.action.opacity(0.09) : Color(uiColor: .secondarySystemBackground),
                                in: RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(selected ? PPPetGuideStyle.action : .clear))
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(selected ? .isSelected : [])
        }
    }

    private func genderKey(_ value: String) -> String {
        switch value {
        case "male": return "Male"
        case "female": return "Female"
        default: return "ad_gender_unspecified"
        }
    }

    private var genderSelector: some View {
        VStack(alignment: .leading, spacing: 8) {
            label("pp.guide.sale.gender")
            if typeSize.isAccessibilitySize {
                VStack(spacing: 8) { genderChoices }
            } else {
                HStack(spacing: 8) { genderChoices }
            }
        }
    }

    private var review: some View {
        VStack(spacing: 0) {
            if !model.thumbnails.isEmpty {
                Button { go(to: 0, fromReview: true) } label: {
                    Color.clear.frame(height: 218)
                        .overlay { thumbnail(0) }
                        .clipShape(RoundedRectangle(cornerRadius: 20))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(saleString("pp.guide.sale.editMedia")))
            }
            summary(0, model.title)
            summary(1, [model.species, model.breed, model.age + " " + saleString("pp.guide.sale.months"),
                        saleString(genderKey(model.gender))].filter { !$0.isEmpty }.joined(separator: " · "))
            summary(2, saleString("ad_price_qar_title") + " " + model.price + "\n" + model.details)
            summary(3, model.location)
        }
    }

    @ViewBuilder
    private func summary(_ destination: Int, _ text: String) -> some View {
        Button { go(to: destination, fromReview: true) } label: {
            HStack(spacing: 16) {
                Text(text)
                    .font(.custom(destination == 0 ? "Beiruti-Bold" : "Beiruti-Medium", size: destination == 0 ? 23 : 19))
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)
                Spacer()
                Image(systemName: "pencil").foregroundStyle(PPPetGuideStyle.action)
            }
            .padding(.vertical, 15)
            .frame(maxWidth: .infinity, minHeight: 54)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(Text(saleString("pp.guide.sale.revise")))
        Divider()
    }

    private func advance() {
        guard let actions = model.actions, !model.loading, !model.uploading else { return }
        focused = nil
        let range = (step >= 3 || returningToReview) ? (0...3) : (step...step)
        for target in range {
            if let problem = actions.saleIssue(for: target) {
                if target != step { go(to: target, fromReview: true) }
                model.error = problem
                UIAccessibility.post(notification: .announcement, argument: problem)
                return
            }
        }
        if step == 4 {
            actions.saleSubmit()
        } else {
            go(to: returningToReview ? 4 : step + 1, fromReview: false)
        }
    }

    private func go(to destination: Int, fromReview: Bool) {
        focused = nil
        model.error = nil
        returningToReview = fromReview
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) {
            model.step = destination
        }
        DispatchQueue.main.async {
            UIAccessibility.post(notification: .screenChanged, argument: nil)
        }
    }
}
