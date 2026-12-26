"""Source-contract regression for Add New Pet Ad identity, localization, and publish dock motion."""
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SOURCE = (ROOT / "Pure Pets/MainApp/PetsAdsFiles/New Ad/AddNewAd.m").read_text()
FORM_ENGINE_H = (ROOT / "Pure Pets/DesignFiles/PP/PPFormEngine/PPFormEngine.h").read_text()
FORM_ENGINE_M = (ROOT / "Pure Pets/DesignFiles/PP/PPFormEngine/PPFormEngine.m").read_text()


def method(signature: str) -> str:
    start = SOURCE.index(signature)
    next_method = SOURCE.find("\n- (", start + len(signature))
    end = next_method if next_method >= 0 else len(SOURCE)
    return SOURCE[start:end]


def check(name: str, condition: bool) -> None:
    assert condition, name
    print("PASS", name)


init_form = method("- (void)initForm {")
rebuild_form = method("- (void)pp_rebuildFormFields {")
category_card = method("- (UIView *)pp_buildCategoryCardView {")
species_picker = method("- (void)pp_presentMainCategoryPickerForConfig:(PPFormFieldConfig *)config {")
breed_picker = method("- (void)pp_presentSubCategoryPickerForConfig:(PPFormFieldConfig *)config {")
dock_setup = method("- (void)pp_setupFloatingActionDock {")
dock_visibility = method("- (void)pp_setPublishDockVisible:(BOOL)visible animated:(BOOL)animated {")
readiness = method("- (void)pp_updateStudioReadinessRadarAnimated:(BOOL)animated {")
submit = method("- (void)pp_handleAdSubmitIsEditing:(BOOL)isEditing {")
language = method("- (void)pp_handleLanguageDidChange:")
localize_helper = method("- (NSString *)pp_localizedStringForKey:(NSString *)key fallback:(NSString *)fallback")

check(
    "Pinned header is built and hosted outside the scroll view",
    "pp_buildApexHeaderView" in init_form and "[self.view addSubview:header]" in init_form,
)
check(
    "Scrollable form starts below the fixed header",
    "[scroll.topAnchor constraintEqualToAnchor:header.bottomAnchor" in init_form,
)
check(
    "Header is not reinserted into the scrolling content stack on form rebuild",
    "addArrangedSubview:[self pp_buildApexHeaderView]" not in rebuild_form,
)
check(
    "Form scroll view has a stable UI-test/accessibility identifier",
    'scroll.accessibilityIdentifier = @"addNewAd.formScroll";' in init_form,
)
check(
    "Species and Breed are both visible required PPFormInputTypePicker fields",
    "PPFormFieldConfig *catField = [PPFormFieldConfig fieldWithIdentifier:kcategory" in rebuild_form
    and "catField.required = YES;" in rebuild_form
    and "catField.hidden" not in rebuild_form
    and "PPFormFieldConfig *subField = [PPFormFieldConfig fieldWithIdentifier:ksubcategory" in rebuild_form
    and "subField.required = YES;" in rebuild_form
    and "subField.hidden" not in rebuild_form,
)
check(
    "Species and Breed pickers sit side-by-side in one horizontal row with accessibility vertical reflow",
    "@property (nonatomic, assign) UILayoutConstraintAxis layoutAxis;" in FORM_ENGINE_H
    and "UIStackViewDistributionFillEqually" in FORM_ENGINE_M
    and "pairStyle.layoutAxis = isAccessibilityTextSize ? UILayoutConstraintAxisVertical : UILayoutConstraintAxisHorizontal;" in rebuild_form
    and "[self.basicFormView setFields:@[catField, subField]];" in rebuild_form
    and 'self.basicFormView.accessibilityIdentifier = @"addNewAd.speciesBreedRow";' in rebuild_form
    and '[self.basicFormView rowForIdentifier:kcategory].accessibilityIdentifier = @"addNewAd.speciesPicker";' in rebuild_form
    and '[self.basicFormView rowForIdentifier:ksubcategory].accessibilityIdentifier = @"addNewAd.breedPicker";' in rebuild_form,
)
check(
    "Horizontal species chip rail is removed from the Pet identity card",
    "studioSpeciesChipsScrollView" not in category_card
    and "studioSpeciesChipsStack" not in category_card
    and "[UIStackView alloc] initWithArrangedSubviews:@[header, self.basicFormView]" in category_card,
)
check(
    "Species picker updates Breed picker state and readiness in place",
    "[MKM visibleMainKindsSnapshot]" in species_picker
    and "forIdentifier:kcategory]" in species_picker
    and "forIdentifier:ksubcategory]" in species_picker
    and "setFieldEnabled:(kind.SubKindsArray.count > 0) identifier:ksubcategory" in species_picker
    and "[strongSelf pp_updateStudioReadinessRadarAnimated:YES];" in species_picker
    and "[strongSelf pp_updateStudioReadinessRadarAnimated:YES];" in breed_picker,
)
check(
    "Category remains explicitly validated before submit",
    "if (self.adModel.category <= 0)" in submit,
)
check(
    "Localization helper uses missing-key sentinel so equal English keys never fall back to Arabic",
    '@"__PP_MISSING__"' in localize_helper
    and "[Language get:key alter:PPMissingLocalizationSentinel]" in localize_helper
    and "isEqualToString:key" not in localize_helper,
)
check(
    "Pinned header and publish dock localization/RTL state refresh on language change",
    "pp_refreshStudioHeaderLocalization" in language
    and "pp_refreshFloatingDockLocalization" in language
    and "pp_rebuildFormFields" in language,
)
check(
    "Publish dock is hidden by default until listing completeness reaches 100%",
    "self.studioPublishDockVisible = NO;" in dock_setup
    and "dock.hidden = YES;" in dock_setup
    and "dock.transform = [self pp_hiddenPublishDockTransform];" in dock_setup,
)
check(
    "Publish dock slides up from bottom at 100% completeness and slides back down when incomplete",
    "BOOL isComplete = percentage >= 100;" in readiness
    and "BOOL shouldShowPublishDock = (isComplete && !self.isPrefillInProgress) || self.isSubmittingAd;" in readiness
    and "[self pp_setPublishDockVisible:shouldShowPublishDock animated:animated];" in readiness
    and "dock.transform = [self pp_hiddenPublishDockTransform];" in dock_visibility
    and "dock.transform = CGAffineTransformIdentity;" in dock_visibility
    and "UIAccessibilityIsReduceMotionEnabled()" in dock_visibility
    and "studioDockVisibilityAnimationGeneration" in dock_visibility,
)

print("13/13 Add New Pet Ad source-contract checks passed")
