"""Source-contract regression for Add New Pet Ad identity and pinned header."""
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SOURCE = (ROOT / "Pure Pets/MainApp/PetsAdsFiles/New Ad/AddNewAd.m").read_text()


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
species_chips = method("- (void)pp_rebuildSpeciesChips {")
rail_position = method("- (void)pp_scrollSpeciesPickerToLeadingIfNeeded\n{")
chip_tap = method("- (void)pp_handleDynamicSpeciesChipTapped:(UIButton *)sender {")
submit = method("- (void)pp_handleAdSubmitIsEditing:(BOOL)isEditing {")
language = method("- (void)pp_handleLanguageDidChange:")
layout_start = SOURCE.index("-(void)viewDidLayoutSubviews")
layout_end = SOURCE.find("\n- (", layout_start + 1)
layout = SOURCE[layout_start:layout_end if layout_end >= 0 else len(SOURCE)]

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
    "Only the horizontal species chips are visible for main-category selection",
    "catField.hidden = YES;" in rebuild_form
    and "setFields:@[catField, subField]" in rebuild_form
    and "self.studioSpeciesChipsStack" in category_card,
)
check(
    "Breed selector remains visible and required",
    "subField.required = YES;" in rebuild_form and "subField.hidden" not in rebuild_form,
)
check(
    "Category chips still drive the existing category selection flow",
    "pp_handleDynamicSpeciesChipTapped:" in species_chips
    and "setValue:matchedKind.KindName forIdentifier:kcategory" in chip_tap
    and "forIdentifier:ksubcategory" in chip_tap,
)
check(
    "Hidden category remains explicitly validated from the ad model",
    "if (self.adModel.category <= 0)" in submit,
)
check(
    "Pinned header localization/RTL state is refreshed when app language changes",
    "pp_refreshStudioHeaderLocalization" in language,
)
check(
    "Species rail retains its own scroll view and logical RTL direction",
    "self.studioSpeciesChipsScrollView = chipsScroll;" in category_card
    and "scroll.effectiveUserInterfaceLayoutDirection" in rail_position,
)
check(
    "Initial rail position aligns to the logical leading edge in both directions",
    "CGFloat minimumOffsetX" in rail_position
    and "CGFloat maximumOffsetX" in rail_position
    and "isRTL ? maximumOffsetX : minimumOffsetX" in rail_position,
)
check(
    "Rail waits for taxonomy and applies the offset only once after layout",
    "availableKinds.count == 0" in rail_position
    and "studioDidSetInitialSpeciesRailPosition" in rail_position
    and "[self pp_scrollSpeciesPickerToLeadingIfNeeded];" in layout,
)
check(
    "Rebuilt taxonomy requests layout and language changes re-evaluate direction",
    "[self.studioSpeciesChipsScrollView setNeedsLayout];" in species_chips
    and "studioDidSetInitialSpeciesRailPosition = NO;" in language,
)

print("12/12 Add New Pet Ad source-contract checks passed")
